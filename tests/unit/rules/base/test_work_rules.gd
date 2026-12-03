extends GdUnitTestSuite
## Trabalho dos moradores (ADR-057): vagas, prioridade, produção proporcional, turno
## noturno, limites e save.


func _state() -> GameState:
	var s: GameState = Fixtures.new_state()
	s.base.facility(&"farm").level = 2
	s.base.facility(&"workshop").level = 1
	s.base.facility(&"research").level = 1
	return s


func test_vagas_pelo_nivel() -> void:
	var s: GameState = _state()
	var d: GameData = Fixtures.data()
	assert_int(WorkRules.slots(s.base, d, &"post")).is_equal(60)
	assert_int(WorkRules.slots(s.base, d, &"farm")).is_equal(40)
	assert_int(WorkRules.slots(s.base, d, &"workshop")).is_equal(15)
	assert_int(WorkRules.slots(s.base, d, &"research")).is_equal(10)


func test_falta_de_gente_tira_das_frentes_de_menor_prioridade() -> void:
	var s: GameState = _state()
	var d: GameData = Fixtures.data()
	s.base.population = 110 # posto 60 + horta 40 + 10 na oficina, pesquisa vazia
	var a: Dictionary[StringName, int] = WorkRules.allocation(s.base, d)
	assert_int(a[&"post"]).is_equal(60)
	assert_int(a[&"farm"]).is_equal(40)
	assert_int(a[&"workshop"]).is_equal(10)
	assert_int(a[&"research"]).is_equal(0)
	assert_float(WorkRules.factor(s.base, d, &"workshop")).is_equal_approx(10.0 / 15.0, 1e-6)


func test_producao_proporcional_aos_trabalhadores() -> void:
	var s: GameState = _state()
	var d: GameData = Fixtures.data()
	var full: float = BaseQueries.production(s.base, d).amount(ResourceType.Kind.AMMO)
	s.base.population = 30 # metade do posto
	assert_float(BaseQueries.production(s.base, d).amount(ResourceType.Kind.AMMO)).is_equal_approx(full / 2.0, 1e-4)


func test_turno_noturno_rende_metade_por_vaga() -> void:
	var s: GameState = _state()
	var d: GameData = Fixtures.data()
	s.base.population = 500
	s.base.night_shifts.append(&"farm")
	assert_int(WorkRules.workers(s.base, d, &"farm")).is_equal(80)
	assert_float(WorkRules.factor(s.base, d, &"farm")).is_equal_approx(1.5, 1e-6)


func test_limite_do_jogador_deixa_ociosos_e_maximo_tira() -> void:
	var sim: Simulation = Fixtures.new_sim()
	var base: BaseState = sim.state.base
	assert_str(sim.apply(SetWorkCommand.new(&"post", 20, false))).is_empty()
	assert_int(WorkRules.workers(base, sim.data, &"post")).is_equal(20)
	assert_int(WorkRules.idle(base, sim.data)).is_equal(base.population - 20)
	sim.apply(SetWorkCommand.new(&"post", -1, true))
	assert_bool(base.work_limits.has(&"post")).is_false()
	assert_bool(&"post" in base.night_shifts).is_true()


func test_save_guarda_limites_e_turnos() -> void:
	var s: GameState = _state()
	s.base.work_limits[&"farm"] = 15
	s.base.night_shifts.append(&"post")
	var parsed: Dictionary = JSON.parse_string(Fixtures.json(s.to_dict()))
	var loaded: GameState = GameState.from_dict(parsed)
	assert_int(loaded.base.work_limits[&"farm"]).is_equal(15)
	assert_bool(&"post" in loaded.base.night_shifts).is_true()


func test_turno_noturno_come_mais() -> void:
	var s: GameState = _state()
	var d: GameData = Fixtures.data()
	var before: float = BaseQueries.daily_balance(s.base, d).consumption.amount(ResourceType.Kind.FOOD)
	s.base.night_shifts.append(&"post")
	var after: float = BaseQueries.daily_balance(s.base, d).consumption.amount(ResourceType.Kind.FOOD)
	var ration: float = 1.0 - BaseQueries.rationing(s.base, d)
	assert_int(WorkRules.night_workers(s.base, d)).is_equal(60)
	assert_float(after - before).is_equal_approx(d.balance.civilian_upkeep.food * 60 * 0.5 * ration, 1e-4)
