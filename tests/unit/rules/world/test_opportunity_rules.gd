extends GdUnitTestSuite
## Oportunidades no mapa (ADR-057): surgem num local descoberto, somem no prazo e uma
## expedição de Recolher que chega a tempo as encontra.


func _sim() -> Simulation:
	var src: GameData = Fixtures.data_without_travel_events()
	var d := GameData.new()
	d.balance = src.balance.duplicate(true)
	d.scenario = src.scenario
	d.world = src.world
	d.events = src.events
	d.clues = src.clues
	for id: StringName in src.facility_ids():
		d.add_facility(src.facility(id))
	d.balance.opportunity_min_days = 3.0
	d.balance.opportunity_max_days = 5.0
	return Simulation.new(GameState.new_game(d, 1), d)


func _run_until_opportunity(sim: Simulation, limit: int = 24 * 8) -> void:
	for _i: int in limit:
		sim.tick()
		if sim.state.opportunity != null:
			return


func test_surge_em_local_descoberto_dentro_do_intervalo() -> void:
	var sim: Simulation = _sim()
	var start: int = sim.state.hour
	_run_until_opportunity(sim)
	var o: OpportunityState = sim.state.opportunity
	assert_object(o).is_not_null()
	var waited: int = sim.state.hour - start
	assert_int(waited).is_between(3 * 24 - 1, 5 * 24 + 1)
	assert_bool(o.location_id in OpportunityRules.candidates(sim.state, sim.data)).is_true()
	assert_float(o.amount).is_between(40.0, 80.0)
	assert_int(o.expires_hour - sim.state.hour).is_equal(36)
	assert_str(sim.state.events.entries[-1].text).contains("Comando Central")


func test_some_no_prazo_e_marca_a_proxima() -> void:
	var sim: Simulation = _sim()
	_run_until_opportunity(sim)
	for _i: int in 36:
		sim.tick()
	assert_object(sim.state.opportunity).is_null()
	assert_int(sim.state.next_opportunity_hour).is_greater(sim.state.hour + 3 * 24 - 2)


func test_expedicao_que_chega_a_tempo_encontra_a_carga() -> void:
	var sim: Simulation = _sim()
	_run_until_opportunity(sim)
	var o: OpportunityState = sim.state.opportunity
	o.location_id = &"avenue_fuel_station"
	o.kind = ResourceType.Kind.AMMO
	o.amount = 50.0
	var before: float = sim.state.world.location(o.location_id).stock.amount(ResourceType.Kind.AMMO)
	var e: ExpeditionState = Fixtures.launch(sim, o.location_id, 6)
	while e.phase == ExpeditionState.Phase.OUTBOUND and e.pending_event == &"":
		sim.tick()
	assert_object(sim.state.opportunity).is_null()
	var after: float = sim.state.world.location(&"avenue_fuel_station").stock.amount(ResourceType.Kind.AMMO)
	assert_float(after).is_equal_approx(before + 50.0, 0.01)


func test_save_guarda_a_oportunidade() -> void:
	var sim: Simulation = _sim()
	_run_until_opportunity(sim)
	var parsed: Dictionary = JSON.parse_string(Fixtures.json(sim.state.to_dict()))
	var loaded: GameState = GameState.from_dict(parsed)
	assert_object(loaded).is_not_null()
	assert_str(String(loaded.opportunity.location_id)).is_equal(String(sim.state.opportunity.location_id))
	assert_int(loaded.opportunity.kind).is_equal(sim.state.opportunity.kind)
	assert_int(loaded.next_opportunity_hour).is_equal(sim.state.next_opportunity_hour)
	var old: Dictionary = sim.state.to_dict()
	old.erase("opportunity")
	old.erase("next_opportunity_hour")
	var parsed_old: Dictionary = JSON.parse_string(Fixtures.json(old))
	var from_old: GameState = GameState.from_dict(parsed_old)
	assert_object(from_old).is_not_null()
	assert_object(from_old.opportunity).is_null()
