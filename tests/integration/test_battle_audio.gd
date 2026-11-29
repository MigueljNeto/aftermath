extends GdUnitTestSuite
## Sons do combate na base: arquivos carregados, limites por tipo, silêncio pausado e
## sons disparados pelas mortes.

var _main: Node
var _session: GameSession
var _battle: BattleLayer
var _audio: BattleAudio


func before_test() -> void:
	_main = auto_free(Fixtures.main_scene())
	add_child(_main)
	_session = _main.get_node("GameSession")
	_battle = (_main.get_node("BaseScreen") as BaseScreen).battle()
	_audio = _battle.audio()
	_session.set_speed(1)


func test_todos_os_tipos_tem_arquivos() -> void:
	for kind: StringName in BattleAudio.KINDS:
		assert_bool(_audio.play(kind, Vector2.ZERO)).override_failure_message("sem som: %s" % kind).is_true()


func test_limite_por_tipo_e_intervalo() -> void:
	assert_bool(_audio.play(&"zumbi_gemido", Vector2.ZERO)).is_true()
	assert_bool(_audio.play(&"zumbi_gemido", Vector2.ZERO)).is_false() # intervalo mínimo
	var limit: int = BattleAudio.KINDS[&"tiro_soldado"][1]
	var played: int = 0
	for _i: int in limit + 3:
		_audio._clock += 1.0
		if _audio.play(&"tiro_soldado", Vector2.ZERO):
			played += 1
	assert_int(played).is_equal(limit)


func test_mudo_nao_toca() -> void:
	_audio.set_muted(true)
	assert_bool(_audio.play(&"impacto", Vector2.ZERO)).is_false()
	_audio.set_muted(false)
	assert_bool(_audio.play(&"impacto", Vector2.ZERO)).is_true()


func test_zumbi_morto_faz_som() -> void:
	var region: StringName = InfectionRules.base_region(_session.data)
	_session.state().world.region(region).infected = 0.0
	var h: HordeState = HordeRules.form(_session.state(), _session.data, &"hospital")
	h.count = 300.0
	h.target = 300.0
	h.position_index = h.path.size() - 1
	h.phase = HordeState.Phase.ATTACKING
	_battle.sync()
	h.count = 100.0
	_battle.sync()
	assert_int(_audio.playing(&"morte_zumbi")).is_greater(0)
