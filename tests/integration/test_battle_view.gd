extends GdUnitTestSuite
## Combate visível na base: figuras seguem a simulação, morrem, vão embora e congelam pausadas.

var _main: Node
var _session: GameSession
var _battle: BattleLayer


func before_test() -> void:
	_main = auto_free(Fixtures.main_scene())
	add_child(_main)
	_session = _main.get_node("GameSession")
	_battle = (_main.get_node("BaseScreen") as BaseScreen).battle()
	_session.set_speed(1)


func _quiet_front() -> void:
	var region: StringName = InfectionRules.base_region(_session.data)
	_session.state().world.region(region).infected = 0.0


func _horde_attacking(count: float) -> HordeState:
	var h: HordeState = HordeRules.form(_session.state(), _session.data, &"hospital")
	h.count = count
	h.target = count
	h.position_index = h.path.size() - 1
	h.phase = HordeState.Phase.ATTACKING
	return h


func test_sem_ataque_nao_ha_combate() -> void:
	_quiet_front()
	_battle.sync()
	assert_array(_battle.figures(BattleFigure.Kind.ZOMBIE)).is_empty()
	assert_array(_battle.figures(BattleFigure.Kind.SOLDIER)).is_empty()


func test_horda_poe_zumbis_e_soldados_e_contida_eles_caem() -> void:
	_quiet_front()
	var h: HordeState = _horde_attacking(300.0)
	_battle.sync()
	assert_int(_battle.figures(BattleFigure.Kind.ZOMBIE).size()).is_equal(30) # 1 por 10
	assert_int(_battle.figures(BattleFigure.Kind.SOLDIER).size()).is_equal(
			mini(BattleLayer.MAX_DEFENDERS, _session.state().base.soldiers.size()))
	h.count = 150.0
	_battle.sync()
	assert_int(_battle.figures(BattleFigure.Kind.ZOMBIE).size()).is_equal(15)
	assert_int(_battle.decals().count()).is_equal(15)
	_session.state().hordes.clear() # contida
	h.count = 10.0
	_battle.sync()
	assert_array(_battle.figures(BattleFigure.Kind.ZOMBIE)).is_empty()


func test_horda_que_desiste_vai_embora_sem_morrer() -> void:
	_quiet_front()
	var h: HordeState = _horde_attacking(300.0)
	_battle.sync()
	var decals: int = _battle.decals().count()
	h.hours = _session.data.balance.horde_attack_hours
	_session.state().hordes.clear() # desistiu
	_battle.sync()
	assert_int(_battle.decals().count()).is_equal(decals)


func test_incursao_poe_rebeldes_que_atiram() -> void:
	_quiet_front()
	var r: RaidState = RebelRules.launch(_session.state(), _session.data, 16)
	r.position_index = r.path.size() - 1
	r.phase = RaidState.Phase.ATTACKING
	_battle.sync()
	assert_int(_battle.figures(BattleFigure.Kind.REBEL).size()).is_equal(16)
	_battle.settle()
	_battle._shoot(2.0)
	var effects: BattleEffects = (_main.get_node("BaseScreen") as BaseScreen).effects()
	assert_int(effects.tracer_count()).is_greater(0)


func test_pausado_as_figuras_nao_se_mexem() -> void:
	_quiet_front()
	_horde_attacking(200.0)
	_battle.sync()
	var z: BattleFigure = _battle.figures(BattleFigure.Kind.ZOMBIE)[0]
	_session.set_speed(0)
	var before: Vector2 = z.position
	await await_millis(200)
	assert_vector(z.position).is_equal(before)


func test_lado_do_ataque_segue_o_caminho() -> void:
	var path: Array[StringName] = [&"central_hospital", _session.data.world.home_location]
	var side: int = BattleLayer.side_from_path(path, _session.data)
	assert_int(side).is_between(0, 3)
	assert_vector(BattleLayer.to_layer(Vector2(96, 34))).is_equal(Vector2(702, 65)) # cerca do Tiled


func test_predio_que_perde_nivel_no_ataque_pega_fogo() -> void:
	_quiet_front()
	_horde_attacking(300.0)
	_battle.sync()
	_session.state().base.facility(&"barracks").level -= 1
	_battle.sync()
	var effects: BattleEffects = (_main.get_node("BaseScreen") as BaseScreen).effects()
	assert_int(effects.fire_count()).is_equal(1)


func test_figuras_de_soldado_seguem_os_lados() -> void:
	var sim: Simulation = Fixtures.live_sim(1)
	SectorRules.update(sim.state, sim.data)
	var calm: Array[int] = BattleLayer.defender_sides(sim.state, 2)
	assert_int(calm.max()).is_equal(2) # na ronda, todos num lado
	for s: SoldierState in sim.state.base.soldiers:
		s.post = BaseLayout.Side.SOUTH
	var h := HordeState.new()
	h.id = 1
	h.count = 300.0
	h.phase = HordeState.Phase.ATTACKING
	h.origin_region = &"hospital"
	h.path = [sim.data.world.home_location]
	sim.state.hordes.append(h)
	assert_array(BattleLayer.defender_sides(sim.state, 8)).is_equal([0, 0, 8, 0])
