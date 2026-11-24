extends GdUnitTestSuite
## Tela da base: vistas das instalações ligadas ao estado, seleção e visual por nível.

var _session: GameSession
var _screen: BaseScreen


func before_test() -> void:
	_session = auto_free(GameSession.new())
	_session.start_new_game(Fixtures.data(), 1)
	var scene: PackedScene = load("res://scenes/base/base_screen.tscn")
	_screen = auto_free(scene.instantiate())
	add_child(_screen)
	_screen.setup(_session)


func test_uma_vista_por_instalacao() -> void:
	var ids: Array[StringName] = []
	for v: FacilityView in _screen.views():
		ids.append(v.facility_id)
	assert_array(ids).contains_exactly_in_any_order([&"barracks", &"shelter", &"farm", &"workshop", &"logistics", &"research", &"fortification"])


func test_vista_mostra_o_nivel_atual() -> void:
	var view: FacilityView = _screen.view(&"barracks")
	var sprite: Sprite2D = view.get_node("Sprite")
	var data: GameData = _session.data
	assert_object(sprite.texture).is_same(data.facility(&"barracks").texture_for(1))
	assert_str((view.get_node("NameLabel") as Label).text).is_equal("Quartel · nível 1")
	var workshop: FacilityView = _screen.view(&"workshop")
	assert_str((workshop.get_node("NameLabel") as Label).text).is_equal("Oficina · inoperante")


func test_obra_e_conclusao_mudam_o_visual() -> void:
	var view: FacilityView = _screen.view(&"barracks")
	var progress: ProgressBar = view.get_node("BuildProgress")
	assert_str(_session.apply(UpgradeFacilityCommand.new(&"barracks"))).is_empty()
	view.refresh()
	assert_bool(progress.visible).is_true()
	_session.simulation.advance_hours(24)
	view.refresh()
	assert_bool(progress.visible).is_false()
	var sprite: Sprite2D = view.get_node("Sprite")
	assert_object(sprite.texture).is_same(_session.data.facility(&"barracks").texture_for(2))


func test_clique_seleciona_e_clique_fora_desfaz() -> void:
	var selected: Array[StringName] = []
	_screen.facility_selected.connect(func(id: StringName) -> void: selected.append(id))
	var view: FacilityView = _screen.view(&"shelter")
	var inside: Vector2 = view.click_point()
	assert_str(String(_screen.facility_at(inside))).is_equal("shelter")
	_screen.select(_screen.facility_at(inside))
	assert_bool(view.selected).is_true()
	_screen.select(_screen.facility_at(Vector2(640, 560))) # heliponto, sem instalação
	assert_bool(view.selected).is_false()
	assert_array(selected).contains_exactly([&"shelter", &""])


func test_clique_no_telhado_seleciona_e_canto_vazio_nao() -> void:
	var view: FacilityView = _screen.view(&"barracks")
	var hull: PackedVector2Array = view.hull_local()
	var roof: Vector2 = view.to_global((hull[0] + hull[1]) / 2.0 + Vector2(0, 8)) # perto da cumeeira
	assert_str(String(_screen.facility_at(roof))).is_equal("barracks")
	assert_bool(view.contains(view.to_global(Vector2(0, 40)))).is_false() # abaixo do canto sul


func test_instalacao_fica_no_canto_sul_para_a_ordem_de_desenho() -> void:
	var view: FacilityView = _screen.view(&"barracks")
	var sprite: Sprite2D = view.get_node("Sprite")
	# O canto norte da área (onde o Tiled pôs o objeto) cai no pixel IMAGE_ORIGIN da imagem.
	var north: Vector2 = view.position - view.front()
	assert_vector(view.position + sprite.position + FacilityView.IMAGE_ORIGIN).is_equal(north)
	# A imagem entra no y-sort em fatias, cada uma acima da linha da frente da área na sua
	# coluna: quem está na frente da face sul (mais alto na tela que o canto sul) fica por cima.
	var points: PackedVector2Array = view.slice_sort_points()
	assert_int(points.size()).is_greater(1)
	for p: Vector2 in points:
		assert_float(p.y).is_less(view.front_edge_y(p.x) + 0.01)
		assert_float(p.y).is_less(0.0)
	assert_bool(view.y_sort_enabled).is_true()



func test_zoom_mantem_o_ponto_do_cursor_e_respeita_os_limites() -> void:
	assert_float(_screen.zoom()).is_equal(1.0)
	var cursor := Vector2(400, 300)
	var before: Vector2 = _screen.get_canvas_transform().affine_inverse() * cursor
	_screen.zoom_at(1.5, cursor)
	assert_float(_screen.zoom()).is_equal_approx(1.5, 0.001)
	var after: Vector2 = _screen.get_canvas_transform().affine_inverse() * cursor
	assert_float(before.distance_to(after)).is_less(2.0)
	for _i: int in 20:
		_screen.zoom_at(1.5, cursor)
	assert_float(_screen.zoom()).is_equal(BaseScreen.ZOOM_MAX)
	for _i: int in 20:
		_screen.zoom_at(0.5, cursor)
	assert_float(_screen.zoom()).is_equal(BaseScreen.ZOOM_MIN)


func test_arrastar_move_a_vista_sem_sair_do_mapa() -> void:
	_screen.zoom_at(2.0, Vector2(640, 360))
	var camera: Camera2D = _screen.get_node("Camera")
	var start: Vector2 = camera.position
	_screen.pan(Vector2(100, 0))
	assert_float(camera.position.x).is_less(start.x)
	_screen.pan(Vector2(100000, 100000))
	assert_bool(BaseScreen.MAP_RECT.grow(200).has_point(camera.position)).is_true()
