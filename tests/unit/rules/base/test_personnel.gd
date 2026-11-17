extends GdUnitTestSuite
## Recrutamento, treino e oficina. Portes de TestRecruitment, TestRecruitValidation,
## TestTrainingNeedsAmmo (tick_test.go), TestWorkshopEquipsAndCostsMaterials e
## TestRecruitsDiluteEquipment (facilities_ext_test.go).


## Porte de TestRecruitment.
func test_recrutamento() -> void:
	var sim := Fixtures.new_sim()
	var base: BaseState = sim.state.base
	var data: GameData = Fixtures.data()
	Fixtures.set_training(sim, 0.6)
	var pop: int = base.population
	var soldiers: int = base.soldiers.size()
	var stock: ResourceBag = base.stock.duplicate_bag()
	assert_str(sim.apply(RecruitCommand.new())).is_empty()
	assert_int(base.population).is_equal(pop - data.balance.recruit_batch)
	assert_int(base.soldiers.size()).is_equal(soldiers)
	assert_int(base.recruit_queue.size()).is_equal(1)
	assert_bool(base.stock.equals(stock.sub(data.balance.recruit_cost.to_bag()))) \
			.override_failure_message("o custo é pago na ordem").is_true()
	sim.advance_hours(data.balance.recruit_hours - 1)
	assert_int(base.soldiers.size()).override_failure_message("recrutas chegaram antes do prazo").is_equal(soldiers)
	var before: float = BaseQueries.average_training(base)
	sim.advance_hours(1)
	assert_int(base.soldiers.size()).is_equal(soldiers + data.balance.recruit_batch)
	assert_int(base.recruit_queue.size()).is_equal(0)
	# Recrutas chegam sem treino e diluem a média.
	var want: float = before * soldiers / (soldiers + data.balance.recruit_batch)
	assert_float(BaseQueries.average_training(base)).is_equal_approx(want, 0.01)


## Porte de TestRecruitValidation.
func test_validacao_do_recrutamento() -> void:
	var sim := Fixtures.new_sim()
	var base: BaseState = sim.state.base
	var data: GameData = Fixtures.data()
	assert_str(sim.apply(RecruitCommand.new())).is_empty()
	# Quartel nível 1: só 1 lote na fila.
	assert_str(sim.apply(RecruitCommand.new())).is_equal(RecruitCommand.ERR_QUEUE_FULL)
	base.recruit_queue.clear()

	while base.soldiers.size() < BaseQueries.soldier_capacity(base, data) - data.balance.recruit_batch + 1:
		base.add_soldier(0, 0)
	assert_str(sim.apply(RecruitCommand.new())).is_equal(RecruitCommand.ERR_NO_CAPACITY)
	base.soldiers.clear()

	base.population = data.balance.recruit_batch - 1
	assert_str(sim.apply(RecruitCommand.new())).is_equal(RecruitCommand.ERR_NO_VOLUNTEERS)
	base.population = 100

	base.stock = ResourceBag.new()
	assert_str(sim.apply(RecruitCommand.new())).starts_with("recursos insuficientes")

	base.stock = ResourceBag.of(500, 500, 500, 500, 500)
	base.facility(&"barracks").level = 0
	assert_str(sim.apply(RecruitCommand.new())).is_equal(RecruitCommand.ERR_NO_BARRACKS)


## Porte de TestTrainingNeedsAmmo.
func test_treino_precisa_de_municao() -> void:
	var sim := Fixtures.sim_without_production() # como zerar o Yield de munição no Go
	var base: BaseState = sim.state.base
	var data: GameData = sim.data
	Fixtures.set_training(sim, 0.0)
	sim.advance_hours(24)
	var rate: float = BaseQueries.training_rate(base, data)
	assert_float(rate).is_equal_approx(0.11, 1e-9) # 0,10 × (1 + 0,1 × nível 1)
	assert_float(base.soldiers[0].training).is_equal_approx(rate, 1e-9)

	# Sem munição (estoque zerado e sem produção), o treino para.
	base.stock.set_amount(ResourceType.Kind.AMMO, 0)
	var before: float = base.soldiers[0].training
	sim.advance_hours(24)
	assert_float(base.soldiers[0].training).is_equal(before)
	assert_bool(base.training_halted).is_true()
	# A munição voltando retoma o treino.
	base.stock.set_amount(ResourceType.Kind.AMMO, 100)
	sim.advance_hours(1)
	assert_float(base.soldiers[0].training).is_greater(before)
	assert_bool(base.training_halted).is_false()


## Porte de TestWorkshopEquipsAndCostsMaterials (sem a eficácia em combate, Fase 4).
func test_oficina_equipa_e_gasta_materiais() -> void:
	var sim := Fixtures.rich_sim()
	var data: GameData = Fixtures.data()
	assert_str(Fixtures.upgrade(sim, &"workshop")).is_empty()
	var materials: float = BaseQueries.daily_balance(sim.state.base, data).consumption.amount(ResourceType.Kind.MATERIALS)
	assert_float(materials).is_greater_equal(3.0 * data.balance.materials_per_equip)
	sim.advance_hours(24 * 10)
	for s: SoldierState in sim.state.base.soldiers:
		assert_float(s.equipment).override_failure_message("10 dias de oficina equipam os 24 soldados") \
				.is_greater_equal(0.99)
	assert_float(BaseQueries.daily_balance(sim.state.base, data).consumption.amount(ResourceType.Kind.MATERIALS)) \
			.override_failure_message("sem ninguém para equipar, a oficina não consome").is_equal(0.0)


func test_oficina_equipa_os_menos_equipados_primeiro() -> void:
	var sim := Fixtures.rich_sim()
	assert_str(Fixtures.upgrade(sim, &"workshop")).is_empty()
	Fixtures.set_equipment(sim, 1.0)
	var poor: SoldierState = sim.state.base.soldiers[5]
	poor.equipment = 0.0
	sim.advance_hours(1)
	assert_float(poor.equipment).is_equal_approx(3.0 / 24.0, 1e-9) # 3 soldados-equipamento por dia


func test_oficina_para_sem_materiais() -> void:
	# Sem produção do posto: com materiais a 1 por equipamento (J3b), a produção diária
	# passou a superar o gasto da oficina e o estoque não ficaria em zero.
	var sim := Fixtures.sim_without_production()
	sim.state.base.stock = ResourceBag.of(900, 900, 900, 900, 900)
	assert_str(Fixtures.upgrade(sim, &"workshop")).is_empty()
	sim.state.base.stock.set_amount(ResourceType.Kind.MATERIALS, 0)
	var before: float = BaseQueries.average_equipment(sim.state.base)
	sim.advance_hours(5)
	assert_float(BaseQueries.average_equipment(sim.state.base)).is_equal(before)


## Porte de TestRecruitsDiluteEquipment.
func test_recrutas_diluem_o_equipamento() -> void:
	var sim := Fixtures.rich_sim()
	Fixtures.set_equipment(sim, 1.0)
	assert_str(sim.apply(RecruitCommand.new())).is_empty()
	sim.advance_hours(Fixtures.data().balance.recruit_hours)
	assert_float(BaseQueries.average_equipment(sim.state.base)).is_equal_approx(24.0 / 29.0, 1e-9)
