extends GdUnitTestSuite
## Combate pelas regras do Go (internal/sim/combat.go, warfare.go).


func test_eficacia_do_go() -> void:
	var b: BalanceConfig = Fixtures.data().balance
	assert_float(ExpeditionCombat.efficiency(0.3, 0.3, true, b)).is_equal_approx(0.58 * 0.955, 1e-9)
	assert_float(ExpeditionCombat.efficiency(1.0, 1.0, true, b)).is_equal_approx(1.2, 1e-9)
	assert_float(ExpeditionCombat.efficiency(1.0, 1.0, false, b)).is_equal_approx(1.2 * 0.3, 1e-9)


func _ctx(n: int = 6) -> EffectContext:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"central_hospital", n)
	return EffectContext.make(sim.state, sim.data, e)


func test_hora_de_combate_de_campo() -> void:
	var ctx := _ctx()
	ctx.expedition.supplies.set_amount(ResourceType.Kind.MEDICINE, 0)
	var force: float = ExpeditionCombat.force(ctx.expedition.members, true, ctx.data.balance)
	var ammo: float = ctx.expedition.supplies.amount(ResourceType.Kind.AMMO)
	var kills: float = ExpeditionCombat.field_hour(ctx, &"hospital", 50.0, 1.0)
	assert_float(kills).is_equal_approx(force, 1e-9)
	assert_float(ammo - ctx.expedition.supplies.amount(ResourceType.Kind.AMMO)).is_equal_approx(kills * 0.05, 1e-9)
	var expected_loss: float = (50.0 - kills - force) * 0.004 * (1.0 - 0.5 * 0.3)
	assert_float(ctx.expedition.loss_acc).is_equal_approx(expected_loss, 1e-9)


func test_sem_combate_com_poucos_infectados() -> void:
	var ctx := _ctx()
	assert_float(ExpeditionCombat.field_hour(ctx, &"hospital", 3.0, 1.0)).is_equal(0.0) # Go: ClaimClearBelow
	assert_float(ctx.expedition.loss_acc).is_equal(0.0)


func test_atendimento_salva_35_por_cento_com_medicamentos() -> void:
	var ctx := _ctx()
	ctx.expedition.supplies.set_amount(ResourceType.Kind.MEDICINE, 100)
	ExpeditionCombat.apply_losses(ctx, 1.0)
	assert_float(ctx.expedition.report.saved).is_equal_approx(0.35, 1e-9)
	assert_float(ctx.expedition.supplies.amount(ResourceType.Kind.MEDICINE)).is_equal_approx(100 - 0.7, 1e-9)
	assert_float(ctx.expedition.loss_acc).is_equal_approx(0.65, 1e-9)


func test_baixas_inteiras_viram_mortes() -> void:
	var ctx := _ctx()
	ctx.expedition.supplies.set_amount(ResourceType.Kind.MEDICINE, 0)
	ExpeditionCombat.apply_losses(ctx, 2.5)
	assert_int(ctx.expedition.report.deaths).is_equal(2)
	assert_int(ctx.expedition.members.size()).is_equal(4)


func test_abates_reduzem_a_infestacao() -> void:
	var ctx := _ctx()
	var before: float = ctx.state.world.region(&"hospital").infected
	ExpeditionCombat.fight_infected(ctx, &"hospital", 20.0)
	assert_float(ctx.state.world.region(&"hospital").infected).is_less(before)


func test_combate_de_acontecimento_e_integral() -> void:
	# Achado registrado (2026-11-09): 2× a densidade do hospital (~115) dizima 6 soldados novos.
	var ctx := _ctx(6)
	var count: float = ExpeditionQueries.density(&"hospital", ctx.state.world, ctx.data) * 2.0
	ExpeditionCombat.fight_infected(ctx, &"hospital", count)
	assert_int(ctx.expedition.report.deaths).is_greater_equal(4)


func test_emboscada_rebelde_ate_metade() -> void:
	var ctx := _ctx(20)
	Fixtures.set_training(Simulation.new(ctx.state, ctx.data), 1.0)
	for s: SoldierState in ctx.expedition.members:
		s.training = 1.0
		s.equipment = 1.0
	var rebels_before: int = ctx.state.world.region(&"outskirts").faction_soldiers
	ExpeditionCombat.fight_rebels(ctx)
	var lost: int = rebels_before - ctx.state.world.region(&"outskirts").faction_soldiers
	assert_int(lost).is_between(5, 6) # recuam ao perder metade de 10 (Go)
	assert_bool(ctx.expedition.members.is_empty()).is_false()
