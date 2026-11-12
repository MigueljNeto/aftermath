extends GdUnitTestSuite
## Rotas e caminhos do mapa global, conferidos com as tabelas aprovadas em
## docs/proposta-mundo-fase3.md (seção 5).

const ROUTE_HOURS: Dictionary = {
	"forward_post-avenue_fuel_station": 7,
	"forward_post-factory_complex": 18,
	"forward_post-central_hospital": 17,
	"avenue_fuel_station-factory_complex": 13,
	"central_hospital-research_facility": 6,
	"factory_complex-central_supermarket": 18,
	"central_hospital-central_supermarket": 18,
	"central_supermarket-neighborhood_supermarket": 15,
	"neighborhood_supermarket-survivor_camp": 6,
	"survivor_camp-rebel_stronghold": 20,
	"research_facility-rebel_stronghold": 15,
}

const ROUTE_DANGER: Dictionary = {
	"forward_post-avenue_fuel_station": ThreatLevel.Level.MODERATE,
	"forward_post-central_hospital": ThreatLevel.Level.CRITICAL,
	"factory_complex-central_supermarket": ThreatLevel.Level.HIGH,
	"research_facility-rebel_stronghold": ThreatLevel.Level.CRITICAL,
	"survivor_camp-rebel_stronghold": ThreatLevel.Level.MODERATE,
}

const FROM_BASE: Dictionary = {
	"avenue_fuel_station": 7, "central_hospital": 17, "factory_complex": 18, "research_facility": 23,
	"central_supermarket": 35, "neighborhood_supermarket": 50, "survivor_camp": 56, "rebel_stronghold": 38,
}


func _key(r: RouteDefinition) -> String:
	return "%s-%s" % [r.from_id, r.to_id]


func test_duracao_de_cada_rota() -> void:
	var data: GameData = Fixtures.data()
	assert_int(data.world.routes.size()).is_equal(ROUTE_HOURS.size())
	for r: RouteDefinition in data.world.routes:
		var expected: int = ROUTE_HOURS[_key(r)]
		assert_int(WorldQueries.route_hours(r, data.world, data.balance)) \
				.override_failure_message("rota %s" % _key(r)).is_equal(expected)


func test_perigo_e_o_maior_nivel_das_regioes() -> void:
	var data: GameData = Fixtures.data()
	var state: WorldState = Fixtures.new_state().world
	for r: RouteDefinition in data.world.routes:
		if ROUTE_DANGER.has(_key(r)):
			var expected: int = ROUTE_DANGER[_key(r)]
			assert_int(WorldQueries.route_danger(r, data.world, state)).is_equal(expected)


func test_caminhos_mais_curtos_a_partir_da_base() -> void:
	var data: GameData = Fixtures.data()
	for target: String in FROM_BASE:
		var result: Dictionary = WorldQueries.shortest_path(&"forward_post", StringName(target), data.world, data.balance)
		var hours: int = result["hours"]
		var expected: int = FROM_BASE[target]
		assert_int(hours).override_failure_message("até %s" % target).is_equal(expected)


func test_caminho_lista_os_locais() -> void:
	var data: GameData = Fixtures.data()
	var result: Dictionary = WorldQueries.shortest_path(&"forward_post", &"central_supermarket", data.world, data.balance)
	var path: Array[StringName] = result["path"]
	assert_array(path).contains_exactly([&"forward_post", &"central_hospital", &"central_supermarket"])


func test_so_rotas_conhecidas() -> void:
	var data: GameData = Fixtures.data()
	var state: WorldState = Fixtures.new_state().world
	var to_factory: Dictionary = WorldQueries.shortest_path(&"forward_post", &"factory_complex", data.world,
			data.balance, state, true)
	assert_int(Fixtures.hours(to_factory)).is_equal(18)
	var to_market: Dictionary = WorldQueries.shortest_path(&"forward_post", &"central_supermarket", data.world,
			data.balance, state, true)
	assert_int(Fixtures.hours(to_market)).override_failure_message("rota ainda desconhecida").is_equal(-1)


func test_mesmo_local() -> void:
	var data: GameData = Fixtures.data()
	var result: Dictionary = WorldQueries.shortest_path(&"forward_post", &"forward_post", data.world, data.balance)
	assert_int(Fixtures.hours(result)).is_equal(0)


func test_niveis_de_ameaca_do_go() -> void:
	assert_int(ThreatLevel.from_infection(0.1)).is_equal(ThreatLevel.Level.LOW)
	assert_int(ThreatLevel.from_infection(0.16)).is_equal(ThreatLevel.Level.MODERATE)
	assert_int(ThreatLevel.from_infection(0.68)).is_equal(ThreatLevel.Level.HIGH)
	assert_int(ThreatLevel.from_infection(0.9)).is_equal(ThreatLevel.Level.CRITICAL)
