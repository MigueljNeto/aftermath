extends GdUnitTestSuite
## Grupo do herói na cidade procedural (ADR-062/063).

static var _city_data: GameData


func _sim() -> Simulation:
	if _city_data == null:
		_city_data = CityWorld.data_for(7)[0]
		_city_data.balance = Fixtures.data().balance
	var state: GameState = GameState.new_game(_city_data, 3)
	state.city_seed = 7
	state.base.heroes.append(&"commander")
	return Simulation.new(state, _city_data)


func _ids(sim: Simulation, n: int) -> Array[int]:
	var out: Array[int] = []
	for s: SoldierState in sim.state.base.soldiers.slice(0, n):
		out.append(s.id)
	return out


func _launch(sim: Simulation, n: int = 4, food: float = 20.0) -> void:
	var bag := ResourceBag.of(food, 0, 10, 0, 10)
	assert_str(sim.apply(LaunchPartyCommand.new(&"commander", _ids(sim, n), bag))).is_empty()


## Um local diferente da base com rua perto.
func _far_road(sim: Simulation) -> Vector2i:
	var home: Vector2i = PartyRules.home_tile(sim.data)
	var best := Vector2i(-1, -1)
	for l: LocationDefinition in sim.data.world.locations:
		var road: Vector2i = CityPaths.nearest_road(sim.data.city, l.position)
		if l.id != sim.data.world.home_location and road != home \
				and not CityPaths.find(sim.data.city, home, road).is_empty():
			best = road
			break
	return best


func test_saida_tira_soldados_heroi_e_suprimentos_da_base() -> void:
	var sim: Simulation = _sim()
	var soldiers: int = sim.state.base.soldiers.size()
	var food: float = sim.state.base.stock.amount(ResourceType.Kind.FOOD)
	_launch(sim, 4)
	assert_int(sim.state.base.soldiers.size()).is_equal(soldiers - 4)
	assert_bool(&"commander" in sim.state.base.heroes).is_false()
	assert_float(sim.state.base.stock.amount(ResourceType.Kind.FOOD)).is_equal_approx(food - 20.0, 0.001)
	assert_int(sim.state.party.size()).is_equal(5)


func test_limites_do_grupo_e_da_mochila() -> void:
	var sim: Simulation = _sim()
	while sim.state.base.soldiers.size() < 11:
		sim.state.base.add_soldier(0.5, 0.5)
	var many: String = sim.apply(LaunchPartyCommand.new(&"commander", _ids(sim, 11), ResourceBag.new()))
	assert_str(many).is_not_empty()
	var heavy: String = sim.apply(LaunchPartyCommand.new(&"commander", _ids(sim, 1), ResourceBag.of(41, 0, 0, 0, 0)))
	assert_str(heavy).contains("40")
	assert_object(sim.state.party).is_null()


func test_fora_da_cidade_nao_sai() -> void:
	var sim := Simulation.new(GameState.new_game(Fixtures.data(), 1), Fixtures.data())
	sim.state.base.heroes.append(&"commander")
	assert_str(sim.apply(LaunchPartyCommand.new(&"commander", [], ResourceBag.new()))).is_not_empty()


func test_anda_pelas_ruas_na_velocidade_das_expedicoes_e_consome() -> void:
	var sim: Simulation = _sim()
	_launch(sim)
	var target: Vector2i = _far_road(sim)
	assert_str(sim.apply(MovePartyCommand.new(target))).is_empty()
	var start: Vector2 = sim.state.party.tile
	var steps: int = sim.state.party.path.size()
	sim.tick()
	var p: PartyState = sim.state.party
	assert_int(steps - p.path.size()).is_between(2, 3)
	assert_bool(sim.data.city.is_road(floori(p.tile.x), floori(p.tile.y))).is_true()
	assert_bool(p.tile != start).is_true()
	assert_float(p.supplies.amount(ResourceType.Kind.FOOD)).is_less(20.0)
	assert_float(p.supplies.amount(ResourceType.Kind.FUEL)).is_less(10.0)


func test_chega_ao_local_e_explora() -> void:
	var sim: Simulation = _sim()
	_launch(sim, 4, 60.0)
	var target: Vector2i = _far_road(sim)
	sim.apply(MovePartyCommand.new(target))
	for _i: int in 200:
		if not sim.state.party.is_moving():
			break
		sim.tick()
	assert_bool(sim.state.party.is_moving()).is_false()
	var found: bool = false
	for l: LocationDefinition in sim.data.world.locations:
		if CityPaths.nearest_road(sim.data.city, l.position) == target:
			found = found or sim.state.world.location(l.id).discovered
	assert_bool(found).is_true()


func test_volta_e_devolve_tudo_para_a_base() -> void:
	var sim: Simulation = _sim()
	var soldiers: int = sim.state.base.soldiers.size()
	_launch(sim, 4, 60.0)
	sim.apply(MovePartyCommand.new(_far_road(sim)))
	sim.advance_hours(3)
	assert_str(sim.apply(ReturnPartyCommand.new())).is_empty()
	for _i: int in 200:
		if sim.state.party == null:
			break
		sim.tick()
	assert_object(sim.state.party).is_null()
	assert_int(sim.state.base.soldiers.size()).is_equal(soldiers)
	assert_bool(&"commander" in sim.state.base.heroes).is_true()


func test_para_ao_chegar_perto_de_uma_horda() -> void:
	var sim: Simulation = _sim()
	_launch(sim)
	sim.apply(MovePartyCommand.new(_far_road(sim)))
	var h := HordeState.new()
	h.id = 1
	h.count = 300.0
	h.path = [sim.data.world.home_location]
	h.phase = HordeState.Phase.FORMING
	h.origin_region = sim.data.world.location(sim.data.world.home_location).region_id
	sim.state.hordes.append(h)
	sim.state.party.tile = PartyRules.horde_tile(h, sim.data) + Vector2(1, 0)
	PartyRules.tick(sim.state, sim.data)
	assert_bool(sim.state.party.is_moving()).is_false()
	assert_array(sim.state.party.warned_hordes).contains([1])
	sim.apply(MovePartyCommand.new(_far_road(sim)))
	PartyRules.tick(sim.state, sim.data)
	assert_bool(sim.state.party.is_moving() or sim.state.party.tile.distance_to(PartyRules.horde_tile(h, sim.data)) > 3.0).is_true()


func test_save_guarda_o_grupo() -> void:
	var sim: Simulation = _sim()
	_launch(sim)
	sim.apply(MovePartyCommand.new(_far_road(sim)))
	sim.tick()
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(sim.state.to_dict()))
	var copy: GameState = GameState.from_dict(parsed)
	assert_object(copy.party).is_not_null()
	assert_str(String(copy.party.hero)).is_equal("commander")
	assert_int(copy.party.members.size()).is_equal(4)
	assert_int(copy.party.path.size()).is_equal(sim.state.party.path.size())
	assert_float(copy.party.tile.x).is_equal(sim.state.party.tile.x)
