extends GdUnitTestSuite
## Mapa global na cidade procedural: fundo desenhado, cliques por piso, foco e marcações.

var _main: Node
var _session: GameSession
var _map: WorldMapScreen


func before_test() -> void:
	_main = auto_free(Fixtures.main_scene())
	add_child(_main)
	_session = _main.get_node("GameSession")
	_map = _main.get_node("WorldMapScreen")
	_session.start_city_game(7, 1)
	_main.call(&"show_screen", ScreenTabs.MAP)
	await get_tree().process_frame


func test_cidade_desenhada_atras_das_marcacoes() -> void:
	var view: CityView = _map.get_node("City")
	assert_bool(view.show_behind_parent).is_true()
	assert_int(view.ground.get_used_cells().size()).is_equal(_session.city.size.x * _session.city.size.y)


func test_clique_acha_regiao_pelo_piso_e_local_pelo_marcador() -> void:
	var home: LocationDefinition = _session.data.world.location(_session.data.world.home_location)
	var p: Vector2 = _map.tile_to_scene(Vector2(home.position))
	assert_str(String(_map.location_at(p))).is_equal(String(home.id))
	var cell := Vector2i(home.position)
	var kind: StringName = _session.city.region_kinds[_session.city.region[_session.city.index(cell.x, cell.y)]]
	assert_str(String(_map.region_at(_map.tile_to_scene(Vector2(cell) + Vector2(0.5, 0.5))))).is_equal(String(kind))


func test_selecionar_de_outra_tela_leva_a_vista_ate_o_local() -> void:
	var camera: PanZoomCamera = _map.get_node("Camera")
	var target: Vector2 = _map.tile_to_scene(Vector2(_session.data.world.location(&"central_hospital").position))
	_map.select_and_focus(&"location", &"central_hospital")
	assert_str(String(_map.selected_kind())).is_equal("location")
	# a vista fica no hospital, deslocada para a esquerda do painel (ou presa na borda da cidade)
	var half: Vector2 = camera.get_viewport_rect().size / (2.0 * camera.zoom.x)
	assert_bool(Rect2(camera.position - half, half * 2.0).has_point(target)).is_true()


func test_trecho_pelas_ruas_e_marcacao_no_caminho() -> void:
	var route: RouteDefinition = _session.data.world.routes[0]
	var pts: PackedVector2Array = _map.leg_points(route.from_id, route.to_id)
	assert_int(pts.size()).is_equal(route.street_path.size() + 2)
	var mid: Vector2 = _map.on_leg(route.from_id, route.to_id, 0.5)
	var nearest: float = INF
	for i: int in pts.size() - 1:
		nearest = minf(nearest, Geometry2D.get_closest_point_to_segment(mid, pts[i], pts[i + 1]).distance_to(mid))
	assert_float(nearest).is_less(0.01)


func test_nova_partida_usa_cidade_procedural() -> void:
	_main.set("random_seed", false)
	_main.call(&"_new_game")
	await get_tree().process_frame
	assert_object(_session.city).is_not_null()
	assert_int(_session.state().city_seed).is_greater_equal(0)
	assert_object(_map.get_node_or_null("City")).is_not_null()
