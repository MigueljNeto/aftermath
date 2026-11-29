class_name PostState
extends RefCounted
## Local ocupado (ADR-066): guarnição, civis, nível e o estoque do próprio posto
## (produção acumulada e comida para quem está lá).

var location_id: StringName
var garrison: Array[SoldierState] = []
var civilians: int = 0
var level: int = 1
var stock := ResourceBag.new()
var starving_hours: int = 0
var founded_hour: int = 0
## Próximo comboio automático (hora) e escolta escolhida para ele.
var next_convoy_hour: int = -1
var escort: int = 3
## O próximo comboio leva os materiais para subir um nível.
var upgrade_requested: bool = false
## Ataque em andamento: baixas, dano de ruptura e saque fracionários acumulados.
var loss_acc: float = 0.0
var damage_acc: float = 0.0
var capture_acc: float = 0.0


func to_dict() -> Dictionary:
	var soldiers: Array[Dictionary] = []
	for s: SoldierState in garrison:
		soldiers.append(s.to_dict())
	return {"location_id": String(location_id), "garrison": soldiers, "civilians": civilians, "level": level,
			"stock": stock.to_dict(), "starving_hours": starving_hours, "founded_hour": founded_hour,
			"next_convoy_hour": next_convoy_hour, "escort": escort,
			"upgrade_requested": upgrade_requested, "loss_acc": StateIO.encode_float(loss_acc),
			"damage_acc": StateIO.encode_float(damage_acc), "capture_acc": StateIO.encode_float(capture_acc)}


static func from_dict(d: Dictionary) -> PostState:
	var id_value: Variant = d.get("location_id")
	var garrison_items: Variant = StateIO.dict_list(d.get("garrison"))
	var stock_value: Variant = d.get("stock")
	if not id_value is String or garrison_items == null or not stock_value is Dictionary:
		push_error("PostState: dados inválidos")
		return null
	var p := PostState.new()
	var id_text: String = id_value
	p.location_id = StringName(id_text)
	var dicts: Array[Dictionary] = garrison_items
	for item: Dictionary in dicts:
		var s: SoldierState = SoldierState.from_dict(item)
		if s == null:
			return null
		p.garrison.append(s)
	var stock_dict: Dictionary = stock_value
	var bag: ResourceBag = ResourceBag.from_dict(stock_dict)
	if bag == null:
		return null
	p.stock = bag
	var upgrade_value: Variant = d.get("upgrade_requested", false)
	if upgrade_value is bool:
		var flag: bool = upgrade_value
		p.upgrade_requested = flag
	for key: String in ["loss_acc", "damage_acc", "capture_acc"]:
		var acc: Variant = d.get(key, 0.0)
		if not StateIO.is_float(acc):
			push_error("PostState: %s inválido" % key)
			return null
		p.set(key, StateIO.decode_float(acc))
	for key: String in ["civilians", "level", "starving_hours", "founded_hour", "next_convoy_hour", "escort"]:
		var value: Variant = d.get(key, p.get(key))
		if not StateIO.is_number(value):
			push_error("PostState: %s inválido" % key)
			return null
		p.set(key, roundi(StateIO.decode_float(value)))
	return p
