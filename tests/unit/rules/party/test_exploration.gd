extends GdUnitTestSuite
## Exploração andando, vasculhar prédios e ruas bloqueadas (ADR-068).

static var _city_data: GameData


func _sim() -> Simulation:
	if _city_data == null:
		_city_data = CityWorld.data_for(7)[0]
		_city_data.balance = Fixtures.data().balance
	var state: GameState = GameState.new_game(_city_data, 3)
	state.city_seed = 7
	state.base.heroes.append(&"commander")
	var sim := Simulation.new(state, _city_data)
	var ids: Array[int] = []
	for s: SoldierState in state.base.soldiers.slice(0, 3):
		ids.append(s.id)
	sim.apply(LaunchPartyCommand.new(&"commander", ids, ResourceBag.of(10, 20, 5, 0, 5)))
	return sim


func test_descobre_locais_a_6_pisos() -> void:
	var sim: Simulation = _sim()
	var target: LocationDefinition = null
	for l: LocationDefinition in sim.data.world.locations:
		if not sim.state.world.location(l.id).discovered:
			target = l
			break
	var road: Vector2i = CityPaths.nearest_road(sim.data.city, target.position)
	sim.state.party.tile = Vector2(road) + Vector2(0.5, 0.5)
	sim.state.party.path = PackedVector2Array([Vector2(road)])
	PartyRules.tick(sim.state, sim.data)
	assert_bool(sim.state.world.location(target.id).discovered).is_true()


func _next_to_building(sim: Simulation) -> void:
	var city: CityLayout = sim.data.city
	var kit: CityKit = CityKit.load_default()
	for i: int in city.names.size():
		var piece: CityKit.Piece = kit.piece(city.names[i])
		if piece == null or piece.prop != &"" or piece.landmark != &"":
			continue
		var corner := Vector2i(floori(city.positions[i].x), floori(city.positions[i].y))
		var road: Vector2i = CityPaths.nearest_road(city, corner)
		sim.state.party.tile = Vector2(road) + Vector2(0.5, 0.5)
		if PartyRules.searchable_building(sim.state, sim.data) >= 0:
			return


func test_vasculhar_leva_1h_e_marca_o_predio() -> void:
	var sim: Simulation = _sim()
	_next_to_building(sim)
	var index: int = PartyRules.searchable_building(sim.state, sim.data)
	assert_int(index).is_greater_equal(0)
	assert_str(sim.apply(PartyTaskCommand.new(&"search"))).is_empty()
	assert_str(String(sim.state.party.task_kind)).is_equal("search")
	PartyRules.tick(sim.state, sim.data)
	assert_str(String(sim.state.party.task_kind)).is_empty()
	assert_bool(sim.state.searched.has(index)).is_true()
	assert_bool(PartyRules.searchable_building(sim.state, sim.data) != index).is_true()


func test_resultados_do_vasculhar_seguem_as_chances() -> void:
	var sim: Simulation = _sim()
	var counts: Array[int] = [0, 0, 0, 0]
	var p: PartyState = sim.state.party
	for k: int in 400:
		var load: float = PartyRules.load_of(p.supplies)
		var survivors: int = p.survivors
		var packs: int = sim.state.packs.size()
		p.task_index = 100000 + k
		PartyRules._search_result(sim.state, sim.data, p)
		if sim.state.packs.size() > packs:
			counts[3] += 1
			sim.state.packs.clear()
		elif p.survivors > survivors:
			counts[2] += 1
		elif PartyRules.load_of(p.supplies) > load:
			counts[1] += 1
			p.supplies = ResourceBag.of(10, 20, 5, 0, 5)
		else:
			counts[0] += 1
	assert_int(counts[0]).is_between(120, 200)
	assert_int(counts[1]).is_between(120, 200)
	assert_int(counts[2]).is_between(20, 65)
	assert_int(counts[3]).is_between(20, 65)


func test_sempre_12_bloqueios_que_expiram() -> void:
	var sim: Simulation = _sim()
	BlockRules.tick(sim.state, sim.data)
	assert_int(sim.state.blocks.size()).is_equal(12)
	var first: BlockState = sim.state.blocks[0]
	assert_bool(sim.data.city.is_road(first.tile.x, first.tile.y)).is_true()
	assert_int(first.until_hour - sim.state.hour).is_between(72, 144)
	sim.state.hour = first.until_hour
	BlockRules.tick(sim.state, sim.data)
	assert_int(sim.state.blocks.size()).is_equal(12)
	assert_bool(sim.state.blocks.has(first)).is_false()


func test_caminho_desvia_do_bloqueio_e_limpar_custa_materiais() -> void:
	var sim: Simulation = _sim()
	var home: Vector2i = PartyRules.home_tile(sim.data)
	var far: Vector2i = CityPaths.nearest_road(sim.data.city, home + Vector2i(12, 0))
	var path: PackedVector2Array = CityPaths.find(sim.data.city, home, far)
	var mid := Vector2i(path[path.size() / 2])
	var blk := BlockState.new()
	blk.tile = mid
	blk.until_hour = sim.state.hour + 100
	sim.state.blocks.append(blk)
	var around: PackedVector2Array = CityPaths.find(sim.data.city, home, far, BlockRules.tiles(sim.state))
	assert_bool(Vector2(mid) in around).is_false()
	sim.state.party.tile = Vector2(path[path.size() / 2 - 1]) + Vector2(0.5, 0.5)
	assert_str(sim.apply(PartyTaskCommand.new(&"clear"))).is_empty()
	sim.advance_hours(3)
	assert_object(BlockRules.at(sim.state, mid)).is_null()
	assert_float(sim.state.party.supplies.amount(ResourceType.Kind.MATERIALS)).is_equal_approx(10.0, 0.001)


func test_sobrevivente_vira_civil_na_base() -> void:
	var sim: Simulation = _sim()
	var pop: int = sim.state.base.population
	sim.state.party.survivors = 2
	PartyRules.enter_base(sim.state, sim.data, sim.state.party)
	assert_int(sim.state.base.population).is_equal(pop + 2)


func test_save_guarda_bloqueios_vasculhados_e_tarefa() -> void:
	var sim: Simulation = _sim()
	BlockRules.tick(sim.state, sim.data)
	sim.state.searched.append(42)
	sim.state.party.task_kind = &"search"
	sim.state.party.task_hours = 1
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(sim.state.to_dict()))
	var copy: GameState = GameState.from_dict(parsed)
	assert_int(copy.blocks.size()).is_equal(12)
	assert_bool(copy.searched.has(42)).is_true()
	assert_str(String(copy.party.task_kind)).is_equal("search")
