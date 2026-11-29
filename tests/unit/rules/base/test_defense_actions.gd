extends GdUnitTestSuite
## Ações de comando (ADR-059): custo, recarga, duração e efeito de cada uma.


func _sim() -> Simulation:
	var sim: Simulation = Fixtures.live_sim(1)
	for def: RegionDefinition in sim.data.world.regions:
		sim.state.world.region(def.id).infected = 0.0
		sim.state.world.region(def.id).survivors = 0
	SectorRules.update(sim.state, sim.data)
	return sim


func _horde(sim: Simulation, count: float) -> HordeState:
	var h := HordeState.new()
	h.id = 4
	h.count = count
	h.phase = HordeState.Phase.ATTACKING
	h.origin_region = &"hospital"
	h.path = [sim.data.world.home_location] # leste
	sim.state.hordes.append(h)
	return h


func test_so_durante_ataque_e_respeita_recarga_e_custo() -> void:
	var sim := _sim()
	var east: int = BaseLayout.Side.EAST
	assert_str(DefenseActions.check(sim.state, sim.data, DefenseActions.MORTAR, east)).contains("ataque")
	var h := _horde(sim, 500.0)
	var ammo: float = sim.state.base.stock.amount(ResourceType.Kind.AMMO)
	assert_str(DefenseActions.check(sim.state, sim.data, DefenseActions.MORTAR, east)).is_empty()
	DefenseActions.use(sim.state, sim.data, DefenseActions.MORTAR, east)
	assert_float(h.count).is_equal_approx(500.0 - sim.data.balance.mortar_infected, 0.01)
	assert_float(sim.state.base.stock.amount(ResourceType.Kind.AMMO)).is_equal_approx(ammo - sim.data.balance.mortar_ammo, 0.01)
	assert_int(DefenseActions.hours_left(sim.state, DefenseActions.MORTAR)).is_equal(sim.data.balance.mortar_cooldown)
	assert_str(DefenseActions.check(sim.state, sim.data, DefenseActions.MORTAR, east)).contains("disponível em")
	sim.state.base.stock.set_amount(ResourceType.Kind.MATERIALS, 0.0)
	assert_str(DefenseActions.check(sim.state, sim.data, DefenseActions.BARRICADE, east)).contains("faltam")


func test_morteiro_acerta_rebeldes_do_lado() -> void:
	var sim := _sim()
	var r := RaidState.new()
	r.id = 2
	r.soldiers = 16
	r.phase = RaidState.Phase.ATTACKING
	r.path = [sim.data.world.home_location]
	sim.state.raids.append(r)
	DefenseActions.use(sim.state, sim.data, DefenseActions.MORTAR, BaseLayout.Side.EAST)
	assert_int(r.soldiers).is_equal(16 - sim.data.balance.mortar_rebels)


func test_barricada_segura_a_ruptura_pelas_horas_dadas() -> void:
	var sim := _sim()
	_horde(sim, 5000.0)
	var levels: int = _levels(sim)
	DefenseActions.use(sim.state, sim.data, DefenseActions.BARRICADE, BaseLayout.Side.EAST)
	for _i: int in sim.data.balance.barricade_hours:
		sim.state.hour += 1
		assert_bool(DefenseActions.active(sim.state, DefenseActions.BARRICADE, BaseLayout.Side.EAST)).is_true()
		DefenseRules.tick(sim.state, sim.data)
	assert_int(_levels(sim)).is_equal(levels)
	sim.state.hour += 1
	assert_bool(DefenseActions.active(sim.state, DefenseActions.BARRICADE, BaseLayout.Side.EAST)).is_false()


func test_contra_ataque_dobra_a_forca_do_lado() -> void:
	var sim := _sim()
	_horde(sim, 500.0)
	var east: int = BaseLayout.Side.EAST
	var before: float = DefenseRules.side_force(sim.state, sim.data, east)
	DefenseActions.use(sim.state, sim.data, DefenseActions.COUNTER, east)
	sim.state.hour += 1
	assert_float(DefenseRules.side_force(sim.state, sim.data, east)).is_equal_approx(before * sim.data.balance.counter_force, 0.001)
	assert_float(DefenseRules.loss_multiplier(sim.state, sim.data, east)).is_equal(sim.data.balance.counter_losses)
	assert_float(DefenseRules.loss_multiplier(sim.state, sim.data, BaseLayout.Side.WEST)).is_equal(1.0)


func test_socorro_salva_todos_que_o_remedio_cobre() -> void:
	var sim := _sim()
	_horde(sim, 500.0)
	var base: BaseState = sim.state.base
	base.stock.set_amount(ResourceType.Kind.MEDICINE, 100.0)
	DefenseActions.use(sim.state, sim.data, DefenseActions.AID, -1)
	sim.state.hour += 1
	var soldiers: int = base.soldiers.size()
	DefenseRules.apply_losses(sim.state, sim.data, 3.0, "Teste")
	assert_int(base.soldiers.size()).is_equal(soldiers)
	assert_float(base.stock.amount(ResourceType.Kind.MEDICINE)).is_equal_approx(100.0 - 3.0 * sim.data.balance.medicine_per_soldier, 0.01)


func test_efeitos_somem_quando_o_ataque_acaba_e_o_save_guarda() -> void:
	var sim := _sim()
	var h := _horde(sim, 500.0)
	DefenseActions.use(sim.state, sim.data, DefenseActions.COUNTER, BaseLayout.Side.EAST)
	var back: BaseState = BaseState.from_dict(sim.state.base.to_dict())
	assert_int(back.action_ready.get("counter", -1)).is_equal(sim.state.base.action_ready["counter"])
	assert_bool(back.action_until.has("counter:1")).is_true()
	sim.state.hordes.erase(h)
	DefenseRules.tick_orders(sim.state, sim.data)
	assert_bool(sim.state.base.action_until.is_empty()).is_true()
	assert_int(DefenseActions.hours_left(sim.state, DefenseActions.COUNTER)).is_greater(0)


func _levels(sim: Simulation) -> int:
	var n: int = 0
	for f: FacilityState in sim.state.base.facilities:
		n += f.level
	return n
