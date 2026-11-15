extends GdUnitTestSuite
## Cena principal: abre a base com partida nova, liga seleção e painel, trata os
## atalhos e lê as opções de linha de comando.


func _new_main() -> Node:
	var scene: PackedScene = load("res://scenes/main/main.tscn")
	var main: Node = auto_free(scene.instantiate())
	add_child(main)
	return main


func test_cena_principal_abre_com_partida_nova() -> void:
	var session: GameSession = _new_main().get_node("GameSession")
	assert_object(session.simulation).is_not_null()
	assert_int(session.state().day()).is_equal(1)
	assert_int(session.state().hour_of_day()).is_equal(8)
	assert_bool(session.clock.is_paused()).is_true()


func test_selecionar_abre_o_painel_e_fechar_desfaz() -> void:
	var main: Node = _new_main()
	var screen: BaseScreen = main.get_node("BaseScreen")
	var panel: FacilityPanel = main.get_node("%FacilityPanel")
	screen.select(&"barracks")
	assert_bool(panel.visible).is_true()
	assert_str(String(panel.facility_id)).is_equal("barracks")
	(panel.get_node("%CloseButton") as Button).pressed.emit()
	assert_str(String(screen.selected())).is_empty()
	assert_bool(screen.view(&"barracks").selected).is_false()


func test_troca_de_tela() -> void:
	var main: Node = _new_main()
	var base: BaseScreen = main.get_node("BaseScreen")
	var map: WorldMapScreen = main.get_node("WorldMapScreen")
	var tabs: ScreenTabs = main.get_node("%ScreenTabs")
	base.select(&"barracks")
	(tabs.get_node("%MapButton") as Button).pressed.emit()
	assert_bool(map.visible).is_true()
	assert_bool(base.visible).is_false()
	assert_bool((main.get_node("%FacilityPanel") as Control).visible).override_failure_message("painel da base fecha").is_false()
	var event := InputEventAction.new()
	event.action = &"screen_toggle"
	event.pressed = true
	get_viewport().push_input(event) # Mapa → Central
	var ops: OperationsScreen = main.get_node("%OperationsScreen")
	assert_bool(ops.visible).is_true()
	assert_bool(map.visible).is_false()
	assert_bool(base.visible).is_false()
	assert_bool((main.get_node("%EventFeed") as Control).visible).override_failure_message("o feed some na Central").is_false()
	get_viewport().push_input(event) # Central → Base
	assert_bool(base.visible).is_true()
	assert_bool(ops.visible).is_false()
	assert_bool((main.get_node("%EventFeed") as Control).visible).is_true()


func test_atalho_de_pausa() -> void:
	var main: Node = _new_main()
	var session: GameSession = main.get_node("GameSession")
	var event := InputEventAction.new()
	event.action = &"time_toggle_pause"
	event.pressed = true
	get_viewport().push_input(event)
	assert_int(session.clock.speed()).is_equal(1)


func test_opcoes_de_linha_de_comando() -> void:
	var opts := CommandLineOptions.parse(PackedStringArray(["--seed", "7", "--hours", "30", "--speed", "2",
			"--recruit", "--upgrade", "shelter", "--upgrade", "workshop", "--select", "barracks",
			"--screenshot", "/tmp/x.png", "--screen", "map", "--explore", "central_hospital", "--reveal-all",
			"--select-map", "hospital"]))
	assert_int(opts.seed_value).is_equal(7)
	assert_int(opts.hours).is_equal(30)
	assert_int(opts.speed).is_equal(2)
	assert_bool(opts.recruit).is_true()
	assert_array(opts.upgrades).contains_exactly([&"shelter", &"workshop"])
	assert_str(String(opts.select)).is_equal("barracks")
	assert_str(opts.screenshot).is_equal("/tmp/x.png")
	assert_str(String(opts.screen)).is_equal("map")
	assert_array(opts.explore).contains_exactly([&"central_hospital"])
	assert_bool(opts.reveal_all).is_true()
	assert_str(String(opts.select_map)).is_equal("hospital")


func test_padroes_e_opcao_invalida_ignorada() -> void:
	var opts := CommandLineOptions.parse(PackedStringArray(["--hours", "abc", "--seed", "3", "--xyz"]))
	assert_int(opts.seed_value).is_equal(3)
	assert_int(opts.hours).is_equal(0)
	assert_bool(opts.recruit).is_false()
	assert_str(opts.screenshot).is_empty()
	assert_int(CommandLineOptions.parse(PackedStringArray()).seed_value).is_equal(CommandLineOptions.DEFAULT_SEED)


func test_opcoes_de_expedicao() -> void:
	var opts := CommandLineOptions.parse(PackedStringArray(["--launch", "avenue_fuel_station", "--launch",
			"factory_complex", "--choose", "1", "--plan", "central_hospital"]))
	assert_array(opts.launch).is_equal([&"avenue_fuel_station", &"factory_complex"])
	assert_int(opts.choose).is_equal(1)
	assert_str(String(opts.plan)).is_equal("central_hospital")
	assert_int(CommandLineOptions.parse(PackedStringArray(["--choose", "-1"])).choose).is_equal(-1)


func test_opcao_de_nivel() -> void:
	var opts := CommandLineOptions.parse(PackedStringArray(["--level", "fortification=3", "--level", "research=2"]))
	assert_int(opts.levels[&"fortification"]).is_equal(3)
	assert_int(opts.levels[&"research"]).is_equal(2)

