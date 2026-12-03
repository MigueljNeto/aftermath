extends GdUnitTestSuite
## Interface da vitória: objetivo no HUD, janela de vitória e continuar jogando.

var _main: Node
var _session: GameSession


func before_test() -> void:
	_main = auto_free(Fixtures.main_scene())
	add_child(_main)
	_session = _main.get_node("GameSession")


func test_painel_mostra_o_objetivo() -> void:
	var goal: GoalPanel = _main.find_child("GoalPanel", true, false)
	assert_object(goal).is_not_null()
	assert_bool(goal.visible).is_true()
	assert_str(goal.title_text()).contains("/4")
	assert_str(goal.tooltip_text).contains("Base Militar")


func test_vitoria_pausa_mostra_a_janela_e_deixa_continuar() -> void:
	var state: GameState = _session.state()
	for def: RegionDefinition in _session.data.world.regions:
		state.world.region(def.id).infected = 0.0
	state.hour = 30 * 24
	state.safe_since_hour = state.hour + 1 - 7 * 24
	_session.set_speed(1)
	_session.simulation.tick()
	var dialog: VictoryDialog = _main.find_child("VictoryDialog", true, false)
	assert_bool(VictoryRules.has_won(state)).is_true()
	assert_bool(dialog.visible).is_true()
	assert_str(dialog.summary_text()).contains("7 dias")
	assert_bool(_session.clock.is_paused()).is_true()
	var goal: GoalPanel = _main.find_child("GoalPanel", true, false)
	assert_str(goal.detail_text()).contains("cumprido")
	(dialog.find_child("ContinueButton", true, false) as Button).pressed.emit()
	assert_bool(dialog.visible).is_false()
	_session.set_speed(1)
	assert_bool(_session.clock.is_paused()).override_failure_message("a partida continua").is_false()
