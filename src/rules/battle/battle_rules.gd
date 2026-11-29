class_name BattleRules
extends RefCounted
## Batalha tática em tempo real (ADR-064), em passos fixos de BattleState.STEP segundos.
## Soldados parados ou segurando atiram no inimigo mais perto ao alcance; andando não
## atiram; com ordem de ataque perseguem o alvo. Infectados correm para o soldado mais
## perto e golpeiam; rebeldes se aproximam até o alcance e atiram.

## Alcance do corpo a corpo (pisos) e distância mínima entre figuras.
const MELEE: float = 0.8
const SPACING: float = 0.45
const REPATH_CHASE: float = 0.5
const REPATH_ZOMBIE: float = 1.0
const ACT_SECONDS: float = 0.3
const SHOT_SECONDS: float = 0.12
## Distância (pisos) para pegar uma caixa e espaçamento entre caixas.
const LOOT_REACH: float = 1.0
const CRATE_SPACING: float = 2.0
const CRATE_RADIUS: int = 8
## As caixas ficam a pelo menos esta distância da entrada (onde o grupo começa).
const CRATE_MIN_DISTANCE: float = 3.0


static func start(state: GameState, data: GameData, enemy: BattleState.Enemy, horde_id: int,
		region_id: StringName, location_id: StringName = &"", post_id: StringName = &"") -> BattleState:
	var b: BalanceConfig = data.balance
	var p: PartyState = state.party
	var city: CityLayout = data.city
	var battle := BattleState.new()
	battle.enemy = enemy
	battle.horde_id = horde_id
	battle.region_id = region_id
	battle.location_id = location_id
	battle.post_id = post_id
	var post: PostState = PostRules.post_at(state, post_id) if post_id != &"" else null
	if enemy == BattleState.Enemy.REBELS and post != null:
		battle.raid_id = horde_id
		battle.horde_id = -1
	battle.rng = SimRng.with_seed(state.rng.randi_range(0, 2147483647))
	var size := Vector2i(mini(b.battle_size, city.size.x), mini(b.battle_size, city.size.y))
	var center := Vector2i(floori(p.tile.x), floori(p.tile.y))
	var origin := Vector2i(clampi(center.x - size.x / 2, 0, city.size.x - size.x),
			clampi(center.y - size.y / 2, 0, city.size.y - size.y))
	battle.rect = Rect2i(origin, size)
	_build_ground(battle, city)
	_keep_reachable(battle, center)
	battle.ammo = p.supplies.amount(ResourceType.Kind.AMMO)
	var garrison: Array[SoldierState] = []
	if post != null:
		garrison = post.garrison
	var spots: Array[Vector2i] = _free_tiles(battle, center, p.size() + garrison.size())
	var i: int = 0
	if p.hero != &"":
		var hero: BattleUnit = _add(battle, BattleUnit.Kind.HERO, Vector2(spots[i]) + Vector2(0.5, 0.5))
		hero.name = data.heroes[p.hero].display_name
		hero.hp = b.battle_hero_hp
		hero.damage = b.battle_damage * b.battle_hero_damage_mult
		hero.speed = b.battle_soldier_speed
		hero.max_hp = hero.hp
		i += 1
	for s: SoldierState in p.members:
		var u: BattleUnit = _add(battle, BattleUnit.Kind.SOLDIER, Vector2(spots[mini(i, spots.size() - 1)]) + Vector2(0.5, 0.5))
		u.soldier_id = s.id
		u.name = s.full_name()
		u.hp = b.battle_soldier_hp
		u.max_hp = u.hp
		u.damage = b.battle_damage * ExpeditionCombat.soldier_efficiency(s, true, b)
		u.speed = b.battle_soldier_speed
		i += 1
	for s: SoldierState in garrison:
		var g: BattleUnit = _add(battle, BattleUnit.Kind.SOLDIER, Vector2(spots[mini(i, spots.size() - 1)]) + Vector2(0.5, 0.5))
		g.soldier_id = s.id
		g.garrison = true
		g.name = s.full_name()
		g.hp = b.battle_soldier_hp
		g.max_hp = g.hp
		g.damage = b.battle_damage * ExpeditionCombat.soldier_efficiency(s, true, b)
		g.speed = b.battle_soldier_speed
		i += 1
	if post != null:
		battle.ammo += post.stock.amount(ResourceType.Kind.AMMO)
	var toward := Vector2.ZERO
	if enemy == BattleState.Enemy.LOCATION:
		_setup_location(battle, state, data, center, spots)
		return battle
	if enemy == BattleState.Enemy.PACK:
		var pack: PackState = PackRules.pack(state, horde_id)
		battle.pool = floori(pack.count) if pack != null else 0
		if pack != null:
			toward = pack.tile - p.tile
	elif enemy == BattleState.Enemy.HORDE:
		var h: HordeState = _horde(state, horde_id)
		battle.pool = floori(h.count) if h != null else 0
		if h != null:
			toward = PartyRules.horde_tile(h, data) - p.tile
	elif battle.raid_id >= 0:
		var raid: RaidState = _raid(state, battle.raid_id)
		if raid != null:
			toward = RebelRules.map_position(raid, data) - p.tile
	else:
		var region: RegionDefinition = data.world.region(region_id)
		toward = Vector2(region.bounds.get_center()) - p.tile
	battle.spawn_tiles = _spawn_side(battle, toward)
	if enemy == BattleState.Enemy.REBELS:
		var count: int
		if battle.raid_id >= 0:
			var raid: RaidState = _raid(state, battle.raid_id)
			count = raid.soldiers if raid != null else 0
		else:
			count = mini(b.rebel_group, state.world.region(region_id).faction_soldiers)
		var rebel_damage: float = b.battle_damage * RebelRules.efficiency(data)
		for k: int in count:
			var r: BattleUnit = _add(battle, BattleUnit.Kind.REBEL, _spawn_point(battle))
			r.name = "Rebelde"
			r.hp = b.battle_soldier_hp
			r.max_hp = r.hp
			r.damage = rebel_damage
			r.speed = b.battle_soldier_speed
	return battle


## Um passo de BattleState.STEP segundos.
static func step(battle: BattleState, data: GameData) -> void:
	if battle.is_over():
		return
	var b: BalanceConfig = data.balance
	var dt: float = BattleState.STEP
	battle.time += dt
	if battle.enemy != BattleState.Enemy.REBELS:
		_spawn_wave(battle, b, dt)
	for u: BattleUnit in battle.units.duplicate():
		if not u.in_field():
			continue
		u.cooldown = maxf(0.0, u.cooldown - dt)
		u.acting = maxf(0.0, u.acting - dt)
		u.shot_left = maxf(0.0, u.shot_left - dt)
		u.repath = maxf(0.0, u.repath - dt)
		u.walking = false
		if u.is_player():
			if not _loot(battle, u, b, dt):
				_player_act(battle, u, b, dt)
		elif u.kind == BattleUnit.Kind.ZOMBIE:
			_zombie_act(battle, u, b, dt)
		else:
			_rebel_act(battle, u, b, dt)
	_separate(battle)
	_check_end(battle)


static func order_move(battle: BattleState, ids: Array[int], tile: Vector2i) -> void:
	var spots: Array[Vector2i] = _free_tiles(battle, _nearest_walkable(battle, tile), ids.size())
	var k: int = 0
	for id: int in ids:
		var u: BattleUnit = battle.unit(id)
		if u == null or not u.in_field() or not u.is_player():
			continue
		u.order = BattleUnit.Order.MOVE
		u.target_id = -1
		u.path = _path(battle, u.pos, spots[mini(k, spots.size() - 1)])
		k += 1


static func order_attack(battle: BattleState, ids: Array[int], target_id: int) -> void:
	for id: int in ids:
		var u: BattleUnit = battle.unit(id)
		if u != null and u.in_field() and u.is_player():
			u.order = BattleUnit.Order.ATTACK
			u.target_id = target_id
			u.path.clear()
			u.repath = 0.0


static func order_hold(battle: BattleState, ids: Array[int]) -> void:
	for id: int in ids:
		var u: BattleUnit = battle.unit(id)
		if u != null and u.in_field() and u.is_player():
			u.order = BattleUnit.Order.HOLD
			u.target_id = -1
			u.path.clear()


static func order_retreat(battle: BattleState, ids: Array[int]) -> void:
	for id: int in ids:
		var u: BattleUnit = battle.unit(id)
		if u != null and u.in_field() and u.is_player():
			u.order = BattleUnit.Order.RETREAT
			u.target_id = -1
			u.path = _path(battle, u.pos, _nearest_border(battle, u.pos))


## Figura viva no ponto (pisos), ou null.
static func unit_at(battle: BattleState, pos: Vector2, radius: float = 0.6) -> BattleUnit:
	var best: BattleUnit = null
	var best_d: float = radius
	for u: BattleUnit in battle.units:
		if u.in_field() and u.pos.distance_to(pos) <= best_d:
			best = u
			best_d = u.pos.distance_to(pos)
	return best


static func has_ammo(battle: BattleState, b: BalanceConfig) -> bool:
	return battle.ammo >= b.battle_ammo_per_shot


# --- comportamento ---------------------------------------------------------

static func _player_act(battle: BattleState, u: BattleUnit, b: BalanceConfig, dt: float) -> void:
	var reach: float = b.battle_range if has_ammo(battle, b) else MELEE
	match u.order:
		BattleUnit.Order.MOVE:
			if _walk(battle, u, dt):
				u.order = BattleUnit.Order.IDLE
		BattleUnit.Order.RETREAT:
			if _on_border(battle, u.pos) and u.path.is_empty():
				u.extracted = true
				return
			if u.path.is_empty():
				u.path = _path(battle, u.pos, _nearest_border(battle, u.pos))
			_walk(battle, u, dt)
		BattleUnit.Order.ATTACK:
			var t: BattleUnit = battle.unit(u.target_id)
			if t == null or not t.in_field():
				u.order = BattleUnit.Order.IDLE
				u.path.clear()
				return
			if u.pos.distance_to(t.pos) <= reach:
				u.path.clear()
				_strike(battle, u, t, b)
			else:
				_chase(battle, u, t, dt, REPATH_CHASE)
		_:
			var t: BattleUnit = _nearest(battle, u, false, reach)
			if t != null:
				_strike(battle, u, t, b)


static func _zombie_act(battle: BattleState, u: BattleUnit, b: BalanceConfig, dt: float) -> void:
	var t: BattleUnit = _nearest(battle, u, true, INF)
	if t == null:
		return
	if u.pos.distance_to(t.pos) <= MELEE:
		u.path.clear()
		if u.cooldown <= 0.0:
			u.cooldown = b.battle_zombie_interval
			u.acting = ACT_SECONDS
			u.facing = t.pos - u.pos
			_hurt(battle, t, b.battle_zombie_damage)
	else:
		_chase(battle, u, t, dt, REPATH_ZOMBIE)


static func _rebel_act(battle: BattleState, u: BattleUnit, b: BalanceConfig, dt: float) -> void:
	var t: BattleUnit = _nearest(battle, u, true, INF)
	if t == null:
		return
	if u.pos.distance_to(t.pos) <= b.battle_range:
		u.path.clear()
		if u.cooldown <= 0.0:
			u.cooldown = b.battle_fire_interval
			u.acting = ACT_SECONDS
			u.facing = t.pos - u.pos
			u.shot = t.pos
			u.shot_left = SHOT_SECONDS
			_hurt(battle, t, u.damage)
	else:
		_chase(battle, u, t, dt, REPATH_CHASE)


## Tiro (com munição e no alcance) ou golpe corpo a corpo.
static func _strike(battle: BattleState, u: BattleUnit, t: BattleUnit, b: BalanceConfig) -> void:
	if u.cooldown > 0.0:
		return
	var d: float = u.pos.distance_to(t.pos)
	var dmg: float
	if has_ammo(battle, b) and d <= b.battle_range:
		battle.ammo -= b.battle_ammo_per_shot
		battle.ammo_used += b.battle_ammo_per_shot
		dmg = u.damage
		u.shot = t.pos
		u.shot_left = SHOT_SECONDS
	elif d <= MELEE:
		dmg = b.battle_melee_damage
	else:
		return
	u.cooldown = b.battle_fire_interval
	u.acting = ACT_SECONDS
	u.facing = t.pos - u.pos
	_hurt(battle, t, dmg)


static func _hurt(battle: BattleState, t: BattleUnit, dmg: float) -> void:
	t.hp -= dmg
	if t.hp > 0.0:
		return
	t.hp = 0.0
	t.dead = true
	match t.kind:
		BattleUnit.Kind.SOLDIER:
			battle.fallen.append(t.name)
		BattleUnit.Kind.HERO:
			battle.hero_fallen = true
			battle.hero_fallen_at = t.pos
		_:
			battle.kills += 1


static func _chase(battle: BattleState, u: BattleUnit, t: BattleUnit, dt: float, every: float) -> void:
	if u.repath <= 0.0 or u.path.is_empty():
		u.repath = every
		u.path = _path(battle, u.pos, Vector2i(floori(t.pos.x), floori(t.pos.y)))
		if u.path.is_empty():
			_step_toward(battle, u, t.pos, dt)
			return
	_walk(battle, u, dt)


## Anda pelo caminho; devolve true quando chegou.
static func _walk(battle: BattleState, u: BattleUnit, dt: float) -> bool:
	var budget: float = u.speed * dt
	while budget > 0.0 and not u.path.is_empty():
		var next: Vector2 = u.path[0] + Vector2(0.5, 0.5)
		var d: float = u.pos.distance_to(next)
		if d > 0.001:
			u.facing = next - u.pos
		u.walking = true
		if d > budget:
			u.pos = u.pos.move_toward(next, budget)
			return false
		u.pos = next
		budget -= d
		u.path.remove_at(0)
	return u.path.is_empty()


static func _step_toward(battle: BattleState, u: BattleUnit, to: Vector2, dt: float) -> void:
	var next: Vector2 = u.pos.move_toward(to, u.speed * dt)
	if battle.walkable(Vector2i(floori(next.x), floori(next.y))):
		u.facing = to - u.pos
		u.pos = next
		u.walking = true


static func _nearest(battle: BattleState, u: BattleUnit, players: bool, reach: float) -> BattleUnit:
	var best: BattleUnit = null
	var best_d: float = reach
	for o: BattleUnit in battle.units:
		if o.in_field() and o.is_player() == players and o != u:
			var d: float = u.pos.distance_to(o.pos)
			if d <= best_d:
				best = o
				best_d = d
	return best


static func _separate(battle: BattleState) -> void:
	var live: Array[BattleUnit] = []
	for u: BattleUnit in battle.units:
		if u.in_field():
			live.append(u)
	for i: int in live.size():
		for j: int in range(i + 1, live.size()):
			var a: BattleUnit = live[i]
			var c: BattleUnit = live[j]
			var delta: Vector2 = c.pos - a.pos
			var d: float = delta.length()
			if d >= SPACING:
				continue
			var n: Vector2 = delta / d if d > 0.0001 else Vector2(1, 0).rotated(float(a.id + c.id))
			var push: Vector2 = n * (SPACING - d) * 0.5
			_nudge(battle, a, -push)
			_nudge(battle, c, push)


static func _nudge(battle: BattleState, u: BattleUnit, by: Vector2) -> void:
	var to: Vector2 = u.pos + by
	if battle.walkable(Vector2i(floori(to.x), floori(to.y))):
		u.pos = to


static func _check_end(battle: BattleState) -> void:
	if battle.player_units().is_empty():
		var any_out: bool = false
		for u: BattleUnit in battle.units:
			any_out = any_out or (u.is_player() and u.extracted)
		battle.outcome = BattleState.Outcome.RETREAT if any_out else BattleState.Outcome.WIPED
	elif battle.enemy_units().is_empty() and battle.pool <= 0:
		if battle.enemy == BattleState.Enemy.LOCATION:
			for c: BattleState.Crate in battle.crates:
				if not c.taken:
					_take(battle, c)
		battle.outcome = BattleState.Outcome.VICTORY


## Local (ADR-065): defensores pela densidade da região e caixas perto da entrada.
static func _setup_location(battle: BattleState, state: GameState, data: GameData, center: Vector2i,
		taken_spots: Array[Vector2i]) -> void:
	var b: BalanceConfig = data.balance
	var loc: LocationDefinition = data.world.location(battle.location_id)
	var region: RegionState = state.world.region(loc.region_id)
	var area: int = maxi(1, data.world.region(loc.region_id).area())
	battle.region_id = loc.region_id
	battle.pool = roundi(region.infected / area * b.location_defense_per_density)
	battle.spawn_tiles = _border_tiles(battle)
	battle.room = maxf(0.0, PartyRules.capacity(state.party.members.size(), b) - PartyRules.load_of(state.party.supplies))
	var stock: ResourceBag = state.world.location(battle.location_id).stock.duplicate_bag()
	var amounts: Array[Dictionary] = []
	while amounts.size() < b.loot_crate_max:
		var added: bool = false
		for kind: ResourceType.Kind in ResourceType.all():
			if amounts.size() >= b.loot_crate_max:
				break
			var left: float = stock.amount(kind)
			if left >= 1.0:
				var amount: float = minf(b.loot_crate_size, left)
				stock.set_amount(kind, left - amount)
				amounts.append({"kind": kind, "amount": amount})
				added = true
		if not added:
			break
	var spots: Array[Vector2i] = _crate_spots(battle, CityPaths.nearest_road(data.city, loc.position), taken_spots,
			amounts.size())
	for i: int in mini(spots.size(), amounts.size()):
		var c := BattleState.Crate.new()
		c.pos = Vector2(spots[i]) + Vector2(0.5, 0.5)
		c.kind = amounts[i]["kind"]
		c.amount = amounts[i]["amount"]
		battle.crates.append(c)


static func _crate_spots(battle: BattleState, around: Vector2i, avoid: Array[Vector2i], n: int) -> Array[Vector2i]:
	var options: Array[Vector2i] = []
	for dy: int in range(-CRATE_RADIUS, CRATE_RADIUS + 1):
		for dx: int in range(-CRATE_RADIUS, CRATE_RADIUS + 1):
			var t: Vector2i = around + Vector2i(dx, dy)
			if battle.walkable(t) and not t in avoid and Vector2(dx, dy).length() >= CRATE_MIN_DISTANCE:
				options.append(t)
	options.sort_custom(func(a: Vector2i, c: Vector2i) -> bool:
		return Vector2(a).distance_squared_to(Vector2(around)) < Vector2(c).distance_squared_to(Vector2(around)))
	var out: Array[Vector2i] = []
	for t: Vector2i in options:
		var ok: bool = true
		for o: Vector2i in out:
			ok = ok and Vector2(o).distance_to(Vector2(t)) >= CRATE_SPACING
		if ok:
			out.append(t)
			if out.size() >= n:
				break
	return out


## Soldado parado ao lado de uma caixa: pega (sem atirar nesse tempo). Devolve se saqueou.
static func _loot(battle: BattleState, u: BattleUnit, b: BalanceConfig, dt: float) -> bool:
	if battle.crates.is_empty() or not u.path.is_empty() or u.order == BattleUnit.Order.RETREAT \
			or u.order == BattleUnit.Order.ATTACK or battle.room < 1.0:
		return false
	for c: BattleState.Crate in battle.crates:
		if not c.taken and c.busy_at != battle.time and u.pos.distance_to(c.pos) <= LOOT_REACH:
			c.busy_at = battle.time
			c.progress += dt
			u.acting = ACT_SECONDS
			u.facing = c.pos - u.pos
			if c.progress >= b.loot_seconds:
				_take(battle, c)
			return true
	return false


## Pega o que couber da caixa; o resto continua nela.
static func _take(battle: BattleState, c: BattleState.Crate) -> void:
	var got: float = minf(c.amount, battle.room)
	if got <= 0.0:
		return
	battle.room -= got
	battle.looted.set_amount(c.kind, battle.looted.amount(c.kind) + got)
	c.amount -= got
	c.progress = 0.0
	c.taken = c.amount < 1.0


static func _spawn_wave(battle: BattleState, b: BalanceConfig, dt: float) -> void:
	battle.wave_timer -= dt
	if battle.wave_timer > 0.0 or battle.pool <= 0:
		return
	battle.wave_timer = b.battle_wave_interval
	var room: int = b.battle_max_alive - battle.enemy_units().size()
	var n: int = mini(mini(b.battle_wave_size, battle.pool), maxi(room, 0))
	for _k: int in n:
		var z: BattleUnit = _add(battle, BattleUnit.Kind.ZOMBIE, _spawn_point(battle))
		z.name = "Infectado"
		z.hp = b.battle_zombie_hp
		z.max_hp = z.hp
		z.damage = b.battle_zombie_damage
		z.speed = b.battle_zombie_speed
		battle.pool -= 1


# --- terreno ---------------------------------------------------------------

static func _add(battle: BattleState, kind: BattleUnit.Kind, pos: Vector2) -> BattleUnit:
	var u := BattleUnit.new()
	u.id = battle.next_id
	battle.next_id += 1
	u.kind = kind
	u.pos = pos
	battle.units.append(u)
	return u


## Prédios e marcos bloqueiam; objetos soltos (carros, árvores) não.
static func _build_ground(battle: BattleState, city: CityLayout) -> void:
	var r: Rect2i = battle.rect
	battle.blocked.resize(r.size.x * r.size.y)
	battle.blocked.fill(0)
	var kit: CityKit = CityKit.load_default()
	for i: int in city.names.size():
		var piece: CityKit.Piece = kit.piece(city.names[i])
		if piece == null or piece.prop != &"":
			continue
		var at := Vector2i(floori(city.positions[i].x), floori(city.positions[i].y))
		var area := Rect2i(at, piece.foot).intersection(r)
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				battle.blocked[(y - r.position.y) * r.size.x + (x - r.position.x)] = 1
	# a rua nunca fica bloqueada (o grupo e as entradas dos marcos estão nela)
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			if city.is_road(x, y):
				battle.blocked[(y - r.position.y) * r.size.x + (x - r.position.x)] = 0
	var g := AStarGrid2D.new()
	g.region = r
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			if battle.blocked[(y - r.position.y) * r.size.x + (x - r.position.x)] != 0:
				g.set_point_solid(Vector2i(x, y))
	battle.grid = g


## Pisos que o grupo não alcança (cercados por prédios) ficam bloqueados: ninguém nasce
## nem fica preso neles.
static func _keep_reachable(battle: BattleState, center: Vector2i) -> void:
	var start: Vector2i = _nearest_walkable(battle, center)
	if start == Vector2i(-1, -1):
		return
	var r: Rect2i = battle.rect
	var seen := PackedByteArray()
	seen.resize(r.size.x * r.size.y)
	var queue: Array[Vector2i] = [start]
	seen[(start.y - r.position.y) * r.size.x + (start.x - r.position.x)] = 1
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + d
			if battle.walkable(n):
				var i: int = (n.y - r.position.y) * r.size.x + (n.x - r.position.x)
				if seen[i] == 0:
					seen[i] = 1
					queue.append(n)
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var i: int = (y - r.position.y) * r.size.x + (x - r.position.x)
			if seen[i] == 0 and battle.blocked[i] == 0:
				battle.blocked[i] = 1
				battle.grid.set_point_solid(Vector2i(x, y))


static func _path(battle: BattleState, from: Vector2, to: Vector2i) -> PackedVector2Array:
	var out := PackedVector2Array()
	var a: Vector2i = _nearest_walkable(battle, Vector2i(floori(from.x), floori(from.y)))
	var z: Vector2i = _nearest_walkable(battle, to)
	if a == Vector2i(-1, -1) or z == Vector2i(-1, -1):
		return out
	var ids: Array[Vector2i] = battle.grid.get_id_path(a, z)
	for k: int in range(1, ids.size()):
		out.append(Vector2(ids[k]))
	if ids.size() == 1 or (ids.is_empty() and a == z):
		out.append(Vector2(z))
	return out


static func _nearest_walkable(battle: BattleState, tile: Vector2i) -> Vector2i:
	var t := Vector2i(clampi(tile.x, battle.rect.position.x, battle.rect.end.x - 1),
			clampi(tile.y, battle.rect.position.y, battle.rect.end.y - 1))
	if battle.walkable(t):
		return t
	for radius: int in range(1, 8):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) == radius and battle.walkable(t + Vector2i(dx, dy)):
					return t + Vector2i(dx, dy)
	return Vector2i(-1, -1)


## `n` pisos livres perto de `center` (busca em largura), para posicionar um grupo.
static func _free_tiles(battle: BattleState, center: Vector2i, n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var start: Vector2i = _nearest_walkable(battle, center)
	if start == Vector2i(-1, -1):
		out.append(center)
		return out
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty() and out.size() < maxi(n, 1):
		var t: Vector2i = queue.pop_front()
		out.append(t)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nt: Vector2i = t + d
			if not seen.has(nt) and battle.walkable(nt):
				seen[nt] = true
				queue.append(nt)
	return out


static func _on_border(battle: BattleState, pos: Vector2) -> bool:
	var t := Vector2i(floori(pos.x), floori(pos.y))
	var r: Rect2i = battle.rect
	return t.x == r.position.x or t.y == r.position.y or t.x == r.end.x - 1 or t.y == r.end.y - 1


static func _border_tiles(battle: BattleState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r: Rect2i = battle.rect
	for x: int in range(r.position.x, r.end.x):
		for y: int in [r.position.y, r.end.y - 1]:
			if battle.walkable(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	for y: int in range(r.position.y + 1, r.end.y - 1):
		for x: int in [r.position.x, r.end.x - 1]:
			if battle.walkable(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


static func _nearest_border(battle: BattleState, pos: Vector2) -> Vector2i:
	var best := Vector2i(floori(pos.x), floori(pos.y))
	var best_d: float = INF
	for t: Vector2i in _border_tiles(battle):
		var d: float = pos.distance_squared_to(Vector2(t) + Vector2(0.5, 0.5))
		if d < best_d:
			best_d = d
			best = t
	return best


## Pisos da borda do lado para onde aponta `toward` (todos se ele não tiver lado).
static func _spawn_side(battle: BattleState, toward: Vector2) -> Array[Vector2i]:
	var all: Array[Vector2i] = _border_tiles(battle)
	if toward.length_squared() < 0.01:
		return all
	var r: Rect2i = battle.rect
	var out: Array[Vector2i] = []
	for t: Vector2i in all:
		var on_side: bool
		if absf(toward.x) >= absf(toward.y):
			on_side = t.x == (r.end.x - 1 if toward.x > 0.0 else r.position.x)
		else:
			on_side = t.y == (r.end.y - 1 if toward.y > 0.0 else r.position.y)
		if on_side:
			out.append(t)
	return out if not out.is_empty() else all


static func _spawn_point(battle: BattleState) -> Vector2:
	if battle.spawn_tiles.is_empty():
		return Vector2(battle.rect.get_center())
	var t: Vector2i = battle.spawn_tiles[battle.rng.randi_range(0, battle.spawn_tiles.size() - 1)]
	return Vector2(t) + Vector2(0.25 + battle.rng.randf() * 0.5, 0.25 + battle.rng.randf() * 0.5)


static func _raid(state: GameState, id: int) -> RaidState:
	for r: RaidState in state.raids:
		if r.id == id:
			return r
	return null


static func _horde(state: GameState, id: int) -> HordeState:
	for h: HordeState in state.hordes:
		if h.id == id:
			return h
	return null
