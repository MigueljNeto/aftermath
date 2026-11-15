extends GdUnitTestSuite
## Ciclo de dia e noite da base (etapa 4 da repaginação): cor ambiente, intensidade das
## luzes e janelas que acendem à noite.

var _session: GameSession
var _screen: BaseScreen


func before_test() -> void:
	_session = auto_free(GameSession.new())
	_session.start_new_game(Fixtures.data(), 1)
	var scene: PackedScene = load("res://scenes/base/base_screen.tscn")
	_screen = auto_free(scene.instantiate())
	add_child(_screen)
	_screen.setup(_session)


func test_cor_e_luzes_pela_hora() -> void:
	assert_object(DayNight.ambient(12.0)).is_equal(DayNight.DAY)
	assert_object(DayNight.ambient(23.0)).is_equal(DayNight.NIGHT)
	assert_object(DayNight.ambient(3.0)).is_equal(DayNight.NIGHT)
	assert_object(DayNight.ambient(19.0)).is_equal(DayNight.DUSK)
	assert_float(DayNight.night_amount(12.0)).is_equal(0.0)
	assert_float(DayNight.night_amount(19.0)).is_equal(0.5)
	assert_float(DayNight.night_amount(23.0)).is_equal(1.0)
	assert_float(DayNight.night_amount(6.0)).is_equal(0.5)


func test_comeca_de_dia_e_janelas_apagadas() -> void:
	assert_int(_session.state().hour_of_day()).is_equal(8)
	assert_object(_screen.day_night().color).is_equal(DayNight.DAY)
	for v: FacilityView in _screen.views():
		assert_bool(v.lights_on()).is_false()


func test_a_noite_janelas_habitadas_acendem() -> void:
	var barracks: FacilityView = _screen.view(&"barracks")
	_session.state().base.facility(&"barracks").level = 2 # nível 2+: janelas com vidro
	barracks.refresh()
	_session.simulation.advance_hours(14) # 22 h
	_screen.day_night().snap()
	assert_float(_screen.day_night().night).is_equal(1.0)
	assert_bool(barracks.lights_on()).is_true()
	assert_bool(_screen.view(&"workshop").lights_on()).is_false() # ruína: sem luz
	var any_glow: bool = false
	for g: PointLight2D in _screen.decor_glows():
		any_glow = any_glow or g.enabled
	assert_bool(any_glow).override_failure_message("postes e fogueira acendem").is_true()


func test_nivel_1_tem_janelas_tapadas_e_sem_luz() -> void:
	_session.simulation.advance_hours(14)
	_screen.day_night().snap()
	assert_bool(_screen.view(&"barracks").lights_on()).is_false() # nível 1: tábuas
