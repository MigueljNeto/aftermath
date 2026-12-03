extends GdUnitTestSuite
## Gerador da cidade procedural (ADR-049): determinismo, ruas ligadas, regiões contíguas,
## marcos com entrada na rua e objetos sem sobreposição.

var _kit: CityKit
var _template: CityTemplate


func before() -> void:
	_kit = CityKit.load_default()
	_template = CityTemplate.new()


func _city(seed_value: int = 7) -> CityLayout:
	return CityGenerator.generate(_template, _kit, seed_value)


func test_kit_tem_pisos_pecas_e_marcos() -> void:
	assert_bool(_kit.ground.has("road_15")).is_true()
	assert_bool(_kit.ground.has("avex_11")).is_true()
	for kind: StringName in _template.regions:
		assert_bool(_kit.by_style.has(kind)).override_failure_message("sem prédios de %s" % kind).is_true()
	for kind: StringName in _template.landmarks:
		for type_text: String in _template.landmarks[kind]:
			assert_bool(_kit.landmark_for.has(StringName(type_text))).override_failure_message("sem marco %s" % type_text).is_true()


func test_mesma_semente_mesma_cidade() -> void:
	var a: CityLayout = _city(42)
	var b: CityLayout = _city(42)
	var c: CityLayout = _city(43)
	assert_bool(a.cells == b.cells and a.region == b.region and a.names == b.names and a.positions == b.positions).is_true()
	assert_bool(a.cells == c.cells and a.names == c.names).override_failure_message("sementes diferentes, cidades iguais").is_false()


func test_todo_piso_tem_peca_no_kit() -> void:
	var city: CityLayout = _city()
	for y: int in city.size.y:
		for x: int in city.size.x:
			var tile_name: String = city.tile_name(x, y)
			if not _kit.ground.has(tile_name):
				fail("peça %s inexistente em (%d, %d)" % [tile_name, x, y])
				return


func test_ruas_formam_uma_rede_so() -> void:
	var city: CityLayout = _city()
	var total: int = 0
	var start := Vector2i(-1, -1)
	for y: int in city.size.y:
		for x: int in city.size.x:
			if city.is_road(x, y):
				total += 1
				if start.x < 0:
					start = Vector2i(x, y)
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = p + d
			if city.is_road(n.x, n.y) and not seen.has(n):
				seen[n] = true
				queue.append(n)
	assert_int(seen.size()).is_equal(total)
	assert_float(float(total) / (city.size.x * city.size.y)).is_between(0.15, 0.4)


func test_seis_regioes_contiguas_e_de_tamanho_razoavel() -> void:
	for seed_value: int in [1, 2, 3, 4, 5]:
		var city: CityLayout = _city(seed_value)
		for r: int in city.region_kinds.size():
			var cells: int = city.region_cells(r)
			assert_int(cells).override_failure_message("região %s vazia (semente %d)" % [city.region_kinds[r], seed_value]).is_greater(0)
			assert_int(_components(city, r)).override_failure_message("região %s partida (semente %d)" % [city.region_kinds[r], seed_value]).is_equal(1)


func _components(city: CityLayout, r: int) -> int:
	var seen := PackedByteArray()
	seen.resize(city.size.x * city.size.y)
	var parts: int = 0
	for y: int in city.size.y:
		for x: int in city.size.x:
			var i: int = city.index(x, y)
			if city.region[i] != r or seen[i] == 1:
				continue
			parts += 1
			seen[i] = 1
			var queue: Array[Vector2i] = [Vector2i(x, y)]
			while not queue.is_empty():
				var p: Vector2i = queue.pop_back()
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = p + d
					if city.inside(n.x, n.y) and city.region[city.index(n.x, n.y)] == r and seen[city.index(n.x, n.y)] == 0:
						seen[city.index(n.x, n.y)] = 1
						queue.append(n)
	return parts


func test_marcos_em_cada_regiao_com_entrada_na_rua() -> void:
	for seed_value: int in [1, 2, 3]:
		var city: CityLayout = _city(seed_value)
		var expected: int = 0
		for kind: StringName in _template.landmarks:
			expected += _template.landmarks[kind].size()
		assert_int(city.sites.size()).is_equal(expected)
		for site: CityLayout.Site in city.sites:
			assert_bool(city.is_road(site.entrance.x, site.entrance.y)).override_failure_message(
					"%s sem entrada na rua" % site.type_id).is_true()
			var kind: StringName = city.region_kinds[site.region]
			assert_bool(_template.landmarks[kind].has(String(site.type_id))).is_true()


func test_predios_nao_se_sobrepoem_nem_caem_na_rua() -> void:
	var city: CityLayout = _city()
	var taken := PackedByteArray()
	taken.resize(city.size.x * city.size.y)
	for i: int in city.names.size():
		var p: CityKit.Piece = _kit.piece(city.names[i])
		if p.prop != &"":
			continue  # objetos soltos ficam em posições livres
		var at := Vector2i(city.positions[i])
		for y: int in range(at.y, at.y + p.foot.y):
			for x: int in range(at.x, at.x + p.foot.x):
				assert_bool(city.is_road(x, y)).override_failure_message("%s na rua" % city.names[i]).is_false()
				assert_int(taken[city.index(x, y)]).override_failure_message("%s sobreposto" % city.names[i]).is_equal(0)
				taken[city.index(x, y)] = 1
