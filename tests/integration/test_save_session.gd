extends GdUnitTestSuite
## GameSession: salvar, carregar e salvamento automático diário (J1).

var _session: GameSession


func before_test() -> void:
	_session = auto_free(GameSession.new())
	_session.saves.service.dir = Fixtures.save_dir("session")
	_session.start_new_game(Fixtures.data(), 1)


func after_test() -> void:
	Fixtures.clear_save_dir(_session.saves.service.dir)


func test_salvar_avancar_e_carregar_volta_ao_estado_salvo() -> void:
	_session.simulation.advance_hours(30)
	var saved_json: String = Fixtures.json(_session.state().to_dict())
	var slots: Array[String] = []
	_session.saved.connect(func(slot: String) -> void: slots.append(slot))
	assert_str(_session.save_game("manual_1")).is_empty()
	assert_array(slots).is_equal(["manual_1"])
	_session.simulation.advance_hours(20)
	_session.set_speed(2)
	assert_str(_session.load_game("manual_1")).is_empty()
	assert_str(Fixtures.json(_session.state().to_dict())).is_equal(saved_json)
	assert_bool(_session.clock.is_paused()).is_true()


func test_carregar_slot_vazio_informa_o_motivo() -> void:
	var hour: int = _session.state().hour
	assert_str(_session.load_game("manual_4")).contains("não encontrado")
	assert_int(_session.state().hour).is_equal(hour)


func test_nao_salva_partida_perdida() -> void:
	_session.state().defeated = true
	assert_str(_session.save_game("manual_1")).contains("terminou")
	assert_bool(_session.saves.entry("manual_1").exists).is_false()


func test_automatico_desligado_por_padrao() -> void:
	_session.simulation.advance_hours(48)
	assert_array(_session.saves.existing_by_date()).is_empty()


func test_automatico_diario_em_rodizio() -> void:
	_session.autosave_enabled = true
	_session.simulation.advance_hours(16) # dia 1, 08:00 → dia 2, 00:00
	assert_bool(_session.saves.entry("auto_1").exists).is_true()
	assert_int(_session.saves.entry("auto_1").hour).is_equal(24)
	_session.simulation.advance_hours(24 * 3) # mais 3 dias: auto_2, auto_3 e de novo um deles
	for slot: String in SaveCatalog.auto_slots():
		assert_bool(_session.saves.entry(slot).exists).is_true()
	assert_int(_session.saves.latest().hour).is_equal(24 * 4)
	assert_int(_session.saves.existing_by_date().size()).is_equal(3)


func test_automatico_nao_grava_partida_perdida() -> void:
	_session.autosave_enabled = true
	_session.state().defeated = true
	assert_str(_session.autosave()).is_empty()
	assert_array(_session.saves.existing_by_date()).is_empty()
