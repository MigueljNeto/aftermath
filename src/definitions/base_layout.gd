class_name BaseLayout
extends RefCounted
## Geometria da base que as regras usam (ADR-059): os 4 lados e o centro de cada
## instalação no mundo da base (0..640), tirados de maps/base/base.tmx (canto do
## objeto + metade da área). O teste de conteúdo confere com o mapa.

enum Side { NORTH, EAST, SOUTH, WEST }

const SIDES: int = 4
const EDGE: float = 640.0
const NAMES: Array[String] = ["Norte", "Leste", "Sul", "Oeste"]
const CENTERS: Dictionary[StringName, Vector2] = {
	&"barracks": Vector2(144, 80), &"shelter": Vector2(144, 208), &"farm": Vector2(496, 80),
	&"workshop": Vector2(144, 464), &"logistics": Vector2(144, 560), &"research": Vector2(496, 432),
	&"fortification": Vector2(336, 38),
}


## Distância do centro da instalação até a borda do lado.
static func edge_distance(facility_id: StringName, side: int) -> float:
	var c: Vector2 = CENTERS.get(facility_id, Vector2(EDGE / 2.0, EDGE / 2.0))
	match side:
		Side.NORTH:
			return c.y
		Side.EAST:
			return EDGE - c.x
		Side.SOUTH:
			return EDGE - c.y
	return c.x


## Lado por onde chega quem vem pelo caminho: a direção do penúltimo local até a base
## no mapa global.
static func side_from_path(path: Array[StringName], data: GameData) -> int:
	if path.size() < 2:
		return Side.EAST
	var home := Vector2(data.world.location(path[-1]).position)
	var prev := Vector2(data.world.location(path[-2]).position)
	var d: Vector2 = prev - home
	if absf(d.x) >= absf(d.y):
		return Side.EAST if d.x >= 0.0 else Side.WEST
	return Side.SOUTH if d.y >= 0.0 else Side.NORTH
