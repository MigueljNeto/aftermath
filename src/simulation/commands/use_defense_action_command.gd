class_name UseDefenseActionCommand
extends Command
## Usa uma ação de comando durante um ataque (ADR-059): morteiro, barricada e
## contra-ataque num lado; socorro de campo na base (side = -1).

var action: StringName
var side: int


func _init(action_id: StringName, on_side: int = -1) -> void:
	action = action_id
	side = on_side


func validate(state: GameState, data: GameData) -> String:
	return DefenseActions.check(state, data, action, side)


func apply(state: GameState, data: GameData) -> void:
	DefenseActions.use(state, data, action, side)
