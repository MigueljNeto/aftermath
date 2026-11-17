extends GdUnitTestSuite
## Jogadores automáticos do balanceamento (J3a): só comandos válidos, resultado
## reproduzível e as partes certas de cada estratégia.

const DAYS: int = 12


func _run(strategy: BalanceStrategy, seed_value: int = 1) -> Simulation:
	var data: GameData = Fixtures.live_data()
	var sim := Simulation.new(GameState.new_game(data, seed_value), data)
	for _h: int in DAYS * 24:
		sim.tick()
		strategy.act(sim)
	return sim


func test_nenhum_comando_recusado() -> void:
	for strategy: BalanceStrategy in [PassiveStrategy.new(), BuilderStrategy.new(), ExplorerStrategy.new(), BalancedStrategy.new()]:
		_run(strategy)
		assert_int(strategy.refused).override_failure_message(strategy.id()).is_equal(0)


func test_mesma_semente_mesmo_resultado() -> void:
	var a: Simulation = _run(BalancedStrategy.new(), 3)
	var b: Simulation = _run(BalancedStrategy.new(), 3)
	assert_str(Fixtures.json(a.state.to_dict())).is_equal(Fixtures.json(b.state.to_dict()))


func test_parado_nao_age() -> void:
	var sim: Simulation = _run(PassiveStrategy.new())
	assert_array(sim.state.expeditions).is_empty()
	assert_bool(sim.state.base.recruit_queue.is_empty()).is_true()
	assert_int(sim.state.base.facility_level(&"farm")).is_equal(0)


func test_construtor_constroi_e_nao_explora() -> void:
	var sim: Simulation = _run(BuilderStrategy.new())
	assert_int(sim.state.base.facility_level(&"farm")).is_greater_equal(1)
	assert_array(sim.state.expeditions).is_empty()


func test_explorador_envia_expedicoes_e_nao_constroi() -> void:
	var sim: Simulation = _run(ExplorerStrategy.new())
	assert_int(sim.state.expeditions.size()).is_greater(0)
	assert_int(sim.state.base.facility_level(&"farm")).is_equal(0)


func test_relatorio_mede_uma_partida() -> void:
	var r: BalanceRun = BalanceRun.run(BuilderStrategy.new(), Fixtures.live_data(), 1, 15)
	assert_int(r.days_run).is_greater_equal(15)
	assert_int(r.soldiers_at[10]).is_greater(0)
	assert_int(r.soldiers_at[20]).is_equal(-1) # não chegou ao dia 20
	assert_float(r.metric("soldiers_10")).is_equal(float(r.soldiers_at[10]))
