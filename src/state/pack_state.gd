class_name PackState
extends RefCounted
## Bando errante de infectados (ADR-067): anda pelas ruas da região e persegue o grupo
## do herói quando ele passa perto. Seus infectados saem da contagem da região.

var id: int
var region: StringName
var count: float = 0.0
## Posição em pisos e caminho pelas ruas.
var tile := Vector2.ZERO
var path := PackedVector2Array()
var chasing: bool = false
## Achado ao vasculhar um prédio (não conta no limite da região nem atrasa o próximo bando).
var ambush: bool = false


func to_dict() -> Dictionary:
	return {"id": id, "region": String(region), "count": StateIO.encode_float(count),
			"x": StateIO.encode_float(tile.x), "y": StateIO.encode_float(tile.y),
			"path": PartyState._coords(path), "chasing": chasing, "ambush": ambush}


static func from_dict(d: Dictionary) -> PackState:
	var region_value: Variant = d.get("region")
	var path_value: Variant = PartyState._parse_coords(d.get("path", []))
	var chasing_value: Variant = d.get("chasing", false)
	if not region_value is String or path_value == null or not chasing_value is bool or not StateIO.is_whole(d.get("id")) \
			or not StateIO.is_float(d.get("count")) or not StateIO.is_float(d.get("x")) or not StateIO.is_float(d.get("y")):
		push_error("PackState: dados inválidos")
		return null
	var p := PackState.new()
	p.id = StateIO.to_int(d.get("id"))
	var region_text: String = region_value
	p.region = StringName(region_text)
	p.count = StateIO.decode_float(d.get("count"))
	p.tile = Vector2(StateIO.decode_float(d.get("x")), StateIO.decode_float(d.get("y")))
	var path_list: PackedVector2Array = path_value
	p.path = path_list
	var flag: bool = chasing_value
	p.chasing = flag
	var ambush_value: Variant = d.get("ambush", false)
	if ambush_value is bool:
		var ambush_flag: bool = ambush_value
		p.ambush = ambush_flag
	return p
