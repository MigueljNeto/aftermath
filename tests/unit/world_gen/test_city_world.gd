extends GdUnitTestSuite
## Mundo jogável da cidade procedural (ADR-051): regiões, locais e rotas a partir da
## cidade, com o mundo fixo como molde.

var _mold: WorldDefinition


func before() -> void:
	_mold = GameData.load_default().world


func _world(city_seed: int = 7) -> Array:
	var pair: Array = CityWorld.data_for(city_seed)
	return pair


func test_regioes_com_ids_do_molde_area_e_vizinhas() -> void:
	var pair: Array = _world()
	var data: GameData = pair[0]
	var city: CityLayout = pair[1]
	var total: int = 0
	for r: RegionDefinition in data.world.regions:
		var src: RegionDefinition = _mold.region(r.id)
		assert_object(src).override_failure_message("região %s sem molde" % r.id).is_not_null()
		assert_str(r.display_name).is_equal(src.display_name)
		assert_int(r.area()).is_equal(r.area_tiles)
		assert_array(r.neighbors).is_not_empty()
		# mesma densidade do molde
		assert_float(r.infected / float(r.area())).is_equal_approx(src.infected / float(src.area()), 0.02)
		total += r.area()
	assert_int(total).is_equal(city.size.x * city.size.y)


func test_locais_do_molde_nas_regioes_certas() -> void:
	var data: GameData = _world()[0]
	assert_int(data.world.locations.size()).is_equal(_mold.locations.size())
	for l: LocationDefinition in data.world.locations:
		var src: LocationDefinition = _mold.location(l.id)
		assert_object(src).override_failure_message("local %s sem molde" % l.id).is_not_null()
		assert_str(String(l.region_id)).is_equal(String(src.region_id))
		assert_str(String(l.type_id)).is_equal(String(src.type_id))
	assert_str(String(data.world.home_location)).is_equal("forward_post")


func test_rotas_ligam_todos_os_locais_pelas_ruas() -> void:
	var pair: Array = _world()
	var data: GameData = pair[0]
	var city: CityLayout = pair[1]
	assert_int(data.world.routes.size()).is_equal(_mold.routes.size())
	for loc: LocationDefinition in data.world.locations:
		var result: Dictionary = WorldQueries.shortest_path(data.world.home_location, loc.id, data.world, data.balance)
		assert_int(result["hours"]).override_failure_message("%s inalcançável" % loc.id).is_greater_equal(0)
	for r: RouteDefinition in data.world.routes:
		assert_int(r.street_path.size()).override_failure_message("rota sem caminho").is_greater(1)
		for k: int in r.street_path.size():
			var p := Vector2i(r.street_path[k])
			assert_bool(city.is_road(p.x, p.y)).is_true()
			if k > 0:
				assert_int(absi(p.x - int(r.street_path[k - 1].x)) + absi(p.y - int(r.street_path[k - 1].y))).is_equal(1)


func test_partida_roda_na_cidade_procedural() -> void:
	var data: GameData = _world(11)[0]
	var sim := Simulation.new(GameState.new_game(data, 1), data)
	for _i: int in 24 * 5:
		sim.tick()
	assert_int(sim.state.hour).is_greater(24 * 5)
	for def: RegionDefinition in data.world.regions:
		assert_float(sim.state.world.region(def.id).infection).is_between(0.0, 1.0)
