class_name RecruitOrder
extends RefCounted
## Lote de recrutas em formação no quartel; só o primeiro da fila avança.
## Go: sim.RecruitOrder.

var soldiers: int
var hours_left: int


static func make(count: int, hours: int) -> RecruitOrder:
	var o := RecruitOrder.new()
	o.soldiers = count
	o.hours_left = hours
	return o


func to_dict() -> Dictionary:
	return {"soldiers": soldiers, "hours_left": hours_left}


static func from_dict(d: Dictionary) -> RecruitOrder:
	var soldiers_value: Variant = d.get("soldiers")
	var hours_value: Variant = d.get("hours_left")
	if not StateIO.is_whole(soldiers_value) or not StateIO.is_whole(hours_value):
		push_error("RecruitOrder: dados inválidos: %s" % [d])
		return null
	return make(StateIO.to_int(soldiers_value), StateIO.to_int(hours_value))
