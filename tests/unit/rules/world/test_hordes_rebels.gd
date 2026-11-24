extends GdUnitTestSuite
## Hordas contra os rebeldes: alvo pela distância e luta com a guarnição.


func _awake_sim() -> Simulation:
	var sim := Fixtures.live_sim(1)
	sim.state.rebels_awake_hour = sim.state.hour
	return sim


func test_rebeldes_dormindo_toda_horda_vai_para_a_base() -> void:
	var sim := Fixtures.live_sim(1)
	var h: HordeState = HordeRules.form(sim.state, sim.data, &"residential")
	assert_bool(h.targets_base()).is_true()
	assert_str(String(h.path[-1])).is_equal(String(sim.data.world.home_location))


func test_alvo_e_o_mais_perto_pelas_rotas() -> void:
	var sim := _awake_sim()
	var rebels: StringName = RebelRules.home_region(sim.state, sim.data)
	# residencial: rebeldes a 26 h, base a 50 h; hospital: base a 17 h, rebeldes a 21 h
	var near_rebels: HordeState = HordeRules.form(sim.state, sim.data, &"residential")
	assert_str(String(near_rebels.target_region)).is_equal(String(rebels))
	assert_str(String(sim.data.world.location(near_rebels.path[-1]).region_id)).is_equal(String(rebels))
	assert_str(sim.state.events.entries[-1].text).contains("rebeldes")
	sim.state.hordes.clear()
	var near_base: HordeState = HordeRules.form(sim.state, sim.data, &"hospital")
	assert_bool(near_base.targets_base()).is_true()


func test_horda_nos_rebeldes_mata_guarnicao_e_populacao_e_poupa_a_base() -> void:
	var sim := _awake_sim()
	var rebels: StringName = RebelRules.home_region(sim.state, sim.data)
	var region: RegionState = sim.state.world.region(rebels)
	region.faction_soldiers = 10
	var soldiers: int = region.faction_soldiers
	var survivors: int = region.survivors
	var infected: float = region.infected
	var h: HordeState = HordeRules.form_toward(sim.state, sim.data, &"residential", rebels)
	h.count = 3000.0
	h.position_index = h.path.size() - 1
	h.phase = HordeState.Phase.ATTACKING
	assert_array(HordeRules.attacking(sim.state)).is_empty()
	assert_float(DefenseRules.threat(sim.state, sim.data)).is_equal(DefenseRules.front_threat(sim.state, sim.data))
	for _i: int in 12:
		HordeRules.tick(sim.state, sim.data)
	assert_float(h.count).is_less(3000.0)
	assert_int(region.faction_soldiers).is_less(soldiers)
	assert_int(region.survivors).is_less(survivors)
	assert_int(h.rebels_killed).is_equal(soldiers - region.faction_soldiers)
	assert_float(region.infected - infected).is_equal(float(h.survivors_lost))


func test_fim_do_ataque_aos_rebeldes_resume_as_baixas() -> void:
	var sim := _awake_sim()
	var rebels: StringName = RebelRules.home_region(sim.state, sim.data)
	var h: HordeState = HordeRules.form_toward(sim.state, sim.data, &"residential", rebels)
	h.count = 3000.0
	h.position_index = h.path.size() - 1
	h.phase = HordeState.Phase.ATTACKING
	h.hours = sim.data.balance.horde_attack_hours
	HordeRules.tick(sim.state, sim.data)
	assert_array(sim.state.hordes).is_empty()
	assert_str(sim.state.events.entries[-1].text).contains("rebeldes").contains("soldado")


func test_alvo_sobrevive_ao_save() -> void:
	var sim := _awake_sim()
	var rebels: StringName = RebelRules.home_region(sim.state, sim.data)
	var h: HordeState = HordeRules.form_toward(sim.state, sim.data, &"residential", rebels)
	h.rebels_killed = 3
	h.soldier_loss_acc = 0.5
	var copy: HordeState = HordeState.from_dict(h.to_dict())
	assert_str(String(copy.target_region)).is_equal(String(rebels))
	assert_int(copy.rebels_killed).is_equal(3)
	assert_float(copy.soldier_loss_acc).is_equal(0.5)
	var old: Dictionary = h.to_dict()
	old.erase("target_region")
	assert_bool(HordeState.from_dict(old).targets_base()).override_failure_message("save antigo mira a base").is_true()
