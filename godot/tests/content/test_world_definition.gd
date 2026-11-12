extends GdUnitTestSuite
## Coerência do mapa global (data/world/world.tres) e fidelidade à proposta aprovada.

## Rendimento diário dos bairros no Go × 10 dias (aprovado), somado por região.
const REGION_STOCK: Dictionary = {
	"military": [0, 0, 240, 0, 0], # só o combustível: o resto já rende para o posto (Q1)
	"industrial": [20, 200, 140, 0, 40],
	"commercial": [120, 120, 60, 60, 20],
	"hospital": [20, 40, 20, 200, 0],
	"residential": [160, 60, 20, 40, 0],
	"outskirts": [140, 100, 40, 20, 40], # estoque inicial dos rebeldes (Q7)
}

const REGION_THREAT: Dictionary = {
	"military": ThreatLevel.Level.MODERATE, "industrial": ThreatLevel.Level.MODERATE,
	"commercial": ThreatLevel.Level.HIGH, "hospital": ThreatLevel.Level.CRITICAL,
	"residential": ThreatLevel.Level.MODERATE, "outskirts": ThreatLevel.Level.MODERATE,
}

var _world: WorldDefinition


func before_test() -> void:
	_world = Fixtures.data().world


func test_ids_unicos_e_referencias_validas() -> void:
	var ids: Dictionary = {}
	for r: RegionDefinition in _world.regions:
		ids["r:" + r.id] = true
		assert_str(r.display_name).is_not_empty()
		for n: StringName in r.neighbors:
			assert_object(_world.region(n)).override_failure_message("%s: vizinha %s não existe" % [r.id, n]).is_not_null()
	for t: LocationTypeDefinition in _world.location_types:
		ids["t:" + t.id] = true
	for l: LocationDefinition in _world.locations:
		ids["l:" + l.id] = true
		assert_object(_world.region(l.region_id)).override_failure_message("%s: região" % l.id).is_not_null()
		assert_object(_world.location_type(l.type_id)).override_failure_message("%s: tipo" % l.id).is_not_null()
		assert_object(l.stock).is_not_null()
		assert_bool(l.stock.to_bag().covers(ResourceBag.new())).is_true()
	assert_int(ids.size()).is_equal(_world.regions.size() + _world.location_types.size() + _world.locations.size())
	assert_int(_world.regions.size()).override_failure_message("Q13: 4–6 regiões").is_between(4, 6)
	assert_int(_world.locations.size()).override_failure_message("Q13: 8–12 locais").is_between(8, 12)


func test_vizinhanca_simetrica() -> void:
	for r: RegionDefinition in _world.regions:
		for n: StringName in r.neighbors:
			assert_bool(r.id in _world.region(n).neighbors) \
					.override_failure_message("%s → %s sem volta" % [r.id, n]).is_true()


func test_locais_dentro_da_regiao() -> void:
	for l: LocationDefinition in _world.locations:
		assert_bool(_world.region(l.region_id).bounds.has_point(l.position)) \
				.override_failure_message("%s fora de %s" % [l.id, l.region_id]).is_true()


func test_rotas_so_entre_mesma_regiao_ou_vizinhas() -> void:
	for r: RouteDefinition in _world.routes:
		var a: LocationDefinition = _world.location(r.from_id)
		var b: LocationDefinition = _world.location(r.to_id)
		assert_object(a).is_not_null()
		assert_object(b).is_not_null()
		var ok: bool = a.region_id == b.region_id or b.region_id in _world.region(a.region_id).neighbors
		assert_bool(ok).override_failure_message("rota %s-%s atravessa regiões não vizinhas" % [r.from_id, r.to_id]).is_true()


func test_grafo_conexo_a_partir_da_base() -> void:
	var data: GameData = Fixtures.data()
	for l: LocationDefinition in _world.locations:
		var result: Dictionary = WorldQueries.shortest_path(_world.home_location, l.id, _world, data.balance)
		assert_int(Fixtures.hours(result)).override_failure_message("%s inalcançável" % l.id).is_greater_equal(0)


func test_base_do_jogador() -> void:
	var home: LocationDefinition = _world.location(_world.home_location)
	assert_object(home).is_not_null()
	assert_str(String(home.type_id)).is_equal("military_base")
	assert_str(String(home.region_id)).is_equal("military")
	assert_int(_world.region(home.region_id).controller).is_equal(Faction.Kind.GOVERNMENT)


func test_estoques_sao_10_dias_do_go() -> void:
	for region_id: String in REGION_STOCK:
		var total := ResourceBag.new()
		for l: LocationDefinition in _world.locations_in(StringName(region_id)):
			total = total.add(l.stock.to_bag())
		var values: Array = REGION_STOCK[region_id]
		var expected: ResourceBag = Fixtures.bag(values)
		assert_bool(total.equals(expected)).override_failure_message("%s: %s" % [region_id, total]).is_true()


func test_niveis_de_infeccao_da_proposta() -> void:
	for r: RegionDefinition in _world.regions:
		var expected: int = REGION_THREAT[String(r.id)]
		assert_int(ThreatLevel.from_infection(r.infection)).override_failure_message(String(r.id)).is_equal(expected)
