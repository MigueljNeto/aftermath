class_name BlockState
extends RefCounted
## Rua bloqueada (ADR-068): um piso de rua que ninguém atravessa a pé até sumir ou ser limpo.

enum Kind { BARRICADE, RUBBLE, CARS }

const NAMES: Array[String] = ["Barricada", "Desabamento", "Engavetamento"]

var tile := Vector2i.ZERO
var kind: Kind = Kind.BARRICADE
var until_hour: int = 0


func to_dict() -> Dictionary:
	return {"x": tile.x, "y": tile.y, "kind": int(kind), "until": until_hour}


static func from_dict(d: Dictionary) -> BlockState:
	for key: String in ["x", "y", "kind", "until"]:
		if not StateIO.is_whole(d.get(key)):
			push_error("BlockState: dados inválidos")
			return null
	var b := BlockState.new()
	b.tile = Vector2i(StateIO.to_int(d.get("x")), StateIO.to_int(d.get("y")))
	b.kind = clampi(StateIO.to_int(d.get("kind")), 0, 2) as Kind
	b.until_hour = StateIO.to_int(d.get("until"))
	return b
