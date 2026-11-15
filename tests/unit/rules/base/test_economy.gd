extends GdUnitTestSuite
## Saldo diário e estoque. Portes de TestDailyBalance (economy_test.go),
## TestOneDayAppliesDailyBalance e TestStockRespectsStorageAndZero (tick_test.go)
## e TestLogisticsExpandsStorageAndRations (facilities_ext_test.go).


## Porte de TestDailyBalance. A produção é a do posto (Q1, opção d): os valores do Go.
func test_saldo_diario_inicial() -> void:
	var sim := Fixtures.new_sim()
	var base: BaseState = sim.state.base
	var data: GameData = Fixtures.data()
	var b: DailyBalance = BaseQueries.daily_balance(base, data)
	assert_bool(b.production.equals(ResourceBag.of(4, 6, 8, 2, 10))).override_failure_message("produção do posto (Go)").is_true()
	var want_upkeep: ResourceBag = data.facility(&"barracks").upkeep(1).add(data.facility(&"shelter").upkeep(1))
	assert_bool(b.upkeep.equals(want_upkeep)).is_true()
	var want_food: float = base.population / 40.0 + base.soldiers.size() * 0.15
	assert_float(b.consumption.amount(ResourceType.Kind.FOOD)).is_equal_approx(want_food, 1e-9)
	# munição: sustento (0,05/soldado) + treino (0,10/soldado em treinamento)
	assert_float(b.consumption.amount(ResourceType.Kind.AMMO)).is_equal_approx(24 * 0.05 + 24 * 0.10, 1e-9)
	assert_float(b.net().amount(ResourceType.Kind.FOOD)) \
			.override_failure_message("o posto inicial não se alimenta sozinho").is_less(0.0)


## Porte de TestOneDayAppliesDailyBalance.
func test_um_dia_aplica_o_saldo() -> void:
	var sim := Fixtures.sim_without_contagion() # o contágio (Fase 5a) gasta remédio fora do saldo
	var base: BaseState = sim.state.base
	base.population = BaseQueries.housing_capacity(base, Fixtures.data()) # sem chegadas mudando o consumo
	var start: ResourceBag = base.stock.duplicate_bag()
	var net: ResourceBag = BaseQueries.daily_balance(base, Fixtures.data()).net()
	sim.advance_hours(24)
	for kind: ResourceType.Kind in ResourceType.all():
		assert_float(base.stock.amount(kind)).is_equal_approx(start.amount(kind) + net.amount(kind), 0.01)


## Porte de TestStockRespectsStorageAndZero.
func test_estoque_fica_entre_zero_e_o_armazem() -> void:
	var sim := Fixtures.new_sim()
	var base: BaseState = sim.state.base
	base.stock.set_amount(ResourceType.Kind.MATERIALS, 900)
	base.stock.set_amount(ResourceType.Kind.FOOD, 0.01) # comida tem saldo negativo
	sim.advance_hours(24)
	assert_float(base.stock.amount(ResourceType.Kind.MATERIALS)).is_less_equal(500.0)
	assert_float(base.stock.amount(ResourceType.Kind.FOOD)).is_equal(0.0)


## Porte de TestLogisticsExpandsStorageAndRations.
func test_logistica_amplia_armazem_e_raciona() -> void:
	var sim := Fixtures.rich_sim()
	var base: BaseState = sim.state.base
	var data: GameData = Fixtures.data()
	assert_float(BaseQueries.storage_capacity(base, data)).is_equal(500.0)
	var food_before: float = BaseQueries.daily_balance(base, data).consumption.amount(ResourceType.Kind.FOOD)
	assert_str(Fixtures.upgrade(sim, &"logistics")).is_empty()
	assert_float(BaseQueries.storage_capacity(base, data)).is_equal(900.0) # 500 + 400 × 1
	assert_float(BaseQueries.rationing(base, data)).is_equal_approx(0.05, 1e-9)
	var food_after: float = BaseQueries.daily_balance(base, data).consumption.amount(ResourceType.Kind.FOOD)
	assert_float(food_after).override_failure_message("o racionamento deveria reduzir o consumo") \
			.is_less(food_before)


func test_manutencao_entra_no_saldo_ao_restaurar() -> void:
	var sim := Fixtures.rich_sim()
	var data: GameData = Fixtures.data()
	var fuel_before: float = BaseQueries.daily_balance(sim.state.base, data).upkeep.amount(ResourceType.Kind.FUEL)
	Fixtures.upgrade(sim, &"workshop")
	var fuel_after: float = BaseQueries.daily_balance(sim.state.base, data).upkeep.amount(ResourceType.Kind.FUEL)
	assert_float(fuel_after - fuel_before).is_equal_approx(1.0, 1e-9) # Oficina: 1 combustível por nível
