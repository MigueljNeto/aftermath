class_name ConvoyRules
extends RefCounted
## Comboio automático entre a base e cada posto (ADR-066): a cada convoy_interval_days sai
## com a escolta do posto (os mais preparados da base), leva civis ociosos para as vagas,
## comida para o posto aguentar até o próximo comboio e, se pedido, os materiais do
## próximo nível; volta com o que o posto juntou. É uma expedição (rotas, desgaste e
## acontecimentos), sem limite de carga (veículos).

## Sem escolta disponível, tenta de novo depois destas horas.
const RETRY_HOURS: int = 24


static func tick(state: GameState, data: GameData) -> void:
	for post: PostState in state.posts:
		if post.next_convoy_hour < 0 or state.hour < post.next_convoy_hour or active_for(state, post.location_id) != null:
			continue
		if launch(state, data, post):
			post.next_convoy_hour = state.hour + data.balance.convoy_interval_days * 24
		else:
			post.next_convoy_hour = state.hour + RETRY_HOURS


static func active_for(state: GameState, location_id: StringName) -> ExpeditionState:
	for e: ExpeditionState in ExpeditionQueries.active(state):
		if e.objective == ExpeditionState.Objective.CONVOY and e.destination == location_id:
			return e
	return null


static func upgrade_cost(post: PostState, b: BalanceConfig) -> float:
	if post.level >= PostRules.MAX_LEVEL:
		return -1.0
	return b.post_upgrade_materials[post.level - 1]


## Comida que o posto precisa receber para aguentar um intervalo de comboio.
static func food_needed(post: PostState, data: GameData, arriving: int) -> float:
	var b: BalanceConfig = data.balance
	var daily: float = PostRules.daily_food(post, b) + b.civilian_upkeep.food * arriving
	if PostRules.resource_of(data, post.location_id) == ResourceType.Kind.FOOD:
		daily -= mini(post.civilians + arriving, PostRules.slots(post, b)) * b.post_production_per_civilian
	return maxf(0.0, daily * b.convoy_interval_days - post.stock.amount(ResourceType.Kind.FOOD))


static func launch(state: GameState, data: GameData, post: PostState) -> bool:
	var b: BalanceConfig = data.balance
	var name: String = data.world.location(post.location_id).display_name
	var escort: Array[SoldierState] = ExpeditionQueries.most_prepared(state.base.soldiers, b).slice(0, post.escort)
	if escort.is_empty():
		state.events.add(state.hour, "Comboio para %s adiado: nenhum soldado na base para escoltar." % name, true)
		return false
	var est: Dictionary = ExpeditionQueries.estimate(state, data, post.location_id, escort, ExpeditionState.Objective.CONVOY)
	var est_hours: int = est["hours"]
	if est_hours < 0:
		state.events.add(state.hour, "Comboio para %s adiado: não há rota conhecida." % name, true)
		return false
	var supplies: ResourceBag = est["supplies"]
	for kind: ResourceType.Kind in ResourceType.all():
		supplies.set_amount(kind, minf(supplies.amount(kind), state.base.stock.amount(kind)))
	var ids: Array[int] = []
	for s: SoldierState in escort:
		ids.append(s.id)
	var e: ExpeditionState = ExpeditionRules.launch(state, data, post.location_id, ExpeditionState.Objective.CONVOY,
			ids, supplies)
	var arriving: int = mini(maxi(0, PostRules.slots(post, b) - post.civilians), WorkRules.idle(state.base, data))
	state.base.population -= arriving
	e.convoy_civilians = arriving
	e.report_seen = true # comboio de rotina: o relatório fica na Central, sem abrir sozinho
	var cargo := ResourceBag.new()
	cargo.set_amount(ResourceType.Kind.FOOD, minf(food_needed(post, data, arriving), state.base.stock.amount(ResourceType.Kind.FOOD)))
	var cost: float = upgrade_cost(post, b)
	if post.upgrade_requested and cost > 0.0 and state.base.stock.amount(ResourceType.Kind.MATERIALS) >= cost:
		cargo.set_amount(ResourceType.Kind.MATERIALS, cost)
	state.base.stock = state.base.stock.sub(cargo)
	e.cargo = cargo
	e.report.add_line(state.hour, "Comboio para %s: %d civis, %s." % [name, arriving,
			cargo.describe_whole() if not cargo.is_zero() else "sem carga"])
	return true


## Chegada ao posto: entrega civis e carga, sobe de nível se levou os materiais e
## recolhe a produção (deixa comida para o próximo intervalo).
static func arrive(ctx: EffectContext) -> void:
	var e: ExpeditionState = ctx.expedition
	var state: GameState = ctx.state
	var data: GameData = ctx.data
	var b: BalanceConfig = data.balance
	var post: PostState = PostRules.post_at(state, e.destination)
	if post == null:
		e.survivors += e.convoy_civilians
		e.convoy_civilians = 0
		ctx.note("O posto não existe mais: o comboio volta com tudo.")
		return
	post.civilians += e.convoy_civilians
	var cost: float = upgrade_cost(post, b)
	var materials: float = e.cargo.amount(ResourceType.Kind.MATERIALS)
	if post.upgrade_requested and cost > 0.0 and materials >= cost:
		post.level += 1
		post.upgrade_requested = false
		e.cargo.set_amount(ResourceType.Kind.MATERIALS, materials - cost)
		state.events.add(state.hour, "%s subiu para o nível %d." % [data.world.location(post.location_id).display_name,
				post.level], false)
		state.world.version += 1
	post.stock = post.stock.add(e.cargo)
	ctx.note("Entregue no posto: %d civis e %s." % [e.convoy_civilians, e.cargo.describe_whole() if not e.cargo.is_zero() else "nada"])
	e.convoy_civilians = 0
	var reserve: float = PostRules.daily_food(post, b) * b.convoy_interval_days
	var pickup: ResourceBag = post.stock.duplicate_bag()
	pickup.set_amount(ResourceType.Kind.FOOD, maxf(0.0, pickup.amount(ResourceType.Kind.FOOD) - reserve))
	for kind: ResourceType.Kind in ResourceType.all():
		pickup.set_amount(kind, floorf(pickup.amount(kind)))
	post.stock = post.stock.sub(pickup)
	e.cargo = pickup
	ctx.note("Recolhido no posto: %s." % (pickup.describe_whole() if not pickup.is_zero() else "nada"))
