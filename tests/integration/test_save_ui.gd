extends GdUnitTestSuite
## Interface de salvar e carregar (J1): menu de pausa (Esc e botão Menu), janela de
## saves, confirmações, F5/F9 e o aviso no HUD.

var _main: Node
var _session: GameSession
var _menu: PauseMenu
var _saves: SaveDialog
var _confirm: ConfirmDialog


func before_test() -> void:
	var scene: PackedScene = load("res://scenes/main/main.tscn")
	_main = auto_free(scene.instantiate())
	add_child(_main)
	_session = _main.get_node("GameSession")
	_session.saves.service.dir = Fixtures.save_dir("ui")
	_menu = _main.get_node("%PauseMenu")
	_saves = _main.get_node("%SaveDialog")
	_confirm = _main.get_node("%ConfirmDialog")


func after_test() -> void:
	Fixtures.clear_save_dir(_session.saves.service.dir)


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)


func _button(root: Node, node_name: String) -> Button:
	return root.find_child(node_name, true, false) as Button


func test_jogo_liga_o_salvamento_automatico() -> void:
	assert_bool(_session.autosave_enabled).is_true()


func test_esc_abre_o_menu_pausando_e_fecha_retomando() -> void:
	_session.set_speed(2)
	_press(&"ui_cancel")
	assert_bool(_menu.visible).is_true()
	assert_bool(_session.clock.is_paused()).is_true()
	_press(&"time_toggle_pause") # atalhos do jogo parados com o menu aberto
	assert_bool(_session.clock.is_paused()).is_true()
	_press(&"ui_cancel")
	assert_bool(_menu.visible).is_false()
	assert_int(_session.clock.speed()).is_equal(2)


func test_esc_fecha_o_painel_antes_de_abrir_o_menu() -> void:
	var base: BaseScreen = _main.get_node("BaseScreen")
	base.select(&"barracks")
	_press(&"ui_cancel")
	assert_str(String(base.selected())).is_empty()
	assert_bool(_menu.visible).is_false()
	_press(&"ui_cancel")
	assert_bool(_menu.visible).is_true()


func test_botao_menu_do_hud_abre_o_menu() -> void:
	(_main.get_node("%TimePanel").get_node("%MenuButton") as Button).pressed.emit()
	assert_bool(_menu.visible).is_true()


func test_salvar_pelo_menu() -> void:
	_menu.open()
	_button(_menu, "SaveButton").pressed.emit()
	assert_bool(_saves.visible).is_true()
	assert_int(_saves.mode).is_equal(SaveDialog.Mode.SAVE)
	var row: Node = _saves.find_child("manual_1", true, false)
	(row.find_child("SaveButton", true, false) as Button).pressed.emit()
	assert_bool(_session.saves.entry("manual_1").exists).is_true()
	assert_bool(_saves.visible).is_false()
	var notice: NoticeLabel = _main.get_node("%NoticeLabel")
	assert_bool(notice.visible).is_true()
	assert_str(notice.text()).contains("slot 1")


func test_sobrescrever_pede_confirmacao() -> void:
	_session.save_game("manual_2")
	_session.simulation.advance_hours(5)
	_saves.open(SaveDialog.Mode.SAVE)
	var row: Node = _saves.find_child("manual_2", true, false)
	var button: Button = row.find_child("SaveButton", true, false)
	assert_str(button.text).is_equal("Sobrescrever")
	button.pressed.emit()
	assert_bool(_confirm.visible).is_true()
	_button(_confirm, "CancelButton").pressed.emit()
	assert_int(_session.saves.entry("manual_2").hour).is_equal(8)
	button.pressed.emit()
	_button(_confirm, "ConfirmButton").pressed.emit()
	assert_int(_session.saves.entry("manual_2").hour).is_equal(13)


func test_carregar_pela_janela() -> void:
	_session.save_game("manual_1")
	_session.simulation.advance_hours(30)
	_menu.open()
	_button(_menu, "LoadButton").pressed.emit()
	assert_int(_saves.mode).is_equal(SaveDialog.Mode.LOAD)
	var row: Node = _saves.find_child("manual_1", true, false)
	(row.find_child("LoadButton", true, false) as Button).pressed.emit()
	assert_bool(_confirm.visible).is_true()
	_button(_confirm, "ConfirmButton").pressed.emit()
	assert_int(_session.state().hour).is_equal(8)
	assert_bool(_saves.visible).is_false()
	assert_bool(_menu.visible).is_false()
	assert_bool(_session.clock.is_paused()).is_true()


func test_carregar_lista_todos_os_saves_e_apaga() -> void:
	_session.save_game("manual_3")
	_session.save_game("quick")
	_saves.open(SaveDialog.Mode.LOAD)
	assert_object(_saves.find_child("manual_3", true, false)).is_not_null()
	assert_object(_saves.find_child("quick", true, false)).is_not_null()
	assert_object(_saves.find_child("manual_1", true, false)).is_null() # vazio não aparece
	var row: Node = _saves.find_child("quick", true, false)
	(row.find_child("DeleteButton", true, false) as Button).pressed.emit()
	_button(_confirm, "ConfirmButton").pressed.emit()
	assert_bool(_session.saves.entry("quick").exists).is_false()
	assert_bool(_saves.visible).is_true()


func test_esc_fecha_as_janelas_de_cima_para_baixo() -> void:
	_menu.open()
	_saves.open(SaveDialog.Mode.LOAD)
	_confirm.ask("t", "x", "ok", func() -> void: pass)
	_press(&"ui_cancel")
	assert_bool(_confirm.visible).is_false()
	assert_bool(_saves.visible).is_true()
	_press(&"ui_cancel")
	assert_bool(_saves.visible).is_false()
	assert_bool(_menu.visible).is_true()
	_press(&"ui_cancel")
	assert_bool(_menu.visible).is_false()


func test_f5_salva_e_f9_carrega_com_confirmacao() -> void:
	_press(&"quick_load")
	assert_bool(_confirm.visible).override_failure_message("sem save rápido, não pergunta").is_false()
	_press(&"quick_save")
	assert_bool(_session.saves.entry("quick").exists).is_true()
	_session.simulation.advance_hours(10)
	_press(&"quick_load")
	assert_bool(_confirm.visible).is_true()
	_button(_confirm, "ConfirmButton").pressed.emit()
	assert_int(_session.state().hour).is_equal(8)


func test_nova_partida_pelo_menu_pede_confirmacao() -> void:
	_session.simulation.advance_hours(10)
	_menu.open()
	_button(_menu, "NewGameButton").pressed.emit()
	assert_bool(_confirm.visible).is_true()
	_button(_confirm, "ConfirmButton").pressed.emit()
	assert_int(_session.state().hour).is_equal(8)
	assert_bool(_menu.visible).is_false()


func test_menu_nao_salva_partida_perdida() -> void:
	_session.state().defeated = true
	_menu.open()
	assert_bool(_button(_menu, "SaveButton").disabled).is_true()


func test_fechar_a_janela_salva_no_automatico() -> void:
	_main.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert_bool(_session.saves.entry("auto_1").exists).is_true()


func test_opcoes_save_e_load_da_linha_de_comando() -> void:
	var opts := CommandLineOptions.parse(PackedStringArray(["--load", "quick", "--save", "manual_2", "--menu", "--saves", "load"]))
	assert_str(opts.load_slot).is_equal("quick")
	assert_str(opts.save_slot).is_equal("manual_2")
	assert_bool(opts.menu).is_true()
	assert_str(opts.saves_mode).is_equal("load")
