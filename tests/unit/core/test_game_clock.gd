extends GdUnitTestSuite
## GameClock. O primeiro teste é o porte de TestClock (internal/sim/tick_test.go).


func test_relogio_como_no_go() -> void:
	var c := GameClock.new()
	assert_bool(c.is_paused() and c.advance(10) == 0).override_failure_message("o relógio começa pausado").is_true()
	c.toggle_pause()
	assert_int(c.speed()).override_failure_message("despausar retoma na velocidade 1").is_equal(1)
	# 10 s na velocidade 1 = 10 × HOURS_PER_SECOND[1] ticks, mesmo em passos de 1/60 s.
	var n: int = 0
	for _i: int in 600:
		n += c.advance(1.0 / 60.0)
	assert_int(n).is_equal(roundi(10.0 * GameClock.HOURS_PER_SECOND[1]))
	c.faster()
	c.faster()
	c.faster()
	assert_int(c.speed()).override_failure_message("velocidade acima do máximo").is_equal(GameClock.MAX_SPEED)
	c.toggle_pause()
	c.slower()
	assert_bool(c.is_paused() and c.resume_speed() == GameClock.MAX_SPEED - 1) \
			.override_failure_message("pausado, slower só ajusta a velocidade de retomada").is_true()
	c.toggle_pause()
	assert_int(c.speed()).is_equal(GameClock.MAX_SPEED - 1)


func test_set_speed_limita_e_lembra_a_ultima() -> void:
	var c := GameClock.new()
	c.set_speed(99)
	assert_int(c.speed()).is_equal(GameClock.MAX_SPEED)
	c.set_speed(-5)
	assert_bool(c.is_paused()).is_true()
	assert_int(c.resume_speed()).is_equal(GameClock.MAX_SPEED)


func test_slower_nao_pausa() -> void:
	var c := GameClock.new()
	c.set_speed(1)
	c.slower()
	assert_int(c.speed()).is_equal(1)


func test_velocidade_maxima_passa_um_dia_em_10_segundos() -> void:
	var c := GameClock.new()
	c.set_speed(3)
	assert_int(c.advance(10.0)).is_equal(24)
	assert_int(c.advance(5.0)).is_equal(12)


func test_minutos_seguem_a_fracao_da_hora_e_zeram_no_reset() -> void:
	var c := GameClock.new()
	c.set_speed(1)
	assert_int(c.advance(2.5)).is_equal(0)
	assert_int(c.minute()).is_equal(30)
	assert_int(c.advance(3.75)).is_equal(1)
	assert_int(c.minute()).is_equal(15)
	c.reset()
	assert_int(c.minute()).is_equal(0)
	assert_bool(c.is_paused()).is_true()
