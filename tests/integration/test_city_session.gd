extends GdUnitTestSuite
## Partida na cidade procedural: a semente vai no save e a cidade é regenerada ao carregar.

var _dir: String


func before_test() -> void:
	_dir = Fixtures.save_dir("city_session")


func after_test() -> void:
	Fixtures.clear_save_dir(_dir)


func _session() -> GameSession:
	var s: GameSession = auto_free(GameSession.new())
	s.saves.service.dir = _dir
	return s


func test_salvar_e_carregar_regenera_a_cidade() -> void:
	var s: GameSession = _session()
	s.start_city_game(21, 3)
	assert_int(s.state().city_seed).is_equal(21)
	var home := Vector2i(s.data.world.location(s.data.world.home_location).position)
	assert_str(s.save_game("manual_1")).is_equal("")
	s.start_new_game(GameData.load_default(), 3)
	assert_object(s.city).is_null()
	assert_str(s.load_game("manual_1")).is_equal("")
	assert_object(s.city).is_not_null()
	assert_int(s.city.seed_value).is_equal(21)
	assert_vector(Vector2(s.data.world.location(s.data.world.home_location).position)).is_equal(Vector2(home))


func test_carregar_save_do_mundo_fixo_volta_ao_mundo_fixo() -> void:
	var s: GameSession = _session()
	s.start_new_game(GameData.load_default(), 3)
	assert_str(s.save_game("manual_2")).is_equal("")
	s.start_city_game(5, 3)
	assert_str(s.load_game("manual_2")).is_equal("")
	assert_object(s.city).is_null()
	assert_int(s.data.world.regions[0].area_tiles).is_equal(0)
