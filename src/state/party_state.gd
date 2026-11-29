class_name PartyState
extends RefCounted
## O grupo do herói fora da base (ADR-062/063): o herói, os soldados e a mochila, numa
## posição da cidade procedural. Os soldados saem de BaseState.soldiers e o herói de
## BaseState.heroes enquanto o grupo está fora.

var hero: StringName
var members: Array[SoldierState] = []
var supplies := ResourceBag.new()
## Posição em pisos (o centro do piso (x, y) é (x + 0,5, y + 0,5)).
var tile := Vector2.ZERO
## Pisos ainda a percorrer, em ordem.
var path := PackedVector2Array()
## O caminho atual termina na base: ao chegar, o grupo entra.
var returning: bool = false
var starving_hours: int = 0
## Região onde o grupo está (índice da cidade; -1 = ainda não calculada).
var region: int = -1
## Contatos já avisados (não param o grupo de novo enquanto continuam perto/dentro).
var warned_hordes: Array[int] = []
var warned_region: int = -1
var warned_packs: Array[int] = []
## Tarefa parada (ADR-068): &"search" (task_index = objeto da cidade) ou &"clear"
## (task_tile = rua bloqueada), com as horas que faltam; &"" = nenhuma.
var task_kind: StringName = &""
var task_index: int = -1
var task_tile := Vector2i(-1, -1)
var task_hours: int = 0
## Sobreviventes achados vasculhando: viram civis quando o grupo entra na base.
var survivors: int = 0
## Perseguição (ADR-067): &"horde" ou &"pack" com o ID; &"" = nenhuma.
var pursue_kind: StringName = &""
var pursue_id: int = -1
## Contato esperando a decisão do jogador (lutar ou recuar): &"horde" (contact_id = horda),
## &"rebels" (contact_region) ou &"" = nenhum.
var contact_kind: StringName = &""
var contact_id: int = -1
var contact_region: StringName = &""
## Últimos pisos percorridos (para recuar pelo caminho feito).
var trail := PackedVector2Array()
## Último local limpo numa batalha vencida (pode ser ocupado enquanto o grupo estiver lá).
var cleared_location: StringName = &""
## Heróis resgatados levados de volta à base (além do líder).
var carried: Array[StringName] = []


func is_moving() -> bool:
	return not path.is_empty()


func size() -> int:
	return members.size() + (1 if hero != &"" else 0)


func has_contact() -> bool:
	return contact_kind != &""


func to_dict() -> Dictionary:
	var member_list: Array[Dictionary] = []
	for s: SoldierState in members:
		member_list.append(s.to_dict())
	var path_list: Array[int] = []
	for p: Vector2 in path:
		path_list.append(roundi(p.x))
		path_list.append(roundi(p.y))
	return {"hero": String(hero), "members": member_list, "supplies": supplies.to_dict(),
			"x": StateIO.encode_float(tile.x), "y": StateIO.encode_float(tile.y), "path": path_list,
			"returning": returning, "starving_hours": starving_hours, "region": region,
			"warned_hordes": warned_hordes.duplicate(), "warned_region": warned_region,
			"contact_kind": String(contact_kind), "contact_id": contact_id, "contact_region": String(contact_region),
			"trail": _coords(trail), "cleared_location": String(cleared_location),
			"warned_packs": warned_packs.duplicate(), "task_kind": String(task_kind), "task_index": task_index,
			"task_x": task_tile.x, "task_y": task_tile.y, "task_hours": task_hours, "survivors": survivors, "pursue_kind": String(pursue_kind), "pursue_id": pursue_id, "carried": Array(carried.map(func(h: StringName) -> String: return String(h)))}


static func _coords(list: PackedVector2Array) -> Array[int]:
	var out: Array[int] = []
	for v: Vector2 in list:
		out.append(roundi(v.x))
		out.append(roundi(v.y))
	return out


static func _parse_coords(value: Variant) -> Variant:
	if not value is Array:
		return null
	var coords: Array = value
	if coords.size() % 2 != 0:
		return null
	var out := PackedVector2Array()
	for i: int in range(0, coords.size(), 2):
		if not StateIO.is_whole(coords[i]) or not StateIO.is_whole(coords[i + 1]):
			return null
		out.append(Vector2(StateIO.to_int(coords[i]), StateIO.to_int(coords[i + 1])))
	return out


static func from_dict(d: Dictionary) -> PartyState:
	var hero_value: Variant = d.get("hero")
	var member_items: Variant = StateIO.dict_list(d.get("members"))
	var supplies_value: Variant = d.get("supplies")
	var path_value: Variant = d.get("path")
	var warned_value: Variant = d.get("warned_hordes", [])
	var returning_value: Variant = d.get("returning", false)
	if not hero_value is String or member_items == null or not supplies_value is Dictionary \
			or not path_value is Array or not warned_value is Array or not returning_value is bool \
			or not StateIO.is_float(d.get("x")) or not StateIO.is_float(d.get("y")):
		push_error("PartyState: dados inválidos")
		return null
	var p := PartyState.new()
	var hero_text: String = hero_value
	p.hero = StringName(hero_text)
	var member_dicts: Array[Dictionary] = member_items
	for item: Dictionary in member_dicts:
		var s: SoldierState = SoldierState.from_dict(item)
		if s == null:
			return null
		p.members.append(s)
	var supplies_dict: Dictionary = supplies_value
	var bag: ResourceBag = ResourceBag.from_dict(supplies_dict)
	if bag == null:
		return null
	p.supplies = bag
	p.tile = Vector2(StateIO.decode_float(d.get("x")), StateIO.decode_float(d.get("y")))
	var coords: Array = path_value
	if coords.size() % 2 != 0:
		push_error("PartyState: caminho inválido")
		return null
	for i: int in range(0, coords.size(), 2):
		if not StateIO.is_whole(coords[i]) or not StateIO.is_whole(coords[i + 1]):
			push_error("PartyState: caminho inválido")
			return null
		p.path.append(Vector2(StateIO.to_int(coords[i]), StateIO.to_int(coords[i + 1])))
	var warned: Array = warned_value
	for w: Variant in warned:
		if not StateIO.is_whole(w):
			push_error("PartyState: contatos inválidos")
			return null
		p.warned_hordes.append(StateIO.to_int(w))
	var returning_flag: bool = returning_value
	p.returning = returning_flag
	var trail_value: Variant = _parse_coords(d.get("trail", []))
	var carried_value: Variant = StateIO.string_list(d.get("carried", []))
	var kind_value: Variant = d.get("contact_kind", "")
	var region_value: Variant = d.get("contact_region", "")
	if trail_value == null or carried_value == null or not kind_value is String or not region_value is String:
		push_error("PartyState: contato ou resgate inválidos")
		return null
	var trail_list: PackedVector2Array = trail_value
	p.trail = trail_list
	var carried_strings: Array[String] = carried_value
	for c: String in carried_strings:
		p.carried.append(StringName(c))
	var task_value: Variant = d.get("task_kind", "")
	if task_value is String:
		var task_text: String = task_value
		p.task_kind = StringName(task_text)
	for key: String in ["task_index", "task_hours", "survivors"]:
		var v: Variant = d.get(key, p.get(key))
		if StateIO.is_number(v):
			p.set(key, roundi(StateIO.decode_float(v)))
	var tx: Variant = d.get("task_x", -1)
	var ty: Variant = d.get("task_y", -1)
	if StateIO.is_number(tx) and StateIO.is_number(ty):
		p.task_tile = Vector2i(roundi(StateIO.decode_float(tx)), roundi(StateIO.decode_float(ty)))
	var packs_value: Variant = d.get("warned_packs", [])
	if packs_value is Array:
		var packs_list: Array = packs_value
		for w: Variant in packs_list:
			if StateIO.is_whole(w):
				p.warned_packs.append(StateIO.to_int(w))
	var pursue_value: Variant = d.get("pursue_kind", "")
	if pursue_value is String:
		var pursue_text: String = pursue_value
		p.pursue_kind = StringName(pursue_text)
	var pursue_id_value: Variant = d.get("pursue_id", -1)
	if StateIO.is_number(pursue_id_value):
		p.pursue_id = roundi(StateIO.decode_float(pursue_id_value))
	var cleared_value: Variant = d.get("cleared_location", "")
	if cleared_value is String:
		var cleared_text: String = cleared_value
		p.cleared_location = StringName(cleared_text)
	var kind_text: String = kind_value
	var region_text: String = region_value
	p.contact_kind = StringName(kind_text)
	p.contact_region = StringName(region_text)
	for key: String in ["starving_hours", "region", "warned_region", "contact_id"]:
		var value: Variant = d.get(key, -1 if key != "starving_hours" else 0)
		if not StateIO.is_number(value):
			push_error("PartyState: %s inválido" % key)
			return null
		p.set(key, roundi(StateIO.decode_float(value)))
	return p
