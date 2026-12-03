class_name CityView
extends Node2D
## Desenha um CityLayout com as peças do kit (ADR-049): o chão num TileMapLayer
## isométrico e prédios, marcos e objetos como Sprite2D num nó com y-sort (a posição de
## cada sprite é o canto sul da sua área). O canto norte do piso (0, 0) fica na origem.

var ground: TileMapLayer
var objects: Node2D
var _textures: Dictionary[String, Texture2D] = {}
var _tile_size := Vector2i(64, 32)


func build(city: CityLayout, kit: CityKit) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_tile_size = kit.tile_size
	ground = TileMapLayer.new()
	ground.name = "Ground"
	ground.tile_set = _tile_set(kit)
	add_child(ground)
	for y: int in city.size.y:
		for x: int in city.size.x:
			var tile_name: String = city.tile_name(x, y)
			if kit.ground.has(tile_name):
				ground.set_cell(Vector2i(x, y), 0, kit.ground[tile_name])
	ground.position = Vector2(0, _tile_size.y / 2.0) - ground.map_to_local(Vector2i.ZERO)
	objects = Node2D.new()
	objects.name = "Objects"
	objects.y_sort_enabled = true
	add_child(objects)
	for i: int in city.names.size():
		var p: CityKit.Piece = kit.piece(city.names[i])
		if p == null:
			continue
		var sprite := Sprite2D.new()
		sprite.texture = _texture(kit, p.name)
		sprite.centered = false
		sprite.offset = -p.anchor
		sprite.position = CityLayout.to_screen(city.positions[i] + Vector2(p.foot), _tile_size)
		objects.add_child(sprite)


## Retângulo da cidade na cena (com folga em cima para os prédios altos).
func bounds(city: CityLayout) -> Rect2:
	var left: float = -city.size.y * _tile_size.x / 2.0
	var right: float = city.size.x * _tile_size.x / 2.0
	var bottom: float = (city.size.x + city.size.y) * _tile_size.y / 2.0
	return Rect2(left, -200.0, right - left, bottom + 200.0)


func _texture(kit: CityKit, piece_name: String) -> Texture2D:
	if not _textures.has(piece_name):
		_textures[piece_name] = load(kit.sprite_path(piece_name))
	return _textures[piece_name]


static func _tile_set(kit: CityKit) -> TileSet:
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = kit.tile_size
	var src := TileSetAtlasSource.new()
	src.texture = load(CityKit.GROUND_ATLAS)
	src.texture_region_size = kit.tile_size
	for coords: Vector2i in kit.ground.values():
		if not src.has_tile(coords):
			src.create_tile(coords)
	ts.add_source(src, 0)
	return ts
