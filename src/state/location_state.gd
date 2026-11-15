class_name LocationState
extends RefCounted
## Estado de um local: se o jogador já o descobriu e quanto resta para recolher.

var id: StringName
var discovered: bool = false
var stock: ResourceBag = ResourceBag.new()


static func from_definition(def: LocationDefinition) -> LocationState:
	var l := LocationState.new()
	l.id = def.id
	l.stock = def.stock.to_bag() if def.stock != null else ResourceBag.new()
	return l


func to_dict() -> Dictionary:
	return {"id": String(id), "discovered": discovered, "stock": stock.to_dict()}


static func from_dict(d: Dictionary) -> LocationState:
	var id_value: Variant = d.get("id")
	var discovered_value: Variant = d.get("discovered")
	var stock_value: Variant = d.get("stock")
	if not id_value is String or not discovered_value is bool or not stock_value is Dictionary:
		push_error("LocationState: dados inválidos: %s" % [d])
		return null
	var stock_dict: Dictionary = stock_value
	var bag: ResourceBag = ResourceBag.from_dict(stock_dict)
	if bag == null:
		return null
	var id_text: String = id_value
	var l := LocationState.new()
	l.id = StringName(id_text)
	l.discovered = discovered_value
	l.stock = bag
	return l
