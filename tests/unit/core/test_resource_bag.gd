extends GdUnitTestSuite
## ResourceBag. O primeiro teste é o porte de TestResourcesArithmetic
## (internal/sim/economy_test.go).


func test_aritmetica_como_no_go() -> void:
	var a := ResourceBag.of(10, 5, 0, 2, 1)
	var b := ResourceBag.of(3, 5, 1, 0, 0)
	assert_bool(a.sub(b).equals(ResourceBag.of(7, 0, -1, 2, 1))).is_true()
	assert_bool(a.covers(b)).override_failure_message("a não cobre b (falta combustível)").is_false()
	assert_bool(a.missing(b).equals(ResourceBag.of(0, 0, 1, 0, 0))).is_true()
	assert_bool(a.covers(ResourceBag.of(10, 5, 0, 2, 1))) \
			.override_failure_message("valores iguais devem ser cobertos").is_true()


func test_add_e_scale() -> void:
	var a := ResourceBag.of(1, 2, 3, 4, 5)
	assert_bool(a.add(a).equals(ResourceBag.of(2, 4, 6, 8, 10))).is_true()
	assert_bool(a.scale(0.5).equals(ResourceBag.of(0.5, 1, 1.5, 2, 2.5))).is_true()


func test_operacoes_nao_alteram_o_original() -> void:
	var a := ResourceBag.of(1, 1, 1, 1, 1)
	a.add(a)
	a.sub(a)
	a.scale(3)
	assert_bool(a.equals(ResourceBag.of(1, 1, 1, 1, 1))).is_true()


func test_is_zero() -> void:
	assert_bool(ResourceBag.new().is_zero()).is_true()
	assert_bool(ResourceBag.of(0, 0, 0, 0, 0.1).is_zero()).is_false()


func test_amount_por_tipo() -> void:
	var a := ResourceBag.of(10, 20, 30, 40, 50)
	assert_float(a.amount(ResourceType.Kind.FUEL)).is_equal(30.0)
	a.set_amount(ResourceType.Kind.AMMO, 7)
	assert_float(a.amount(ResourceType.Kind.AMMO)).is_equal(7.0)


func test_ida_e_volta_pelo_json() -> void:
	var a := ResourceBag.of(120, 150, 60, 30, 80.5)
	var parsed: Dictionary = JSON.parse_string(Fixtures.json(a.to_dict()))
	assert_bool(ResourceBag.from_dict(parsed).equals(a)).is_true()


func test_dict_usa_ids_estaveis() -> void:
	assert_array(ResourceBag.new().to_dict().keys()) \
			.contains_exactly(["food", "materials", "fuel", "medicine", "ammo"])


func test_from_dict_recusa_dados_invalidos() -> void:
	assert_object(ResourceBag.from_dict({"food": 1})).is_null()
	assert_object(ResourceBag.from_dict({"food": 1, "materials": 1, "fuel": 1, "medicine": 1, "gold": 1})).is_null()
	assert_object(ResourceBag.from_dict({"food": "x", "materials": 1, "fuel": 1, "medicine": 1, "ammo": 1})).is_null()


func test_describe_whole_mostra_inteiros_e_menos_de_um() -> void:
	assert_str(ResourceBag.of(0.3, 12.7, 0, 0, 1).describe_whole()).is_equal("<1 alimentos, 12 materiais, 1 munição")
	assert_str(ResourceBag.new().describe_whole()).is_equal("nada")
	assert_str(ResourceBag.of(0.5, 0, 0, 0, 0).describe()).is_equal("0,5 alimentos") # custos continuam exatos
