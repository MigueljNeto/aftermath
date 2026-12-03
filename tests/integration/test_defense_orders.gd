extends GdUnitTestSuite
## Ordens de defesa (ADR-057): só durante um ataque, mudam força, munição, produção,
## contágio e mortes de civis, gastam combustível à noite e se desligam no fim do ataque.


func _attack(sim: Simulation, count: float = 400.0) -> HordeState:
	var h: HordeState = HordeRules.form(sim.state, sim.data, &"hospital")
	h.count = count
	h.target = count
	h.position_index = h.path.size() - 1
	h.phase = HordeState.Phase.ATTACKING
	return h


func _at_hour(sim: Simulation, hour_of_day: int) -> void:
	sim.state.hour = (sim.state.hour / 24 + 1) * 24 + hour_of_day


func test_ordem_so_durante_ataque() -> void:
	var sim: Simulation = Fixtures.live_sim()
	assert_str(sim.apply(SetDefenseOrderCommand.new(&"focus_fire", true))).is_not_empty()
	_attack(sim)
	assert_str(sim.apply(SetDefenseOrderCommand.new(&"focus_fire", true))).is_empty()
	assert_bool(sim.state.base.focus_fire).is_true()


func test_fogo_concentrado_mais_forca_e_municao() -> void:
	var sim: Simulation = Fixtures.live_sim()
	_at_hour(sim, 12)
	_attack(sim)
	var b: BalanceConfig = sim.data.balance
	var plain: float = DefenseRules.force(sim.state, sim.data)
	sim.apply(SetDefenseOrderCommand.new(&"focus_fire", true))
	assert_float(DefenseRules.force(sim.state, sim.data)).is_equal_approx(plain * b.focus_fire_force, 1e-4)
	assert_float(DefenseRules.ammo_multiplier(sim.state, sim.data)).is_equal(b.focus_fire_ammo)


func test_noite_sem_holofotes_perde_forca_e_holofotes_gastam_combustivel() -> void:
	var sim: Simulation = Fixtures.live_sim()
	_attack(sim)
	_at_hour(sim, 12)
	var day: float = DefenseRules.force(sim.state, sim.data)
	_at_hour(sim, 22)
	var b: BalanceConfig = sim.data.balance
	assert_float(DefenseRules.force(sim.state, sim.data)).is_equal_approx(day * b.night_force, 1e-4)
	sim.apply(SetDefenseOrderCommand.new(&"floodlights", true))
	assert_float(DefenseRules.force(sim.state, sim.data)).is_equal_approx(day, 1e-4)
	var fuel: float = sim.state.base.stock.amount(ResourceType.Kind.FUEL)
	DefenseRules.tick_orders(sim.state, sim.data)
	assert_float(sim.state.base.stock.amount(ResourceType.Kind.FUEL)).is_equal_approx(fuel - b.floodlight_fuel_per_hour, 1e-4)


func test_ruptura_mata_civis_fora_do_abrigo() -> void:
	var sim: Simulation = Fixtures.live_sim()
	_attack(sim)
	var pop: int = sim.state.base.population
	DefenseRules.add_damage(sim.state, sim.data, sim.data.balance.damage_per_level)
	var dead: int = pop - sim.state.base.population
	assert_int(dead).is_equal(roundi(pop * sim.data.balance.breach_civilian_loss))
	sim.apply(SetDefenseOrderCommand.new(&"shelter_civilians", true))
	pop = sim.state.base.population
	DefenseRules.add_damage(sim.state, sim.data, sim.data.balance.damage_per_level)
	assert_int(sim.state.base.population).is_equal(pop)


func test_civis_recolhidos_param_producao_e_contagio() -> void:
	var sim: Simulation = Fixtures.live_sim()
	_attack(sim)
	sim.apply(SetDefenseOrderCommand.new(&"shelter_civilians", true))
	var made: ResourceBag = BaseQueries.production(sim.state.base, sim.data)
	for kind: ResourceType.Kind in ResourceType.all():
		assert_float(made.amount(kind)).is_equal(0.0)
	assert_float(InfectionRules.contagion_per_day(sim.state, sim.data)).is_equal(0.0)


func test_fim_do_ataque_desliga_as_ordens() -> void:
	var sim: Simulation = Fixtures.live_sim()
	_attack(sim)
	sim.apply(SetDefenseOrderCommand.new(&"focus_fire", true))
	sim.apply(SetDefenseOrderCommand.new(&"shelter_civilians", true))
	sim.state.hordes.clear()
	DefenseRules.tick_orders(sim.state, sim.data)
	assert_bool(sim.state.base.focus_fire).is_false()
	assert_bool(sim.state.base.shelter_civilians).is_false()
	assert_float(DefenseRules.force(sim.state, sim.data)).is_greater(0.0)


func test_faixa_aparece_no_ataque_e_liga_ordem() -> void:
	var main: Node = auto_free(Fixtures.main_scene())
	add_child(main)
	var session: GameSession = main.get_node("GameSession")
	var banner: DefenseBanner = main.find_child("DefenseBanner", true, false)
	banner.refresh()
	assert_bool(banner.visible).is_false()
	_attack(session.simulation)
	banner.refresh()
	assert_bool(banner.visible).is_true()
	banner.button(&"focus_fire").button_pressed = true
	assert_bool(session.state().base.focus_fire).is_true()
	assert_str(banner.status_text()).contains("ATAQUE")


func test_cartao_avisa_quem_vem_e_reforca_o_lado() -> void:
	var main: Node = auto_free(Fixtures.main_scene())
	add_child(main)
	var session: GameSession = main.get_node("GameSession")
	var banner: DefenseBanner = main.find_child("DefenseBanner", true, false)
	SectorRules.update(session.state(), session.data)
	var h := HordeState.new()
	h.id = 3
	h.count = 400.0
	h.phase = HordeState.Phase.MARCHING
	h.origin_region = &"hospital"
	h.path = [session.data.world.home_location]
	session.state().hordes.append(h)
	banner.refresh()
	assert_bool(banner.visible).is_true()
	assert_str(banner.status_text()).contains("A CAMINHO")
	assert_str(banner.side_threat_text(BaseLayout.Side.EAST)).contains("horda")
	assert_bool(banner.button(&"focus_fire").is_visible_in_tree()).is_false()
	var east: int = SectorRules.counts(session.state().base)[BaseLayout.Side.EAST]
	assert_str(banner.reinforce_side(BaseLayout.Side.EAST)).is_empty()
	assert_int(SectorRules.counts(session.state().base)[BaseLayout.Side.EAST]).is_equal(east + session.data.balance.sector_move_step)
	assert_bool(session.state().base.sector_auto).is_false()


func test_acao_escolhe_o_lado_e_entra_em_recarga() -> void:
	var main: Node = auto_free(Fixtures.main_scene())
	add_child(main)
	var session: GameSession = main.get_node("GameSession")
	var banner: DefenseBanner = main.find_child("DefenseBanner", true, false)
	SectorRules.update(session.state(), session.data)
	var h := HordeState.new()
	h.id = 8
	h.count = 600.0
	h.phase = HordeState.Phase.ATTACKING
	h.origin_region = &"hospital"
	h.path = [session.data.world.home_location]
	session.state().hordes.append(h)
	banner.refresh()
	var east: int = BaseLayout.Side.EAST
	var moved_before: int = SectorRules.counts(session.state().base)[east]
	assert_str(banner.press_action(DefenseActions.MORTAR)).is_empty()
	assert_bool(banner.action_button(DefenseActions.MORTAR).button_pressed).is_true()
	assert_str(banner.press_side(east)).is_empty()
	assert_int(SectorRules.counts(session.state().base)[east]).is_equal(moved_before) # não reforçou
	assert_float(h.count).is_less(600.0)
	assert_str(banner.action_button(DefenseActions.MORTAR).text).contains(" h")
	assert_str(banner.press_action(DefenseActions.AID)).is_empty()
	assert_bool(DefenseActions.hours_left(session.state(), DefenseActions.AID) > 0).is_true()
