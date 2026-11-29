extends GdUnitTestSuite
## Heróis (ADR-060): entrada na base, bônus do elo somado à patente e save.


func test_comandante_lendaria_soma_50_por_cento_a_patente() -> void:
	var data: GameData = Fixtures.data()
	var state: GameState = Fixtures.new_state(7)
	var b: BalanceConfig = data.balance
	var s: SoldierState = state.base.soldiers[0]
	s.missions = 3
	var base_eff: float = ExpeditionCombat.efficiency(s.training, s.equipment, true, b)
	var before: float = DefenseRules.force(state, data)
	assert_bool(HeroRules.join(state, data, &"commander")).is_true()
	assert_bool(HeroRules.join(state, data, &"commander")).is_false()
	assert_float(HeroRules.troop_bonus(state, data)).is_equal_approx(0.5, 0.0001)
	assert_float(ExpeditionCombat.soldier_efficiency(s, true, b, 0.5)).is_equal_approx(base_eff * 1.55, 0.0001)
	assert_float(DefenseRules.force(state, data)).is_greater(before)


func test_heroi_desconhecido_nao_entra() -> void:
	var state: GameState = Fixtures.new_state(7)
	assert_bool(HeroRules.join(state, Fixtures.data(), &"ninguem")).is_false()
	assert_array(state.base.heroes).is_empty()


func test_save_guarda_herois_e_saves_antigos_abrem() -> void:
	var state: GameState = Fixtures.new_state(7)
	HeroRules.join(state, Fixtures.data(), &"commander")
	var d: Dictionary = state.base.to_dict()
	assert_array(BaseState.from_dict(d).heroes).contains_exactly([&"commander"])
	d.erase("heroes")
	assert_array(BaseState.from_dict(d).heroes).is_empty()


func test_texto_do_efeito() -> void:
	var data: GameData = Fixtures.data()
	var def: HeroDefinition = data.heroes[&"commander"]
	assert_str(def.display_name).is_equal("Natanny")
	assert_str(def.tier_name()).is_equal("Lendário")
	assert_str(HeroRules.effect_text(def, data.balance)).starts_with("+50%")
