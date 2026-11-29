class_name HordeState
extends RefCounted
## Uma horda: grande grupo de infectados
## que se reúne numa região, marcha pelas rotas até o alvo (a base ou a região dos
## rebeldes) e o ataca. Enquanto existe,
## seus infectados saem da contagem da região; ao se dispersar, voltam a ela.

enum Phase { FORMING, MARCHING, ATTACKING }

const _PHASE_IDS: Array[String] = ["forming", "marching", "attacking"]
const _PHASE_NAMES: Array[String] = ["Reunindo", "Marchando", "Atacando"]

var id: int
var count: float = 0.0
## Tamanho que a horda terá ao fim da reunião (cresce aos poucos até ele; os abates de
## uma expedição o reduzem).
var target: float = 0.0
var phase: Phase = Phase.FORMING
## Horas na fase atual.
var hours: int = 0
## Região de origem (para o aviso e para onde voltar se não houver caminho).
var origin_region: StringName
## Região atacada: &"" = a base do jogador; senão, a região dos rebeldes.
var target_region: StringName = &""
## Posto atacado (ID do local; &"" = não é um posto) (ADR-066).
var target_post: StringName = &""
## Baixas fracionárias acumuladas no ataque aos rebeldes (soldados e sobreviventes).
var soldier_loss_acc: float = 0.0
var survivor_loss_acc: float = 0.0
## Rebeldes mortos neste ataque (para o aviso do fim).
var rebels_killed: int = 0
var survivors_lost: int = 0
## Caminho de locais da origem até o alvo.
var path: Array[StringName] = []
## Índice em `path` do último local alcançado.
var position_index: int = 0
## Horas andadas no trecho atual.
var leg_progress: float = 0.0


static func phase_name(p: Phase) -> String:
	return _PHASE_NAMES[p]


func targets_base() -> bool:
	return target_region == &"" and target_post == &""


func targets_post() -> bool:
	return target_post != &""


func current_location() -> StringName:
	return path[position_index]


func next_location() -> StringName:
	return path[position_index + 1] if position_index < path.size() - 1 else &""


func to_dict() -> Dictionary:
	var path_list: Array[String] = []
	for p: StringName in path:
		path_list.append(String(p))
	return {"id": id, "count": StateIO.encode_float(count), "target": StateIO.encode_float(target), "phase": _PHASE_IDS[phase], "hours": hours,
			"origin_region": String(origin_region), "path": path_list, "position_index": position_index,
			"leg_progress": StateIO.encode_float(leg_progress), "target_region": String(target_region),
			"soldier_loss_acc": StateIO.encode_float(soldier_loss_acc),
			"survivor_loss_acc": StateIO.encode_float(survivor_loss_acc),
			"rebels_killed": rebels_killed, "survivors_lost": survivors_lost, "target_post": String(target_post)}


static func from_dict(d: Dictionary) -> HordeState:
	var phase_value: Variant = d.get("phase")
	var origin_value: Variant = d.get("origin_region")
	var path_value: Variant = StateIO.string_list(d.get("path"))
	if not phase_value is String or not origin_value is String or path_value == null \
			or not StateIO.is_float(d.get("count")) or not StateIO.is_float(d.get("leg_progress")):
		push_error("HordeState: dados inválidos: %s" % [d])
		return null
	for key: String in ["id", "hours", "position_index"]:
		if not StateIO.is_whole(d.get(key)):
			push_error("HordeState: %s inválido" % key)
			return null
	var phase_text: String = phase_value
	var phase_index: int = _PHASE_IDS.find(phase_text)
	var path_strings: Array[String] = path_value
	if phase_index < 0 or path_strings.is_empty():
		push_error("HordeState: fase ou caminho inválidos: %s" % [d])
		return null
	var h := HordeState.new()
	h.id = StateIO.to_int(d.get("id"))
	h.count = StateIO.decode_float(d.get("count"))
	var target_value: Variant = d.get("target", d.get("count"))
	if not StateIO.is_float(target_value):
		push_error("HordeState: alvo inválido")
		return null
	h.target = StateIO.decode_float(target_value)
	h.phase = phase_index as Phase
	h.hours = StateIO.to_int(d.get("hours"))
	var origin_text: String = origin_value
	h.origin_region = StringName(origin_text)
	for p: String in path_strings:
		h.path.append(StringName(p))
	h.position_index = mini(StateIO.to_int(d.get("position_index")), h.path.size() - 1)
	h.leg_progress = StateIO.decode_float(d.get("leg_progress"))
	# Campos opcionais (saves de antes do ataque aos rebeldes miram a base).
	var target_region_value: Variant = d.get("target_region", "")
	if target_region_value is String:
		var target_region_text: String = target_region_value
		h.target_region = StringName(target_region_text)
	for key: String in ["soldier_loss_acc", "survivor_loss_acc"]:
		if d.has(key) and StateIO.is_float(d.get(key)):
			h.set(key, StateIO.decode_float(d.get(key)))
	for key: String in ["rebels_killed", "survivors_lost"]:
		if d.has(key) and StateIO.is_whole(d.get(key)):
			h.set(key, StateIO.to_int(d.get(key)))
	var post_value: Variant = d.get("target_post", "")
	if post_value is String:
		var post_text: String = post_value
		h.target_post = StringName(post_text)
	return h
