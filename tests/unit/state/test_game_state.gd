extends GdUnitTestSuite
## GameState: início da partida e contrato de serialização.


func test_nova_partida_comeca_no_dia_1_as_8h() -> void:
	var s := Fixtures.new_state()
	assert_int(s.day()).is_equal(1)
	assert_int(s.hour_of_day()).is_equal(8)


func test_balance_padrao_vem_do_go() -> void:
	var b: BalanceConfig = Fixtures.data().balance
	assert_int(b.start_hour).is_equal(8) # StartHour
	assert_float(b.base_storage).is_equal(500.0) # BaseStorage
	assert_int(b.build_hours_per_level).is_equal(24) # BuildHoursPerLevel
	assert_bool(b.recruit_cost.to_bag().equals(ResourceBag.of(10, 5, 0, 0, 2))).is_true() # RecruitCost (munição 5 → 2 no J3b)
	assert_bool(b.civilian_upkeep.to_bag().equals(ResourceBag.of(1.0 / 40.0, 0, 0, 1.0 / 200.0, 0))).is_true()
	assert_bool(b.soldier_upkeep.to_bag().equals(ResourceBag.of(0.15, 0, 0, 0, 0.05))).is_true()


func test_ida_e_volta_pelo_json() -> void:
	var sim := Fixtures.new_sim(99)
	sim.apply(RecruitCommand.new())
	sim.apply(UpgradeFacilityCommand.new(&"shelter"))
	sim.advance_hours(30) # obras, fila e um evento no registro
	var s: GameState = sim.state
	var parsed: Dictionary = JSON.parse_string(Fixtures.json(s.to_dict()))
	var restored: GameState = GameState.from_dict(parsed)
	assert_object(restored).is_not_null()
	assert_str(Fixtures.json(restored.to_dict())).is_equal(Fixtures.json(s.to_dict()))
	assert_int(restored.events.entries.size()).is_greater(0)


func test_from_dict_recusa_dados_invalidos() -> void:
	var valid: Dictionary = Fixtures.new_state().to_dict()
	assert_object(GameState.from_dict({})).is_null()
	var bad_hour: Dictionary = valid.duplicate(true)
	bad_hour["hour"] = -1
	assert_object(GameState.from_dict(bad_hour)).is_null()
	var bad_rng: Dictionary = valid.duplicate(true)
	bad_rng["rng"] = {"seed": "x"}
	assert_object(GameState.from_dict(bad_rng)).is_null()
	var no_base: Dictionary = valid.duplicate(true)
	no_base.erase("base")
	assert_object(GameState.from_dict(no_base)).is_null()
