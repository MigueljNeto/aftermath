extends GdUnitTestSuite
## Introdução guiada (J5): passos que avançam com as ações do jogador.

var _main: Node
var _session: GameSession
var _panel: TutorialPanel


func before_test() -> void:
	_main = auto_free(Fixtures.main_scene())
	add_child(_main)
	_session = _main.get_node("GameSession")
	_main.call(&"_new_game")
	_panel = _main.find_child("TutorialPanel", true, false)
	await get_tree().process_frame


func _frame() -> void:
	await get_tree().process_frame


func test_nova_partida_comeca_a_introducao() -> void:
	assert_int(_session.state().tutorial_step).is_equal(0)
	assert_bool(_panel.visible).is_true()
	assert_str(_panel.text()).contains("zona segura")


func test_passos_avancam_com_as_acoes() -> void:
	(_panel.find_child("NextButton", true, false) as Button).pressed.emit()
	await _frame()
	assert_str(_panel.step_id()).is_equal("barracks")
	var barracks: FacilityView = (_main.get_node("BaseScreen") as BaseScreen).view(&"barracks")
	assert_bool(barracks.hinted).is_true()
	(_main.get_node("BaseScreen") as BaseScreen).select(&"barracks")
	await _frame()
	assert_str(_panel.step_id()).is_equal("recruit")
	assert_bool(barracks.hinted).override_failure_message("destaque sai no passo seguinte").is_false()
	var panel: FacilityPanel = _main.get_node("%FacilityPanel")
	(panel.get_node("%RecruitButton") as Button).pressed.emit()
	await _frame()
	assert_str(_panel.step_id()).is_equal("upgrade")
	assert_str(_session.simulation.apply(UpgradeFacilityCommand.new(&"farm"))).is_equal("")
	await _frame()
	assert_str(_panel.step_id()).is_equal("time")
	_session.set_speed(1)
	await _frame()
	assert_str(_panel.step_id()).is_equal("map")
	_main.call(&"show_screen", ScreenTabs.MAP)
	await _frame()
	assert_str(_panel.step_id()).is_equal("expedition")
	_main.call(&"show_screen", ScreenTabs.OPS)
	await _frame()
	assert_str(_panel.step_id()).override_failure_message("a ordem dos passos é mantida").is_equal("expedition")


func test_ultimo_passo_mostra_a_meta_e_encerra() -> void:
	_session.state().tutorial_step = TutorialPanel.STEPS.size() - 1
	await _frame()
	assert_str(_panel.text()).contains("4 regiões").contains("7 dias")
	(_panel.find_child("NextButton", true, false) as Button).pressed.emit()
	await _frame()
	assert_int(_session.state().tutorial_step).is_equal(-1)
	assert_bool(_panel.visible).is_false()


func test_pular_encerra_e_o_passo_vai_no_save() -> void:
	_session.state().tutorial_step = 3
	var copy: GameState = GameState.from_dict(_session.state().to_dict())
	assert_int(copy.tutorial_step).is_equal(3)
	(_panel.find_child("SkipButton", true, false) as Button).pressed.emit()
	await _frame()
	assert_int(_session.state().tutorial_step).is_equal(-1)
	assert_bool(_panel.visible).is_false()
