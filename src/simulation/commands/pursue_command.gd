class_name PursueCommand
extends Command
## O grupo do herói persegue uma horda ou um bando errante (ADR-067).

var kind: StringName
var target_id: int


func _init(target_kind: StringName, id: int) -> void:
	kind = target_kind
	target_id = id


func validate(state: GameState, data: GameData) -> String:
	if state.party == null or data.city == null:
		return "o grupo do herói não está fora"
	if state.party.has_contact():
		return "responda primeiro ao contato"
	if PartyRules.pursuit_tile(state, data, kind, target_id) == Vector2.INF:
		return "o alvo não existe mais"
	return ""


func apply(state: GameState, data: GameData) -> void:
	state.party.task_kind = &""
	PartyRules.pursue(state, data, kind, target_id)
