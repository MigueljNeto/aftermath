extends GdUnitTestSuite
## Setores da defesa (ADR-059): distribuição, remanejamento, força por lado e ruptura.


func _sim() -> Simulation:
	var sim: Simulation = Fixtures.live_sim(1)
	for def: RegionDefinition in sim.data.world.regions:
		sim.state.world.region(def.id).infected = 0.0
		sim.state.world.region(def.id).survivors = 0
	return sim


func _horde(sim: Simulation, count: float) -> HordeState:
	var h := HordeState.new()
	h.id = 7
	h.count = count
	h.phase = HordeState.Phase.ATTACKING
	h.origin_region = &"hospital"
	h.path = [sim.data.world.home_location] # um local só: chega pelo leste
	sim.state.hordes.append(h)
	return h


func test_maiores_restos_repartem_pela_demanda() -> void:
	assert_array(SectorRules.targets([1.0, 1.0, 1.0, 1.0] as Array[float], 10)).is_equal([3, 3, 2, 2])
	assert_array(SectorRules.targets([0.0, 3.0, 0.0, 1.0] as Array[float], 8)).is_equal([0, 6, 0, 2])
	assert_array(SectorRules.targets([0.0, 0.0, 0.0, 0.0] as Array[float], 4)).is_equal([1, 1, 1, 1])


func test_sem_ataque_os_soldados_ganham_lado_por_igual_e_prontos() -> void:
	var sim := _sim()
	SectorRules.update(sim.state, sim.data)
	var n: int = sim.state.base.soldiers.size()
	var c: Array[int] = SectorRules.counts(sim.state.base)
	assert_int(c[0] + c[1] + c[2] + c[3]).is_equal(n)
	assert_int(c.max() - c.min()).is_less_equal(1)
	assert_array(SectorRules.moving(sim.state)).is_equal([0, 0, 0, 0])


func test_automatico_reage_no_inicio_do_ataque_e_quem_corre_nao_luta() -> void:
	var sim := _sim()
	SectorRules.update(sim.state, sim.data)
	var before: float = DefenseRules.side_force(sim.state, sim.data, BaseLayout.Side.EAST)
	_horde(sim, 2000.0)
	SectorRules.update(sim.state, sim.data)
	var east: int = SectorRules.counts(sim.state.base)[BaseLayout.Side.EAST]
	assert_int(east).is_greater(sim.state.base.soldiers.size() / 2)
	assert_int(SectorRules.moving(sim.state)[BaseLayout.Side.EAST]).is_greater(0)
	assert_float(DefenseRules.side_force(sim.state, sim.data, BaseLayout.Side.EAST)).is_equal_approx(before, 0.001)
	sim.state.hour += sim.data.balance.sector_move_hours
	assert_float(DefenseRules.side_force(sim.state, sim.data, BaseLayout.Side.EAST)).is_greater(before * 2.0)
	SectorRules.update(sim.state, sim.data) # mesmo ataque: não redistribui de novo
	assert_array(SectorRules.moving(sim.state)).is_equal([0, 0, 0, 0])


func test_mover_passa_ao_manual_e_leva_o_grupo() -> void:
	var sim := _sim()
	SectorRules.update(sim.state, sim.data)
	var north: int = SectorRules.counts(sim.state.base)[BaseLayout.Side.NORTH]
	var cmd := MoveSectorCommand.new(BaseLayout.Side.NORTH, BaseLayout.Side.SOUTH, 5)
	assert_str(cmd.validate(sim.state, sim.data)).is_empty()
	cmd.apply(sim.state, sim.data)
	assert_bool(sim.state.base.sector_auto).is_false()
	assert_int(SectorRules.counts(sim.state.base)[BaseLayout.Side.NORTH]).is_equal(north - 5)
	assert_int(SectorRules.moving(sim.state)[BaseLayout.Side.SOUTH]).is_equal(5)
	_horde(sim, 2000.0)
	SectorRules.update(sim.state, sim.data) # manual: o ataque não move ninguém
	assert_int(SectorRules.moving(sim.state)[BaseLayout.Side.EAST]).is_equal(0)
	assert_str(MoveSectorCommand.new(1, 1, 5).validate(sim.state, sim.data)).is_not_empty()


func test_religar_o_automatico_redistribui_pela_demanda() -> void:
	var sim := _sim()
	SectorRules.update(sim.state, sim.data)
	sim.state.base.sector_auto = false
	_horde(sim, 2000.0)
	SectorRules.update(sim.state, sim.data)
	SetSectorAutoCommand.new(true).apply(sim.state, sim.data)
	assert_int(SectorRules.moving(sim.state)[BaseLayout.Side.EAST]).is_greater(0)


func test_ruptura_danifica_primeiro_o_mais_perto_do_lado() -> void:
	var sim := _sim()
	var base: BaseState = sim.state.base
	base.facility(&"fortification").level = 1
	DefenseRules.add_damage(sim.state, sim.data, sim.data.balance.damage_per_level, BaseLayout.Side.NORTH)
	assert_int(base.facility_level(&"fortification")).is_equal(0)
	var shelter: int = base.facility_level(&"shelter")
	DefenseRules.add_damage(sim.state, sim.data, sim.data.balance.damage_per_level, BaseLayout.Side.WEST)
	assert_int(base.facility_level(&"shelter")).is_equal(shelter - 1)


func test_save_guarda_o_lado_e_o_modo() -> void:
	var sim := _sim()
	SectorRules.update(sim.state, sim.data)
	sim.state.base.sector_auto = false
	var s: SoldierState = sim.state.base.soldiers[0]
	s.post_ready = 42
	var back: BaseState = BaseState.from_dict(sim.state.base.to_dict())
	assert_bool(back.sector_auto).is_false()
	assert_int(back.soldiers[0].post).is_equal(s.post)
	assert_int(back.soldiers[0].post_ready).is_equal(42)
	var old: Dictionary = s.to_dict()
	old.erase("post")
	old.erase("post_ready")
	assert_int(SoldierState.from_dict(old).post).is_equal(-1)


func test_reforco_sai_do_lado_que_mais_sobra() -> void:
	var sim := _sim()
	SectorRules.update(sim.state, sim.data)
	_horde(sim, 2000.0) # leste precisa; os outros sobram
	assert_int(SectorRules.donor(sim.state, sim.data, BaseLayout.Side.EAST)).is_not_equal(BaseLayout.Side.EAST)
	assert_int(SectorRules.donor(sim.state, sim.data, BaseLayout.Side.EAST)).is_greater_equal(0)
	for s: SoldierState in sim.state.base.soldiers:
		s.post = BaseLayout.Side.EAST
	assert_int(SectorRules.donor(sim.state, sim.data, BaseLayout.Side.EAST)).is_equal(-1)
