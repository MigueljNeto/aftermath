extends GdUnitTestSuite
## Batalha tática (ADR-064) e contato do grupo do herói.

static var _city_data: GameData


func _sim() -> Simulation:
	if _city_data == null:
		_city_data = CityWorld.data_for(7)[0]
		_city_data.balance = Fixtures.data().balance
	var state: GameState = GameState.new_game(_city_data, 3)
	state.city_seed = 7
	state.base.heroes.append(&"commander")
	return Simulation.new(state, _city_data)


func _out(sim: Simulation, soldiers: int = 4, ammo: float = 10.0) -> void:
	var ids: Array[int] = []
	for s: SoldierState in sim.state.base.soldiers.slice(0, soldiers):
		ids.append(s.id)
	assert_str(sim.apply(LaunchPartyCommand.new(&"commander", ids, ResourceBag.of(20, 0, 5, 0, ammo)))).is_empty()


func _horde(sim: Simulation, count: float) -> HordeState:
	var h := HordeState.new()
	h.id = 1
	h.count = count
	h.target = count
	h.path = [sim.data.world.home_location]
	h.origin_region = sim.data.world.location(sim.data.world.home_location).region_id
	sim.state.hordes.append(h)
	return h


func _run(battle: BattleState, data: GameData, seconds: float) -> void:
	for _i: int in roundi(seconds / BattleState.STEP):
		if battle.is_over():
			return
		BattleRules.step(battle, data)


func test_contato_com_horda_pausa_e_pede_decisao() -> void:
	var sim: Simulation = _sim()
	_out(sim)
	var h: HordeState = _horde(sim, 100)
	h.phase = HordeState.Phase.FORMING
	sim.state.party.tile = PartyRules.horde_tile(h, sim.data) + Vector2(1, 0)
	var asked: Array[bool] = [false]
	sim.contact_required.connect(func() -> void: asked[0] = true)
	sim.tick()
	assert_bool(asked[0]).is_true()
	assert_str(String(sim.state.party.contact_kind)).is_equal("horde")
	assert_bool(sim.has_pending_decision()).is_true()


func test_recuar_volta_pelo_caminho_feito() -> void:
	var sim: Simulation = _sim()
	_out(sim)
	var p: PartyState = sim.state.party
	p.trail = PackedVector2Array([Vector2(1, 1), Vector2(2, 1), Vector2(3, 1)])
	p.contact_kind = &"horde"
	assert_str(sim.apply(ResolveContactCommand.new(false))).is_empty()
	assert_bool(p.has_contact()).is_false()
	assert_bool(p.is_moving()).is_true()
	assert_bool(sim.has_pending_decision()).is_false()


func test_grupo_monta_no_recorte_e_horda_entra_em_ondas() -> void:
	var sim: Simulation = _sim()
	_out(sim, 4)
	_horde(sim, 100)
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.HORDE, 1, &"")
	assert_int(battle.player_units().size()).is_equal(5)
	for u: BattleUnit in battle.player_units():
		assert_bool(battle.walkable(Vector2i(floori(u.pos.x), floori(u.pos.y)))).is_true()
	assert_int(battle.pool).is_equal(100)
	BattleRules.step(battle, sim.data)
	assert_int(battle.enemy_units().size()).is_equal(sim.data.balance.battle_wave_size)
	assert_int(battle.pool).is_equal(100 - sim.data.balance.battle_wave_size)


func test_soldiers_atiram_gastam_municao_e_abatem() -> void:
	var sim: Simulation = _sim()
	_out(sim, 10, 50.0)
	_horde(sim, 15)
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.HORDE, 1, &"")
	_run(battle, sim.data, 120.0)
	assert_int(battle.kills).is_greater(0)
	assert_float(battle.ammo_used).is_greater(0.0)
	assert_bool(battle.is_over()).is_true()


func test_recuo_tira_o_grupo_pela_borda() -> void:
	var sim: Simulation = _sim()
	_out(sim, 2)
	_horde(sim, 500)
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.HORDE, 1, &"")
	var ids: Array[int] = []
	for u: BattleUnit in battle.player_units():
		ids.append(u.id)
	BattleRules.order_retreat(battle, ids)
	_run(battle, sim.data, 60.0)
	assert_bool(battle.is_over()).is_true()
	assert_int(battle.outcome).is_not_equal(BattleState.Outcome.VICTORY)


func test_resultado_tira_mortos_abates_da_horda_e_derruba_o_heroi() -> void:
	var sim: Simulation = _sim()
	_out(sim, 3)
	var h: HordeState = _horde(sim, 50)
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.HORDE, 1, &"")
	var soldier: BattleUnit = null
	for u: BattleUnit in battle.units:
		if u.kind == BattleUnit.Kind.SOLDIER and soldier == null:
			soldier = u
			u.dead = true
		elif u.kind == BattleUnit.Kind.HERO:
			u.dead = true
			battle.hero_fallen = true
			battle.hero_fallen_at = u.pos
	battle.kills = 20
	battle.outcome = BattleState.Outcome.RETREAT
	assert_str(sim.apply(FinishBattleCommand.new(battle))).is_empty()
	assert_float(h.count).is_equal_approx(30.0, 0.001)
	assert_str(String(sim.state.fallen_hero)).is_equal("commander")
	var p: PartyState = sim.state.party
	assert_int(p.members.size()).is_equal(2)
	assert_str(String(p.hero)).is_empty()
	assert_bool(p.returning).is_true()


func test_heroi_caido_resgatado_ou_morre_no_prazo() -> void:
	var sim: Simulation = _sim()
	sim.state.base.heroes.clear()
	sim.state.fallen_hero = &"commander"
	sim.state.fallen_until = sim.state.hour + 2
	var home: Vector2i = PartyRules.home_tile(sim.data)
	sim.state.fallen_tile = Vector2(home) + Vector2(0.5, 0.5)
	var ids: Array[int] = [sim.state.base.soldiers[0].id]
	assert_str(sim.apply(LaunchPartyCommand.new(&"", ids, ResourceBag.of(5, 0, 0, 0, 0)))).is_empty()
	var road: Vector2i = home
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if sim.data.city.is_road(home.x + d.x, home.y + d.y):
			road = home + d
			break
	sim.apply(MovePartyCommand.new(road))
	sim.tick()
	sim.apply(MovePartyCommand.new(home))
	sim.tick()
	assert_str(String(sim.state.party.hero)).is_equal("commander")
	var other: Simulation = _sim()
	other.state.base.heroes.clear()
	other.state.fallen_hero = &"commander"
	other.state.fallen_until = other.state.hour + 2
	other.advance_hours(2)
	assert_str(String(other.state.fallen_hero)).is_empty()


func test_save_guarda_contato_e_heroi_caido() -> void:
	var sim: Simulation = _sim()
	_out(sim)
	sim.state.party.contact_kind = &"rebels"
	sim.state.party.contact_region = &"industrial"
	sim.state.party.trail = PackedVector2Array([Vector2(4, 5)])
	sim.state.fallen_hero = &"commander"
	sim.state.fallen_until = 99
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(sim.state.to_dict()))
	var copy: GameState = GameState.from_dict(parsed)
	assert_str(String(copy.party.contact_kind)).is_equal("rebels")
	assert_str(String(copy.party.contact_region)).is_equal("industrial")
	assert_int(copy.party.trail.size()).is_equal(1)
	assert_int(copy.fallen_until).is_equal(99)


## Grupo parado na entrada de um local com estoque.
func _at_location(sim: Simulation, soldiers: int = 6) -> StringName:
	_out(sim, soldiers, 10.0)
	for l: LocationDefinition in sim.data.world.locations:
		if l.id != sim.data.world.home_location and not sim.state.world.location(l.id).stock.is_zero():
			sim.state.party.tile = Vector2(CityPaths.nearest_road(sim.data.city, l.position)) + Vector2(0.5, 0.5)
			return l.id
	return &""


func test_entrar_so_parado_num_local_com_estoque() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _at_location(sim)
	assert_str(String(PartyRules.location_here(sim.state, sim.data))).is_equal(String(id))
	assert_str(sim.apply(EnterLocationCommand.new(id))).is_empty()
	sim.state.world.location(id).stock = ResourceBag.new()
	assert_str(sim.apply(EnterLocationCommand.new(id))).is_not_empty()


func test_local_tem_defensores_pela_densidade_e_caixas_de_20() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _at_location(sim)
	var loc: LocationDefinition = sim.data.world.location(id)
	var region: RegionState = sim.state.world.region(loc.region_id)
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.LOCATION, -1, &"", id)
	var expected: int = roundi(region.infected / sim.data.world.region(loc.region_id).area() * 20.0)
	assert_int(battle.pool).is_equal(expected)
	assert_int(battle.crates.size()).is_between(1, 12)
	for c: BattleState.Crate in battle.crates:
		assert_float(c.amount).is_less_equal(20.0)
		assert_bool(battle.walkable(Vector2i(floori(c.pos.x), floori(c.pos.y)))).is_true()


func test_soldado_parado_ao_lado_pega_a_caixa_em_4s() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _at_location(sim, 1)
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.LOCATION, -1, &"", id)
	battle.pool = 0
	battle.room = 100.0
	var c: BattleState.Crate = battle.crates[0]
	var amount: float = c.amount
	var u: BattleUnit = battle.player_units()[0]
	u.pos = c.pos
	for other: BattleUnit in battle.player_units().slice(1):
		other.extracted = true
	battle.spawn_tiles.clear()
	var z: BattleUnit = BattleRules._add(battle, BattleUnit.Kind.ZOMBIE, Vector2(battle.rect.position) + Vector2(0.5, 0.5))
	z.hp = 1000.0
	z.speed = 0.0
	_run(battle, sim.data, 3.9)
	assert_bool(c.taken).is_false()
	_run(battle, sim.data, 0.3)
	assert_bool(c.taken).is_true()
	assert_float(battle.looted.amount(c.kind)).is_equal_approx(amount, 0.001)


func test_caixa_que_nao_cabe_fica_com_o_resto() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _at_location(sim, 1)
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.LOCATION, -1, &"", id)
	var c: BattleState.Crate = battle.crates[0]
	var amount: float = c.amount
	battle.room = 5.0
	BattleRules._take(battle, c)
	assert_float(c.amount).is_equal_approx(amount - 5.0, 0.001)
	assert_float(battle.room).is_equal_approx(0.0, 0.001)


func test_area_limpa_recolhe_o_resto_e_aplica_o_saque() -> void:
	var sim: Simulation = _sim()
	var id: StringName = _at_location(sim)
	var before: ResourceBag = sim.state.world.location(id).stock.duplicate_bag()
	var loc: LocationDefinition = sim.data.world.location(id)
	var infected: float = sim.state.world.region(loc.region_id).infected
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.LOCATION, -1, &"", id)
	battle.pool = 0
	battle.kills = 5
	BattleRules.step(battle, sim.data)
	assert_int(battle.outcome).is_equal(BattleState.Outcome.VICTORY)
	var looted: float = PartyRules.load_of(battle.looted)
	assert_float(looted).is_greater(0.0)
	var load_before: float = PartyRules.load_of(sim.state.party.supplies)
	assert_str(sim.apply(FinishBattleCommand.new(battle))).is_empty()
	assert_float(PartyRules.load_of(sim.state.world.location(id).stock)).is_equal_approx(PartyRules.load_of(before) - looted, 0.01)
	assert_float(PartyRules.load_of(sim.state.party.supplies)).is_less_equal(PartyRules.capacity(6, sim.data.balance) + 0.01)
	assert_float(PartyRules.load_of(sim.state.party.supplies)).is_greater(load_before)
	assert_float(sim.state.world.region(loc.region_id).infected).is_equal_approx(infected - 5.0, 0.01)
