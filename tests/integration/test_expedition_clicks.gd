extends GdUnitTestSuite
## O ciclo da 4b-1 com cliques de mouse de verdade na cena principal (eventos de
## entrada passando pela interface): a moldura dos diálogos não pode engolir os botões.

var _runner: GdUnitSceneRunner


func _click(control: Control) -> void:
	assert_bool(control.is_visible_in_tree()).is_true()
	_runner.set_mouse_position(control.get_global_rect().get_center())
	_runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await _runner.await_input_processed()


func _button(root: Node, text: String) -> Button:
	for node: Node in root.find_children("*", "Button", true, false):
		var b: Button = node
		if b.text == text or b.text.begins_with(text):
			return b
	return null


func test_enviar_decidir_e_voltar_com_cliques() -> void:
	_runner = scene_runner(auto_free(Fixtures.main_scene()))
	var main: Node = _runner.scene()
	var session: GameSession = main.get_node("GameSession")
	var map: WorldMapScreen = main.get_node("WorldMapScreen")
	var planner: ExpeditionPlanner = main.get_node("%ExpeditionPlanner")
	var decision: DecisionDialog = main.get_node("%DecisionDialog")
	var panel: WorldPanel = main.get_node("%WorldPanel")
	main.call("show_screen", ScreenTabs.MAP)
	map.select(&"location", &"avenue_fuel_station")
	await _runner.simulate_frames(2)
	var action: Button = panel.get_node("%ActionButton")
	await _click(action)
	assert_bool(planner.visible).is_true()
	await _runner.simulate_frames(2)
	await _click(_button(planner, "Enviar expedição"))
	assert_int(session.state().expeditions.size()).is_equal(1)
	assert_bool(planner.visible).is_false()
	var e: ExpeditionState = session.state().expeditions[0]
	while e.pending_event == &"":
		session.simulation.tick()
	await _runner.simulate_frames(2)
	assert_bool(decision.visible).is_true()
	await _click(_button(decision, "1. "))
	assert_str(String(e.pending_event)).is_empty()
	assert_bool(decision.visible).is_false()
	# Clique no marcador da expedição seleciona a expedição no painel.
	_runner.set_mouse_position(map.get_global_transform_with_canvas() * map.expedition_points()[e.id])
	_runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await _runner.await_input_processed()
	await _runner.simulate_frames(1)
	assert_str((panel.get_node("%Title") as Label).text).is_equal("Expedição 1")
