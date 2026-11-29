class_name OpportunityRules
extends RefCounted
## Oportunidades no mapa (ADR-057, item 3): de tempos em tempos o Comando Central lança
## uma carga de um recurso num local descoberto; uma expedição de Recolher que chegue
## ao local antes do prazo a encontra no estoque do local e leva o que couber. Uma por
## vez. Os sorteios saem do hash da semente com a hora, sem consumir o sorteio da
## simulação (as outras regras seguem iguais).


static func tick(state: GameState, data: GameData) -> void:
	var b: BalanceConfig = data.balance
	var o: OpportunityState = state.opportunity
	if o != null:
		if state.hour >= o.expires_hour:
			state.events.add(state.hour, "A carga em %s se perdeu: nenhuma expedição chegou a tempo." % [
					data.world.location(o.location_id).display_name], true)
			state.opportunity = null
			_schedule(state, b)
		return
	if state.next_opportunity_hour < 0:
		_schedule(state, b)
		return
	if state.hour < state.next_opportunity_hour:
		return
	var places: Array[StringName] = candidates(state, data)
	if places.is_empty():
		state.next_opportunity_hour = state.hour + 24
		return
	o = OpportunityState.new()
	o.location_id = places[int(_roll(state, 1) * places.size()) % places.size()]
	o.kind = _pick_kind(_roll(state, 2), b)
	o.amount = roundf(lerpf(b.opportunity_amount_min, b.opportunity_amount_max, _roll(state, 3)))
	o.expires_hour = state.hour + b.opportunity_hours
	state.opportunity = o
	state.events.add(state.hour, "Comando Central: carga de suprimentos lançada em %s (%d de %s). Recolha em até %d h." % [
			data.world.location(o.location_id).display_name, roundi(o.amount),
			ResourceType.display_name(o.kind).to_lower(), b.opportunity_hours], false)


## Locais descobertos onde dá para recolher (fora a base).
static func candidates(state: GameState, data: GameData) -> Array[StringName]:
	var out: Array[StringName] = []
	for def: LocationDefinition in data.world.locations:
		if def.id == data.world.home_location or not state.world.location(def.id).discovered:
			continue
		if data.world.location_type(def.type_id).lootable:
			out.append(def.id)
	return out


## Expedição de Recolher chegou ao destino: a carga, se ainda vale, entra no estoque do local.
static func claim(ctx: EffectContext) -> void:
	var o: OpportunityState = ctx.state.opportunity
	var e: ExpeditionState = ctx.expedition
	if o == null or o.location_id != e.destination or e.objective != ExpeditionState.Objective.COLLECT:
		return
	var stock: ResourceBag = ctx.state.world.location(o.location_id).stock
	stock.set_amount(o.kind, stock.amount(o.kind) + o.amount)
	ctx.note("Carga do Comando Central encontrada: %d de %s." % [roundi(o.amount),
			ResourceType.display_name(o.kind).to_lower()])
	ctx.state.events.add(ctx.state.hour, "Expedição %d achou a carga do Comando Central em %s." % [e.id,
			ctx.data.world.location(o.location_id).display_name], false)
	ctx.state.opportunity = null
	ctx.state.world.version += 1
	_schedule(ctx.state, ctx.data.balance)


static func hours_left(state: GameState) -> int:
	return maxi(0, state.opportunity.expires_hour - state.hour) if state.opportunity != null else 0


static func _schedule(state: GameState, b: BalanceConfig) -> void:
	var days: float = lerpf(b.opportunity_min_days, b.opportunity_max_days, _roll(state, 0))
	state.next_opportunity_hour = state.hour + roundi(days * 24.0)


static func _pick_kind(r: float, b: BalanceConfig) -> ResourceType.Kind:
	var total: float = 0.0
	for w: float in b.opportunity_weights:
		total += w
	var acc: float = 0.0
	for kind: ResourceType.Kind in ResourceType.all():
		acc += b.opportunity_weights[kind] / total
		if r < acc:
			return kind
	return ResourceType.Kind.AMMO


## 0..1 do hash da semente da partida, da hora e de `salt`.
static func _roll(state: GameState, salt: int) -> float:
	return float(hash([state.base.name_seed, state.hour, salt, &"opportunity"]) & 0xffffff) / 16777216.0
