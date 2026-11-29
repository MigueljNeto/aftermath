extends GdUnitTestSuite
## Soldados com identidade (ADR-054): nomes, patentes, bônus, ficha e saves antigos.


func _soldier(missions: int) -> SoldierState:
	var s := SoldierState.make(1, 0.5, 0.5)
	s.missions = missions
	return s


func test_nova_partida_da_nomes_unicos_e_estaveis() -> void:
	var a: GameState = Fixtures.new_state(7)
	var b: GameState = Fixtures.new_state(7)
	var seen: Dictionary = {}
	for i: int in a.base.soldiers.size():
		var s: SoldierState = a.base.soldiers[i]
		assert_str(s.first_name).is_not_empty()
		assert_str(s.full_name()).is_equal(b.base.soldiers[i].full_name())
		seen[s.full_name()] = true
	assert_int(seen.size()).is_equal(a.base.soldiers.size())
	var other: GameState = Fixtures.new_state(8)
	var differs: bool = false
	for i: int in a.base.soldiers.size():
		differs = differs or a.base.soldiers[i].full_name() != other.base.soldiers[i].full_name()
	assert_bool(differs).is_true()


func test_patente_pelas_missoes() -> void:
	var b: BalanceConfig = Fixtures.data().balance
	for case: Array in [[0, "Recruta"], [2, "Recruta"], [3, "Soldado"], [8, "Cabo"], [15, "Sargento"],
			[25, "Tenente"], [99, "Tenente"]]:
		var missions: int = case[0]
		var expected: String = case[1]
		assert_str(RankRules.title(_soldier(missions), b)).is_equal(expected)
	assert_int(RankRules.missions_to_next(_soldier(5), b)).is_equal(3)
	assert_int(RankRules.missions_to_next(_soldier(30), b)).is_equal(-1)


func test_bonus_de_patente_na_eficacia() -> void:
	var b: BalanceConfig = Fixtures.data().balance
	var base: float = ExpeditionCombat.efficiency(0.5, 0.5, true, b)
	assert_float(ExpeditionCombat.soldier_efficiency(_soldier(0), true, b)).is_equal_approx(base, 1e-6)
	assert_float(ExpeditionCombat.soldier_efficiency(_soldier(25), true, b)).is_equal_approx(base * 1.2, 1e-6)


func test_promocao_anota_ficha_e_mensagem() -> void:
	var b: BalanceConfig = Fixtures.data().balance
	var s: SoldierState = _soldier(2)
	s.first_name = "Ana"
	s.last_name = "Costa"
	var text: String = RankRules.complete_mission(s, 48, "Expedição 4", b)
	assert_int(s.missions).is_equal(3)
	assert_str(text).contains("Recruta Ana Costa").contains("Soldado")
	assert_int(s.history.size()).is_equal(2)
	assert_str(s.history[0]).starts_with("Dia 3")
	assert_str(RankRules.complete_mission(s, 72, "Expedição 5", b)).is_empty()


func test_expedicao_concluida_conta_missao() -> void:
	var sim: Simulation = Fixtures.calm_sim()
	var e: ExpeditionState = Fixtures.launch(sim, &"avenue_fuel_station", 6)
	var ids: Array[int] = e.report.member_ids.duplicate()
	Fixtures.run_expedition(sim, e)
	assert_int(e.phase).is_equal(ExpeditionState.Phase.RETURNED)
	for s: SoldierState in sim.state.base.soldiers:
		assert_int(s.missions).is_equal(1 if s.id in ids else 0)
	assert_int(e.report.fallen.size()).is_equal(e.report.deaths)


func test_save_guarda_identidade_e_antigo_ganha_nomes() -> void:
	var state: GameState = Fixtures.new_state(3)
	var s: SoldierState = state.base.soldiers[0]
	s.missions = 4
	s.add_history(10, "teste")
	var loaded: GameState = GameState.from_dict(_round_trip(state.to_dict()))
	var l: SoldierState = loaded.base.soldiers[0]
	assert_str(l.full_name()).is_equal(s.full_name())
	assert_int(l.missions).is_equal(4)
	assert_array(l.history).is_equal(s.history)
	var old: Dictionary = state.to_dict()
	var old_base: Dictionary = old["base"]
	old_base.erase("name_seed")
	var old_soldiers: Array = old_base["soldiers"]
	for item: Variant in old_soldiers:
		var d: Dictionary = item
		for key: String in ["first_name", "last_name", "missions", "history"]:
			d.erase(key)
	var from_old: GameState = GameState.from_dict(_round_trip(old))
	assert_object(from_old).is_not_null()
	assert_str(from_old.base.soldiers[0].first_name).is_not_empty()
	assert_int(from_old.base.soldiers[0].missions).is_equal(0)


func _round_trip(d: Dictionary) -> Dictionary:
	var parsed: Dictionary = JSON.parse_string(Fixtures.json(d))
	return parsed
