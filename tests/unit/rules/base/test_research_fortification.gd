extends GdUnitTestSuite
## Pesquisa e fortificações (Fase 5d; números do Go, internal/sim/facilities_ext.go).


func _sim() -> Simulation:
	return Fixtures.live_sim(1)


func test_comecam_inoperantes_e_exigem_o_centro() -> void:
	var sim := _sim()
	assert_int(sim.state.base.facility_level(&"research")).is_equal(0)
	assert_int(sim.state.base.facility_level(&"fortification")).is_equal(0)
	assert_str(sim.apply(StartResearchCommand.new(ResearchRules.VACCINE))).is_equal("é preciso um centro de pesquisa pronto")
	sim.state.base.facility(&"research").level = 1
	assert_str(sim.apply(StartResearchCommand.new(&"xyz"))).is_equal("projeto desconhecido")
	assert_str(sim.apply(StartResearchCommand.new(ResearchRules.VACCINE))).is_empty()
	assert_str(sim.apply(StartResearchCommand.new(ResearchRules.VACCINE))).is_equal("este projeto já está em andamento")


func test_pesquisa_avanca_gasta_remedio_e_conclui() -> void:
	var sim := _sim()
	var base: BaseState = sim.state.base
	base.facility(&"research").level = 2 # 6 pontos/dia
	base.stock.set_amount(ResourceType.Kind.MEDICINE, 400.0)
	sim.apply(StartResearchCommand.new(ResearchRules.VACCINE))
	assert_float(ResearchRules.rate(base, sim.data)).is_equal(6.0)
	assert_float(ResearchRules.medicine_per_day(base, sim.data)).is_equal(3.0) # 0,5 por ponto
	var consumption: float = BaseQueries.daily_balance(base, sim.data).consumption.amount(ResourceType.Kind.MEDICINE)
	base.research_active = &""
	var without: float = BaseQueries.daily_balance(base, sim.data).consumption.amount(ResourceType.Kind.MEDICINE)
	assert_float(consumption - without).is_equal_approx(3.0, 0.0001)
	base.research_active = ResearchRules.VACCINE
	for _i: int in 5 * 24: # 30 pontos a 6 por dia
		ResearchRules.tick(sim.state, sim.data)
	assert_bool(ResearchRules.is_done(base, ResearchRules.VACCINE)).is_true()
	assert_str(String(base.research_active)).is_empty()
	assert_str(sim.state.events.entries[-1].text).contains("Pesquisa concluída: Vacina experimental")
	assert_str(sim.apply(StartResearchCommand.new(ResearchRules.VACCINE))).is_equal("projeto já concluído")


func test_sem_remedio_a_pesquisa_para() -> void:
	var sim := _sim()
	var base: BaseState = sim.state.base
	base.facility(&"research").level = 1
	sim.apply(StartResearchCommand.new(ResearchRules.HOLLOW_POINT))
	base.stock.set_amount(ResourceType.Kind.MEDICINE, 0.0)
	ResearchRules.tick(sim.state, sim.data)
	assert_float(base.research_progress).is_equal(0.0)


func test_trocar_de_projeto_perde_o_progresso() -> void:
	var sim := _sim()
	var base: BaseState = sim.state.base
	base.facility(&"research").level = 1
	sim.apply(StartResearchCommand.new(ResearchRules.VACCINE))
	base.research_progress = 12.0
	sim.apply(StartResearchCommand.new(ResearchRules.FIELD_CARE))
	assert_float(base.research_progress).is_equal(0.0)


func test_efeitos_dos_projetos() -> void:
	var sim := _sim()
	var base: BaseState = sim.state.base
	var b: BalanceConfig = sim.data.balance
	var contagion: float = InfectionRules.contagion_per_day(sim.state, sim.data)
	var chance: float = HordeRules.daily_chance(sim.state, sim.data)
	base.research_done = [ResearchRules.VACCINE, ResearchRules.FIELD_CARE, ResearchRules.HOLLOW_POINT, ResearchRules.HORDE_STUDY]
	assert_float(InfectionRules.contagion_per_day(sim.state, sim.data)).is_equal_approx(contagion * 0.6, 0.0001)
	assert_float(ResearchRules.medical_save(base, b)).is_equal(0.55)
	assert_float(DefenseRules.kills_per_soldier(sim.state, sim.data)).is_equal(1.25)
	assert_float(HordeRules.daily_chance(sim.state, sim.data)).is_equal_approx(chance * 0.6, 0.0001)


func test_fortificacao_reduz_baixas_e_segura_a_ruptura() -> void:
	var sim := _sim()
	var base: BaseState = sim.state.base
	assert_float(BaseQueries.effect_total(base, sim.data, FacilityEffect.DEFENSE_LOSS_CUT)).is_equal(0.0)
	base.facility(&"fortification").level = 3
	assert_float(BaseQueries.effect_total(base, sim.data, FacilityEffect.DEFENSE_LOSS_CUT)).is_equal_approx(0.6, 0.0001)
	assert_float(BaseQueries.effect_total(base, sim.data, FacilityEffect.BREACH_RESISTANCE)).is_equal(3.0)
	assert_float(BaseQueries.effect_total(base, sim.data, FacilityEffect.HUMAN_DAMAGE_CUT)).is_equal_approx(0.45, 0.0001)
	# mesma horda: com fortificação 3, a ruptura precisa de mais excedente (força × (3 + 3))
	for def: RegionDefinition in sim.data.world.regions:
		sim.state.world.region(def.id).infected = 0.0
	var horde := HordeState.new()
	horde.id = 1
	horde.count = 8.0 * DefenseRules.force(sim.state, sim.data) # excedente ≈ 7 × força
	horde.phase = HordeState.Phase.ATTACKING
	horde.origin_region = &"hospital"
	horde.path = [sim.data.world.home_location]
	sim.state.hordes.append(horde)
	DefenseRules.tick(sim.state, sim.data)
	var with_fort: float = base.damage_acc
	base.facility(&"fortification").level = 0
	base.damage_acc = 0.0
	horde.count = 8.0 * DefenseRules.force(sim.state, sim.data)
	DefenseRules.tick(sim.state, sim.data)
	assert_float(base.damage_acc).is_greater(with_fort)


func test_salva_e_le_a_pesquisa() -> void:
	var sim := _sim()
	var base: BaseState = sim.state.base
	base.facility(&"research").level = 1
	sim.apply(StartResearchCommand.new(ResearchRules.HORDE_STUDY))
	base.research_progress = 7.5
	base.research_done = [ResearchRules.VACCINE]
	var copy: BaseState = BaseState.from_dict(base.to_dict())
	assert_str(String(copy.research_active)).is_equal("horde_study")
	assert_float(copy.research_progress).is_equal(7.5)
	assert_array(copy.research_done).is_equal([ResearchRules.VACCINE])
