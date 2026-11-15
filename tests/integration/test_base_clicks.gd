extends GdUnitTestSuite
## Clique de mouse de verdade num prédio da base (pela cena principal, com a interface
## por cima): o painel da instalação precisa abrir.

func test_clique_no_predio_abre_o_painel() -> void:
	var runner: GdUnitSceneRunner = scene_runner("res://scenes/main/main.tscn")
	var main: Node = runner.scene()
	var base: BaseScreen = main.get_node("BaseScreen")
	var panel: Control = main.get_node("%FacilityPanel")
	await runner.simulate_frames(2)
	for id: StringName in [&"barracks", &"shelter", &"workshop"]:
		var v: FacilityView = base.view(id)
		var center: Vector2 = v.global_position + FacilityView.SIZE / 2.0
		runner.set_mouse_position(base.get_global_transform_with_canvas() * center)
		runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		await runner.await_input_processed()
		await runner.simulate_frames(1)
		assert_str(String(base.selected())).is_equal(String(id))
		assert_bool(panel.visible).is_true()
