extends GdUnitTestSuite
## StateIO: floats gravados de forma exata (o texto decimal não volta exato no Godot).


func test_floats_voltam_exatos_pelo_json() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var values: Array[float] = [0.0, -0.0, 1.0, -1.0, 0.1, 1.0 / 3.0, 25.588333333333306, 1e-300, 1.7e308]
	for _i: int in 2000:
		values.append((rng.randf() - 0.5) * pow(10.0, rng.randi_range(-6, 6)))
	for v: float in values:
		var parsed: Variant = JSON.parse_string(Fixtures.json([StateIO.encode_float(v)]))
		var items: Array = parsed
		assert_bool(StateIO.is_float(items[0])).is_true()
		assert_float(StateIO.decode_float(items[0])).is_equal(v)


func test_aceita_numeros_comuns() -> void:
	assert_bool(StateIO.is_float(3)).is_true()
	assert_float(StateIO.decode_float(2.5)).is_equal(2.5)


func test_recusa_texto_invalido() -> void:
	assert_bool(StateIO.is_float("abc")).is_false()
	assert_bool(StateIO.is_float("bits:xyz")).is_false()
	assert_bool(StateIO.is_float(null)).is_false()


func test_inteiros() -> void:
	assert_bool(StateIO.is_whole(3.0)).is_true()
	assert_bool(StateIO.is_whole(3.5)).is_false()
	assert_bool(StateIO.is_whole(-1)).is_false()
	assert_int(StateIO.to_int(42.0)).is_equal(42)
