extends GdUnitTestSuite
## Envio de expedições: validação e efeitos na base.


func test_envio_tira_soldados_e_suprimentos_da_base() -> void:
	var sim := Fixtures.calm_sim()
	var base: BaseState = sim.state.base
	var stock: ResourceBag = base.stock.duplicate_bag()
	var supplies := ResourceBag.of(5, 0, 5, 2, 10)
	var ids: Array[int] = Fixtures.soldier_ids(sim, 6)
	var reason: String = sim.apply(LaunchExpeditionCommand.new(&"avenue_fuel_station",
			ExpeditionState.Objective.COLLECT, ids, supplies))
	assert_str(reason).is_empty()
	assert_int(base.soldiers.size()).is_equal(18)
	assert_bool(base.stock.equals(stock.sub(supplies))).is_true()
	var e: ExpeditionState = sim.state.expeditions[0]
	assert_int(e.members.size()).is_equal(6)
	assert_array(e.path).contains_exactly([&"forward_post", &"avenue_fuel_station"])
	assert_int(e.phase).is_equal(ExpeditionState.Phase.OUTBOUND)
	assert_int(ExpeditionQueries.soldiers_away(sim.state)).is_equal(6)
	assert_str(sim.state.events.entries[-1].text).is_equal("Expedição 1 partiu para Posto de combustível da avenida.")


func test_validacao() -> void:
	var sim := Fixtures.calm_sim()
	var none := ResourceBag.new()
	var ids: Array[int] = Fixtures.soldier_ids(sim, 6)
	var C := ExpeditionState.Objective.COLLECT
	assert_str(sim.apply(LaunchExpeditionCommand.new(&"nada", C, ids, none))).is_equal(LaunchExpeditionCommand.ERR_DESTINATION)
	assert_str(sim.apply(LaunchExpeditionCommand.new(&"forward_post", C, ids, none))).is_equal(LaunchExpeditionCommand.ERR_HOME)
	assert_str(sim.apply(LaunchExpeditionCommand.new(&"central_supermarket", C, ids, none))) \
			.override_failure_message("sem rota conhecida no início").is_equal(LaunchExpeditionCommand.ERR_NO_ROUTE)
	assert_str(sim.apply(LaunchExpeditionCommand.new(&"avenue_fuel_station", C, Fixtures.soldier_ids(sim, 4), none))) \
			.is_equal("a expedição precisa de pelo menos 5 soldados") # Go: MinPatrol
	var dup: Array[int] = [ids[0], ids[0], ids[1], ids[2], ids[3]]
	assert_str(sim.apply(LaunchExpeditionCommand.new(&"avenue_fuel_station", C, dup, none))).is_equal(LaunchExpeditionCommand.ERR_DUPLICATE)
	var ghost: Array[int] = [999, ids[1], ids[2], ids[3], ids[4]]
	assert_str(sim.apply(LaunchExpeditionCommand.new(&"avenue_fuel_station", C, ghost, none))).is_equal(LaunchExpeditionCommand.ERR_SOLDIER)
	assert_str(sim.apply(LaunchExpeditionCommand.new(&"avenue_fuel_station", C, ids, ResourceBag.of(9999, 0, 0, 0, 0)))) \
			.starts_with("recursos insuficientes")
	assert_int(sim.state.expeditions.size()).is_equal(0)


func test_local_desconhecido_alcancavel_por_rota_conhecida() -> void:
	var sim := Fixtures.calm_sim()
	var reason: String = sim.apply(LaunchExpeditionCommand.new(&"central_hospital", ExpeditionState.Objective.EXPLORE,
			Fixtures.soldier_ids(sim, 5), ResourceBag.new()))
	assert_str(reason).is_empty()
	assert_str(sim.state.expeditions[0].report.lines[0]).contains("um local desconhecido")


func test_soldados_fora_ocupam_vaga_no_quartel() -> void:
	var sim := Fixtures.calm_sim()
	Fixtures.launch(sim, &"avenue_fuel_station", 10)
	while sim.state.base.soldiers.size() + 10 < 40 - 4:
		sim.state.base.add_soldier(0, 0)
	assert_str(sim.apply(RecruitCommand.new())).is_equal(RecruitCommand.ERR_NO_CAPACITY)
