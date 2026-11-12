extends GdUnitTestSuite
## SaveService: formato versionado, erros claros e "salvar no meio" (ADR-025).

const TEST_SLOT: String = "teste_unitario"


func after_test() -> void:
	DirAccess.remove_absolute(SaveService.slot_path(TEST_SLOT))


func test_ida_e_volta_em_texto() -> void:
	var service := SaveService.new()
	var s := Fixtures.new_state(7)
	s.hour = 500
	var restored: GameState = service.deserialize(service.serialize(s))
	assert_str(service.last_error).is_empty()
	assert_str(Fixtures.json(restored.to_dict())).is_equal(Fixtures.json(s.to_dict()))


func test_ida_e_volta_em_arquivo() -> void:
	var service := SaveService.new()
	var s := Fixtures.new_state(7)
	assert_int(service.save_slot(TEST_SLOT, s)).is_equal(OK)
	var restored: GameState = service.load_slot(TEST_SLOT)
	assert_object(restored).is_not_null()
	assert_str(Fixtures.json(restored.to_dict())).is_equal(Fixtures.json(s.to_dict()))


func test_salvar_no_meio_da_o_mesmo_resultado() -> void:
	# N + M horas seguidas == N horas, salvar, carregar, M horas. Com fome desde o
	# início, as mortes de soldados são sorteadas: o RNG também precisa sobreviver ao save.
	var service := SaveService.new()
	var direct := _hungry_sim()
	direct.advance_hours(80)

	var first := _hungry_sim()
	first.advance_hours(50)
	var second := Simulation.new(service.deserialize(service.serialize(first.state)), Fixtures.data())
	second.advance_hours(30)
	assert_str(Fixtures.json(second.state.to_dict())).is_equal(Fixtures.json(direct.state.to_dict()))
	assert_int(direct.state.base.soldiers.size()).is_less(29) # 24 + 5 recrutas; a fome de fato matou soldados


func _hungry_sim() -> Simulation:
	var sim := Fixtures.new_sim(3)
	sim.apply(RecruitCommand.new())
	sim.state.base.stock.set_amount(ResourceType.Kind.FOOD, 0)
	return sim


func test_recusa_json_malformado() -> void:
	var service := SaveService.new()
	assert_object(service.deserialize("{nao é json")).is_null()
	assert_str(service.last_error).contains("JSON")


func test_recusa_versao_futura() -> void:
	var service := SaveService.new()
	var text: String = Fixtures.json({"save_version": SaveService.SAVE_VERSION + 1, "state": {}})
	assert_object(service.deserialize(text)).is_null()
	assert_str(service.last_error).contains("versão mais nova")


func test_recusa_estado_corrompido() -> void:
	var service := SaveService.new()
	var text: String = Fixtures.json({"save_version": SaveService.SAVE_VERSION, "state": {"hour": "x"}})
	assert_object(service.deserialize(text)).is_null()
	assert_str(service.last_error).contains("corrompido")


func test_save_inexistente() -> void:
	var service := SaveService.new()
	assert_object(service.load_slot("nao_existe_123")).is_null()
	assert_str(service.last_error).contains("não encontrado")
