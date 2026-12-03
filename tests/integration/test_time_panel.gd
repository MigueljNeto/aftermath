extends GdUnitTestSuite
## TimePanel: o que o jogador vê e os controles de velocidade.

var _session: GameSession
var _panel: TimePanel


func before_test() -> void:
	_session = auto_free(GameSession.new())
	_session.start_new_game(Fixtures.data(), 1)
	var scene: PackedScene = load("res://scenes/ui/hud/time_panel.tscn")
	_panel = auto_free(scene.instantiate())
	add_child(_panel)
	_panel.setup(_session)


func _text(node_name: String) -> String:
	return (_panel.get_node("%" + node_name) as Control).get("text")


func _button(node_name: String) -> Button:
	return _panel.get_node("%" + node_name) as Button


func test_mostra_data_e_pausa_no_inicio() -> void:
	assert_str(_text("DateLabel")).is_equal("Dia 1 · 08:00")
	assert_str(_text("StatusLabel")).is_equal("PAUSADO")
	assert_str(_button("PauseButton").tooltip_text).starts_with("Retomar")


func test_botao_de_pausa_retoma_e_pausa() -> void:
	_button("PauseButton").pressed.emit()
	assert_int(_session.clock.speed()).is_equal(1)
	assert_str(_text("StatusLabel")).is_equal("Velocidade 1")
	assert_str(_button("PauseButton").tooltip_text).starts_with("Pausar")
	_button("PauseButton").pressed.emit()
	assert_bool(_session.clock.is_paused()).is_true()


func test_degrau_define_a_velocidade() -> void:
	_button("Speed3").pressed.emit()
	assert_int(_session.clock.speed()).is_equal(3)
	assert_bool(_button("Speed3").button_pressed).is_true()
	assert_bool(_button("Speed1").button_pressed or _button("Speed2").button_pressed).is_false()
	_button("Speed2").pressed.emit()
	assert_bool(_button("Speed3").button_pressed).is_false()


func test_atualiza_a_hora_quando_o_tempo_passa() -> void:
	_session.simulation.advance_hours(17)
	assert_str(_text("DateLabel")).is_equal("Dia 2 · 01:00")


func test_mostra_os_minutos_entre_as_horas() -> void:
	_session.set_speed(1)
	_session.clock.advance(2.5)
	_session.set_speed(0)
	await get_tree().process_frame
	assert_str(_text("DateLabel")).ends_with(":30")
