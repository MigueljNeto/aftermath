extends GdUnitTestSuite
## 30 dias sem ações (critério da Fase 2; ver ADR-013 do Go, "balanceamento verificado").
## Medido em 2026-11-09 (semente 2026): sem ações, a comida zera no dia 19 e a fome
## começa no dia 20; com a Horta no nível 2, não há fome. As margens abaixo deixam
## espaço para pequenos ajustes, mas pegam mudanças de comportamento.
## Economia da base isolada: sem o contágio da Fase 5a (que tem os próprios testes).

const DAYS: int = 30


func _run(sim: Simulation) -> Dictionary:
	var food_zero_day: int = -1
	var lowest: ResourceBag = sim.state.base.stock.duplicate_bag()
	for _h: int in DAYS * 24:
		sim.tick()
		var stock: ResourceBag = sim.state.base.stock
		for kind: ResourceType.Kind in ResourceType.all():
			lowest.set_amount(kind, minf(lowest.amount(kind), stock.amount(kind)))
		if food_zero_day < 0 and stock.amount(ResourceType.Kind.FOOD) <= 0.0:
			food_zero_day = sim.state.day()
	var famine_day: int = -1
	for e: GameLog.Entry in sim.state.events.entries:
		if famine_day < 0 and e.text.begins_with("Fome"):
			famine_day = e.hour / 24 + 1
	return {"food_zero_day": food_zero_day, "famine_day": famine_day, "lowest": lowest}


func test_sem_acoes_a_comida_acaba_perto_do_dia_19() -> void:
	var sim := Fixtures.sim_without_contagion(2026)
	var r: Dictionary = _run(sim)
	var food_zero_day: int = r["food_zero_day"]
	var famine_day: int = r["famine_day"]
	assert_int(food_zero_day).is_between(17, 21)
	assert_int(famine_day).is_between(food_zero_day, food_zero_day + 2)
	assert_int(sim.state.base.population).override_failure_message("a fome reduz a população").is_less(180)
	var lowest: ResourceBag = r["lowest"]
	for kind: ResourceType.Kind in [ResourceType.Kind.MATERIALS, ResourceType.Kind.FUEL,
			ResourceType.Kind.MEDICINE, ResourceType.Kind.AMMO]:
		assert_float(lowest.amount(kind)) \
				.override_failure_message("%s não deveria acabar" % ResourceType.display_name(kind)).is_greater(0.0)


func test_horta_nivel_2_evita_a_fome() -> void:
	var sim := Fixtures.sim_without_contagion(2026)
	sim.state.base.facility(&"farm").level = 2
	var r: Dictionary = _run(sim)
	var famine_day: int = r["famine_day"]
	assert_int(famine_day).is_equal(-1)
	assert_int(sim.state.base.population).is_equal(BaseQueries.housing_capacity(sim.state.base, sim.data))
