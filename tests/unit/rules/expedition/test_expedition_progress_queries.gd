extends GdUnitTestSuite
## Consultas para a interface: horas restantes, posição no mapa e os mais preparados.


func test_horas_restantes_comecam_na_estimativa_e_caem_uma_por_hora() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station", 6)
	assert_int(ExpeditionQueries.remaining_hours(e, sim.data)).is_equal(7 * 2 + 6)
	for _i: int in 3:
		sim.tick()
	assert_int(ExpeditionQueries.remaining_hours(e, sim.data)).is_equal(7 * 2 + 6 - 3)


func test_horas_restantes_na_volta_e_ao_terminar() -> void:
	var sim := Fixtures.calm_sim()
	DiscoveryRules.reveal_all(sim.data.world, sim.state.world)
	var e: ExpeditionState = Fixtures.launch(sim, &"central_hospital", 6)
	e.position_index = e.path.size() - 1
	e.phase = ExpeditionState.Phase.RETURNING
	e.leg_progress = 5.0
	assert_int(ExpeditionQueries.remaining_hours(e, sim.data)).is_equal(17 - 5)
	e.phase = ExpeditionState.Phase.RETURNED
	assert_int(ExpeditionQueries.remaining_hours(e, sim.data)).is_equal(0)


func test_posicao_no_mapa_anda_pela_rota() -> void:
	var sim := Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station", 6)
	var home := Vector2(sim.data.world.location(&"forward_post").position)
	var station := Vector2(sim.data.world.location(&"avenue_fuel_station").position)
	assert_vector(ExpeditionQueries.map_position(e, sim.data)).is_equal(home)
	e.leg_progress = 3.5 # metade do trecho de 7 h
	assert_vector(ExpeditionQueries.map_position(e, sim.data)).is_equal_approx(home.lerp(station, 0.5),
			Vector2(0.001, 0.001))


func test_mais_preparados_primeiro() -> void:
	var sim := Fixtures.new_sim()
	var soldiers: Array[SoldierState] = sim.state.base.soldiers
	soldiers[3].training = 0.9
	soldiers[7].equipment = 1.0
	var ranked: Array[SoldierState] = ExpeditionQueries.most_prepared(soldiers, sim.data.balance)
	assert_int(ranked[0].id).is_equal(soldiers[3].id)
	assert_int(ranked[1].id).is_equal(soldiers[7].id)
	# empate: menor ID primeiro
	assert_int(ranked[2].id).is_less(ranked[3].id)


func test_encerradas_da_mais_recente_e_soldado_em_expedicao() -> void:
	var sim := Fixtures.calm_sim()
	var a: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station", 6)
	var b: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station", 6)
	var c: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station", 6)
	assert_array(ExpeditionQueries.finished(sim.state)).is_empty()
	a.phase = ExpeditionState.Phase.RETURNED
	c.phase = ExpeditionState.Phase.LOST
	assert_array(ExpeditionQueries.finished(sim.state)).is_equal([c, a])
	var member: SoldierState = b.members[0]
	assert_object(ExpeditionQueries.expedition_of(sim.state, member.id)).is_same(b)
	assert_object(ExpeditionQueries.expedition_of(sim.state, sim.state.base.soldiers[0].id)).is_null()
