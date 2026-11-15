extends GdUnitTestSuite
## Conhecimento inicial ("só a base", aprovado) e regras de revelação.

var _data: GameData
var _state: WorldState


func before_test() -> void:
	_data = Fixtures.data()
	_state = Fixtures.new_state().world


func _knowledge(region: StringName) -> int:
	return _state.region(region).knowledge


func test_conhecimento_inicial_so_a_base() -> void:
	assert_int(_knowledge(&"military")).is_equal(RegionState.Knowledge.EXPLORED)
	for r: StringName in [&"industrial", &"commercial", &"residential", &"hospital", &"outskirts"]:
		assert_int(_knowledge(r)).override_failure_message("%s deveria ser desconhecida" % r) \
				.is_equal(RegionState.Knowledge.UNKNOWN)
	var discovered: Array[StringName] = []
	for id: StringName in _state.locations:
		if _state.location(id).discovered:
			discovered.append(id)
	assert_array(discovered).contains_exactly_in_any_order([&"forward_post", &"avenue_fuel_station"])


func test_rotas_saindo_do_conhecido_aparecem() -> void:
	assert_int(WorldQueries.visible_routes(_data.world, _state).size()).is_equal(4)
	var on_map: Array[StringName] = []
	for l: LocationDefinition in _data.world.locations:
		if WorldQueries.is_location_on_map(l.id, _data.world, _state):
			on_map.append(l.id)
	assert_array(on_map).contains_exactly_in_any_order(
			[&"forward_post", &"avenue_fuel_station", &"factory_complex", &"central_hospital"])
	assert_bool(WorldQueries.is_location_on_map(&"rebel_stronghold", _data.world, _state)) \
			.override_failure_message("o Reduto começa escondido").is_false()


func test_explorar_revela_regiao_vizinhas_e_rotas() -> void:
	var version: int = _state.version
	assert_bool(DiscoveryRules.explore_location(&"central_hospital", _data.world, _state)).is_true()
	assert_bool(_state.location(&"central_hospital").discovered).is_true()
	assert_int(_knowledge(&"hospital")).is_equal(RegionState.Knowledge.SIGHTED)
	assert_int(_knowledge(&"commercial")).is_equal(RegionState.Knowledge.SIGHTED)
	assert_int(_knowledge(&"outskirts")).is_equal(RegionState.Knowledge.SIGHTED)
	assert_int(_knowledge(&"military")).override_failure_message("não rebaixa").is_equal(RegionState.Knowledge.EXPLORED)
	assert_int(_knowledge(&"residential")).is_equal(RegionState.Knowledge.UNKNOWN)
	assert_int(_state.version).is_greater(version)
	var to_market: Dictionary = WorldQueries.shortest_path(&"forward_post", &"central_supermarket", _data.world,
			_data.balance, _state, true)
	assert_int(Fixtures.hours(to_market)).is_equal(35)


func test_todos_os_locais_conhecidos_exploram_a_regiao() -> void:
	DiscoveryRules.explore_location(&"central_hospital", _data.world, _state)
	assert_int(_knowledge(&"hospital")).is_equal(RegionState.Knowledge.SIGHTED)
	DiscoveryRules.explore_location(&"research_facility", _data.world, _state)
	assert_int(_knowledge(&"hospital")).is_equal(RegionState.Knowledge.EXPLORED)


func test_explorar_de_novo_nao_muda_nada() -> void:
	DiscoveryRules.explore_location(&"central_hospital", _data.world, _state)
	var version: int = _state.version
	assert_bool(DiscoveryRules.explore_location(&"central_hospital", _data.world, _state)).is_false()
	assert_int(_state.version).is_equal(version)
	assert_bool(DiscoveryRules.explore_location(&"inexistente", _data.world, _state)).is_false()


func test_revelar_tudo() -> void:
	DiscoveryRules.reveal_all(_data.world, _state)
	for id: StringName in _state.regions:
		assert_int(_knowledge(id)).is_equal(RegionState.Knowledge.EXPLORED)
	assert_int(WorldQueries.visible_routes(_data.world, _state).size()).is_equal(_data.world.routes.size())
