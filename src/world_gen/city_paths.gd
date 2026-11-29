class_name CityPaths
extends RefCounted
## Caminhos a pé pelas ruas da cidade procedural (pisos de rua e avenida, sem diagonais).

const SEARCH_RADIUS: int = 16


## Pisos do caminho de `from` até `to`, sem o piso de partida; vazio se não há caminho.
## `blocked`: pisos de rua fechados agora (ruas bloqueadas, ADR-068).
static func find(city: CityLayout, from: Vector2i, to: Vector2i, blocked: Array[Vector2i] = []) -> PackedVector2Array:
	var out := PackedVector2Array()
	if from == to or not city.is_road(from.x, from.y) or not city.is_road(to.x, to.y) or to in blocked:
		return out
	var grid: AStarGrid2D = _grid(city)
	for t: Vector2i in blocked:
		if t != from:
			grid.set_point_solid(t, true)
	var ids: Array[Vector2i] = grid.get_id_path(from, to)
	for t: Vector2i in blocked:
		grid.set_point_solid(t, false)
	for i: int in range(1, ids.size()):
		out.append(Vector2(ids[i]))
	return out


## Piso de rua mais perto de `tile` (Vector2i(-1, -1) se nenhum no raio de busca).
static func nearest_road(city: CityLayout, tile: Vector2i) -> Vector2i:
	if city.is_road(tile.x, tile.y):
		return tile
	var best := Vector2i(-1, -1)
	var best_d: int = 1 << 30
	for dy: int in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
		for dx: int in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
			var d: int = dx * dx + dy * dy
			if d < best_d and city.is_road(tile.x + dx, tile.y + dy):
				best_d = d
				best = tile + Vector2i(dx, dy)
	return best


static func _grid(city: CityLayout) -> AStarGrid2D:
	if city.walk_grid != null:
		return city.walk_grid
	var g := AStarGrid2D.new()
	g.region = Rect2i(Vector2i.ZERO, city.size)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.update()
	for y: int in city.size.y:
		for x: int in city.size.x:
			if not city.is_road(x, y):
				g.set_point_solid(Vector2i(x, y))
	city.walk_grid = g
	return g
