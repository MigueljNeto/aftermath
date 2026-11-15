extends GdUnitTestSuite
## WorldState: valores iniciais (Go) e serialização.


func test_valores_iniciais_do_go() -> void:
	var w: WorldState = Fixtures.new_state().world
	assert_int(w.regions.size()).is_equal(6)
	assert_int(w.locations.size()).is_equal(9)
	var hospital: RegionState = w.region(&"hospital")
	assert_float(hospital.infected).is_equal(6604.0)
	assert_int(hospital.threat()).is_equal(ThreatLevel.Level.CRITICAL)
	var outskirts: RegionState = w.region(&"outskirts")
	assert_int(outskirts.controller).is_equal(Faction.Kind.REBELS)
	assert_int(outskirts.faction_soldiers).is_equal(40)
	assert_int(w.region(&"military").controller).is_equal(Faction.Kind.GOVERNMENT)
	assert_bool(w.location(&"central_hospital").stock.equals(ResourceBag.of(20, 40, 20, 140, 0))).is_true()


func test_ida_e_volta_pelo_json() -> void:
	var data: GameData = Fixtures.data()
	var w: WorldState = Fixtures.new_state().world
	DiscoveryRules.explore_location(&"central_hospital", data.world, w)
	w.location(&"central_hospital").stock.set_amount(ResourceType.Kind.MEDICINE, 12.345)
	var parsed: Dictionary = JSON.parse_string(Fixtures.json(w.to_dict()))
	var restored: WorldState = WorldState.from_dict(parsed)
	assert_object(restored).is_not_null()
	assert_str(Fixtures.json(restored.to_dict())).is_equal(Fixtures.json(w.to_dict()))
	assert_int(restored.region(&"hospital").knowledge).is_equal(RegionState.Knowledge.SIGHTED)


func test_from_dict_recusa_dados_invalidos() -> void:
	var valid: Dictionary = Fixtures.new_state().world.to_dict()
	var bad_knowledge: Dictionary = valid.duplicate(true)
	var regions: Array = bad_knowledge["regions"]
	var first: Dictionary = regions[0]
	first["knowledge"] = "talvez"
	assert_object(WorldState.from_dict(bad_knowledge)).is_null()
	var bad_faction: Dictionary = valid.duplicate(true)
	var regions2: Array = bad_faction["regions"]
	var first2: Dictionary = regions2[0]
	first2["controller"] = "infectados"
	assert_object(WorldState.from_dict(bad_faction)).is_null()
	assert_object(WorldState.from_dict({})).is_null()
