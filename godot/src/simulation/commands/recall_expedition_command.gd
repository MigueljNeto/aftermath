class_name RecallExpeditionCommand
extends Command
## Manda a expedição desistir do objetivo e voltar para a base.

var expedition_id: int


func _init(id: int) -> void:
	expedition_id = id


func validate(state: GameState, _data: GameData) -> String:
	var e: ExpeditionState = ExpeditionQueries.expedition(state, expedition_id)
	if e == null or not e.is_active():
		return "expedição inexistente"
	if e.phase == ExpeditionState.Phase.RETURNING:
		return "a expedição já está voltando"
	if e.pending_event != &"":
		return "responda primeiro ao acontecimento"
	return ""


func apply(state: GameState, data: GameData) -> void:
	var e: ExpeditionState = ExpeditionQueries.expedition(state, expedition_id)
	ExpeditionRules.turn_back(e, data)
	e.report.add_line(state.hour, "Ordem de recuo: a expedição volta para a base.")
