class_name ChooseEventOptionCommand
extends Command
## Responde ao acontecimento pendente de uma expedição.

const ERR_EXPEDITION: String = "expedição inexistente"

var expedition_id: int
var option_index: int


func _init(id: int, index: int) -> void:
	expedition_id = id
	option_index = index


func validate(state: GameState, data: GameData) -> String:
	var e: ExpeditionState = ExpeditionQueries.expedition(state, expedition_id)
	if e == null or not e.is_active():
		return ERR_EXPEDITION
	var ev: EventDefinition = data.event(e.pending_event)
	if ev == null:
		return "não há decisão pendente"
	if option_index < 0 or option_index >= ev.options.size():
		return "opção inexistente"
	if not EventRunner.is_available(ev.options[option_index], e):
		return "suprimentos insuficientes para esta opção"
	return ""


func apply(state: GameState, data: GameData) -> void:
	var e: ExpeditionState = ExpeditionQueries.expedition(state, expedition_id)
	var ctx := EffectContext.make(state, data, e)
	EventRunner.choose(ctx, option_index)
	if e.members.is_empty():
		e.phase = ExpeditionState.Phase.LOST
		e.report.finished_hour = state.hour
		state.events.add(state.hour, "Expedição %d perdida: nenhum soldado sobreviveu." % e.id, true)
