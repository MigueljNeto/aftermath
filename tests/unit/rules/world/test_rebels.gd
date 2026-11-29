extends GdUnitTestSuite
## Rebeldes: recrutamento, incursões, combate, saque e recuo.


func _sim() -> Simulation:
	var sim := Fixtures.live_sim(1)
	for def: RegionDefinition in sim.data.world.regions:
		sim.state.world.region(def.id).infected = 0.0 # sem infectados: só o combate humano
	return sim


func _raid_at_base(sim: Simulation, soldiers: int) -> RaidState:
	var r: RaidState = RebelRules.launch(sim.state, sim.data, soldiers)
	r.position_index = r.path.size() - 1
	r.phase = RaidState.Phase.ATTACKING
	return r


func test_recrutam_por_dia_com_populacao() -> void:
	var sim := _sim()
	var per_day: int = sim.data.balance.rebel_recruit_per_day # Go: 1; ajustado para 2
	var r: RegionState = sim.state.world.region(&"outskirts")
	var soldiers: int = r.faction_soldiers
	var survivors: int = r.survivors
	RebelRules._recruit(sim.state, sim.data)
	assert_int(r.faction_soldiers).is_equal(soldiers + per_day)
	assert_int(r.survivors).is_equal(survivors - per_day)
	r.survivors = 100 # precisa passar de 100
	RebelRules._recruit(sim.state, sim.data)
	assert_int(r.faction_soldiers).is_equal(soldiers + per_day)


func test_sem_incursao_contra_base_forte_e_com_incursao_contra_base_fraca() -> void:
	var sim := _sim()
	var b: BalanceConfig = sim.data.balance
	# 40 rebeldes → grupo de 40 × share; sai só se grupo × eficiência ≥ ratio × defesa.
	var party: int = int(40 * b.rebel_raid_share)
	while DefenseRules.force(sim.state, sim.data) * b.rebel_raid_ratio <= party * RebelRules.efficiency(sim.data):
		sim.state.base.add_soldier(0.3, 0.3) # base forte
	assert_int(RebelRules.raid_party(sim.state, sim.data)).is_equal(0)
	sim.state.base.soldiers.resize(4) # base esvaziada (expedições, baixas)
	assert_int(RebelRules.raid_party(sim.state, sim.data)).is_equal(party)
	var raid: RaidState = RebelRules.try_raid(sim.state, sim.data)
	assert_object(raid).is_not_null()
	assert_int(sim.state.world.region(&"outskirts").faction_soldiers).is_equal(40 - party)
	assert_str(String(raid.path[-1])).is_equal(String(sim.data.world.home_location))
	assert_int(RebelRules.raid_party(sim.state, sim.data)).override_failure_message("uma de cada vez").is_equal(0)


func test_incursao_marcha_e_ataca() -> void:
	var sim := _sim()
	var raid: RaidState = RebelRules.launch(sim.state, sim.data, 16)
	var eta: float = RebelRules.hours_to_arrive(raid, sim.data)
	for _i: int in ceili(eta):
		RebelRules._tick_raid(sim.state, sim.data, raid)
	assert_int(raid.phase).is_equal(RaidState.Phase.ATTACKING)
	assert_str(sim.state.events.entries[-1].text).is_equal("Os rebeldes atacam a base!")


func test_marcha_longa_nao_gasta_as_horas_de_ataque() -> void:
	var sim := _sim()
	var raid: RaidState = RebelRules.launch(sim.state, sim.data, 16)
	raid.hours = sim.data.balance.rebel_raid_hours # marchou o limite inteiro
	raid.position_index = raid.path.size() - 2
	raid.leg_progress = RebelRules.leg_hours(raid, sim.data)
	RebelRules._tick_raid(sim.state, sim.data, raid) # chega
	assert_int(raid.phase).is_equal(RaidState.Phase.ATTACKING)
	sim.state.base.soldiers.clear() # sem baixas rebeldes: só o tempo faz recuar
	for _i: int in sim.data.balance.rebel_raid_hours - 1:
		RebelRules._tick_raid(sim.state, sim.data, raid)
	assert_int(raid.phase).is_equal(RaidState.Phase.ATTACKING)
	RebelRules._tick_raid(sim.state, sim.data, raid)
	assert_int(raid.phase).is_equal(RaidState.Phase.RETURNING)


func test_combate_troca_baixas_e_a_incursao_recua_com_metade() -> void:
	var sim := _sim()
	var raid: RaidState = _raid_at_base(sim, 16)
	var base_soldiers: int = sim.state.base.soldiers.size()
	var guard: int = 0
	while raid.phase == RaidState.Phase.ATTACKING and guard < 60:
		RebelRules._tick_raid(sim.state, sim.data, raid)
		guard += 1
	assert_int(raid.phase).is_equal(RaidState.Phase.RETURNING)
	assert_bool(raid.soldiers * 2 < 16 or raid.hours >= 48).is_true()
	assert_int(sim.state.base.soldiers.size()).is_less_equal(base_soldiers)
	assert_str(String(raid.path[-1])).is_equal("rebel_stronghold") # volta para casa


func test_volta_para_casa_e_reforca_a_guarnicao() -> void:
	var sim := _sim()
	var raid: RaidState = _raid_at_base(sim, 16)
	RebelRules._retreat(sim.state, raid)
	var garrison: int = sim.state.world.region(&"outskirts").faction_soldiers
	var alive: bool = true
	var guard: int = 0
	while alive and guard < 200:
		alive = RebelRules._tick_raid(sim.state, sim.data, raid)
		guard += 1
	assert_bool(alive).is_false()
	assert_int(sim.state.world.region(&"outskirts").faction_soldiers).is_equal(garrison + raid.soldiers)


func test_forca_muito_maior_saqueia_e_danifica() -> void:
	var sim := _sim()
	sim.state.base.soldiers.resize(2)
	var raid: RaidState = _raid_at_base(sim, 30)
	var food: float = sim.state.base.stock.amount(ResourceType.Kind.FOOD)
	sim.state.base.damage_acc = sim.data.balance.damage_per_level - 0.5
	for _i: int in 3:
		RebelRules._fight(sim.state, sim.data, raid)
	assert_float(sim.state.base.stock.amount(ResourceType.Kind.FOOD)).is_less(food)
	assert_float(sim.state.rebel_stock.amount(ResourceType.Kind.FOOD)).is_greater(0.0)
	var texts: PackedStringArray = []
	for e: GameLog.Entry in sim.state.events.entries:
		texts.append(e.text)
	assert_str("\n".join(texts)).contains("Rebeldes saquearam a base")
	assert_str("\n".join(texts)).contains("Ruptura na defesa")


func test_saque_respeita_o_teto_por_hora() -> void:
	var sim := _sim()
	sim.state.base.stock.set_amount(ResourceType.Kind.FOOD, 10000.0)
	RebelRules._loot(sim.state, sim.data, 1)
	assert_float(sim.state.rebel_stock.amount(ResourceType.Kind.FOOD)).is_equal(15.0) # min(15, 3% de 10000)


func test_salvar_no_meio_da_incursao_da_o_mesmo_resultado() -> void:
	var a := _sim()
	a.state.base.soldiers.resize(4)
	RebelRules.launch(a.state, a.data, 16)
	a.advance_hours(5)
	var parsed: Variant = JSON.parse_string(Fixtures.json(a.state.to_dict()))
	var dict: Dictionary = parsed
	var b := Simulation.new(GameState.from_dict(dict), a.data)
	assert_int(b.state.raids.size()).is_equal(1)
	a.advance_hours(60)
	b.advance_hours(60)
	assert_str(Fixtures.json(b.state.to_dict())).is_equal(Fixtures.json(a.state.to_dict()))


func test_inativos_ate_o_jogador_avistar_a_regiao() -> void:
	var sim := _sim()
	sim.state.base.soldiers.resize(2)
	var r: RegionState = sim.state.world.region(&"outskirts")
	var soldiers: int = r.faction_soldiers
	sim.advance_hours(72)
	assert_bool(RebelRules.is_awake(sim.state)).is_false()
	assert_int(r.faction_soldiers).override_failure_message("inativos não recrutam").is_equal(soldiers)
	assert_array(sim.state.raids).is_empty()
	r.knowledge = RegionState.Knowledge.SIGHTED
	sim.tick()
	assert_bool(RebelRules.is_awake(sim.state)).is_true()
	assert_int(sim.state.raid_rest_until).is_equal(sim.state.rebels_awake_hour + sim.data.balance.rebel_first_raid_days * 24)
	sim.advance_hours(sim.state.raid_rest_until - sim.state.hour - 1)
	assert_array(sim.state.raids).override_failure_message("nenhuma incursão antes do prazo").is_empty()


func test_encontram_a_base_no_dia_do_despertar() -> void:
	var sim := _sim()
	sim.state.hour = (sim.data.balance.rebel_wake_day - 1) * 24 - 1
	RebelRules.tick(sim.state, sim.data)
	assert_bool(RebelRules.is_awake(sim.state)).is_false()
	sim.state.hour += 1
	RebelRules.tick(sim.state, sim.data)
	assert_bool(RebelRules.is_awake(sim.state)).is_true()
	assert_str(sim.state.events.entries[-1].text).contains("eles nos encontraram")


func test_descansam_depois_de_cada_incursao() -> void:
	var sim := _sim()
	sim.state.rebels_awake_hour = 0
	var raid: RaidState = _raid_at_base(sim, 16)
	raid.soldiers = 0 # destruída na próxima hora
	sim.state.hour = 20 * 24 + 3
	RebelRules.tick(sim.state, sim.data)
	assert_array(sim.state.raids).is_empty()
	assert_int(sim.state.raid_rest_until).is_equal(sim.state.hour + sim.data.balance.rebel_raid_rest_days * 24)


func test_salvar_guarda_o_estado_dos_rebeldes() -> void:
	var a := _sim()
	assert_int(_round_trip(a.state).rebels_awake_hour).is_equal(-1)
	a.state.rebels_awake_hour = 100
	a.state.raid_rest_until = 220
	a.state.horde_rest_until = 300
	var b: GameState = _round_trip(a.state)
	assert_int(b.rebels_awake_hour).is_equal(100)
	assert_int(b.raid_rest_until).is_equal(220)
	assert_int(b.horde_rest_until).is_equal(300)


func _round_trip(state: GameState) -> GameState:
	var parsed: Variant = JSON.parse_string(Fixtures.json(state.to_dict()))
	var dict: Dictionary = parsed
	return GameState.from_dict(dict)
