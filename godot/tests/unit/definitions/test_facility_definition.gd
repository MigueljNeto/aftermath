extends GdUnitTestSuite
## FacilityDefinition: fórmulas do Go (internal/sim/facility.go) e números das
## instalações (balance.go, facilities_ext.go).


func _def(id: StringName) -> FacilityDefinition:
	return Fixtures.data().facility(id)


## Porte de TestUpgradeCostScalesWithLevel.
func test_custo_e_manutencao_crescem_com_o_nivel() -> void:
	var b := _def(&"barracks")
	assert_bool(b.upgrade_cost(3).equals(b.upgrade_cost(1).scale(3))).is_true()
	assert_bool(b.upkeep(3).equals(b.upkeep(1).scale(3))).is_true()
	assert_bool(b.upgrade_cost(1).equals(ResourceBag.of(0, 50, 15, 0, 10))).is_true()


func test_restaurar_custa_e_dura_como_o_build_facility_do_go() -> void:
	var w := _def(&"workshop")
	var balance: BalanceConfig = Fixtures.data().balance
	assert_bool(w.upgrade_cost(0).equals(ResourceBag.of(0, 60, 20, 0, 0))).is_true() # BuildCost = BaseCost
	assert_int(w.build_hours(0, balance)).is_equal(24)
	assert_int(w.build_hours(1, balance)).is_equal(24)
	assert_int(w.build_hours(2, balance)).is_equal(48)
	assert_bool(w.upkeep(0).is_zero()).override_failure_message("inoperante não tem manutenção").is_true()


func test_efeitos_do_go() -> void:
	assert_float(_def(&"barracks").effect(FacilityEffect.SOLDIER_CAPACITY, 1)).is_equal(40.0) # 20 + 20L
	assert_float(_def(&"barracks").effect(FacilityEffect.SOLDIER_CAPACITY, 2)).is_equal(60.0)
	assert_float(_def(&"barracks").effect(FacilityEffect.TRAINING_BONUS, 3)).is_equal_approx(0.3, 1e-9)
	assert_float(_def(&"shelter").effect(FacilityEffect.HOUSING_CAPACITY, 1)).is_equal(200.0) # 100 + 100L
	assert_float(_def(&"shelter").effect(FacilityEffect.CONTAGION_PROTECTION, 2)).is_equal_approx(0.16, 1e-9)
	assert_float(_def(&"workshop").effect(FacilityEffect.EQUIP_PER_DAY, 2)).is_equal(6.0)
	assert_float(_def(&"logistics").effect(FacilityEffect.STORAGE_BONUS, 2)).is_equal(800.0)
	assert_float(_def(&"logistics").effect(FacilityEffect.RATIONING, 1)).is_equal_approx(0.05, 1e-9)


func test_inoperante_nao_tem_efeito() -> void:
	assert_float(_def(&"workshop").effect(FacilityEffect.EQUIP_PER_DAY, 0)).is_equal(0.0)
	assert_float(_def(&"shelter").effect(FacilityEffect.HOUSING_CAPACITY, 0)).is_equal(0.0)


func test_visual_por_nivel() -> void:
	var b := _def(&"barracks")
	assert_object(b.texture_for(0)).is_not_null()
	assert_object(b.texture_for(1)).is_not_same(b.texture_for(2))
	assert_object(b.texture_for(99)).is_same(b.texture_for(b.max_level))
