extends GdUnitTestSuite
## Defesa da base, hordas, dano e derrota.


func _sim() -> Simulation:
	return Fixtures.live_sim(1)


func _quiet(sim: Simulation) -> void:
	# Sem deriva nem contágio: só o que o teste mede.
	for def: RegionDefinition in sim.data.world.regions:
		sim.state.world.region(def.id).infected = 0.0
		sim.state.world.region(def.id).survivors = 0


func test_hospital_tem_a_maior_concentracao_no_inicio() -> void:
	var sim := _sim()
	# concentração de 12 × 12 tiles: 6604 × 144 / (40 × 46) × pico (2,5) ≥ 450
	var peak: float = sim.data.balance.horde_cluster_peak
	assert_float(HordeRules.cluster(&"hospital", sim.state, sim.data)).is_equal_approx(6604.0 * 144.0 / 1840.0 * peak, 0.01)
	assert_str(String(HordeRules.best_source(sim.state, sim.data))).override_failure_message(
			"regiões não descobertas não formam hordas").is_equal("")
	_sight_all(sim)
	assert_str(String(HordeRules.best_source(sim.state, sim.data))).is_equal("hospital")


func _sight_all(sim: Simulation) -> void:
	for def: RegionDefinition in sim.data.world.regions:
		var r: RegionState = sim.state.world.region(def.id)
		r.knowledge = maxi(r.knowledge, RegionState.Knowledge.SIGHTED) as RegionState.Knowledge


func test_nada_de_horda_antes_do_dia_3() -> void:
	var sim := _sim()
	# antes da carência (dia 3) não há sorteio nem horda
	assert_object(HordeRules.try_form(sim.state, sim.data)).is_null()


func test_horda_se_forma_marcha_e_ataca_a_base() -> void:
	var sim := _sim()
	var hospital: RegionState = sim.state.world.region(&"hospital")
	var before: float = hospital.infected
	var h: HordeState = HordeRules.form(sim.state, sim.data, &"hospital")
	assert_object(h).is_not_null()
	var peak: float = sim.data.balance.horde_cluster_peak
	var target: float = 6604.0 * 144.0 / 1840.0 * peak * 0.6 # 60% da concentração
	assert_float(h.target).is_equal_approx(target, 0.01)
	assert_float(h.count).is_equal(0.0) # cresce durante a reunião
	assert_str(String(h.path[-1])).is_equal(String(sim.data.world.home_location))
	assert_str(sim.state.events.entries[-1].text).contains("começa a se reunir")
	var eta: float = HordeRules.hours_to_base(h, sim.data)
	assert_float(eta).is_greater(float(sim.data.balance.horde_forming_hours))
	var guard: int = 0
	while h.phase != HordeState.Phase.ATTACKING and guard < 400:
		HordeRules._move(sim.state, sim.data, h)
		guard += 1
		if guard == sim.data.balance.horde_forming_hours:
			assert_float(h.count).is_equal_approx(target, 0.01)
			assert_float(hospital.infected).is_equal_approx(before - target, 0.01)
	assert_int(h.phase).is_equal(HordeState.Phase.ATTACKING)
	assert_int(guard).is_equal(ceili(eta))
	assert_str(sim.state.events.entries[-1].text).is_equal("A horda chegou e ataca a base!")


func test_defesa_abate_gasta_municao_e_mata_soldados_com_excedente() -> void:
	var sim := _sim()
	_quiet(sim)
	var horde := HordeState.new()
	horde.id = 99
	horde.count = 300.0
	horde.phase = HordeState.Phase.ATTACKING
	horde.origin_region = &"hospital"
	horde.path = [sim.data.world.home_location]
	sim.state.hordes.append(horde)
	var base: BaseState = sim.state.base
	var f: float = DefenseRules.force(sim.state, sim.data)
	var ammo: float = base.stock.amount(ResourceType.Kind.AMMO)
	base.stock.set_amount(ResourceType.Kind.MEDICINE, 0.0) # sem atendimento
	var soldiers: int = base.soldiers.size()
	for _i: int in 10:
		DefenseRules.tick(sim.state, sim.data)
	assert_float(horde.count).is_less(300.0)
	assert_float(base.stock.amount(ResourceType.Kind.AMMO)).is_less(ammo)
	# excedente (300 − força) × 0,002 × (1 − 0,5 × treino) ≈ 0,4 por hora: em 10 h morrem alguns
	assert_int(base.soldiers.size()).is_less(soldiers)
	assert_float(f).is_greater(0.0)


func test_ruptura_danifica_instalacao_e_derrota_quando_quartel_e_abrigo_caem() -> void:
	var sim := _sim()
	_quiet(sim)
	var horde := HordeState.new()
	horde.id = 1
	horde.count = 5000.0 # bem acima de 3 × a força
	horde.phase = HordeState.Phase.ATTACKING
	horde.origin_region = &"hospital"
	horde.path = [sim.data.world.home_location]
	sim.state.hordes.append(horde)
	var levels_before: int = 0
	for f: FacilityState in sim.state.base.facilities:
		levels_before += f.level
	sim.state.base.damage_acc = sim.data.balance.damage_per_level - 0.001
	DefenseRules.tick(sim.state, sim.data)
	var levels_after: int = 0
	for f: FacilityState in sim.state.base.facilities:
		levels_after += f.level
	assert_int(levels_after).is_equal(levels_before - 1)
	var texts: PackedStringArray = []
	for e: GameLog.Entry in sim.state.events.entries:
		texts.append(e.text)
	assert_str("\n".join(texts)).contains("Ruptura na defesa")
	sim.state.base.facility(&"barracks").level = 0
	sim.state.base.facility(&"shelter").level = 0
	assert_bool(DefenseRules.is_defeated(sim.state)).is_true()


func test_base_perdida_para_a_simulacao() -> void:
	var sim := _sim()
	sim.state.base.facility(&"barracks").level = 0
	sim.state.base.facility(&"shelter").level = 0
	var fired: Array[bool] = []
	sim.defeated.connect(func() -> void: fired.append(true))
	sim.tick()
	assert_bool(sim.state.defeated).is_true()
	assert_array(fired).has_size(1)
	var hour: int = sim.state.hour
	sim.tick()
	assert_int(sim.state.hour).is_equal(hour)


func test_horda_pequena_se_dispersa_e_devolve_os_infectados() -> void:
	var sim := _sim()
	_quiet(sim)
	var horde := HordeState.new()
	horde.id = 1
	horde.count = 20.0
	horde.phase = HordeState.Phase.MARCHING
	horde.origin_region = &"hospital"
	horde.path = [sim.data.world.home_location]
	sim.state.hordes.append(horde)
	HordeRules.tick(sim.state, sim.data)
	assert_array(sim.state.hordes).is_empty()
	assert_float(sim.state.world.region(&"military").infected).is_equal_approx(20.0, 0.001)


func test_salvar_com_horda_no_caminho_da_o_mesmo_resultado() -> void:
	var a := _sim()
	HordeRules.form(a.state, a.data, &"hospital")
	a.advance_hours(10)
	var parsed: Variant = JSON.parse_string(Fixtures.json(a.state.to_dict()))
	var dict: Dictionary = parsed
	var b := Simulation.new(GameState.from_dict(dict), a.data)
	assert_int(b.state.hordes.size()).is_equal(1)
	a.advance_hours(60)
	b.advance_hours(60)
	assert_str(Fixtures.json(b.state.to_dict())).is_equal(Fixtures.json(a.state.to_dict()))


func test_uma_horda_por_vez_e_descanso_depois_que_termina() -> void:
	var d: GameData = Fixtures.live_copy()
	d.balance.horde_daily_chance = 1.0
	var b: BalanceConfig = d.balance
	var sim := Simulation.new(GameState.new_game(d, 1), d)
	_sight_all(sim)
	sim.state.hour = b.horde_grace_days * 24 + 6
	var h: HordeState = HordeRules.try_form(sim.state, sim.data)
	assert_object(h).is_not_null()
	assert_object(HordeRules.try_form(sim.state, sim.data)).override_failure_message("uma por vez").is_null()
	h.phase = HordeState.Phase.MARCHING
	h.count = 1.0
	HordeRules.tick(sim.state, sim.data) # pequena demais: dispersa
	assert_array(sim.state.hordes).is_empty()
	assert_int(sim.state.horde_rest_until).is_equal(sim.state.hour + b.horde_rest_days * 24)
	assert_object(HordeRules.try_form(sim.state, sim.data)).override_failure_message("descanso").is_null()
	sim.state.hour = sim.state.horde_rest_until
	assert_object(HordeRules.try_form(sim.state, sim.data)).is_not_null()


func test_horda_que_ataca_desiste_e_volta_para_a_origem() -> void:
	var sim := _sim()
	_quiet(sim)
	var horde := HordeState.new()
	horde.id = 1
	horde.count = 400.0
	horde.target = 400.0
	horde.phase = HordeState.Phase.ATTACKING
	horde.origin_region = &"hospital"
	horde.path = [sim.data.world.home_location]
	sim.state.hordes.append(horde)
	for _i: int in sim.data.balance.horde_attack_hours:
		HordeRules.tick(sim.state, sim.data)
	assert_array(sim.state.hordes).has_size(1)
	HordeRules.tick(sim.state, sim.data)
	assert_array(sim.state.hordes).is_empty()
	assert_float(sim.state.world.region(&"hospital").infected).is_equal_approx(400.0, 0.001)
	assert_str(sim.state.events.entries[-1].text).contains("desistiu do ataque")


func test_expedicao_combate_a_horda_que_se_reune_e_a_enfraquece() -> void:
	var d: GameData = Fixtures.live_copy()
	d.balance.travel_event_chance = [0.0, 0.0, 0.0, 0.0]
	var sim := Simulation.new(GameState.new_game(d, 1), d)
	_quiet(sim)
	sim.state.base.stock = ResourceBag.of(900, 900, 900, 900, 900)
	var h: HordeState = HordeRules.form(sim.state, sim.data, &"hospital")
	h.target = 300.0
	sim.state.world.region(&"hospital").infected = 300.0
	var dest: StringName = h.path[0]
	DiscoveryRules.reveal_all(sim.data.world, sim.state.world)
	var ids: Array[int] = []
	for s: SoldierState in sim.state.base.soldiers.slice(0, 12):
		ids.append(s.id)
	var cmd := LaunchExpeditionCommand.new(dest, ExpeditionState.Objective.STRIKE, ids, ResourceBag.of(50, 0, 50, 50, 20))
	assert_str(cmd.validate(sim.state, sim.data)).is_equal("")
	assert_str(LaunchExpeditionCommand.new(&"central_supermarket", ExpeditionState.Objective.STRIKE, ids,
			ResourceBag.new()).validate(sim.state, sim.data)).is_equal(LaunchExpeditionCommand.ERR_NO_HORDE)
	cmd.apply(sim.state, sim.data)
	var e: ExpeditionState = sim.state.expeditions[0]
	var guard: int = 0
	while e.is_active() and guard < 200:
		sim.tick()
		guard += 1
	assert_float(e.strike_kills).is_greater(0.0)
	assert_float(h.target).is_less(300.0)
