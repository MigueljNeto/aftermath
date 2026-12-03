extends GdUnitTestSuite
## GameSession: relógio → ticks, teto por quadro, troca de partida, comandos.


func _new_session() -> GameSession:
	var session: GameSession = auto_free(GameSession.new())
	session.start_new_game(Fixtures.data(), 1)
	return session


func test_comeca_pausada() -> void:
	var session := _new_session()
	session._process(10.0)
	assert_int(session.state().hour).is_equal(8)


func test_dez_segundos_na_velocidade_3_avancam_um_dia() -> void:
	var session := _new_session()
	session.set_speed(3)
	session._process(10.0)
	assert_int(session.state().day()).is_equal(2)
	assert_int(session.state().hour_of_day()).is_equal(8)


func test_teto_de_ticks_por_quadro() -> void:
	var session := _new_session()
	session.set_speed(3)
	session._process(100.0) # pediria 240 ticks
	assert_int(session.state().hour).is_equal(8 + GameSession.MAX_TICKS_PER_FRAME)


func test_trocar_partida_pausa_e_avisa() -> void:
	var session := _new_session()
	session.set_speed(2)
	var started: Array[bool] = []
	session.session_started.connect(func() -> void: started.append(true))
	var loaded := Fixtures.new_state(5)
	loaded.hour = 100
	session.use_state(loaded)
	assert_array(started).has_size(1)
	assert_bool(session.clock.is_paused()).is_true()
	assert_int(session.state().hour).is_equal(100)


func test_reemite_sinais_so_da_partida_atual() -> void:
	var session := _new_session()
	var old_sim: Simulation = session.simulation
	session.use_state(Fixtures.new_state(2))
	var hours: Array[int] = []
	var changes: Array[bool] = []
	session.hour_passed.connect(func(h: int) -> void: hours.append(h))
	session.changed.connect(func() -> void: changes.append(true))
	old_sim.tick() # a partida antiga não deve mais chegar à interface
	assert_array(changes).is_empty()
	session.simulation.tick()
	assert_array(hours).contains_exactly([9])
	assert_array(changes).has_size(1)


func test_check_nao_executa_e_apply_executa() -> void:
	var session := _new_session()
	var command := UpgradeFacilityCommand.new(&"shelter")
	assert_str(session.check(command)).is_empty()
	assert_bool(session.state().base.facility(&"shelter").is_under_construction()).is_false()
	assert_str(session.apply(command)).is_empty()
	assert_bool(session.state().base.facility(&"shelter").is_under_construction()).is_true()


func test_decisao_pendente_impede_o_tempo_de_voltar() -> void:
	var session := _new_session()
	DiscoveryRules.reveal_all(session.data.world, session.state().world)
	Fixtures.launch(session.simulation, &"avenue_fuel_station", 5)
	session.state().expeditions[0].pending_event = &"v1_infected_ahead"
	session.set_speed(2)
	session.toggle_pause()
	session.faster()
	assert_bool(session.clock.is_paused()).is_true()
	session._process(5.0)
	assert_int(session.state().hour).is_equal(8)
	assert_str(session.apply(ChooseEventOptionCommand.new(1, 1))).is_empty()
	session.set_speed(2)
	assert_bool(session.clock.is_paused()).is_false()


func test_ataque_comecando_com_tempo_rapido_cai_para_a_velocidade_1() -> void:
	var session := _new_session()
	session.set_speed(3)
	var h := HordeState.new()
	h.id = 5
	h.count = 500.0
	h.phase = HordeState.Phase.ATTACKING
	h.origin_region = &"hospital"
	h.path = [session.data.world.home_location]
	session.state().hordes.append(h)
	session.simulation.tick()
	assert_int(session.clock.speed()).is_equal(1)
	session.set_speed(2) # o jogador pode acelerar de novo durante o mesmo ataque
	session.simulation.tick()
	assert_int(session.clock.speed()).is_equal(2)
