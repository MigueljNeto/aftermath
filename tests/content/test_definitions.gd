extends GdUnitTestSuite
## Verifica as definições em res://data e a coerência entre o mapa da base e os dados.

const BASE_MAP: String = "res://maps/base/base.tmx"


func test_instalacoes_validas() -> void:
	var data: GameData = Fixtures.data()
	assert_array(data.facility_ids()).is_not_empty()
	for id: StringName in data.facility_ids():
		var def: FacilityDefinition = data.facility(id)
		var where: String = "instalação %s" % id
		assert_str(def.display_name).override_failure_message(where + ": sem nome").is_not_empty()
		assert_str(def.description).override_failure_message(where + ": sem descrição").is_not_empty()
		assert_int(def.max_level).is_greater_equal(1)
		assert_object(def.base_cost).override_failure_message(where + ": sem custo").is_not_null()
		assert_object(def.upkeep_per_level).override_failure_message(where + ": sem manutenção").is_not_null()
		assert_bool(def.base_cost.to_bag().covers(ResourceBag.new())).is_true() # nada negativo
		assert_bool(def.upkeep_per_level.to_bag().covers(ResourceBag.new())).is_true()
		assert_int(def.level_textures.size()).override_failure_message(where + ": uma imagem por nível (0..máx)") \
				.is_equal(def.max_level + 1)
		for tex: Texture2D in def.level_textures:
			assert_object(tex).override_failure_message(where + ": imagem ausente").is_not_null()
		for e: FacilityEffect in def.effects:
			assert_bool(e.stat in FacilityEffect.KNOWN_STATS) \
					.override_failure_message("%s: efeito desconhecido %s" % [where, e.stat]).is_true()
			assert_str(e.label).is_not_empty()


func test_id_igual_ao_nome_do_arquivo() -> void:
	for file: String in ResourceLoader.list_directory(GameData.FACILITIES_DIR):
		if file.ends_with(".tres"):
			var def: FacilityDefinition = load(GameData.FACILITIES_DIR.path_join(file))
			assert_str(String(def.id)).is_equal(file.get_basename())


func test_cenario_referencia_instalacoes_existentes() -> void:
	var data: GameData = Fixtures.data()
	assert_dict(data.scenario.facility_levels).is_not_empty()
	for id: StringName in data.scenario.facility_levels:
		var def: FacilityDefinition = data.facility(id)
		assert_object(def).override_failure_message("cenário: instalação %s não existe" % id).is_not_null()
		var level: int = data.scenario.facility_levels[id]
		assert_int(level).is_between(0, def.max_level)
	var stock: ResourceBag = data.scenario.start_stock.to_bag()
	assert_bool(ResourceBag.of(500, 500, 500, 500, 500).covers(stock)) \
			.override_failure_message("estoque inicial acima do armazém").is_true()


func test_mapa_da_base_tem_uma_vista_por_instalacao() -> void:
	var scene: PackedScene = load(BASE_MAP)
	var map: Node = auto_free(scene.instantiate())
	var ids: Array[StringName] = []
	var rects: Array[Rect2] = []
	for node: Node in map.find_children("*", "", true, false):
		if node is FacilityView:
			var view: FacilityView = node
			var meta: Variant = view.get_meta(&"facility_id", "")
			var id_text: String = str(meta)
			ids.append(StringName(id_text))
			# fora da árvore (sem _ready), o nó está no canto norte da área; tela → mundo, a menos
			# de um deslocamento igual para todos (não muda a sobreposição)
			var n: Vector2 = view.position
			var world := Vector2(n.y + n.x / 2.0, n.y - n.x / 2.0)
			var fw: Variant = view.get_meta(&"foot_w", FacilityView.FOOT.x)
			var fd: Variant = view.get_meta(&"foot_d", FacilityView.FOOT.y)
			var w: float = fw
			var dd: float = fd
			rects.append(Rect2(world, Vector2(w, dd)))
	var expected: Array[StringName] = Fixtures.data().scenario.facility_levels.keys()
	assert_array(ids).contains_exactly_in_any_order(expected)
	for i: int in rects.size():
		for j: int in range(i + 1, rects.size()):
			assert_bool(rects[i].intersects(rects[j])) \
					.override_failure_message("instalações sobrepostas: %s e %s" % [ids[i], ids[j]]).is_false()


func test_mapa_da_base_tem_camadas_com_tipo_de_terreno() -> void:
	var scene: PackedScene = load(BASE_MAP)
	var map: Node = auto_free(scene.instantiate())
	var layers: Array[Node] = map.find_children("*", "TileMapLayer", true, false)
	assert_int(layers.size()).is_greater_equal(1) # chão; cerca e sacos de areia são objetos
	var ground: TileMapLayer = map.find_child("ground", true, false) as TileMapLayer
	assert_object(ground).is_not_null()
	assert_int(ground.tile_set.tile_shape).is_equal(TileSet.TILE_SHAPE_ISOMETRIC)
	assert_vector(Vector2(ground.tile_set.tile_size)).is_equal(Vector2(64, 32))
	var data: TileData = ground.get_cell_tile_data(Vector2i(4, 4))
	assert_str(str(data.get_custom_data("kind"))).is_equal("concrete")
	var road: TileData = ground.get_cell_tile_data(Vector2i(4, 10))
	assert_str(str(road.get_custom_data("kind"))).is_equal("asphalt")
