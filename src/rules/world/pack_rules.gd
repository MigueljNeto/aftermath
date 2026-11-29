class_name PackRules
extends RefCounted
## Bandos errantes na cidade procedural (ADR-067). Por hora: recolhe os bandos de regiões
## que ficaram Baixa → surge um bando nas regiões infestadas sem bando (com espera) →
## cada bando anda horde_speed pisos, pela região ou atrás do grupo do herói.


static func tick(state: GameState, data: GameData) -> void:
	if data.city == null:
		return
	for pack: PackState in state.packs.duplicate():
		if not pack.ambush and _eligible(state, pack.region) == false:
			state.world.region(pack.region).infected += pack.count
			state.packs.erase(pack)
			state.world.version += 1
	_spawn(state, data)
	for pack: PackState in state.packs:
		_move(state, data, pack)


static func pack(state: GameState, id: int) -> PackState:
	for p: PackState in state.packs:
		if p.id == id:
			return p
	return null


## Bando derrotado ou desfeito: a região pode ter outro depois da espera.
static func remove(state: GameState, data: GameData, pack: PackState) -> void:
	state.packs.erase(pack)
	if not pack.ambush:
		state.pack_ready[pack.region] = state.hour + data.balance.pack_respawn_hours
	state.world.version += 1


static func _eligible(state: GameState, region_id: StringName) -> bool:
	var r: RegionState = state.world.region(region_id)
	return r != null and r.is_known() and r.threat() >= ThreatLevel.Level.MODERATE


static func _spawn(state: GameState, data: GameData) -> void:
	var b: BalanceConfig = data.balance
	for def: RegionDefinition in data.world.regions:
		if state.packs.size() >= b.packs_max:
			return
		if not _eligible(state, def.id) or state.hour < state.pack_ready.get(def.id, 0):
			continue
		var here: int = 0
		for p: PackState in state.packs:
			here += 1 if p.region == def.id and not p.ambush else 0
		if here >= b.packs_per_region:
			continue
		var tile: Vector2i = _random_road(state, data, def.id)
		if tile == Vector2i(-1, -1):
			continue
		var region: RegionState = state.world.region(def.id)
		var density: float = region.infected / maxf(1.0, def.area())
		var size: float = (b.pack_min_size + b.pack_size_per_density * density) * state.rng.randf_range(0.8, 1.2)
		size = minf(clampf(roundf(size), b.pack_min_size, b.pack_max_size), floorf(region.infected))
		if size < b.pack_min_size:
			continue
		var p := PackState.new()
		p.id = state.next_pack_id
		state.next_pack_id += 1
		p.region = def.id
		p.count = size
		p.tile = Vector2(tile) + Vector2(0.5, 0.5)
		region.infected -= size
		state.packs.append(p)
		state.world.version += 1


static func _move(state: GameState, data: GameData, pack: PackState) -> void:
	var party: PartyState = state.party
	var chase: bool = party != null and not party.has_contact() and party.tile.distance_to(pack.tile) <= data.balance.pack_chase_tiles
	var here := Vector2i(floori(pack.tile.x), floori(pack.tile.y))
	if chase:
		pack.chasing = true
		pack.path = CityPaths.find(data.city, here, Vector2i(floori(party.tile.x), floori(party.tile.y)))
	elif pack.chasing or pack.path.is_empty():
		pack.chasing = false
		var goal: Vector2i = _random_road(state, data, pack.region)
		pack.path = CityPaths.find(data.city, here, goal) if goal != Vector2i(-1, -1) else PackedVector2Array()
	var budget: float = data.balance.horde_speed
	while budget > 0.0 and not pack.path.is_empty():
		var next: Vector2 = pack.path[0] + Vector2(0.5, 0.5)
		var d: float = pack.tile.distance_to(next)
		if d > budget:
			pack.tile = pack.tile.move_toward(next, budget)
			return
		pack.tile = next
		budget -= d
		pack.path.remove_at(0)


static func _random_road(state: GameState, data: GameData, region_id: StringName) -> Vector2i:
	var city: CityLayout = data.city
	var r: int = city.region_kinds.find(region_id)
	for _i: int in 40:
		var t := Vector2i(state.rng.randi_range(0, city.size.x - 1), state.rng.randi_range(0, city.size.y - 1))
		if city.region[city.index(t.x, t.y)] == r and city.is_road(t.x, t.y):
			return t
	return Vector2i(-1, -1)
