extends GdUnitTestSuite
## Melhorias e restauração. Portes de TestUpgradeTakesTime (tick_test.go),
## TestUpgradeFacilitySpendsAndRaisesLevel, TestUpgradeRejectsInsufficientResources,
## TestUpgradeValidation (economy_test.go) e TestBuildFacility (facilities_ext_test.go).


## Porte de TestUpgradeTakesTime.
func test_melhoria_leva_tempo() -> void:
	var sim := Fixtures.rich_sim()
	var f: FacilityState = sim.state.base.facility(&"shelter")
	var hours: int = Fixtures.data().facility(&"shelter").build_hours(f.level, Fixtures.data().balance)
	assert_str(sim.apply(UpgradeFacilityCommand.new(&"shelter"))).is_empty()
	assert_str(sim.apply(UpgradeFacilityCommand.new(&"shelter"))).is_equal(UpgradeFacilityCommand.ERR_BUILDING)
	sim.advance_hours(hours - 1)
	assert_int(f.level).override_failure_message("a obra terminou cedo").is_equal(1)
	assert_bool(f.is_under_construction()).is_true()
	sim.advance_hours(1)
	assert_int(f.level).is_equal(2)
	assert_bool(f.is_under_construction()).is_false()
	assert_int(Fixtures.data().facility(&"shelter").build_hours(f.level, Fixtures.data().balance)) \
			.override_failure_message("a próxima obra deveria levar o dobro").is_equal(2 * hours)


## Porte de TestUpgradeFacilitySpendsAndRaisesLevel.
func test_melhoria_paga_na_hora_e_sobe_o_nivel() -> void:
	var sim := Fixtures.new_sim(2)
	var base: BaseState = sim.state.base
	var data: GameData = Fixtures.data()
	var before: ResourceBag = base.stock.duplicate_bag()
	var cost: ResourceBag = data.facility(&"barracks").upgrade_cost(1)
	var capacity_before: int = BaseQueries.soldier_capacity(base, data)
	var food_upkeep_before: float = BaseQueries.daily_balance(base, data).upkeep.amount(ResourceType.Kind.FOOD)
	assert_str(sim.apply(UpgradeFacilityCommand.new(&"barracks"))).is_empty()
	assert_bool(base.stock.equals(before.sub(cost))).override_failure_message("o custo é pago na hora").is_true()
	Fixtures.finish_construction(sim, &"barracks")
	assert_int(base.facility_level(&"barracks")).is_equal(2)
	assert_int(BaseQueries.soldier_capacity(base, data)).is_greater(capacity_before)
	assert_float(BaseQueries.daily_balance(base, data).upkeep.amount(ResourceType.Kind.FOOD)) \
			.override_failure_message("a manutenção diária deveria aumentar").is_greater(food_upkeep_before)


## Porte de TestUpgradeRejectsInsufficientResources.
func test_recusa_sem_recursos_e_nao_altera_nada() -> void:
	var sim := Fixtures.new_sim(3)
	sim.state.base.stock = ResourceBag.new()
	var before: String = Fixtures.json(sim.state.to_dict())
	var reason: String = sim.apply(UpgradeFacilityCommand.new(&"shelter"))
	assert_str(reason).is_equal(
			"recursos insuficientes: faltam 20 de alimentos; faltam 40 de materiais; faltam 5 de medicamentos")
	assert_str(Fixtures.json(sim.state.to_dict())).override_failure_message("comando recusado não altera o estado") \
			.is_equal(before)


## Porte de TestUpgradeValidation.
func test_validacao_da_melhoria() -> void:
	var sim := Fixtures.new_sim(4)
	sim.state.base.stock = ResourceBag.of(9999, 9999, 9999, 9999, 9999)
	assert_str(sim.apply(UpgradeFacilityCommand.new(&"inexistente"))).is_equal(UpgradeFacilityCommand.ERR_NO_FACILITY)
	var max_level: int = Fixtures.data().facility(&"barracks").max_level
	while sim.state.base.facility_level(&"barracks") < max_level:
		sim.state.base.stock = ResourceBag.of(9999, 9999, 9999, 9999, 9999)
		assert_str(Fixtures.upgrade(sim, &"barracks")).is_empty()
	sim.state.base.stock = ResourceBag.of(9999, 9999, 9999, 9999, 9999)
	assert_str(sim.apply(UpgradeFacilityCommand.new(&"barracks"))).is_equal(UpgradeFacilityCommand.ERR_MAX_LEVEL)


## Porte de TestBuildFacility: no conceito da base fixa, "construir" virou restaurar (Q4).
func test_restaurar_instalacao_inoperante() -> void:
	var sim := Fixtures.rich_sim()
	sim.advance_hours(1) # o armazém limita o estoque farto a 500
	var base: BaseState = sim.state.base
	var stock: ResourceBag = base.stock.duplicate_bag()
	assert_str(sim.apply(UpgradeFacilityCommand.new(&"workshop"))).is_empty()
	var f: FacilityState = base.facility(&"workshop")
	assert_int(f.level).is_equal(0)
	assert_bool(f.is_under_construction()).is_true()
	assert_bool(base.stock.equals(stock.sub(ResourceBag.of(0, 60, 20, 0, 0)))).is_true()
	Fixtures.finish_construction(sim, &"workshop")
	assert_int(f.level).override_failure_message("pronta, a oficina fica no nível 1").is_equal(1)
	sim.state.base.stock = ResourceBag.new()
	assert_str(sim.apply(UpgradeFacilityCommand.new(&"logistics"))).starts_with("recursos insuficientes")
