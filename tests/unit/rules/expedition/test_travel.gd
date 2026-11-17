extends GdUnitTestSuite
## Andamento da expedição: viagem, chegada, coleta, volta, recuo e consumo.


func test_ida_chegada_coleta_e_volta() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station")
	var start: int = sim.state.hour
	sim.advance_hours(7) # trecho de 7 h
	assert_int(e.phase).is_equal(ExpeditionState.Phase.AT_DESTINATION)
	sim.advance_hours(1)
	assert_str(String(e.pending_event)).is_equal("l4_fuel_station")
	var fuel_before: float = sim.state.base.stock.amount(ResourceType.Kind.FUEL)
	assert_str(sim.apply(ChooseEventOptionCommand.new(e.id, 1))).is_empty() # só os galões: metade
	assert_float(e.cargo.amount(ResourceType.Kind.FUEL)).is_equal(60.0) # carga: 6 × 10, metade do local (120) não cabe
	var hours: int = Fixtures.run_expedition(sim, e)
	assert_int(e.phase).is_equal(ExpeditionState.Phase.RETURNED)
	assert_int(sim.state.hour - start).is_between(15, 17)
	assert_int(sim.state.base.soldiers.size()).is_equal(24)
	assert_float(sim.state.base.stock.amount(ResourceType.Kind.FUEL)).is_greater(fuel_before + 59.0)
	assert_float(sim.state.world.location(&"avenue_fuel_station").stock.amount(ResourceType.Kind.FUEL)).is_equal(180.0)
	assert_int(e.report.finished_hour).is_equal(sim.state.hour)
	assert_bool(e.members.is_empty()).override_failure_message("soldados só na base, sem aliasing").is_true()
	assert_int(e.report.member_ids.size()).is_equal(6)
	assert_int(hours).is_greater(0)


func test_explorar_nao_recolhe_e_descobre_o_destino() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"central_hospital", 12, ExpeditionState.Objective.EXPLORE)
	assert_bool(sim.state.world.location(&"central_hospital").discovered).is_false()
	Fixtures.run_expedition(sim, e, 1) # recolher só os medicamentos visíveis (sem combate)
	assert_bool(sim.state.world.location(&"central_hospital").discovered).is_true()
	assert_int(sim.state.world.region(&"hospital").knowledge).is_equal(RegionState.Knowledge.SIGHTED)
	assert_array(e.report.discovered).contains([&"central_hospital"])
	assert_bool(e.cargo.is_zero()).override_failure_message("explorar não recolhe").is_true()
	assert_float(sim.state.world.location(&"central_hospital").stock.amount(ResourceType.Kind.MEDICINE)).is_equal(140.0)


func test_coleta_padrao_quando_a_escolha_nao_decide() -> void:
	var sim := Fixtures.calm_sim()
	DiscoveryRules.reveal_all(sim.data.world, sim.state.world)
	var e: ExpeditionState = Fixtures.launch(sim, &"survivor_camp", 12)
	while e.pending_event != &"l6_survivor_camp" and e.is_active():
		if e.pending_event != &"":
			sim.apply(ChooseEventOptionCommand.new(e.id, 0))
		else:
			sim.tick()
	sim.apply(ChooseEventOptionCommand.new(e.id, 1)) # pedir voluntários: não decide a coleta
	assert_int(e.members.size()).is_greater(12 - 6) # voluntários entraram
	sim.advance_hours(1)
	assert_int(e.site_hours_left).is_equal(6) # coleta padrão aprovada
	sim.advance_hours(6)
	assert_bool(e.cargo.is_zero()).is_false()


func test_recuo_no_meio_do_trecho() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"factory_complex") # 18 h
	sim.advance_hours(5)
	assert_str(sim.apply(RecallExpeditionCommand.new(e.id))).is_empty()
	assert_int(e.phase).is_equal(ExpeditionState.Phase.RETURNING)
	assert_str(sim.apply(RecallExpeditionCommand.new(e.id))).is_equal("a expedição já está voltando")
	sim.advance_hours(5)
	assert_int(e.phase).override_failure_message("volta pelo que andou").is_equal(ExpeditionState.Phase.RETURNED)
	assert_bool(sim.state.world.location(&"factory_complex").discovered).override_failure_message("não chegou lá").is_false()


func test_consumo_de_suprimentos() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"factory_complex")
	var supplies: ResourceBag = e.supplies.duplicate_bag()
	sim.advance_hours(10)
	var used_food: float = supplies.amount(ResourceType.Kind.FOOD) - e.supplies.amount(ResourceType.Kind.FOOD)
	var used_fuel: float = supplies.amount(ResourceType.Kind.FUEL) - e.supplies.amount(ResourceType.Kind.FUEL)
	assert_float(used_food).is_equal_approx(0.15 * 6 * 10 / 24.0, 1e-6) # Go: SoldierUpkeep
	assert_float(used_fuel).is_equal_approx(0.01 * 6 * 10, 1e-6) # Go: FuelPerSoldierH


func test_sem_combustivel_anda_na_metade() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station")
	e.supplies.set_amount(ResourceType.Kind.FUEL, 0)
	sim.advance_hours(7)
	assert_int(e.phase).is_equal(ExpeditionState.Phase.OUTBOUND)
	assert_float(e.leg_progress).is_equal(3.5)


func test_comida_acabou_dispara_uma_vez() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"factory_complex")
	e.supplies.set_amount(ResourceType.Kind.FOOD, 0)
	sim.advance_hours(1)
	assert_str(String(e.pending_event)).is_equal("s1_food_out")
	sim.apply(ChooseEventOptionCommand.new(e.id, 1)) # continuar
	sim.advance_hours(3)
	assert_str(String(e.pending_event)).is_empty()
	assert_bool(EventDefinition.FOOD_OUT in e.fired).is_true()


func test_fome_mata_a_cada_24_h() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"factory_complex", 10)
	e.fired.append(EventDefinition.FOOD_OUT)
	e.supplies.set_amount(ResourceType.Kind.FOOD, 0)
	e.supplies.set_amount(ResourceType.Kind.MEDICINE, 0)
	e.wait_hours = 30 # parada no caminho (sem chegar ao destino nem decidir nada)
	var deaths: int = e.report.deaths
	sim.advance_hours(24)
	assert_int(e.report.deaths - deaths).is_greater_equal(1) # Go: 5%, mínimo 1


func test_decisao_pausa_so_a_propria_expedicao() -> void:
	var sim := Fixtures.calm_sim()
	var a: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station")
	var b: ExpeditionState = Fixtures.launch(sim, &"factory_complex")
	sim.advance_hours(8)
	assert_str(String(a.pending_event)).is_equal("l4_fuel_station")
	var progress: float = b.leg_progress
	sim.advance_hours(3)
	assert_float(b.leg_progress).is_greater(progress)
	assert_int(a.phase).is_equal(ExpeditionState.Phase.AT_DESTINATION)


func test_recuo_antes_de_sair_volta_direto_para_a_base() -> void:
	# Achado do J3a: recuar antes de a expedição andar (ainda na base, progresso 0)
	# a deixava "voltando" no índice 0, e o índice ia a −1 no tick seguinte.
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station")
	var soldiers_home: int = sim.state.base.soldiers.size()
	assert_str(sim.apply(RecallExpeditionCommand.new(e.id))).is_empty()
	sim.tick()
	assert_int(e.phase).is_equal(ExpeditionState.Phase.RETURNED)
	assert_int(e.position_index).is_equal(0)
	assert_int(sim.state.base.soldiers.size()).is_equal(soldiers_home + e.start_size)
