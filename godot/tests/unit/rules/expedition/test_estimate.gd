extends GdUnitTestSuite
## Estimativa para planejar, conferida com a tabela aprovada (docs/proposta-expedicoes-fase4.md,
## seção 4, opção B: perdas da viagem × 0,5, já com o atendimento médico).


func _estimate(destination: StringName, n: int) -> Dictionary:
	var sim := Fixtures.calm_sim()
	DiscoveryRules.reveal_all(sim.data.world, sim.state.world)
	return ExpeditionQueries.estimate(sim.state, sim.data, destination, sim.state.base.soldiers.slice(0, n),
			ExpeditionState.Objective.COLLECT)


func test_horas_de_ida_e_volta_com_coleta() -> void:
	assert_int(Fixtures.hours(_estimate(&"avenue_fuel_station", 6))).is_equal(7 * 2 + 6)
	assert_int(Fixtures.hours(_estimate(&"central_hospital", 6))).is_equal(17 * 2 + 6)


func test_perdas_da_tabela_aprovada() -> void:
	var fuel: float = _estimate(&"avenue_fuel_station", 6)["losses"]
	var factory: float = _estimate(&"factory_complex", 6)["losses"]
	var hospital: float = _estimate(&"central_hospital", 6)["losses"]
	assert_float(fuel).is_equal_approx(0.1, 0.06)
	assert_float(factory).is_equal_approx(0.4, 0.06)
	assert_float(hospital).is_equal_approx(1.4, 0.1)


func test_suprimentos_sugeridos_com_margem() -> void:
	var supplies: ResourceBag = _estimate(&"avenue_fuel_station", 6)["supplies"]
	# 20 h: 6 × 0,15 × 20/24 = 0,75 de comida → +50% → 1,125 → arredonda para cima: 2
	assert_float(supplies.amount(ResourceType.Kind.FOOD)).is_equal(2.0)
	# combustível: 0,01 × 6 × 14 h de viagem = 0,84 → +50% → 1,26 → 2
	assert_float(supplies.amount(ResourceType.Kind.FUEL)).is_equal(2.0)


func test_sem_rota_conhecida() -> void:
	var sim := Fixtures.calm_sim()
	var est: Dictionary = ExpeditionQueries.estimate(sim.state, sim.data, &"central_supermarket",
			sim.state.base.soldiers.slice(0, 6), ExpeditionState.Objective.COLLECT)
	assert_int(Fixtures.hours(est)).is_equal(-1)
