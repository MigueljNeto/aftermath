extends GdUnitTestSuite
## BaseState: cenário inicial (números do Go) e serialização.


func test_cenario_inicial_vem_do_go() -> void:
	var b: BaseState = Fixtures.new_state().base
	assert_bool(b.stock.equals(ResourceBag.of(120, 150, 60, 30, 80))).is_true() # StartStock
	assert_int(b.population).is_equal(180)
	assert_int(b.soldiers.size()).is_equal(24)
	for s: SoldierState in b.soldiers:
		assert_float(s.training).is_equal(0.3)
		assert_float(s.equipment).is_equal(0.3) # StartEquipment
	assert_int(b.facility_level(&"barracks")).is_equal(1)
	assert_int(b.facility_level(&"shelter")).is_equal(1)
	assert_int(b.facility_level(&"workshop")).is_equal(0) # Q4: começa inoperante
	assert_int(b.facility_level(&"logistics")).is_equal(0)
	assert_int(b.facility_level(&"farm")).is_equal(0) # Q1 (d): Horta começa inoperante


func test_soldados_tem_ids_unicos() -> void:
	var b: BaseState = Fixtures.new_state().base
	var ids: Dictionary = {}
	for s: SoldierState in b.soldiers:
		ids[s.id] = true
	assert_int(ids.size()).is_equal(b.soldiers.size())
	assert_int(b.add_soldier(0, 0).id).is_equal(25)


func test_ida_e_volta_com_obra_e_fila() -> void:
	var b: BaseState = Fixtures.new_state().base
	b.facility(&"shelter").build_hours_left = 10
	b.facility(&"shelter").build_total = 24
	b.recruit_queue.append(RecruitOrder.make(5, 7))
	b.training_halted = true
	b.famine_hours = 3
	var parsed: Dictionary = JSON.parse_string(Fixtures.json(b.to_dict()))
	var restored: BaseState = BaseState.from_dict(parsed)
	assert_object(restored).is_not_null()
	assert_str(Fixtures.json(restored.to_dict())).is_equal(Fixtures.json(b.to_dict()))


func test_from_dict_recusa_dados_invalidos() -> void:
	var valid: Dictionary = Fixtures.new_state().base.to_dict()
	var bad_soldier: Dictionary = valid.duplicate(true)
	bad_soldier["soldiers"] = [{"id": 1, "training": "x", "equipment": 0}]
	assert_object(BaseState.from_dict(bad_soldier)).is_null()
	var bad_population: Dictionary = valid.duplicate(true)
	bad_population["population"] = 1.5
	assert_object(BaseState.from_dict(bad_population)).is_null()
	var bad_facilities: Dictionary = valid.duplicate(true)
	bad_facilities["facilities"] = "nada"
	assert_object(BaseState.from_dict(bad_facilities)).is_null()
