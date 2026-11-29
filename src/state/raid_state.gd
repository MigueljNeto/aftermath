class_name RaidState
extends RefCounted
## Incursão rebelde contra a base.
## Os soldados saem da guarnição da região rebelde, marcham pelas rotas, atacam a base e
## voltam (com metade das baixas ou depois do tempo máximo).

enum Phase { MARCHING, ATTACKING, RETURNING }

const _PHASE_IDS: Array[String] = ["marching", "attacking", "returning"]
const _PHASE_NAMES: Array[String] = ["Marchando", "Atacando", "Recuando"]

var id: int
var soldiers: int = 0
var start_soldiers: int = 0
var phase: Phase = Phase.MARCHING
## Horas na fase atual: de marcha e, depois de chegar, de ataque (Go: RaidHours).
var hours: int = 0
## Região rebelde de onde saiu (para onde volta).
var home_region: StringName
## Caminho atual (na volta, invertido a partir de onde estava).
var path: Array[StringName] = []
var position_index: int = 0
var leg_progress: float = 0.0
## Frações acumuladas de baixas e de força excedente (saque e dano).
var loss_acc: float = 0.0
var capture_acc: float = 0.0
## Posto atacado (ID do local; &"" = a base) (ADR-066).
var target_post: StringName = &""


static func phase_name(p: Phase) -> String:
	return _PHASE_NAMES[p]


func current_location() -> StringName:
	return path[position_index]


func next_location() -> StringName:
	return path[position_index + 1] if position_index < path.size() - 1 else &""


func to_dict() -> Dictionary:
	var path_list: Array[String] = []
	for p: StringName in path:
		path_list.append(String(p))
	return {"id": id, "soldiers": soldiers, "start_soldiers": start_soldiers, "phase": _PHASE_IDS[phase],
			"hours": hours, "home_region": String(home_region), "path": path_list,
			"position_index": position_index, "leg_progress": StateIO.encode_float(leg_progress),
			"loss_acc": StateIO.encode_float(loss_acc), "capture_acc": StateIO.encode_float(capture_acc),
			"target_post": String(target_post)}


func targets_base() -> bool:
	return target_post == &""


## Atacando a base agora (as que atacam postos ficam de fora).
func attacks_base() -> bool:
	return phase == Phase.ATTACKING and target_post == &""


static func from_dict(d: Dictionary) -> RaidState:
	var phase_value: Variant = d.get("phase")
	var home_value: Variant = d.get("home_region")
	var path_value: Variant = StateIO.string_list(d.get("path"))
	if not phase_value is String or not home_value is String or path_value == null:
		push_error("RaidState: dados inválidos: %s" % [d])
		return null
	for key: String in ["leg_progress", "loss_acc", "capture_acc"]:
		if not StateIO.is_float(d.get(key)):
			push_error("RaidState: %s inválido" % key)
			return null
	for key: String in ["id", "soldiers", "start_soldiers", "hours", "position_index"]:
		if not StateIO.is_whole(d.get(key)):
			push_error("RaidState: %s inválido" % key)
			return null
	var phase_text: String = phase_value
	var phase_index: int = _PHASE_IDS.find(phase_text)
	var path_strings: Array[String] = path_value
	if phase_index < 0 or path_strings.is_empty():
		push_error("RaidState: fase ou caminho inválidos: %s" % [d])
		return null
	var r := RaidState.new()
	r.id = StateIO.to_int(d.get("id"))
	r.soldiers = StateIO.to_int(d.get("soldiers"))
	r.start_soldiers = StateIO.to_int(d.get("start_soldiers"))
	r.phase = phase_index as Phase
	r.hours = StateIO.to_int(d.get("hours"))
	var home_text: String = home_value
	r.home_region = StringName(home_text)
	for p: String in path_strings:
		r.path.append(StringName(p))
	r.position_index = mini(StateIO.to_int(d.get("position_index")), r.path.size() - 1)
	r.leg_progress = StateIO.decode_float(d.get("leg_progress"))
	r.loss_acc = StateIO.decode_float(d.get("loss_acc"))
	r.capture_acc = StateIO.decode_float(d.get("capture_acc"))
	var post_value: Variant = d.get("target_post", "")
	if post_value is String:
		var post_text: String = post_value
		r.target_post = StringName(post_text)
	return r
