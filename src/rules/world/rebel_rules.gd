class_name RebelRules
extends RefCounted
## Rebeldes:
##   - ficam inativos até o jogador avistar a região deles ou até eles encontrarem a base
##     (dia `rebel_wake_day`); a partir daí recrutam e, depois de alguns dias, atacam;
##   - recrutam soldados por dia em cada região controlada com população acima do mínimo;
##   - uma vez por dia (12:00), uma incursão de cada vez e com descanso depois de cada uma,
##     mandam uma fração dos soldados contra a base se esse grupo (mín. 10, menor que a
##     guarnição) superar uma proporção da defesa;
##   - a incursão marcha pelas rotas; na base, troca baixas com os defensores (quem está
##     na base sofre só 60% do dano, menos com fortificação); a força que passa de 1,5 × a
##     defesa saqueia alimentos e munição (para o estoque rebelde) e danifica a base;
##   - recua com metade das baixas ou depois de 48 h e, em casa, volta para a guarnição.
## Sem expansão territorial por enquanto (decisão de 2026-11-15).


static func tick(state: GameState, data: GameData) -> void:
	if not is_awake(state):
		_try_wake(state, data)
	if state.hour_of_day() == 0 and is_awake(state):
		_recruit(state, data)
	var kept: Array[RaidState] = []
	for r: RaidState in state.raids:
		if _tick_raid(state, data, r):
			kept.append(r)
		else:
			state.raid_rest_until = state.hour + data.balance.rebel_raid_rest_days * 24
	state.raids = kept
	if state.hour_of_day() == 12 and is_awake(state) and state.hour >= state.raid_rest_until:
		try_raid(state, data)


static func is_awake(state: GameState) -> bool:
	return state.rebels_awake_hour >= 0


## Desperta os rebeldes quando o jogador avista a região deles ou no dia em que eles
## encontram a base.
static func _try_wake(state: GameState, data: GameData) -> void:
	var home: StringName = home_region(state, data)
	if home == &"":
		return
	var sighted: bool = state.world.region(home).is_known()
	if not sighted and state.day() < data.balance.rebel_wake_day:
		return
	state.rebels_awake_hour = state.hour
	state.raid_rest_until = state.hour + data.balance.rebel_first_raid_days * 24
	state.world.version += 1
	if sighted:
		state.events.add(state.hour, "Avistamos os rebeldes em %s. Agora eles também sabem da base." %
				data.world.region(home).display_name, true)
	else:
		state.events.add(state.hour, "Batedores rebeldes foram vistos perto da base: eles nos encontraram.", true)


## Região rebelde de origem (a primeira controlada pelos rebeldes; &"" se nenhuma).
static func home_region(state: GameState, data: GameData) -> StringName:
	for def: RegionDefinition in data.world.regions:
		if state.world.region(def.id).controller == Faction.Kind.REBELS:
			return def.id
	return &""


## Eficácia de um soldado rebelde (treino e equipamento do cenário do Go; munição abstraída).
static func efficiency(data: GameData) -> float:
	var b: BalanceConfig = data.balance
	return ExpeditionCombat.efficiency(b.rebel_training, b.rebel_equipment, true, b)


## Soldados rebeldes no total (guarnições + incursões).
static func total_soldiers(state: GameState, data: GameData) -> int:
	var n: int = 0
	for def: RegionDefinition in data.world.regions:
		var r: RegionState = state.world.region(def.id)
		if r.controller == Faction.Kind.REBELS:
			n += r.faction_soldiers
	for raid: RaidState in state.raids:
		n += raid.soldiers
	return n


static func _recruit(state: GameState, data: GameData) -> void:
	var b: BalanceConfig = data.balance
	for def: RegionDefinition in data.world.regions:
		var r: RegionState = state.world.region(def.id)
		if r.controller == Faction.Kind.REBELS and r.survivors > b.rebel_recruit_min_population:
			r.faction_soldiers += b.rebel_recruit_per_day
			r.survivors -= b.rebel_recruit_per_day
	state.world.version += 1


## Tamanho do grupo que sairia agora (0 se não sai). Go: tickRaids.
static func raid_party(state: GameState, data: GameData) -> int:
	var b: BalanceConfig = data.balance
	if not state.raids.is_empty():
		return 0
	var home: StringName = home_region(state, data)
	if home == &"":
		return 0
	var garrison: int = state.world.region(home).faction_soldiers
	var party: int = int(total_soldiers(state, data) * b.rebel_raid_share)
	if party < b.rebel_raid_min or party >= garrison:
		return 0
	if party * efficiency(data) < DefenseRules.force(state, data) * b.rebel_raid_ratio:
		return 0
	return party


static func try_raid(state: GameState, data: GameData) -> RaidState:
	var party: int = raid_party(state, data)
	if party <= 0:
		return null
	return launch(state, data, party)


## Manda a incursão (sem as condições; usado também pelos testes).
static func launch(state: GameState, data: GameData, party: int) -> RaidState:
	var home: StringName = home_region(state, data)
	var start: StringName = _first_location(home, data)
	# alvo: a base ou um posto, com a mesma chance (ADR-066; sem postos, sem sorteio)
	var target_post: StringName = &""
	if not state.posts.is_empty():
		var pick: int = state.rng.randi_range(0, state.posts.size())
		target_post = state.posts[pick - 1].location_id if pick > 0 else &""
	var goal: StringName = target_post if target_post != &"" else data.world.home_location
	var result: Dictionary = WorldQueries.shortest_path(start, goal, data.world, data.balance)
	var path: Array[StringName] = result["path"]
	if start == &"" or path.is_empty():
		return null
	state.world.region(home).faction_soldiers -= party
	var r := RaidState.new()
	r.id = state.next_raid_id
	state.next_raid_id += 1
	r.soldiers = party
	r.start_soldiers = party
	r.home_region = home
	r.path = path
	r.target_post = target_post
	state.raids.append(r)
	state.world.version += 1
	state.events.add(state.hour, "Rebeldes partem em incursão contra %s com %d soldados!" % [_raid_target(r, data), party], true)
	return r


## Horas de um trecho (os rebeldes andam como os soldados do jogador).
static func leg_hours(r: RaidState, data: GameData) -> float:
	var a: StringName = r.current_location()
	var b: StringName = r.next_location()
	for route: RouteDefinition in data.world.routes_from(a):
		if route.other_end(a) == b:
			return float(WorldQueries.route_hours(route, data.world, data.balance))
	return 1.0


## Horas até chegar ao fim do caminho atual (a base na ida, a região rebelde na volta).
static func hours_to_arrive(r: RaidState, data: GameData) -> float:
	if r.phase == RaidState.Phase.ATTACKING:
		return 0.0
	var probe := RaidState.new()
	probe.path = r.path
	var total: float = 0.0
	for i: int in range(r.position_index, r.path.size() - 1):
		probe.position_index = i
		total += leg_hours(probe, data)
	return total - r.leg_progress


static func map_position(r: RaidState, data: GameData) -> Vector2:
	var here := Vector2(data.world.location(r.current_location()).position)
	var next: StringName = r.next_location()
	if next == &"" or r.phase == RaidState.Phase.ATTACKING:
		return here
	var there := Vector2(data.world.location(next).position)
	return here.lerp(there, clampf(r.leg_progress / leg_hours(r, data), 0.0, 1.0))


## Uma hora da incursão. Devolve false quando ela acabou (destruída ou de volta).
static func _tick_raid(state: GameState, data: GameData, r: RaidState) -> bool:
	var b: BalanceConfig = data.balance
	r.hours += 1
	state.world.version += 1
	if r.phase == RaidState.Phase.ATTACKING:
		if r.target_post != &"":
			var post: PostState = PostRules.post_at(state, r.target_post)
			if post == null:
				state.events.add(state.hour, "Os rebeldes tomaram o local e voltam com %d soldados." % r.soldiers, false)
				_retreat(state, r)
				return true
			PostDefense.raid_hour(state, data, post, r)
		else:
			_fight(state, data, r)
		if r.soldiers <= 0:
			state.events.add(state.hour, "A incursão rebelde foi destruída.", false)
			return false
		if r.soldiers * 2 < r.start_soldiers or r.hours >= b.rebel_raid_hours:
			_retreat(state, r)
		return true
	r.leg_progress += 1.0
	while r.next_location() != &"" and r.leg_progress >= leg_hours(r, data):
		r.leg_progress -= leg_hours(r, data)
		r.position_index += 1
	if r.next_location() != &"":
		return true
	r.leg_progress = 0.0
	if r.phase == RaidState.Phase.MARCHING:
		r.phase = RaidState.Phase.ATTACKING
		r.hours = 0 # o limite rebel_raid_hours conta só as horas de ataque, não a marcha
		state.events.add(state.hour, "Os rebeldes atacam %s!" % _raid_target(r, data), true)
		if r.target_post != &"":
			PostDefense.offer(state, data, &"post_raid", r.id, r.target_post)
		return true
	state.world.region(r.home_region).faction_soldiers += r.soldiers # voltou para casa
	return false


static func _retreat(state: GameState, r: RaidState) -> void:
	var back: Array[StringName] = r.path.slice(0, r.position_index + 1)
	back.reverse()
	r.path = back
	r.position_index = 0
	r.leg_progress = 0.0
	r.phase = RaidState.Phase.RETURNING
	state.events.add(state.hour, "A incursão rebelde recua com %d soldados." % r.soldiers, false)


## Uma hora de combate na base (Go: tickWarfare, unidades hostis contra uma zona).
static func _fight(state: GameState, data: GameData, r: RaidState) -> void:
	var b: BalanceConfig = data.balance
	var base: BaseState = state.base
	var side: int = SectorRules.raid_side(r, data)
	var defense: float = DefenseRules.side_force(state, data, side)
	var attack: float = r.soldiers * efficiency(data)
	var ammo: float = base.stock.amount(ResourceType.Kind.AMMO)
	if ammo > 0.0:
		base.stock.set_amount(ResourceType.Kind.AMMO, maxf(0.0, ammo - b.ammo_per_fight_hour * SectorRules.ready_on(state, side).size()
				* DefenseRules.ammo_multiplier(state, data)))
	r.loss_acc += defense * b.human_kill_rate
	while r.loss_acc >= 1.0 and r.soldiers > 0:
		r.loss_acc -= 1.0
		r.soldiers -= 1
	var cut: float = BaseQueries.effect_total(base, data, FacilityEffect.HUMAN_DAMAGE_CUT)
	DefenseRules.apply_losses(state, data, attack * b.human_kill_rate * b.fortified_damage * (1.0 - cut)
			* DefenseRules.loss_multiplier(state, data, side), "Combate com os rebeldes")
	var excess: float = attack - defense * b.capture_ratio
	if excess <= 0.0 or DefenseActions.active(state, DefenseActions.BARRICADE, side):
		return
	r.capture_acc += excess / b.capture_per_force
	var n: int = int(r.capture_acc)
	if n <= 0:
		return
	r.capture_acc -= n
	_loot(state, data, n)
	DefenseRules.add_damage(state, data, n, side)


## Saque (Go: capture): por unidade de ruptura, uma fração do estoque de alimentos e munição,
## com teto por recurso; vai para o estoque rebelde.
static func _loot(state: GameState, data: GameData, n: int) -> void:
	var b: BalanceConfig = data.balance
	var stolen: PackedStringArray = []
	for kind: ResourceType.Kind in [ResourceType.Kind.FOOD, ResourceType.Kind.AMMO]:
		var total: float = 0.0
		for _i: int in n:
			var have: float = state.base.stock.amount(kind)
			var take: float = minf(b.loot_max, have * b.loot_fraction)
			state.base.stock.set_amount(kind, have - take)
			state.rebel_stock.set_amount(kind, state.rebel_stock.amount(kind) + take)
			total += take
		if total >= 1.0:
			stolen.append("%d de %s" % [floori(total), ResourceType.display_name(kind).to_lower()])
	if not stolen.is_empty() and (state.base.last_loot_warning < 0 or state.hour - state.base.last_loot_warning >= 12):
		state.base.last_loot_warning = state.hour
		state.events.add(state.hour, "Rebeldes saquearam a base: %s." % " e ".join(stolen), true)


static func _raid_target(r: RaidState, data: GameData) -> String:
	if r.target_post == &"":
		return "a base"
	return "o posto %s" % data.world.location(r.target_post).display_name


static func _first_location(region_id: StringName, data: GameData) -> StringName:
	for l: LocationDefinition in data.world.locations:
		if l.region_id == region_id:
			return l.id
	return &""
