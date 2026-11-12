extends GdUnitTestSuite
## SimRng: determinismo e persistência do estado de 64 bits.


func test_mesma_semente_mesma_sequencia() -> void:
	var a := SimRng.with_seed(42)
	var b := SimRng.with_seed(42)
	for _i: int in 100:
		assert_int(a.randi_range(0, 1_000_000)).is_equal(b.randi_range(0, 1_000_000))


func test_restaurar_pelo_json_continua_a_mesma_sequencia() -> void:
	var original := SimRng.with_seed(2026)
	for _i: int in 37:
		original.randf()
	var parsed: Dictionary = JSON.parse_string(Fixtures.json(original.to_dict()))
	var restored: SimRng = SimRng.from_dict(parsed)
	assert_object(restored).is_not_null()
	for _i: int in 100:
		assert_float(restored.randf()).is_equal(original.randf())


func test_estado_grande_nao_perde_precisao() -> void:
	# O estado do PCG32 usa os 64 bits; como número JSON (double), perderia precisão.
	var r := SimRng.with_seed(-1)
	r.randf()
	var d: Dictionary = r.to_dict()
	var state_text: String = d["state"]
	assert_str(state_text).is_equal(str(SimRng.from_dict(d).to_dict()["state"]))
	assert_bool(state_text.is_valid_int()).is_true()


func test_from_dict_recusa_dados_invalidos() -> void:
	assert_object(SimRng.from_dict({})).is_null()
	assert_object(SimRng.from_dict({"seed": "1", "state": "abc"})).is_null()
