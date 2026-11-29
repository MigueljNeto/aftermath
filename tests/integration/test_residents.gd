extends GdUnitTestSuite
## Moradores da base: rotina por hora, abrigo no ataque e caminhos pelas ruas.

var _main: Node
var _session: GameSession
var _residents: ResidentsLayer


func before_test() -> void:
	_main = auto_free(Fixtures.main_scene())
	add_child(_main)
	_session = _main.get_node("GameSession")
	_residents = (_main.get_node("BaseScreen") as BaseScreen).residents()


func _at_hour(h: int) -> void:
	var s: GameState = _session.state()
	s.hour = (s.hour / 24) * 24 + h
	_residents.sync()


func _role_index(id: String) -> int:
	for i: int in ResidentsLayer.CAST.size():
		if ResidentsLayer.CAST[i]["id"] == id:
			return i
	return -1


func test_de_dia_trabalham_e_a_noite_dormem() -> void:
	_at_hour(10)
	assert_str(_residents.activity_key(_role_index("sergeant"))).starts_with("patrol")
	assert_str(_residents.activity_key(_role_index("worker_1"))).is_equal("work_farm")
	_at_hour(12)
	assert_str(_residents.activity_key(_role_index("medic"))).is_equal("fire")
	assert_str(_residents.activity_key(_role_index("cook"))).is_equal("cook")
	_at_hour(23)
	for i: int in ResidentsLayer.CAST.size():
		assert_str(_residents.activity_key(i)).is_equal("sleep")


func test_turma_vai_para_a_obra() -> void:
	_session.apply(UpgradeFacilityCommand.new(&"workshop"))
	_at_hour(9)
	assert_str(_residents.activity_key(_role_index("worker_2"))).is_equal("work_workshop")


func test_no_ataque_todos_se_abrigam() -> void:
	_at_hour(10)
	var h: HordeState = HordeRules.form(_session.state(), _session.data, &"hospital")
	h.position_index = h.path.size() - 1
	h.phase = HordeState.Phase.ATTACKING
	h.count = 300.0
	_residents.sync()
	for i: int in ResidentsLayer.CAST.size():
		assert_str(_residents.activity_key(i)).is_equal("shelter")


func test_sem_populacao_a_turma_nao_aparece() -> void:
	_session.state().base.population = 0
	_at_hour(10)
	assert_str(_residents.activity_key(_role_index("worker_1"))).is_equal("absent")
	assert_str(_residents.activity_key(_role_index("medic"))).is_equal("absent")


func test_caminho_pelas_ruas_e_porta_fora_do_predio() -> void:
	var p: Array[Vector2] = ResidentsLayer.path(Vector2(236, 80), Vector2(496, 372))
	assert_vector(p[-1]).is_equal(Vector2(496, 372))
	assert_bool(p.has(ResidentsLayer.CROSS)).is_true() # troca de rua no cruzamento
	var screen: BaseScreen = _main.get_node("BaseScreen")
	for v: FacilityView in screen.views():
		var door: Vector2 = ResidentsLayer.door_of(v)
		var south: Vector2 = ResidentsLayer.to_ground(v.position)
		var inside: bool = Rect2(south - v.foot, v.foot).has_point(door)
		assert_bool(inside).override_failure_message("porta de %s dentro do prédio" % v.facility_id).is_false()


func test_cozinheiro_so_cozinha_na_fogueira() -> void:
	var s: GameState = _session.state()
	var worked: int = 0
	for h: int in 24:
		s.hour = (s.hour / 24) * 24 + h
		var act: Dictionary = _residents.activity(&"cook", 0, s)
		if act["work"]:
			worked += 1
			var place: Vector2 = act["place"]
			assert_float(place.distance_to(ResidentsLayer.CAMPFIRE)).is_less(30.0)
	assert_int(worked).is_greater(0)
