extends GdUnitTestSuite
## Produção da base (Q1, opção d): posto (valores do Go) + Horta (aprovada em
## 2026-11-09: +3 alimentos/dia por nível, restaurar 40 materiais + 10 combustível,
## manutenção 0,5 combustível/dia por nível).


func test_producao_do_posto_vem_do_go() -> void:
	var base: BaseState = Fixtures.new_state().base
	var production: ResourceBag = BaseQueries.production(base, Fixtures.data())
	# Go: 4, 6, 8, 2, 10; J3b trocou materiais e combustível (8 e 6).
	assert_bool(production.equals(ResourceBag.of(4, 8, 6, 2, 10))).is_true()


func test_saldo_inicial_de_comida_e_negativo_como_no_go() -> void:
	# Go (seed 2026): saldo de alimentos −6,14/dia no início. Aqui: 4 − 2 − 8,1 = −6,1.
	var net: ResourceBag = BaseQueries.daily_balance(Fixtures.new_state().base, Fixtures.data()).net()
	assert_float(net.amount(ResourceType.Kind.FOOD)).is_equal_approx(-6.1, 1e-9)
	assert_float(net.amount(ResourceType.Kind.AMMO)).is_greater(0.0)


func test_horta() -> void:
	var def: FacilityDefinition = Fixtures.data().facility(&"farm")
	assert_str(def.display_name).is_equal("Horta")
	assert_int(def.max_level).is_equal(5)
	assert_bool(def.upgrade_cost(0).equals(ResourceBag.of(0, 40, 10, 0, 0))).is_true()
	assert_bool(def.upgrade_cost(2).equals(ResourceBag.of(0, 80, 20, 0, 0))).is_true()
	assert_bool(def.upkeep(2).equals(ResourceBag.of(0, 0, 1, 0, 0))).is_true()
	# +3 por nível (Fase 2b); +5 no J3b
	assert_float(def.effect(FacilityEffect.production_stat(ResourceType.Kind.FOOD), 3)).is_equal(15.0)


func test_horta_restaurada_produz_comida() -> void:
	var sim := Fixtures.rich_sim()
	var data: GameData = Fixtures.data()
	var before: ResourceBag = BaseQueries.daily_balance(sim.state.base, data).net()
	assert_str(Fixtures.upgrade(sim, &"farm")).is_empty()
	var after: DailyBalance = BaseQueries.daily_balance(sim.state.base, data)
	assert_float(after.production.amount(ResourceType.Kind.FOOD)).is_equal(4.0 + 5.0) # Horta +5 (J3b)
	assert_float(after.upkeep.amount(ResourceType.Kind.FUEL)).is_equal(0.5)
	# sobreviventes chegaram durante a obra: o consumo subiu um pouco
	assert_float(after.net().amount(ResourceType.Kind.FOOD) - before.amount(ResourceType.Kind.FOOD)).is_between(4.9, 5.0)
