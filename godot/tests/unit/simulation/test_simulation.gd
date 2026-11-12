extends GdUnitTestSuite
## Simulation: passagem do tempo, comandos e sinais. O primeiro teste é o porte
## de TestTickAdvancesClock (internal/sim/tick_test.go).


func test_24_ticks_avancam_um_dia() -> void:
	var sim := Fixtures.new_sim()
	assert_int(sim.state.day()).is_equal(1)
	assert_int(sim.state.hour_of_day()).is_equal(8)
	sim.advance_hours(24)
	assert_int(sim.state.day()).is_equal(2)
	assert_int(sim.state.hour_of_day()).is_equal(8)


func test_sinais_de_hora_e_de_dia() -> void:
	var sim := Fixtures.new_sim()
	var hours: Array[int] = []
	var days: Array[int] = []
	sim.hour_passed.connect(func(h: int) -> void: hours.append(h))
	sim.day_passed.connect(func(d: int) -> void: days.append(d))
	sim.advance_hours(16) # 08:00 do dia 1 → 00:00 do dia 2
	assert_int(hours.size()).is_equal(16)
	assert_int(hours[-1]).is_equal(24)
	assert_array(days).contains_exactly([2])
	sim.advance_hours(24)
	assert_array(days).contains_exactly([2, 3])


func test_comando_recusado_nao_altera_nem_avisa() -> void:
	var sim := Fixtures.new_sim()
	sim.state.base.stock = ResourceBag.new()
	var before: String = Fixtures.json(sim.state.to_dict())
	var changes: Array[bool] = []
	sim.changed.connect(func() -> void: changes.append(true))
	assert_str(sim.apply(UpgradeFacilityCommand.new(&"shelter"))).starts_with("recursos insuficientes")
	assert_str(Fixtures.json(sim.state.to_dict())).is_equal(before)
	assert_array(changes).is_empty()


func test_acontecimentos_sao_avisados() -> void:
	var sim := Fixtures.rich_sim()
	var texts: Array[String] = []
	sim.event_logged.connect(func(e: GameLog.Entry) -> void: texts.append(e.text))
	Fixtures.upgrade(sim, &"workshop")
	assert_array(texts).contains_exactly(["Restauração concluída: Oficina em operação (nível 1)."])
