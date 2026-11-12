class_name GameLog
extends RefCounted
## Registro dos acontecimentos da partida, em ordem (Go: State.Events).

class Entry:
	var hour: int
	var text: String
	## Notícia ruim (destacada na interface).
	var bad: bool

	func to_dict() -> Dictionary:
		return {"hour": hour, "text": text, "bad": bad}


var entries: Array[Entry] = []


func add(hour: int, text: String, bad: bool) -> Entry:
	var e := Entry.new()
	e.hour = hour
	e.text = text
	e.bad = bad
	entries.append(e)
	return e


func to_dict() -> Dictionary:
	var list: Array[Dictionary] = []
	for e: Entry in entries:
		list.append(e.to_dict())
	return {"entries": list}


static func from_dict(d: Dictionary) -> GameLog:
	var items: Variant = StateIO.dict_list(d.get("entries"))
	if items == null:
		push_error("GameLog: dados inválidos")
		return null
	var dicts: Array[Dictionary] = items
	var result := GameLog.new()
	for item: Dictionary in dicts:
		var hour_value: Variant = item.get("hour")
		var text_value: Variant = item.get("text")
		var bad_value: Variant = item.get("bad")
		if not StateIO.is_whole(hour_value) or not text_value is String or not bad_value is bool:
			push_error("GameLog: entrada inválida: %s" % [item])
			return null
		var text: String = text_value
		var bad: bool = bad_value
		result.add(StateIO.to_int(hour_value), text, bad)
	return result
