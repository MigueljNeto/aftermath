class_name OptionEstimate
extends RefCounted
## Baixas estimadas de cada opção de um acontecimento, mostradas antes da decisão
## (Fase 4b; achado de balanceamento da 4a: combates de acontecimento são letais
## para grupos pequenos e novos).
##
## A opção é aplicada numa CÓPIA da partida, com as mesmas regras:
## - combates (infectados ou rebeldes) são resolvidos como seriam de verdade;
## - esperas (+N h) contam o desgaste da viagem dessas horas na região atual;
## - efeitos com chance entram pelo valor esperado (perdas × chance).
## As baixas são as líquidas (depois do atendimento com os medicamentos levados).
## Não conta o resto da viagem nem acontecimentos futuros. Não altera o estado real
## nem o RNG da expedição.


## Baixas esperadas (em soldados) se a opção `option_index` for escolhida agora.
## Devolve 0 se não houver decisão pendente ou a opção não existir.
static func losses(state: GameState, data: GameData, expedition_id: int, option_index: int) -> float:
	var copy: GameState = GameState.from_dict(state.to_dict())
	if copy == null:
		return 0.0
	var e: ExpeditionState = ExpeditionQueries.expedition(copy, expedition_id)
	if e == null:
		return 0.0
	var ev: EventDefinition = data.event(e.pending_event)
	if ev == null or option_index < 0 or option_index >= ev.options.size():
		return 0.0
	e.pending_event = &""
	return _effects(EffectContext.make(copy, data, e), ev.options[option_index].effects, 1.0)


## Baixas de todas as opções do acontecimento pendente, em ordem.
static func all_losses(state: GameState, data: GameData, expedition_id: int) -> Array[float]:
	var out: Array[float] = []
	var e: ExpeditionState = ExpeditionQueries.expedition(state, expedition_id)
	var ev: EventDefinition = data.event(e.pending_event) if e != null else null
	if ev == null:
		return out
	for i: int in ev.options.size():
		out.append(losses(state, data, expedition_id, i))
	return out


static func _effects(ctx: EffectContext, effects: Array[EventEffect], weight: float) -> float:
	var total: float = 0.0
	for effect: EventEffect in effects:
		if effect is ChanceEffect:
			var chance_effect: ChanceEffect = effect
			total += _effects(ctx, chance_effect.effects, weight * chance_effect.chance)
			continue
		var before: float = _lost(ctx.expedition)
		if effect is DelayEffect:
			var delay: DelayEffect = effect
			_wait(ctx, delay.hours)
		else:
			effect.apply(ctx)
		total += (_lost(ctx.expedition) - before) * weight
	return total


## Horas paradas: o desgaste da viagem continua (ExpeditionRules._tick).
static func _wait(ctx: EffectContext, hours: int) -> void:
	for _i: int in hours:
		if ctx.expedition.members.is_empty():
			return
		var region: StringName = ExpeditionQueries.current_region(ctx.expedition, ctx.data)
		ExpeditionCombat.field_hour(ctx, region, ExpeditionQueries.density(region, ctx.state.world, ctx.data),
				ctx.data.balance.travel_attrition)


## Baixas acumuladas: mortes inteiras + a fração que ainda não virou morte.
static func _lost(e: ExpeditionState) -> float:
	return e.report.deaths + e.loss_acc
