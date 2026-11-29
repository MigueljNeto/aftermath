class_name BlockRules
extends RefCounted
## Ruas bloqueadas na cidade procedural (ADR-068): sempre blocks_count bloqueios; cada um
## some em block_days dias e outro surge num piso de rua sorteado (longe da base, das
## entradas dos locais e do grupo do herói).

## Distâncias mínimas (pisos) da saída da base e do grupo para um bloqueio novo.
const HOME_CLEAR: float = 6.0
const PARTY_CLEAR: float = 4.0


static func tick(state: GameState, data: GameData) -> void:
	if data.city == null:
		return
	var changed: bool = false
	for b: BlockState in state.blocks.duplicate():
		if state.hour >= b.until_hour:
			state.blocks.erase(b)
			changed = true
	var tries: int = 0
	while state.blocks.size() < data.balance.blocks_count and tries < 200:
		tries += 1
		var tile := Vector2i(state.rng.randi_range(0, data.city.size.x - 1), state.rng.randi_range(0, data.city.size.y - 1))
		if not _allowed(state, data, tile):
			continue
		var b := BlockState.new()
		b.tile = tile
		b.kind = state.rng.randi_range(0, 2) as BlockState.Kind
		var days: Vector2i = data.balance.block_days
		b.until_hour = state.hour + state.rng.randi_range(days.x, days.y) * 24
		state.blocks.append(b)
		changed = true
	if changed:
		state.world.version += 1


static func tiles(state: GameState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for b: BlockState in state.blocks:
		out.append(b.tile)
	return out


static func at(state: GameState, tile: Vector2i) -> BlockState:
	for b: BlockState in state.blocks:
		if b.tile == tile:
			return b
	return null


## Bloqueio vizinho do grupo parado (null se nenhum).
static func next_to(state: GameState, p: PartyState) -> BlockState:
	for b: BlockState in state.blocks:
		if (Vector2(b.tile) + Vector2(0.5, 0.5)).distance_to(p.tile) <= 1.5:
			return b
	return null


static func _allowed(state: GameState, data: GameData, tile: Vector2i) -> bool:
	if not data.city.is_road(tile.x, tile.y) or at(state, tile) != null:
		return false
	var center := Vector2(tile) + Vector2(0.5, 0.5)
	if center.distance_to(Vector2(PartyRules.home_tile(data))) < HOME_CLEAR:
		return false
	if state.party != null and center.distance_to(state.party.tile) < PARTY_CLEAR:
		return false
	for l: LocationDefinition in data.world.locations:
		if CityPaths.nearest_road(data.city, l.position) == tile:
			return false
	return true
