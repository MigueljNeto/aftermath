extends GdUnitTestSuite
## Salvar no meio de uma expedição (com acontecimento pendente e sorteios) dá o
## mesmo resultado que jogar direto (ADR-025).


func _play(sim: Simulation, hours: int) -> void:
	var done: int = 0
	while done < hours:
		var waiting: Array[ExpeditionState] = ExpeditionQueries.pending(sim.state)
		if not waiting.is_empty():
			var e: ExpeditionState = waiting[0]
			var ev: EventDefinition = sim.data.event(e.pending_event)
			var idx: int = 0
			while not EventRunner.is_available(ev.options[idx], e):
				idx += 1
			var reason: String = sim.apply(ChooseEventOptionCommand.new(e.id, idx))
			assert(reason == "", reason)
			continue
		sim.tick()
		done += 1


func _start() -> Simulation:
	var sim := Fixtures.new_sim(11) # com acontecimentos de viagem
	DiscoveryRules.reveal_all(sim.data.world, sim.state.world)
	Fixtures.launch(sim, &"survivor_camp", 10)
	Fixtures.launch(sim, &"central_hospital", 8)
	return sim


func test_salvar_no_meio_da_expedicao() -> void:
	var service := SaveService.new()
	var direct := _start()
	_play(direct, 120)
	var first := _start()
	_play(first, 47)
	var second := Simulation.new(service.deserialize(service.serialize(first.state)), Fixtures.data())
	_play(second, 73)
	assert_str(Fixtures.json(second.state.to_dict())).is_equal(Fixtures.json(direct.state.to_dict()))
	assert_int(direct.state.expeditions.size()).is_equal(2)


func test_pendente_sobrevive_ao_save() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station")
	sim.advance_hours(8)
	assert_str(String(e.pending_event)).is_equal("l4_fuel_station")
	var service := SaveService.new()
	var restored: GameState = service.deserialize(service.serialize(sim.state))
	assert_str(String(restored.expeditions[0].pending_event)).is_equal("l4_fuel_station")
	assert_int(restored.expeditions[0].members.size()).is_equal(6)
