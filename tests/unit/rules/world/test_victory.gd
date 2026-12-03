extends GdUnitTestSuite
## Vitória "Zona segura": regiões com infecção baixa (com a da base) por dias seguidos.


func _sim() -> Simulation:
	return Fixtures.live_sim(1)


## Deixa as `n` primeiras regiões (a da base primeiro, se `with_base`) com infecção baixa.
func _make_safe(sim: Simulation, n: int, with_base: bool = true) -> void:
	var base_region: StringName = InfectionRules.base_region(sim.data)
	var ids: Array[StringName] = []
	if with_base:
		ids.append(base_region)
	for def: RegionDefinition in sim.data.world.regions:
		if def.id != base_region:
			ids.append(def.id)
	for def: RegionDefinition in sim.data.world.regions:
		var r: RegionState = sim.state.world.region(def.id)
		r.infected = 0.0 if ids.find(def.id) in range(n) else 1.0e5
	InfectionRules.refresh_levels(sim.state, sim.data)


func test_meta_vem_da_definicao_do_mundo() -> void:
	var sim := _sim()
	assert_int(sim.data.world.safe_regions_needed).is_equal(4)
	assert_int(sim.data.world.safe_hold_days).is_equal(7)
	assert_int(VictoryRules.needed(sim.data)).is_equal(4)


func test_segura_exige_a_regiao_da_base() -> void:
	var sim := _sim()
	_make_safe(sim, 3)
	assert_bool(VictoryRules.city_safe(sim.state, sim.data)).is_false()
	_make_safe(sim, 5, false)
	assert_int(VictoryRules.safe_count(sim.state, sim.data)).is_equal(5)
	assert_bool(VictoryRules.city_safe(sim.state, sim.data)).override_failure_message("sem a base não vale").is_false()
	_make_safe(sim, 4)
	assert_bool(VictoryRules.city_safe(sim.state, sim.data)).is_true()


func test_sete_dias_seguidos_dao_a_vitoria_uma_vez() -> void:
	var sim := _sim()
	_make_safe(sim, 4)
	assert_bool(VictoryRules.tick(sim.state, sim.data)).is_false()
	assert_int(sim.state.safe_since_hour).is_equal(sim.state.hour)
	assert_str(sim.state.events.entries[-1].text).contains("7 dias")
	sim.state.hour += 7 * 24 - 1
	assert_bool(VictoryRules.tick(sim.state, sim.data)).is_false()
	sim.state.hour += 1
	assert_bool(VictoryRules.tick(sim.state, sim.data)).is_true()
	assert_bool(VictoryRules.has_won(sim.state)).is_true()
	sim.state.hour += 1
	assert_bool(VictoryRules.tick(sim.state, sim.data)).override_failure_message("vence só uma vez").is_false()


func test_infeccao_subindo_zera_a_contagem() -> void:
	var sim := _sim()
	_make_safe(sim, 4)
	VictoryRules.tick(sim.state, sim.data)
	sim.state.hour += 72
	_make_safe(sim, 3)
	VictoryRules.tick(sim.state, sim.data)
	assert_int(sim.state.safe_since_hour).is_equal(-1)
	assert_int(VictoryRules.hours_held(sim.state)).is_equal(0)
	assert_str(sim.state.events.entries[-1].text).contains("recomeça")


func test_simulacao_avisa_a_vitoria_e_continua() -> void:
	var sim := Fixtures.new_sim(1) # mundo parado: a infecção não se move
	_make_safe(sim, 6)
	sim.state.hour = 30 * 24
	sim.state.safe_since_hour = sim.state.hour + 1 - 7 * 24
	var wins: Array[int] = []
	sim.won.connect(func() -> void: wins.append(sim.state.hour))
	sim.tick()
	assert_array(wins).has_size(1)
	assert_bool(VictoryRules.has_won(sim.state)).is_true()
	sim.tick()
	assert_array(wins).override_failure_message("vence só uma vez").has_size(1)
	assert_int(sim.state.hour).override_failure_message("a partida continua").is_equal(wins[0] + 1)


func test_contagem_e_vitoria_sobrevivem_ao_save() -> void:
	var sim := _sim()
	sim.state.safe_since_hour = 100
	sim.state.victory_hour = 300
	var copy: GameState = GameState.from_dict(sim.state.to_dict())
	assert_int(copy.safe_since_hour).is_equal(100)
	assert_int(copy.victory_hour).is_equal(300)
	var old: Dictionary = sim.state.to_dict()
	old.erase("safe_since_hour")
	old.erase("victory_hour")
	var loaded: GameState = GameState.from_dict(old)
	assert_int(loaded.safe_since_hour).is_equal(-1)
	assert_int(loaded.victory_hour).is_equal(-1)
