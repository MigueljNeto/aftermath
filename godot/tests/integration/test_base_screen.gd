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
	assert_array(ids).contains_exactly_in_any_order([&"barracks", &"shelter", &"farm", &"workshop", &"logistics"])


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
	var inside: Vector2 = view.footprint().get_center()
	assert_str(String(_screen.facility_at(inside))).is_equal("shelter")
	_screen.select(_screen.facility_at(inside))
	assert_bool(view.selected).is_true()
	_screen.select(_screen.facility_at(Vector2(1200, 650))) # pátio vazio
	assert_bool(view.selected).is_false()
	assert_array(selected).contains_exactly([&"shelter", &""])
