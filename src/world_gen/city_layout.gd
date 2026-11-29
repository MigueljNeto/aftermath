class_name CityLayout
extends RefCounted
## A cidade gerada, só dados (CityGenerator): o tipo de cada piso, a região de cada piso,
## os objetos posicionados (prédios, marcos, carros...) e os sítios dos marcos, que a
## etapa 3 transforma em locais do mundo. Coordenadas em pisos; (0, 0) é o canto norte.

enum Cell { GRASS, DIRT, WALK, LOT, FIELD, RUBBLE, ROAD, AVE_X, AVE_Y, AVE_CROSS }

const GROUND_NAMES: Array[String] = ["grass", "dirt", "walk", "lot", "field", "rubble"]
## bit → deslocamento do vizinho (igual a tools/city_art.py: SIDES)
const SIDES: Array[Vector3i] = [Vector3i(1, -1, 0), Vector3i(2, 1, 0), Vector3i(4, 0, -1), Vector3i(8, 0, 1)]

## Marco de um tipo de local numa região: área ocupada e o piso de rua da entrada.
class Site:
	var type_id: StringName
	var region: int
	var rect: Rect2i
	var entrance: Vector2i

var size: Vector2i
var seed_value: int
var cells := PackedByteArray()
## Avenidas: 0/1 = primeira/segunda pista; cruzamento: 0..3 = canto (qx + 2·qy).
var half := PackedByteArray()
var region := PackedByteArray()
var variant := PackedByteArray()
## Tipos das regiões (índice = valor em `region`).
var region_kinds: Array[StringName] = []
## Linhas de rua: posição do primeiro piso e se é avenida (2 pisos).
var lines_x := PackedInt32Array()
var lines_y := PackedInt32Array()
var avenue_x := PackedByteArray()
var avenue_y := PackedByteArray()
## Objetos em ordem de desenho: nome da peça e canto norte da área (pisos, fracionário).
var names := PackedStringArray()
var positions := PackedVector2Array()
var sites: Array[Site] = []
## Grade de caminhos a pé (CityPaths), criada no primeiro uso.
var walk_grid: AStarGrid2D = null


func _init(map_size: Vector2i = Vector2i.ONE) -> void:
	size = map_size
	var n: int = size.x * size.y
	cells.resize(n)
	half.resize(n)
	region.resize(n)
	variant.resize(n)


func index(x: int, y: int) -> int:
	return y * size.x + x


func inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < size.x and y < size.y


func cell(x: int, y: int) -> Cell:
	return cells[index(x, y)] as Cell


func set_cell(x: int, y: int, kind: Cell, h: int = 0) -> void:
	var i: int = index(x, y)
	cells[i] = kind
	half[i] = h


static func is_road_kind(kind: Cell) -> bool:
	return kind >= Cell.ROAD


func is_road(x: int, y: int) -> bool:
	return inside(x, y) and is_road_kind(cell(x, y))


## Nome da peça de chão do piso (mesmas regras da prévia de tools/city_art.py).
func tile_name(x: int, y: int) -> String:
	var i: int = index(x, y)
	var kind: Cell = cells[i] as Cell
	match kind:
		Cell.ROAD:
			var mask: int = 0
			for s: Vector3i in SIDES:
				if is_road(x + s.y, y + s.z):
					mask |= s.x
			return "road_%d" % mask
		Cell.AVE_CROSS:
			return "avex_%d%d" % [half[i] % 2, half[i] / 2]
		Cell.AVE_X, Cell.AVE_Y:
			var along_x: bool = kind == Cell.AVE_X
			var median: int = 1 if half[i] == 0 else -1
			var d := Vector2i(0, -median) if along_x else Vector2i(-median, 0)
			# d aponta para fora (lado oposto ao canteiro); a outra pista fica em -d
			var outer: bool = is_road(x + d.x, y + d.y)
			var cross: bool = outer and is_road(x - 2 * d.x, y - 2 * d.y)
			return "ave_%s_%s_%d_%d" % ["x" if along_x else "y", "p" if median > 0 else "n", int(outer), int(cross)]
	return "%s_%d" % [GROUND_NAMES[kind], variant[i]]


## Centro do piso no plano da tela (pixels; canto norte do piso (0, 0) na origem).
static func to_screen(tile: Vector2, tile_size: Vector2i = Vector2i(64, 32)) -> Vector2:
	return Vector2((tile.x - tile.y) * tile_size.x / 2.0, (tile.x + tile.y) * tile_size.y / 2.0)


func region_cells(r: int) -> int:
	var n: int = 0
	for v: int in region:
		if v == r:
			n += 1
	return n
