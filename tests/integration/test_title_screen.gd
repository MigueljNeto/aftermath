extends GdUnitTestSuite
## Tela inicial e volta a ela (J4, docs/proposta-fluxo-j4.md).

var _main: Node
var _session: GameSession
var _title: TitleScreen
var _saves: SaveDialog
var _menu: PauseMenu


func before_test() -> void:
	_main = auto_free(Fixtures.main_scene())
	_main.set("show_title", true)
	add_child(_main)
	_session = _main.get_node("GameSession")
	_session.saves.service.dir = Fixtures.save_dir("title")
	_title = _main.get_node("%TitleScreen")
	_title.refresh() # a pasta de saves do teste foi trocada depois de abrir
	_saves = _main.get_node("%SaveDialog")
	_menu = _main.get_node("%PauseMenu")


func after_test() -> void:
	Fixtures.clear_save_dir(_session.saves.service.dir)


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)


func _button(root: Node, node_name: String) -> Button:
	return root.find_child(node_name, true, false) as Button


func _hud_visible() -> bool:
	return (_main.get_node("%ResourceBar") as Control).visible


func test_abre_na_tela_inicial_com_o_jogo_parado() -> void:
	assert_bool(_title.visible).is_true()
	assert_bool(_hud_visible()).is_false()
	assert_bool(_session.clock.is_paused()).is_true()
	_press(&"time_toggle_pause")
	assert_bool(_session.clock.is_paused()).is_true()
	_press(&"ui_cancel")
	assert_bool(_menu.visible).is_false()
	assert_bool(_title.visible).is_true()


func test_continuar_sem_saves_fica_desabilitado() -> void:
	assert_bool(_button(_title, "ContinueButton").disabled).is_true()
	assert_str((_title.find_child("ContinueInfo", true, false) as Label).text).contains("Nenhuma")


func test_continuar_carrega_o_save_mais_recente() -> void:
	_session.simulation.advance_hours(30)
	_session.save_game("manual_2")
	_session.start_new_game(_session.data, 5)
	_title.refresh()
	assert_str(_title.continue_slot()).is_equal("manual_2")
	assert_str((_title.find_child("ContinueInfo", true, false) as Label).text).contains("Dia 2, 14:00")
	_button(_title, "ContinueButton").pressed.emit()
	assert_bool(_title.visible).is_false()
	assert_bool(_hud_visible()).is_true()
	assert_int(_session.state().hour).is_equal(38)


func test_nova_partida_esconde_a_tela() -> void:
	_session.simulation.advance_hours(10)
	_button(_title, "NewGameButton").pressed.emit()
	assert_bool(_title.visible).is_false()
	assert_bool(_hud_visible()).is_true()
	assert_int(_session.state().hour).is_equal(8)
	assert_bool(_session.clock.is_paused()).is_true()


func test_carregar_pela_tela_inicial_sem_aviso_de_progresso() -> void:
	_session.save_game("manual_1")
	_button(_title, "LoadButton").pressed.emit()
	assert_bool(_saves.visible).is_true()
	_press(&"ui_cancel") # fechar a janela volta à tela inicial
	assert_bool(_saves.visible).is_false()
	assert_bool(_title.visible).is_true()
	_button(_title, "LoadButton").pressed.emit()
	var row: Node = _saves.find_child("manual_1", true, false)
	(row.find_child("LoadButton", true, false) as Button).pressed.emit()
	assert_bool((_main.get_node("%ConfirmDialog") as Control).visible).is_false()
	assert_bool(_title.visible).is_false()


func test_menu_principal_salva_e_volta_a_tela_inicial() -> void:
	_button(_title, "NewGameButton").pressed.emit()
	_session.set_speed(2)
	_menu.open()
	_button(_menu, "MainMenuButton").pressed.emit()
	assert_bool(_title.visible).is_true()
	assert_bool(_menu.visible).is_false()
	assert_bool(_hud_visible()).is_false()
	assert_bool(_session.clock.is_paused()).is_true()
	assert_bool(_session.saves.entry("auto_1").exists).is_true()
	assert_str(_title.continue_slot()).is_equal("auto_1")


func test_fechar_a_janela_na_tela_inicial_nao_salva() -> void:
	_main.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert_array(_session.saves.existing_by_date()).is_empty()


func test_derrota_oferece_carregar_e_menu_principal() -> void:
	_button(_title, "NewGameButton").pressed.emit()
	var defeat: DefeatDialog = _main.get_node("%DefeatDialog")
	_session.save_game("manual_1")
	_session.state().defeated = true
	defeat.show_defeat()
	_button(defeat, "LoadButton").pressed.emit()
	assert_bool(_saves.visible).is_true()
	assert_int(_saves.mode).is_equal(SaveDialog.Mode.LOAD)
	_saves.close()
	_button(defeat, "MainMenuButton").pressed.emit()
	assert_bool(_title.visible).is_true()


func test_opcoes_de_validacao_pulam_a_tela_inicial() -> void:
	assert_bool(CommandLineOptions.parse(PackedStringArray()).validation).is_false()
	assert_bool(CommandLineOptions.parse(PackedStringArray(["--hours", "5"])).validation).is_true()
	assert_bool(CommandLineOptions.parse(PackedStringArray(["--seed", "3"])).validation).is_true()
	var only_title := CommandLineOptions.parse(PackedStringArray(["--title"]))
	assert_bool(only_title.title).is_true()
	assert_bool(only_title.validation).is_false()
	assert_bool(CommandLineOptions.parse(PackedStringArray(["--opcao-inventada"])).validation).is_false()
