class_name SetWorkCommand
extends Command
## Trabalho dos moradores (ADR-057): limite de trabalhadores numa frente (-1 = sem
## limite) e turno noturno.

var front: StringName
var limit: int
var night_shift: bool


func _init(front_id: StringName, max_workers: int, night: bool) -> void:
	front = front_id
	limit = max_workers
	night_shift = night


func validate(_state: GameState, _data: GameData) -> String:
	if not front in WorkRules.FRONTS:
		return "frente de trabalho desconhecida"
	if limit < -1:
		return "limite inválido"
	return ""


func apply(state: GameState, _data: GameData) -> void:
	var base: BaseState = state.base
	if limit < 0:
		base.work_limits.erase(front)
	else:
		base.work_limits[front] = limit
	var had: bool = front in base.night_shifts
	if night_shift and not had:
		base.night_shifts.append(front)
		state.events.add(state.hour, "%s: turno noturno aberto." % WorkRules.NAMES[front], false)
	elif not night_shift and had:
		base.night_shifts.erase(front)
		state.events.add(state.hour, "%s: turno noturno fechado." % WorkRules.NAMES[front], false)
