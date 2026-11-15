extends GdUnitTestSuite
## Infecção dinâmica e contágio na base (Fase 5a; regras do Go em escala de região).


func _sim() -> Simulation:
	return Fixtures.live_sim(1)


func _total(sim: Simulation) -> float:
	var t: float = 0.0
	for def: RegionDefinition in sim.data.world.regions:
		t += sim.state.world.region(def.id).infected
	return t


func _survivors(sim: Simulation) -> int:
	var t: int = 0
	for def: RegionDefinition in sim.data.world.regions:
		t += sim.state.world.region(def.id).survivors
	return t


func test_espalhamento_e_atracao_conservam_o_total() -> void:
	var sim := _sim()
	for def: RegionDefinition in sim.data.world.regions:
		sim.state.world.region(def.id).survivors = 0 # só movimento, sem crescimento
	var before: float = _total(sim)
	InfectionRules._move_infected(sim.state, sim.data)
	assert_float(_total(sim)).is_equal_approx(before, 0.001)


func test_regiao_vizinha_dos_humanos_manda_infectados_para_eles() -> void:
	var sim := _sim()
	var world: WorldState = sim.state.world
	for def: RegionDefinition in sim.data.world.regions:
		world.region(def.id).infected = 0.0
	world.region(&"hospital").infected = 1000.0 # vizinho da Base Militar (governo)
	InfectionRules._move_infected(sim.state, sim.data)
	var b: BalanceConfig = sim.data.balance
	var neighbors: int = sim.data.world.region(&"hospital").neighbors.size()
	var expected: float = 1000.0 * b.region_spread / neighbors + 1000.0 * b.region_attraction
	assert_float(world.region(&"military").infected).is_equal_approx(expected, 0.0001)
	assert_float(world.region(&"hospital").infected).is_equal_approx(
			1000.0 * (1.0 - b.region_spread - b.region_attraction), 0.0001)


func test_regiao_com_humanos_nao_manda_por_atracao() -> void:
	var sim := _sim()
	var world: WorldState = sim.state.world
	for def: RegionDefinition in sim.data.world.regions:
		world.region(def.id).infected = 0.0
	world.region(&"military").infected = 1000.0
	InfectionRules._move_infected(sim.state, sim.data)
	assert_float(world.region(&"military").infected).is_equal_approx(1000.0 * (1.0 - sim.data.balance.region_spread), 0.0001)


func test_sobreviventes_dispersos_viram_infectados() -> void:
	var sim := _sim()
	var r: RegionState = sim.state.world.region(&"residential")
	r.survivors = 1000 # 0,05%/h → 0,5 por hora: 1 a cada 2 horas
	var infected_before: float = r.infected
	for _i: int in 2:
		InfectionRules._infect_survivors(sim.state, sim.data)
	assert_int(r.survivors).is_equal(999)
	assert_float(r.infected).is_equal_approx(infected_before + 1.0, 0.0001)
	var rebels: RegionState = sim.state.world.region(&"outskirts") # controlada: não perde gente
	var rebel_survivors: int = rebels.survivors
	for _i: int in 48:
		InfectionRules._infect_survivors(sim.state, sim.data)
	assert_int(rebels.survivors).is_equal(rebel_survivors)


func test_nivel_de_infeccao_vem_da_contagem() -> void:
	var sim := _sim()
	var r: RegionState = sim.state.world.region(&"military")
	InfectionRules.refresh_levels(sim.state, sim.data)
	assert_float(r.infection).is_equal_approx(1252.0 / (42 * 46 * 4.0), 0.0001) # o valor inicial do Go (0,16)
	r.infected = 1.0e6
	InfectionRules.refresh_levels(sim.state, sim.data)
	assert_float(r.infection).is_equal(1.0)


func test_contagio_gasta_remedio_e_sem_ele_mata() -> void:
	var sim := _sim()
	var base: BaseState = sim.state.base
	var per_day: float = InfectionRules.contagion_per_day(sim.state, sim.data)
	assert_float(per_day).is_greater(0.0)
	base.contagion_acc = 0.999
	base.stock.set_amount(ResourceType.Kind.MEDICINE, 10.0)
	InfectionRules.tick_contagion(sim.state, sim.data)
	assert_float(base.stock.amount(ResourceType.Kind.MEDICINE)).is_equal_approx(10.0 - sim.data.balance.medicine_per_case, 0.001)
	var pop: int = base.population
	var region_before: float = sim.state.world.region(&"military").infected
	base.stock.set_amount(ResourceType.Kind.MEDICINE, 0.0)
	base.contagion_acc = 0.999
	InfectionRules.tick_contagion(sim.state, sim.data)
	assert_int(base.population).is_equal(pop - 1)
	assert_float(sim.state.world.region(&"military").infected).is_equal_approx(region_before + 1.0, 0.001)
	assert_str(sim.state.events.entries[-1].text).contains("Sem medicamentos")


func test_abrigo_protege_do_contagio() -> void:
	var sim := _sim()
	var level_1: float = InfectionRules.contagion_per_day(sim.state, sim.data)
	sim.state.base.facility(&"shelter").level = 5 # proteção 8% por nível (Go)
	var level_5: float = InfectionRules.contagion_per_day(sim.state, sim.data)
	assert_float(level_5 / level_1).is_equal_approx((1.0 - 0.4) / (1.0 - 0.08), 0.001)


func test_salvar_no_meio_da_dinamica_da_o_mesmo_resultado() -> void:
	var a := _sim()
	a.advance_hours(100)
	var parsed: Variant = JSON.parse_string(Fixtures.json(a.state.to_dict()))
	assert_bool(parsed is Dictionary).is_true()
	var dict: Dictionary = parsed
	var b := Simulation.new(GameState.from_dict(dict), a.data)
	a.advance_hours(100)
	b.advance_hours(100)
	assert_str(Fixtures.json(b.state.to_dict())).is_equal(Fixtures.json(a.state.to_dict()))
