extends GdUnitTestSuite
## Fome e chegada de sobreviventes. Portes de TestFamineKillsEveryDayWithoutFood,
## TestFoodResetsFamineCounter, TestRefugeesArriveWhileThereIsRoom (tick_test.go)
## e TestStartingHousingFitsPopulation (economy_test.go).


## Porte de TestFamineKillsEveryDayWithoutFood.
func test_fome_mata_a_cada_dia_sem_comida() -> void:
	var sim := Fixtures.new_sim()
	var base: BaseState = sim.state.base
	var data: GameData = Fixtures.data()
	base.stock.set_amount(ResourceType.Kind.FOOD, 0)
	var pop: int = base.population
	var soldiers: int = base.soldiers.size()
	sim.advance_hours(data.balance.famine_interval_hours - 1)
	assert_int(base.population).override_failure_message("ninguém morre antes do intervalo").is_equal(pop)
	assert_int(base.soldiers.size()).is_equal(soldiers)
	sim.advance_hours(1)
	assert_int(base.population).is_equal(pop - PopulationRules.loss_of(pop, data.balance.famine_loss))
	assert_int(base.soldiers.size()).is_equal(soldiers - PopulationRules.loss_of(soldiers, data.balance.famine_loss))
	var last: GameLog.Entry = sim.state.events.entries[-1]
	assert_bool(last.bad).override_failure_message("a fome gera um evento ruim").is_true()


## Porte de TestFoodResetsFamineCounter.
func test_comida_reinicia_a_contagem_da_fome() -> void:
	var sim := Fixtures.new_sim()
	var base: BaseState = sim.state.base
	var interval: int = Fixtures.data().balance.famine_interval_hours
	base.stock.set_amount(ResourceType.Kind.FOOD, 0)
	sim.advance_hours(interval - 1)
	base.stock.set_amount(ResourceType.Kind.FOOD, 100) # chegou comida
	sim.advance_hours(1)
	base.stock.set_amount(ResourceType.Kind.FOOD, 0)
	var pop: int = base.population
	sim.advance_hours(interval - 1)
	assert_int(base.population).override_failure_message("a contagem recomeça quando há comida").is_equal(pop)


func test_perda_minima_e_de_um() -> void:
	assert_int(PopulationRules.loss_of(0, 0.05)).is_equal(0)
	assert_int(PopulationRules.loss_of(3, 0.05)).is_equal(1)
	assert_int(PopulationRules.loss_of(180, 0.05)).is_equal(9)


## Porte de TestRefugeesArriveWhileThereIsRoom.
func test_sobreviventes_chegam_enquanto_ha_vaga() -> void:
	var sim := Fixtures.new_sim()
	var base: BaseState = sim.state.base
	var data: GameData = Fixtures.data()
	var capacity: int = BaseQueries.housing_capacity(base, data)
	base.population = capacity - 1
	sim.advance_hours(data.balance.refugee_interval_hours)
	assert_int(base.population).is_equal(capacity)
	sim.advance_hours(data.balance.refugee_interval_hours * 3)
	assert_int(base.population).override_failure_message("abrigo lotado não recebe mais gente").is_equal(capacity)


## Porte de TestStartingHousingFitsPopulation.
func test_cenario_inicial_cabe_nas_instalacoes() -> void:
	var base: BaseState = Fixtures.new_state().base
	var data: GameData = Fixtures.data()
	assert_int(base.population).is_less_equal(BaseQueries.housing_capacity(base, data))
	assert_int(base.soldiers.size()).is_less_equal(BaseQueries.soldier_capacity(base, data))
