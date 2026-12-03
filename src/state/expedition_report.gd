class_name ExpeditionReport
extends RefCounted
## Relatório de uma expedição: números e linhas do que aconteceu, em ordem.

var launched_hour: int = 0
## -1 enquanto a expedição não terminou.
var finished_hour: int = -1
var start_soldiers: int = 0
## Todos os soldados que participaram (IDs), incluindo voluntários que entraram no caminho.
var member_ids: Array[int] = []
var deaths: int = 0
## Soldados salvos pelo atendimento (fração acumulada).
var saved: float = 0.0
var kills: float = 0.0
var supplies_taken := ResourceBag.new()
## O que entrou no estoque da base no retorno (carga + suprimentos que sobraram).
var delivered := ResourceBag.new()
var survivors_delivered: int = 0
var discovered: Array[StringName] = []
var decisions: Array[String] = []
var clues: Array[StringName] = []
var lines: Array[String] = []
## Nomes dos soldados mortos, em ordem.
var fallen: Array[String] = []


func add_line(hour: int, text: String) -> void:
	lines.append("Dia %d %02d:00 · %s" % [hour / 24 + 1, hour % 24, text])


func to_dict() -> Dictionary:
	var discovered_list: Array[String] = []
	for id: StringName in discovered:
		discovered_list.append(String(id))
	var clue_list: Array[String] = []
	for id: StringName in clues:
		clue_list.append(String(id))
	return {
		"launched_hour": launched_hour, "finished_hour": finished_hour, "start_soldiers": start_soldiers,
		"member_ids": member_ids.duplicate(), "deaths": deaths, "saved": StateIO.encode_float(saved), "kills": StateIO.encode_float(kills),
		"supplies_taken": supplies_taken.to_dict(), "delivered": delivered.to_dict(),
		"survivors_delivered": survivors_delivered, "discovered": discovered_list,
		"decisions": decisions.duplicate(), "clues": clue_list, "lines": lines.duplicate(), "fallen": fallen.duplicate(),
	}


static func from_dict(d: Dictionary) -> ExpeditionReport:
	var r := ExpeditionReport.new()
	for key: String in ["launched_hour", "start_soldiers", "deaths", "survivors_delivered"]:
		if not StateIO.is_whole(d.get(key)):
			push_error("ExpeditionReport: %s inválido" % key)
			return null
	var finished: Variant = d.get("finished_hour")
	var taken: Variant = d.get("supplies_taken")
	var delivered_value: Variant = d.get("delivered")
	if not StateIO.is_number(finished) or not StateIO.is_float(d.get("saved")) or not StateIO.is_float(d.get("kills")) \
			or not taken is Dictionary or not delivered_value is Dictionary:
		push_error("ExpeditionReport: dados inválidos")
		return null
	var taken_dict: Dictionary = taken
	var delivered_dict: Dictionary = delivered_value
	var taken_bag: ResourceBag = ResourceBag.from_dict(taken_dict)
	var delivered_bag: ResourceBag = ResourceBag.from_dict(delivered_dict)
	var discovered_list: Variant = StateIO.string_list(d.get("discovered"))
	var decision_list: Variant = StateIO.string_list(d.get("decisions"))
	var clue_list: Variant = StateIO.string_list(d.get("clues"))
	var line_list: Variant = StateIO.string_list(d.get("lines"))
	var member_value: Variant = d.get("member_ids")
	if not member_value is Array:
		push_error("ExpeditionReport: member_ids inválido")
		return null
	var member_items: Array = member_value
	for item: Variant in member_items:
		if not StateIO.is_whole(item):
			push_error("ExpeditionReport: member_ids inválido")
			return null
		r.member_ids.append(StateIO.to_int(item))
	if taken_bag == null or delivered_bag == null or discovered_list == null or decision_list == null \
			or clue_list == null or line_list == null:
		push_error("ExpeditionReport: listas inválidas")
		return null
	r.launched_hour = StateIO.to_int(d.get("launched_hour"))
	r.finished_hour = StateIO.to_signed_int(finished)
	r.start_soldiers = StateIO.to_int(d.get("start_soldiers"))
	r.deaths = StateIO.to_int(d.get("deaths"))
	r.saved = StateIO.decode_float(d.get("saved"))
	r.kills = StateIO.decode_float(d.get("kills"))
	r.supplies_taken = taken_bag
	r.delivered = delivered_bag
	r.survivors_delivered = StateIO.to_int(d.get("survivors_delivered"))
	var discovered_strings: Array[String] = discovered_list
	for s: String in discovered_strings:
		r.discovered.append(StringName(s))
	var decision_strings: Array[String] = decision_list
	r.decisions = decision_strings
	var clue_strings: Array[String] = clue_list
	for s: String in clue_strings:
		r.clues.append(StringName(s))
	var line_strings: Array[String] = line_list
	r.lines = line_strings
	var fallen_list: Variant = StateIO.string_list(d.get("fallen", []))
	if fallen_list == null:
		push_error("ExpeditionReport: fallen inválido")
		return null
	var fallen_strings: Array[String] = fallen_list
	r.fallen = fallen_strings
	return r
