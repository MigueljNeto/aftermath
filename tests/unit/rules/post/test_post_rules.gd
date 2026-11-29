extends GdUnitTestSuite
## Ocupação de locais com o grupo do herói (ADR-066).

static var _city_data: GameData


func _sim() -> Simulation:
	if _city_data == null:
		_city_data = CityWorld.data_for(7)[0]
		_city_data.balance = Fixtures.data().balance
	var state: GameState = GameState.new_game(_city_data, 3)
	state.city_seed = 7
	state.base.heroes.append(&"commander")
	return Simulation.new(state, _city_data)


## Grupo parado num supermercado que acabou de limpar.
func _cleared(sim: Simulation, soldiers: int = 6) -> StringName:
	var ids: Array[int] = []
	for s: SoldierState in sim.state.base.soldiers.slice(0, soldiers):
		ids.append(s.id)
	assert_str(sim.apply(LaunchPartyCommand.new(&"commander", ids, ResourceBag.of(40, 0, 5, 0, 10)))).is_empty()
	for l: LocationDefinition in sim.data.world.locations:
		if l.type_id == &"supermarket":
			sim.state.party.tile = Vector2(CityPaths.nearest_road(sim.data.city, l.position)) + Vector2(0.5, 0.5)
			sim.state.party.cleared_location = l.id
			return l.id
	return &""


func _ids(list: Array[SoldierState], n: int) -> Array[int]:
	var out: Array[int] = []
	for s: SoldierState in list.slice(0, n):
		out.append(s.id)
	return out


func test_ocupar_exige_vitoria_guarnicao_minima_e_limite() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _cleared(sim)
	var p: PartyState = sim.state.party
	assert_str(sim.apply(OccupyLocationCommand.new(id, _ids(p.members, 2), ResourceBag.new()))).is_not_empty()
	p.cleared_location = &""
	assert_str(sim.apply(OccupyLocationCommand.new(id, _ids(p.members, 3), ResourceBag.new()))).is_not_empty()
	p.cleared_location = id
	assert_str(sim.apply(OccupyLocationCommand.new(id, _ids(p.members, 3), ResourceBag.of(20, 0, 0, 0, 0)))).is_empty()
	var post: PostState = PostRules.post_at(sim.state, id)
	assert_int(post.garrison.size()).is_equal(3)
	assert_int(p.members.size()).is_equal(3)
	assert_float(post.stock.amount(ResourceType.Kind.FOOD)).is_equal_approx(20.0, 0.001)
	assert_int(PostRules.limit(sim.state)).is_equal(1 + sim.state.base.facility_level(&"logistics"))


func test_civis_produzem_e_todos_comem_do_posto() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _cleared(sim)
	sim.apply(OccupyLocationCommand.new(id, _ids(sim.state.party.members, 3), ResourceBag.of(10, 0, 0, 0, 0)))
	var post: PostState = PostRules.post_at(sim.state, id)
	post.civilians = 10
	var b: BalanceConfig = sim.data.balance
	var expected: float = 10.0 + (10 * 0.5 - PostRules.daily_food(post, b))
	for _i: int in 24:
		PostRules.tick(sim.state, sim.data)
	assert_float(post.stock.amount(ResourceType.Kind.FOOD)).is_equal_approx(expected, 0.01)


func test_fome_no_posto_e_abandono_sem_guarnicao() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _cleared(sim)
	sim.apply(OccupyLocationCommand.new(id, _ids(sim.state.party.members, 3), ResourceBag.new()))
	var post: PostState = PostRules.post_at(sim.state, id)
	post.civilians = 4
	var population: int = sim.state.base.population
	var p: PartyState = sim.state.party
	assert_str(sim.apply(TransferPostCommand.new(id, [], _ids(post.garrison, 1), ResourceBag.new(), ResourceBag.new()))).is_not_empty()
	assert_str(sim.apply(TransferPostCommand.new(id, [], _ids(post.garrison, 3), ResourceBag.new(), ResourceBag.new()))).is_empty()
	assert_object(PostRules.post_at(sim.state, id)).is_null()
	assert_int(sim.state.base.population).is_equal(population + 4)
	assert_int(p.members.size()).is_equal(6)


func test_save_guarda_postos() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _cleared(sim)
	sim.apply(OccupyLocationCommand.new(id, _ids(sim.state.party.members, 3), ResourceBag.of(5, 0, 0, 0, 0)))
	PostRules.post_at(sim.state, id).civilians = 7
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(sim.state.to_dict()))
	var copy: GameState = GameState.from_dict(parsed)
	var post: PostState = PostRules.post_at(copy, id)
	assert_int(post.garrison.size()).is_equal(3)
	assert_int(post.civilians).is_equal(7)
	assert_float(post.stock.amount(ResourceType.Kind.FOOD)).is_equal_approx(5.0, 0.001)


func _post(sim: Simulation) -> PostState:
	var id: StringName = _cleared(sim)
	sim.apply(OccupyLocationCommand.new(id, _ids(sim.state.party.members, 3), ResourceBag.new()))
	sim.apply(ReturnPartyCommand.new())
	sim.state.party = null
	return PostRules.post_at(sim.state, id)


func test_comboio_sai_no_intervalo_com_escolta_civis_e_comida() -> void:
	var sim: Simulation = _sim()
	var post: PostState = _post(sim)
	sim.state.base.stock.set_amount(ResourceType.Kind.FOOD, 400.0)
	post.next_convoy_hour = sim.state.hour
	ConvoyRules.tick(sim.state, sim.data)
	var e: ExpeditionState = ConvoyRules.active_for(sim.state, post.location_id)
	assert_object(e).is_not_null()
	assert_int(e.members.size()).is_equal(sim.data.balance.convoy_escort)
	assert_int(e.convoy_civilians).is_between(0, 10)
	assert_float(e.cargo.amount(ResourceType.Kind.FOOD)).is_greater_equal(0.0)
	assert_int(post.next_convoy_hour).is_equal(sim.state.hour + 72)


func test_chegada_entrega_sobe_nivel_e_recolhe_producao() -> void:
	var sim: Simulation = _sim()
	var post: PostState = _post(sim)
	post.upgrade_requested = true
	post.stock = ResourceBag.of(100, 0, 0, 0, 0)
	var e := ExpeditionState.new()
	e.objective = ExpeditionState.Objective.CONVOY
	e.destination = post.location_id
	e.convoy_civilians = 5
	e.cargo = ResourceBag.of(0, 60, 0, 0, 0)
	ConvoyRules.arrive(EffectContext.make(sim.state, sim.data, e))
	assert_int(post.level).is_equal(2)
	assert_int(post.civilians).is_equal(5)
	var reserve: float = PostRules.daily_food(post, sim.data.balance) * 3.0
	assert_float(post.stock.amount(ResourceType.Kind.FOOD)).is_between(reserve - 1.0, reserve + 1.0)
	assert_float(e.cargo.amount(ResourceType.Kind.FOOD)).is_greater(0.0)


func test_grupo_perto_escolta_o_comboio() -> void:
	var sim: Simulation = _sim()
	var post: PostState = _post(sim)
	post.next_convoy_hour = sim.state.hour
	ConvoyRules.tick(sim.state, sim.data)
	var e: ExpeditionState = ConvoyRules.active_for(sim.state, post.location_id)
	var ids: Array[int] = []
	for s: SoldierState in sim.state.base.soldiers.slice(0, 2):
		ids.append(s.id)
	sim.state.base.heroes.append(&"commander")
	sim.apply(LaunchPartyCommand.new(&"commander", ids, ResourceBag.new()))
	sim.state.party.tile = PartyRules.expedition_tile(e, sim.data)
	assert_bool(PartyRules.escorting(sim.state, sim.data, e)).is_true()
	sim.state.party.tile += Vector2(20, 0)
	assert_bool(PartyRules.escorting(sim.state, sim.data, e)).is_false()


func _attacker(sim: Simulation, post: PostState, count: float) -> HordeState:
	var h := HordeState.new()
	h.id = 7
	h.count = count
	h.target = count
	h.phase = HordeState.Phase.ATTACKING
	h.path = [post.location_id]
	h.origin_region = sim.data.world.location(post.location_id).region_id
	h.target_post = post.location_id
	sim.state.hordes.append(h)
	return h


func test_horda_mira_o_posto_mais_perto_que_a_base() -> void:
	var sim: Simulation = _sim()
	var post: PostState = _post(sim)
	var region: StringName = sim.data.world.location(post.location_id).region_id
	var found: bool = false
	for def: RegionDefinition in sim.data.world.regions:
		if def.id == region:
			continue
		var target: StringName = HordeRules.nearest_post(sim.state, sim.data, def.id, &"")
		found = found or target == post.location_id
	assert_bool(found).is_true()


func test_horda_grande_derruba_o_posto_e_se_espalha() -> void:
	var sim: Simulation = _sim()
	var post: PostState = _post(sim)
	post.civilians = 10
	_attacker(sim, post, 400.0)
	for _i: int in 24:
		HordeRules.tick(sim.state, sim.data)
		if PostRules.post_at(sim.state, post.location_id) == null:
			break
	assert_object(PostRules.post_at(sim.state, post.location_id)).is_null()
	assert_bool(sim.state.hordes.is_empty()).is_true()


func test_ataque_a_posto_nao_conta_como_ataque_a_base() -> void:
	var sim: Simulation = _sim()
	var post: PostState = _post(sim)
	_attacker(sim, post, 50.0)
	var r := RaidState.new()
	r.phase = RaidState.Phase.ATTACKING
	r.target_post = post.location_id
	r.soldiers = 5
	r.path = [post.location_id]
	sim.state.raids.append(r)
	assert_bool(HordeRules.attacking(sim.state).is_empty()).is_true()
	assert_bool(r.attacks_base()).is_false()


func test_grupo_perto_e_chamado_a_defender_e_guarnicao_entra_na_batalha() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _cleared(sim)
	sim.apply(OccupyLocationCommand.new(id, _ids(sim.state.party.members, 3), ResourceBag.new()))
	var post: PostState = PostRules.post_at(sim.state, id)
	var h: HordeState = _attacker(sim, post, 60.0)
	PostDefense.offer(sim.state, sim.data, &"post_horde", h.id, id)
	assert_str(String(sim.state.party.contact_kind)).is_equal("post_horde")
	assert_str(sim.apply(ResolveContactCommand.new(true))).is_empty()
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.HORDE, h.id, &"", &"", id)
	var garrison: int = 0
	for u: BattleUnit in battle.player_units():
		garrison += 1 if u.garrison else 0
	assert_int(garrison).is_equal(3)
	for u: BattleUnit in battle.units:
		if u.garrison:
			u.dead = true
			break
	battle.outcome = BattleState.Outcome.RETREAT
	assert_str(sim.apply(FinishBattleCommand.new(battle))).is_empty()
	assert_int(PostRules.post_at(sim.state, id).garrison.size()).is_equal(2)


func test_grupo_longe_nao_e_chamado() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _cleared(sim)
	sim.apply(OccupyLocationCommand.new(id, _ids(sim.state.party.members, 3), ResourceBag.new()))
	sim.state.party.tile += Vector2(30, 0)
	PostDefense.offer(sim.state, sim.data, &"post_horde", 1, id)
	assert_bool(sim.state.party.has_contact()).is_false()
