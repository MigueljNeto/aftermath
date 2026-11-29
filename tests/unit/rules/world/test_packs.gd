extends GdUnitTestSuite
## Bandos errantes e perseguição (ADR-067).

static var _city_data: GameData


func _sim() -> Simulation:
	if _city_data == null:
		_city_data = CityWorld.data_for(7)[0]
		_city_data.balance = Fixtures.data().balance
	var state: GameState = GameState.new_game(_city_data, 3)
	state.city_seed = 7
	state.base.heroes.append(&"commander")
	for def: RegionDefinition in _city_data.world.regions:
		state.world.region(def.id).knowledge = RegionState.Knowledge.SIGHTED
	return Simulation.new(state, _city_data)


func _infested(sim: Simulation) -> Array[StringName]:
	var out: Array[StringName] = []
	for def: RegionDefinition in sim.data.world.regions:
		if sim.state.world.region(def.id).threat() >= ThreatLevel.Level.MODERATE:
			out.append(def.id)
	return out


func test_um_bando_por_regiao_infestada_ate_4_tirado_da_regiao() -> void:
	var sim: Simulation = _sim()
	var infested: Array[StringName] = _infested(sim)
	var before: float = 0.0
	for id: StringName in infested:
		before += sim.state.world.region(id).infected
	PackRules.tick(sim.state, sim.data)
	assert_int(sim.state.packs.size()).is_equal(mini(4, infested.size()))
	var taken: float = 0.0
	for p: PackState in sim.state.packs:
		assert_bool(p.region in infested).is_true()
		assert_float(p.count).is_between(20.0, 60.0)
		taken += p.count
	var after: float = 0.0
	for id: StringName in infested:
		after += sim.state.world.region(id).infected
	assert_float(before - after).is_equal_approx(taken, 0.01)


func test_bando_anda_pelas_ruas_e_persegue_o_grupo_perto() -> void:
	var sim: Simulation = _sim()
	PackRules.tick(sim.state, sim.data)
	var pack: PackState = sim.state.packs[0]
	var start: Vector2 = pack.tile
	PackRules.tick(sim.state, sim.data)
	assert_bool(sim.data.city.is_road(floori(pack.tile.x), floori(pack.tile.y))).is_true()
	assert_float(pack.tile.distance_to(start)).is_less_equal(1.01)
	var ids: Array[int] = [sim.state.base.soldiers[0].id]
	sim.apply(LaunchPartyCommand.new(&"commander", ids, ResourceBag.new()))
	var road: Vector2i = CityPaths.nearest_road(sim.data.city, Vector2i(floori(pack.tile.x) + 6, floori(pack.tile.y)))
	sim.state.party.tile = Vector2(road) + Vector2(0.5, 0.5)
	PackRules.tick(sim.state, sim.data)
	assert_bool(pack.chasing).is_true()


func test_contato_com_bando_e_batalha_tira_abates() -> void:
	var sim: Simulation = _sim()
	PackRules.tick(sim.state, sim.data)
	var pack: PackState = sim.state.packs[0]
	var ids: Array[int] = []
	for s: SoldierState in sim.state.base.soldiers.slice(0, 4):
		ids.append(s.id)
	sim.apply(LaunchPartyCommand.new(&"commander", ids, ResourceBag.of(10, 0, 0, 0, 10)))
	sim.state.party.tile = pack.tile
	PartyRules.tick(sim.state, sim.data)
	assert_str(String(sim.state.party.contact_kind)).is_equal("pack")
	sim.apply(ResolveContactCommand.new(true))
	var battle: BattleState = BattleRules.start(sim.state, sim.data, BattleState.Enemy.PACK, pack.id, &"")
	assert_int(battle.pool).is_equal(floori(pack.count))
	battle.kills = floori(pack.count)
	battle.outcome = BattleState.Outcome.VICTORY
	sim.apply(FinishBattleCommand.new(battle))
	assert_object(PackRules.pack(sim.state, pack.id)).is_null()
	assert_int(sim.state.pack_ready[pack.region]).is_equal(sim.state.hour + 24)


func test_perseguir_refaz_o_caminho_ate_o_alvo() -> void:
	var sim: Simulation = _sim()
	PackRules.tick(sim.state, sim.data)
	var pack: PackState = sim.state.packs[0]
	var ids: Array[int] = [sim.state.base.soldiers[0].id]
	sim.apply(LaunchPartyCommand.new(&"commander", ids, ResourceBag.of(10, 0, 5, 0, 0)))
	assert_str(sim.apply(PursueCommand.new(&"pack", pack.id))).is_empty()
	assert_str(String(sim.state.party.pursue_kind)).is_equal("pack")
	var before: float = sim.state.party.tile.distance_to(pack.tile)
	PartyRules.tick(sim.state, sim.data)
	if sim.state.party.has_contact():
		return
	assert_float(sim.state.party.tile.distance_to(pack.tile)).is_less(before)
	sim.apply(MovePartyCommand.new(PartyRules.home_tile(sim.data)))
	assert_str(String(sim.state.party.pursue_kind)).is_empty()


func test_save_guarda_bandos() -> void:
	var sim: Simulation = _sim()
	PackRules.tick(sim.state, sim.data)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(sim.state.to_dict()))
	var copy: GameState = GameState.from_dict(parsed)
	assert_int(copy.packs.size()).is_equal(sim.state.packs.size())
	assert_float(copy.packs[0].count).is_equal(sim.state.packs[0].count)
	assert_int(copy.next_pack_id).is_equal(sim.state.next_pack_id)
