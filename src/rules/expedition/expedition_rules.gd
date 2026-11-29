class_name ExpeditionRules
extends RefCounted
## O andamento das expedições, hora a hora.
##
## Ordem de uma hora: consumo → desgaste (combate de campo do Go × 0,5) →
## perda total? → situações (comida, munição, metade do grupo) → espera, movimento
## ou atividade no destino. Uma expedição com acontecimento pendente não avança.


## Cria a expedição (o comando já validou tudo).
static func launch(state: GameState, data: GameData, destination: StringName, objective: ExpeditionState.Objective,
		soldier_ids: Array[int], supplies: ResourceBag) -> ExpeditionState:
	var e := ExpeditionState.new()
	e.id = state.next_expedition_id
	state.next_expedition_id += 1
	e.objective = objective
	e.destination = destination
	var result: Dictionary = WorldQueries.shortest_path(data.world.home_location, destination, data.world,
			data.balance, state.world, true)
	var path: Array[StringName] = result["path"]
	e.path = path
	for id: int in soldier_ids:
		for s: SoldierState in state.base.soldiers:
			if s.id == id:
				e.members.append(s)
				state.base.soldiers.erase(s)
				break
	e.start_size = e.members.size()
	for s: SoldierState in e.members:
		e.report.member_ids.append(s.id)
	e.supplies = supplies.duplicate_bag()
	state.base.stock = state.base.stock.sub(supplies)
	e.rng = SimRng.with_seed(state.rng.randi_range(0, 2147483647))
	e.report.launched_hour = state.hour
	e.report.start_soldiers = e.start_size
	e.report.supplies_taken = supplies.duplicate_bag()
	state.expeditions.append(e)
	var name: String = data.world.location(destination).display_name
	if not state.world.location(destination).discovered:
		name = "um local desconhecido"
	e.report.add_line(state.hour, "Partida com %d soldados para %s (%s)." % [e.start_size, name,
			ExpeditionState.objective_name(objective).to_lower()])
	state.events.add(state.hour, "Expedição %d partiu para %s." % [e.id, name], false)
	return e


## Avança 1 hora em todas as expedições ativas.
static func tick_all(state: GameState, data: GameData) -> void:
	for e: ExpeditionState in state.expeditions:
		if e.is_active() and e.pending_event == &"":
			_tick(EffectContext.make(state, data, e))


static func _tick(ctx: EffectContext) -> void:
	var e: ExpeditionState = ctx.expedition
	_consume(ctx)
	var region: StringName = ExpeditionQueries.current_region(e, ctx.data)
	var escorted: bool = e.objective == ExpeditionState.Objective.CONVOY and PartyRules.escorting(ctx.state, ctx.data, e)
	if not escorted:
		ExpeditionCombat.field_hour(ctx, region, ExpeditionQueries.density(region, ctx.state.world, ctx.data),
				ctx.data.balance.travel_attrition)
	if e.members.is_empty():
		_lose(ctx)
		return
	if _check_situations(ctx):
		return
	if e.wait_hours > 0:
		e.wait_hours -= 1
	elif e.phase == ExpeditionState.Phase.OUTBOUND or e.phase == ExpeditionState.Phase.RETURNING:
		_travel(ctx)
	elif e.phase == ExpeditionState.Phase.AT_DESTINATION:
		_at_destination(ctx)


## Sustento (Go: 0,15 alimento e 0,05 munição por soldado por dia; sobreviventes
## comem como soldados), combustível em movimento e fome (Go: 5% a cada 24 h).
static func _consume(ctx: EffectContext) -> void:
	var e: ExpeditionState = ctx.expedition
	var b: BalanceConfig = ctx.data.balance
	var eaters: int = e.members.size() + e.survivors
	var food: float = b.soldier_upkeep.food * eaters / 24.0
	var ammo: float = b.soldier_upkeep.ammo * e.members.size() / 24.0
	var hungry: bool = e.supplies.amount(ResourceType.Kind.FOOD) < food
	e.supplies.set_amount(ResourceType.Kind.FOOD, maxf(0.0, e.supplies.amount(ResourceType.Kind.FOOD) - food))
	e.supplies.set_amount(ResourceType.Kind.AMMO, maxf(0.0, e.supplies.amount(ResourceType.Kind.AMMO) - ammo))
	if e.is_moving():
		var fuel: float = b.fuel_per_soldier_hour * e.members.size()
		e.supplies.set_amount(ResourceType.Kind.FUEL, maxf(0.0, e.supplies.amount(ResourceType.Kind.FUEL) - fuel))
	if not hungry:
		e.starving_hours = 0
		return
	e.starving_hours += 1
	if e.starving_hours % b.famine_interval_hours == 0:
		var dead: int = PopulationRules.loss_of(e.members.size(), b.famine_loss)
		for _i: int in dead:
			ExpeditionCombat.kill_one(e)
		ctx.note("Fome: %d soldado(s) morreram." % dead)


## Situações que pedem decisão (cada uma só uma vez por expedição).
static func _check_situations(ctx: EffectContext) -> bool:
	var e: ExpeditionState = ctx.expedition
	var checks: Array[Array] = [
		[EventDefinition.FOOD_OUT, e.supplies.amount(ResourceType.Kind.FOOD) <= 0.0],
		[EventDefinition.AMMO_OUT, e.supplies.amount(ResourceType.Kind.AMMO) <= 0.0],
		[EventDefinition.HALF_LOST, e.report.deaths * 2 >= e.start_size],
	]
	for check: Array in checks:
		var situation: StringName = check[0]
		var happening: bool = check[1]
		if happening and not situation in e.fired and e.phase != ExpeditionState.Phase.RETURNED:
			e.fired.append(situation)
			var ev: EventDefinition = EventRunner.situation_event(situation, ctx.data)
			if ev != null:
				EventRunner.trigger(ctx, ev)
				return true
	return false


static func _travel(ctx: EffectContext) -> void:
	var e: ExpeditionState = ctx.expedition
	if e.phase == ExpeditionState.Phase.RETURNING and e.position_index == 0:
		# Recuou antes de sair do lugar (ainda na base): chega na hora.
		_deliver(ctx)
		return
	if not e.leg_event_rolled and e.objective == ExpeditionState.Objective.CONVOY \
			and PartyRules.escorting(ctx.state, ctx.data, e):
		e.leg_event_rolled = true # escoltado pelo grupo do herói: sem acontecimentos de viagem
	if not e.leg_event_rolled:
		e.leg_event_rolled = true
		var route: RouteDefinition = ExpeditionQueries.leg_route(e, ctx.data.world)
		var danger: ThreatLevel.Level = WorldQueries.route_danger(route, ctx.data.world, ctx.state.world)
		if e.rng.randf() < ctx.data.balance.travel_event_chance[danger]:
			var candidates: Array[EventDefinition] = EventRunner.travel_candidates(e, ctx.data, ctx.state)
			if not candidates.is_empty():
				EventRunner.trigger(ctx, candidates[e.rng.randi_range(0, candidates.size() - 1)])
				return
	# Sem combustível, anda na metade da velocidade (Go).
	e.leg_progress += 1.0 if e.supplies.amount(ResourceType.Kind.FUEL) > 0.0 else 0.5
	if e.leg_progress < ExpeditionQueries.leg_hours(e, ctx.data):
		return
	e.position_index += 1 if e.phase == ExpeditionState.Phase.OUTBOUND else -1
	e.leg_progress = 0.0
	e.leg_event_rolled = false
	var here: StringName = e.current_location()
	if DiscoveryRules.explore_location(here, ctx.data.world, ctx.state.world) \
			and not ctx.state.world.location(here).id in e.report.discovered:
		e.report.discovered.append(here)
	ctx.note("Chegada a %s." % ctx.data.world.location(here).display_name)
	if e.phase == ExpeditionState.Phase.OUTBOUND and e.position_index == e.path.size() - 1:
		e.phase = ExpeditionState.Phase.AT_DESTINATION
		OpportunityRules.claim(ctx)
	elif e.phase == ExpeditionState.Phase.RETURNING and e.position_index == 0:
		_deliver(ctx)


## No destino: acontecimento de chegada → coleta padrão (se o objetivo é Recolher e a
## escolha não decidiu a coleta) → volta.
static func _at_destination(ctx: EffectContext) -> void:
	var e: ExpeditionState = ctx.expedition
	var loc: LocationDefinition = ctx.data.world.location(e.destination)
	if e.objective == ExpeditionState.Objective.STRIKE:
		_strike(ctx)
		return
	if e.objective == ExpeditionState.Objective.CONVOY:
		ConvoyRules.arrive(ctx)
		turn_back(e, ctx.data)
		ctx.note("Início da volta.")
		return
	if not e.arrival_done:
		e.arrival_done = true
		var ev: EventDefinition = EventRunner.arrival_event(loc.type_id, ctx.data)
		if ev != null:
			EventRunner.trigger(ctx, ev)
			return
	if not e.collection_settled:
		e.collection_settled = true
		var lootable: bool = ctx.data.world.location_type(loc.type_id).lootable
		if e.objective == ExpeditionState.Objective.COLLECT and lootable:
			e.site_hours_left = ctx.data.balance.collect_hours
			ctx.note("Coleta em andamento (%d h)." % e.site_hours_left)
			return
	if e.site_hours_left > 0:
		e.site_hours_left -= 1
		if e.site_hours_left == 0:
			collect(ctx, 1.0, &"")
		return
	turn_back(e, ctx.data)
	ctx.note("Início da volta.")


## "Combater horda": no lugar do acontecimento de chegada e da coleta, combate a horda
## que se reúne no destino por algumas horas (ou até ela partir ou acabar) e volta.
static func _strike(ctx: EffectContext) -> void:
	var e: ExpeditionState = ctx.expedition
	if not e.arrival_done:
		e.arrival_done = true
		e.collection_settled = true
		e.site_hours_left = ctx.data.balance.horde_strike_hours
		ctx.note("Combate com a horda (até %d h)." % e.site_hours_left)
	var h: HordeState = HordeRules.gathering_at(ctx.state, e.destination)
	if e.site_hours_left > 0 and h != null and h.count > 0.0:
		var kills: float = ExpeditionCombat.horde_hour(ctx, h)
		e.strike_kills += kills
		e.site_hours_left -= 1
		if e.members.is_empty() or e.site_hours_left > 0:
			return
	elif h == null:
		ctx.note("Não há mais horda reunida aqui.")
	ctx.note("Combate com a horda encerrado: %d infectados abatidos." % roundi(e.strike_kills))
	e.site_hours_left = 0
	turn_back(e, ctx.data)
	ctx.note("Início da volta.")


## Coleta no destino: `fraction` do que o local tem (ou só de um recurso), até a
## capacidade de carga, proporcional ao que há. Só com o objetivo Recolher.
static func collect(ctx: EffectContext, fraction: float, only: StringName) -> void:
	var e: ExpeditionState = ctx.expedition
	if e.objective != ExpeditionState.Objective.COLLECT:
		ctx.note("O objetivo é explorar: nada foi recolhido.")
		return
	var stock: ResourceBag = ctx.state.world.location(e.destination).stock
	var wanted := ResourceBag.new()
	var total: float = 0.0
	for kind: ResourceType.Kind in ResourceType.all():
		if only == &"" or ResourceType.id_of(kind) == only:
			wanted.set_amount(kind, stock.amount(kind) * fraction)
			total += stock.amount(kind) * fraction
	var room: float = ExpeditionQueries.cargo_room(e, ctx.data)
	var ratio: float = 1.0 if total <= room or total == 0.0 else room / total
	var taken: ResourceBag = wanted.scale(ratio)
	ctx.state.world.location(e.destination).stock = stock.sub(taken)
	e.cargo = e.cargo.add(taken)
	ctx.state.world.version += 1
	ctx.note("Recolhido: %s." % taken.describe_whole())


## Desiste do objetivo e volta pelo mesmo caminho.
static func turn_back(e: ExpeditionState, data: GameData) -> void:
	if e.phase == ExpeditionState.Phase.RETURNING or not e.is_active():
		return
	if e.phase == ExpeditionState.Phase.OUTBOUND and e.leg_progress > 0.0:
		# No meio de um trecho: passa a ir do próximo local de volta ao anterior,
		# já tendo percorrido o que falta do trecho de ida.
		var leg: float = ExpeditionQueries.leg_hours(e, data)
		e.position_index += 1
		e.phase = ExpeditionState.Phase.RETURNING
		e.leg_progress = maxf(0.0, leg - e.leg_progress)
	else:
		e.phase = ExpeditionState.Phase.RETURNING
		e.leg_progress = 0.0
	e.leg_event_rolled = false
	e.site_hours_left = 0
	e.arrival_done = true
	e.collection_settled = true


## Retorno à base: soldados, carga, suprimentos que sobraram e sobreviventes.
static func _deliver(ctx: EffectContext) -> void:
	var e: ExpeditionState = ctx.expedition
	var base: BaseState = ctx.state.base
	for s: SoldierState in e.members:
		base.soldiers.append(s)
		var promotion: String = RankRules.complete_mission(s, ctx.state.hour, "Expedição %d" % e.id, ctx.data.balance)
		if promotion != "":
			ctx.note(promotion)
			ctx.state.events.add(ctx.state.hour, promotion, false)
	var returned: int = e.members.size()
	# Os soldados agora pertencem só à base (nada de o mesmo objeto em dois lugares:
	# o save os separaria e a partida carregada divergiria).
	e.members.clear()
	var delivered: ResourceBag = e.cargo.add(e.supplies)
	var limit: float = BaseQueries.storage_capacity(base, ctx.data)
	var before: ResourceBag = base.stock.duplicate_bag()
	for kind: ResourceType.Kind in ResourceType.all():
		base.stock.set_amount(kind, minf(limit, base.stock.amount(kind) + delivered.amount(kind)))
	e.report.delivered = base.stock.sub(before)
	var lost: ResourceBag = delivered.sub(e.report.delivered)
	var lost_total: float = 0.0
	for kind: ResourceType.Kind in ResourceType.all():
		if lost.amount(kind) < 0.5: # ignora resíduos de arredondamento
			lost.set_amount(kind, 0.0)
		lost_total += lost.amount(kind)
	if lost_total > 0.0:
		ctx.note("Não coube no armazém: %s." % lost.describe_whole())
	var room: int = maxi(0, BaseQueries.housing_capacity(base, ctx.data) - base.population)
	var arriving: int = mini(e.survivors, room)
	base.population += arriving
	e.report.survivors_delivered = arriving
	e.phase = ExpeditionState.Phase.RETURNED
	e.report.finished_hour = ctx.state.hour
	ctx.note("Retorno à base com %d soldado(s). Trazido: %s." % [returned, e.report.delivered.describe_whole()])
	if not e.report.fallen.is_empty():
		ctx.note("Mortos: %s." % ", ".join(e.report.fallen))
	if arriving < e.survivors:
		ctx.note("%d sobrevivente(s) não couberam no abrigo." % (e.survivors - arriving))
	ctx.state.events.add(ctx.state.hour, "Expedição %d voltou: %d de %d soldados, %s." % [e.id, returned,
			e.start_size, e.report.delivered.describe_whole()], e.report.deaths > 0)


static func _lose(ctx: EffectContext) -> void:
	var e: ExpeditionState = ctx.expedition
	e.phase = ExpeditionState.Phase.LOST
	e.report.finished_hour = ctx.state.hour
	ctx.note("Todos os soldados morreram. A expedição foi perdida.")
	if not e.report.fallen.is_empty():
		ctx.note("Mortos: %s." % ", ".join(e.report.fallen))
	ctx.state.events.add(ctx.state.hour, "Expedição %d perdida: nenhum soldado sobreviveu." % e.id, true)
