class_name EventRunner
extends RefCounted
## Dispara acontecimentos e aplica a opção escolhida (ADR-022).


## Acontecimentos de viagem possíveis no trecho atual.
static func travel_candidates(e: ExpeditionState, data: GameData, state: GameState) -> Array[EventDefinition]:
	var near_rebels: bool = _leg_near_rebels(e, data, state)
	var out: Array[EventDefinition] = []
	for ev: EventDefinition in data.events:
		if ev.trigger == EventDefinition.Trigger.TRAVEL and (not ev.near_rebels_only or near_rebels):
			out.append(ev)
	return out


static func arrival_event(type_id: StringName, data: GameData) -> EventDefinition:
	for ev: EventDefinition in data.events:
		if ev.trigger == EventDefinition.Trigger.ARRIVAL and ev.location_type == type_id:
			return ev
	return null


static func situation_event(situation: StringName, data: GameData) -> EventDefinition:
	for ev: EventDefinition in data.events:
		if ev.trigger == EventDefinition.Trigger.SITUATION and ev.situation == situation:
			return ev
	return null


## Deixa o acontecimento esperando a decisão do jogador.
static func trigger(ctx: EffectContext, ev: EventDefinition) -> void:
	ctx.expedition.pending_event = ev.id
	ctx.note("%s: %s" % [ev.title, ev.text])


## A opção pode ser escolhida agora? (ex.: dar comida exige comida nos suprimentos)
static func is_available(option: EventOption, e: ExpeditionState) -> bool:
	return option.requires_supplies == null or e.supplies.covers(option.requires_supplies.to_bag())


## Aplica a opção do acontecimento pendente. Devolve "" ou o motivo da recusa.
static func choose(ctx: EffectContext, option_index: int) -> String:
	var e: ExpeditionState = ctx.expedition
	var ev: EventDefinition = ctx.data.event(e.pending_event)
	if ev == null:
		return "não há decisão pendente"
	if option_index < 0 or option_index >= ev.options.size():
		return "opção inexistente"
	var option: EventOption = ev.options[option_index]
	if not is_available(option, e):
		return "suprimentos insuficientes para esta opção"
	e.pending_event = &""
	e.report.decisions.append("%s: %s" % [ev.title, option.label])
	ctx.note("Decisão: %s" % option.label)
	if ev.trigger == EventDefinition.Trigger.ARRIVAL and option.settles_collection:
		e.collection_settled = true
	for effect: EventEffect in option.effects:
		effect.apply(ctx)
	return ""


## O trecho toca a região dos rebeldes ou uma vizinha dela.
static func _leg_near_rebels(e: ExpeditionState, data: GameData, state: GameState) -> bool:
	var regions: Array[StringName] = [data.world.location(e.current_location()).region_id]
	if e.next_location() != &"":
		regions.append(data.world.location(e.next_location()).region_id)
	for r: RegionDefinition in data.world.regions:
		if state.world.region(r.id).controller != Faction.Kind.REBELS:
			continue
		for id: StringName in regions:
			if id == r.id or id in r.neighbors:
				return true
	return false
