class_name PartyRules
extends RefCounted

const TRAIL_KEPT: int = 16
## Distância (pisos) em que um grupo recolhe o herói caído.
const RESCUE_REACH: float = 1.5
## Distância (pisos) do grupo até a área de um prédio para vasculhá-lo.
const SEARCH_REACH: float = 1.6
## Grupo do herói andando pela cidade procedural (ADR-062/063). Por hora: sustento →
## andar pelas ruas → contatos (hordas perto, região rebelde) → entrar na base.
## Velocidade, sustento, combustível e fome iguais aos das expedições (Go).


## Piso de rua da base: o mais perto do local da base.
static func home_tile(data: GameData) -> Vector2i:
	var pos: Vector2i = data.world.location(data.world.home_location).position
	return CityPaths.nearest_road(data.city, pos)


## Mochila do grupo (soma de todos os recursos).
static func capacity(soldiers: int, b: BalanceConfig) -> float:
	return (soldiers + 1) * b.party_carry_per_person


static func load_of(bag: ResourceBag) -> float:
	var total: float = 0.0
	for kind: ResourceType.Kind in ResourceType.all():
		total += bag.amount(kind)
	return total


static func launch(state: GameState, data: GameData, hero: StringName, soldier_ids: Array[int],
		supplies: ResourceBag) -> PartyState:
	var p := PartyState.new()
	p.hero = hero
	if hero != &"":
		state.base.heroes.erase(hero)
	for id: int in soldier_ids:
		for s: SoldierState in state.base.soldiers:
			if s.id == id:
				p.members.append(s)
				state.base.soldiers.erase(s)
				break
	p.supplies = supplies.duplicate_bag()
	state.base.stock = state.base.stock.sub(supplies)
	p.tile = Vector2(home_tile(data)) + Vector2(0.5, 0.5)
	p.region = _region_at(data, p.tile)
	state.party = p
	_reveal(state, data, p)
	state.events.add(state.hour, "%s saiu da base com %d soldados." % [leader_name(p, data), p.members.size()], false)
	return p


## "Natanny" ou "O grupo de resgate" (grupo sem herói).
static func leader_name(p: PartyState, data: GameData) -> String:
	if p.hero != &"" and data.heroes.has(p.hero):
		return data.heroes[p.hero].display_name
	return "O grupo de resgate"


## Caminho até `target` (piso de rua). Devolve se há caminho.
static func move_to(state: GameState, data: GameData, target: Vector2i, returning: bool = false) -> bool:
	var p: PartyState = state.party
	var from: Vector2i = _current_tile(p)
	var path: PackedVector2Array = CityPaths.find(data.city, from, target, BlockRules.tiles(state))
	p.task_kind = &""
	if path.is_empty() and from != target:
		return false
	p.path = path
	p.returning = returning
	if not path.is_empty():
		p.cleared_location = &""
	return true


static func tick(state: GameState, data: GameData) -> void:
	_tick_fallen(state, data)
	var p: PartyState = state.party
	if p == null or data.city == null or p.has_contact():
		return
	_consume(state, data, p)
	if state.party == null:
		return
	if p.task_kind != &"":
		_work(state, data, p)
		_check_hordes(state, data, p)
		return
	_follow(state, data, p)
	if p.is_moving():
		_walk(state, data, p)
	if p.returning and not p.is_moving():
		enter_base(state, data, p)
	else:
		_check_hordes(state, data, p)


## Posição de uma horda em pisos: pelas ruas da rota quando marchando na cidade.
static func horde_tile(h: HordeState, data: GameData) -> Vector2:
	var next: StringName = h.next_location()
	if h.phase != HordeState.Phase.MARCHING or next == &"":
		return Vector2(data.world.location(h.current_location()).position)
	var t: float = clampf(h.leg_progress / HordeRules.leg_hours(h, data), 0.0, 1.0)
	for r: RouteDefinition in data.world.routes_from(h.current_location()):
		if r.other_end(h.current_location()) == next and r.street_path.size() > 1:
			var pts := PackedVector2Array()
			pts.append(Vector2(data.world.location(h.current_location()).position))
			var street: PackedVector2Array = r.street_path.duplicate()
			if r.from_id != h.current_location():
				street.reverse()
			for s: Vector2 in street:
				pts.append(s + Vector2(0.5, 0.5))
			pts.append(Vector2(data.world.location(next).position))
			return _along(pts, t)
	return HordeRules.map_position(h, data)


## Posição de uma expedição em pisos, pelas ruas da rota.
static func expedition_tile(e: ExpeditionState, data: GameData) -> Vector2:
	var next: StringName = e.next_location()
	var hours: int = ExpeditionQueries.leg_hours(e, data)
	if next == &"" or hours <= 0:
		return Vector2(data.world.location(e.current_location()).position)
	return _street_point(data, e.current_location(), next, clampf(e.leg_progress / hours, 0.0, 1.0))


## O grupo do herói anda a até convoy_escort_tiles pisos da expedição (escolta).
static func escorting(state: GameState, data: GameData, e: ExpeditionState) -> bool:
	var p: PartyState = state.party
	if p == null or data.city == null:
		return false
	return expedition_tile(e, data).distance_to(p.tile) <= data.balance.convoy_escort_tiles


static func _street_point(data: GameData, from: StringName, to: StringName, t: float) -> Vector2:
	for r: RouteDefinition in data.world.routes_from(from):
		if r.other_end(from) == to and r.street_path.size() > 1:
			var pts := PackedVector2Array([Vector2(data.world.location(from).position)])
			var street: PackedVector2Array = r.street_path.duplicate()
			if r.from_id != from:
				street.reverse()
			for s: Vector2 in street:
				pts.append(s + Vector2(0.5, 0.5))
			pts.append(Vector2(data.world.location(to).position))
			return _along(pts, t)
	return Vector2(data.world.location(from).position).lerp(Vector2(data.world.location(to).position), t)


static func _along(pts: PackedVector2Array, t: float) -> Vector2:
	var total: float = 0.0
	for i: int in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var left: float = t * total
	for i: int in pts.size() - 1:
		var seg: float = pts[i].distance_to(pts[i + 1])
		if left <= seg:
			return pts[i].lerp(pts[i + 1], left / maxf(seg, 0.001))
		left -= seg
	return pts[pts.size() - 1]


static func _consume(state: GameState, data: GameData, p: PartyState) -> void:
	var b: BalanceConfig = data.balance
	var food: float = b.soldier_upkeep.food * p.size() / 24.0
	var ammo: float = b.soldier_upkeep.ammo * p.size() / 24.0
	var hungry: bool = p.supplies.amount(ResourceType.Kind.FOOD) < food
	p.supplies.set_amount(ResourceType.Kind.FOOD, maxf(0.0, p.supplies.amount(ResourceType.Kind.FOOD) - food))
	p.supplies.set_amount(ResourceType.Kind.AMMO, maxf(0.0, p.supplies.amount(ResourceType.Kind.AMMO) - ammo))
	if p.is_moving():
		var fuel: float = b.fuel_per_soldier_hour * p.size()
		p.supplies.set_amount(ResourceType.Kind.FUEL, maxf(0.0, p.supplies.amount(ResourceType.Kind.FUEL) - fuel))
	if not hungry:
		p.starving_hours = 0
		return
	p.starving_hours += 1
	if p.starving_hours % b.famine_interval_hours == 0:
		var dead: int = PopulationRules.loss_of(p.members.size(), b.famine_loss)
		for _i: int in dead:
			p.members.remove_at(state.rng.randi_range(0, p.members.size() - 1))
		if dead > 0:
			state.events.add(state.hour, "Fome no grupo do herói: %d soldado(s) morreram." % dead, true)


## Anda travel_speed pisos (metade sem combustível, como as expedições do Go), parando
## ao entrar numa região rebelde com rebeldes ativos.
static func _walk(state: GameState, data: GameData, p: PartyState) -> void:
	var budget: float = data.balance.travel_speed
	if p.supplies.amount(ResourceType.Kind.FUEL) <= 0.0:
		budget *= 0.5
	var blocked: Array[Vector2i] = BlockRules.tiles(state)
	while budget > 0.0 and p.is_moving():
		if Vector2i(p.path[0]) in blocked and not _detour(state, data, p, blocked):
			return
		var next: Vector2 = p.path[0] + Vector2(0.5, 0.5)
		var d: float = p.tile.distance_to(next)
		if d > budget:
			p.tile = p.tile.move_toward(next, budget)
			return
		p.tile = next
		budget -= d
		p.path.remove_at(0)
		p.trail.append(next - Vector2(0.5, 0.5))
		if p.trail.size() > TRAIL_KEPT:
			p.trail.remove_at(0)
		_try_rescue(state, data, p)
		_reveal(state, data, p)
		if _entered_region(state, data, p):
			return
	if not p.is_moving():
		_arrive(state, data, p)


static func _entered_region(state: GameState, data: GameData, p: PartyState) -> bool:
	var r: int = _region_at(data, p.tile)
	if r == p.region:
		return false
	p.region = r
	var id: StringName = data.city.region_kinds[r]
	var region: RegionState = state.world.region(id)
	if region.knowledge == RegionState.Knowledge.UNKNOWN:
		region.knowledge = RegionState.Knowledge.SIGHTED
		state.world.version += 1
	if r == p.warned_region:
		return false
	if RebelRules.is_awake(state) and region.controller == Faction.Kind.REBELS and region.faction_soldiers > 0:
		p.warned_region = r
		p.path.clear()
		p.returning = false
		p.contact_kind = &"rebels"
		p.contact_region = id
		state.events.add(state.hour, "%s entrou em território rebelde (%s)." % [leader_name(p, data),
				data.world.region(id).display_name], true)
		return true
	return false


## Fim do caminho: num local, o grupo o explora.
static func _arrive(state: GameState, data: GameData, p: PartyState) -> void:
	if p.returning:
		return
	var here: Vector2i = _current_tile(p)
	for l: LocationDefinition in data.world.locations:
		if CityPaths.nearest_road(data.city, l.position) == here:
			var known: bool = state.world.location(l.id).discovered
			if DiscoveryRules.explore_location(l.id, data.world, state.world):
				state.world.version += 1
			state.events.add(state.hour, "O grupo do herói chegou a %s%s." % [l.display_name,
					"" if known else " (novo local)"], false)
			return


static func _check_hordes(state: GameState, data: GameData, p: PartyState) -> void:
	var reach: float = data.balance.party_contact_tiles
	var near: Array[int] = []
	for h: HordeState in state.hordes:
		if horde_tile(h, data).distance_to(p.tile) <= reach:
			near.append(h.id)
			if not h.id in p.warned_hordes and not p.has_contact():
				p.path.clear()
				p.returning = false
				p.contact_kind = &"horde"
				p.contact_id = h.id
				state.events.add(state.hour, "Contato: %s avistou uma horda de %d infectados." % [
						leader_name(p, data).to_lower() if p.hero == &"" else leader_name(p, data), roundi(h.count)], true)
	p.warned_hordes = near
	var near_packs: Array[int] = []
	for pack: PackState in state.packs:
		if pack.tile.distance_to(p.tile) <= reach:
			near_packs.append(pack.id)
			if not pack.id in p.warned_packs and not p.has_contact():
				p.path.clear()
				p.returning = false
				p.contact_kind = &"pack"
				p.contact_id = pack.id
				state.events.add(state.hour, "Contato: um bando de %d infectados alcançou %s." % [roundi(pack.count),
						leader_name(p, data)], true)
	p.warned_packs = near_packs
	if p.has_contact():
		p.pursue_kind = &""


static func enter_base(state: GameState, data: GameData, p: PartyState) -> void:
	state.base.soldiers.append_array(p.members)
	var heroes: Array[StringName] = p.carried.duplicate()
	if p.hero != &"":
		heroes.push_front(p.hero)
	for h: StringName in heroes:
		if not h in state.base.heroes:
			state.base.heroes.append(h)
	state.base.stock = state.base.stock.add(p.supplies)
	state.base.population += p.survivors
	state.party = null
	state.events.add(state.hour, "%s voltou à base com %d soldados." % [leader_name(p, data), p.members.size()], false)


## Rua bloqueada no caminho: refaz até o mesmo destino desviando; sem desvio, para.
static func _detour(state: GameState, data: GameData, p: PartyState, blocked: Array[Vector2i]) -> bool:
	var goal := Vector2i(p.path[p.path.size() - 1])
	var path: PackedVector2Array = CityPaths.find(data.city, _current_tile(p), goal, blocked)
	if path.is_empty():
		p.path.clear()
		p.returning = false
		state.events.add(state.hour, "Rua bloqueada: %s parou sem caminho até o destino." % leader_name(p, data), true)
		return false
	p.path = path
	return true


## Locais a até party_reveal_tiles pisos são descobertos (ADR-068).
static func _reveal(state: GameState, data: GameData, p: PartyState) -> void:
	for l: LocationDefinition in data.world.locations:
		if state.world.location(l.id).discovered or Vector2(l.position).distance_to(p.tile) > data.balance.party_reveal_tiles:
			continue
		DiscoveryRules.explore_location(l.id, data.world, state.world)
		state.events.add(state.hour, "%s descobriu %s." % [leader_name(p, data), l.display_name], false)


## Prédio comum (objeto da cidade) ao lado do grupo parado e ainda não vasculhado (-1 se nenhum).
static func searchable_building(state: GameState, data: GameData) -> int:
	var p: PartyState = state.party
	if p == null or data.city == null or p.is_moving():
		return -1
	var kit: CityKit = CityKit.load_default()
	var city: CityLayout = data.city
	var best: int = -1
	var best_d: float = SEARCH_REACH
	for i: int in city.names.size():
		var piece: CityKit.Piece = kit.piece(city.names[i])
		if piece == null or piece.prop != &"" or piece.landmark != &"" or state.searched.has(i):
			continue
		var area := Rect2(city.positions[i], Vector2(piece.foot))
		var nearest := Vector2(clampf(p.tile.x, area.position.x, area.end.x), clampf(p.tile.y, area.position.y, area.end.y))
		var d: float = nearest.distance_to(p.tile)
		if d <= best_d:
			best_d = d
			best = i
	return best


static func start_task(state: GameState, data: GameData, kind: StringName, index: int, tile: Vector2i) -> void:
	var p: PartyState = state.party
	p.path.clear()
	p.pursue_kind = &""
	p.task_kind = kind
	p.task_index = index
	p.task_tile = tile
	p.task_hours = data.balance.search_hours if kind == &"search" else data.balance.block_clear_hours


static func _work(state: GameState, data: GameData, p: PartyState) -> void:
	p.task_hours -= 1
	if p.task_hours > 0:
		return
	var kind: StringName = p.task_kind
	p.task_kind = &""
	if kind == &"clear":
		var b: BlockState = BlockRules.at(state, p.task_tile)
		if b != null:
			state.blocks.erase(b)
			p.supplies.set_amount(ResourceType.Kind.MATERIALS, maxf(0.0, p.supplies.amount(ResourceType.Kind.MATERIALS)
					- data.balance.block_clear_materials))
			state.world.version += 1
			state.events.add(state.hour, "%s liberou a rua (%s)." % [leader_name(p, data), BlockState.NAMES[b.kind].to_lower()], false)
		return
	_search_result(state, data, p)


## Resultado do vasculhar: nada, recurso, sobrevivente ou infectados (ADR-068).
static func _search_result(state: GameState, data: GameData, p: PartyState) -> void:
	var b: BalanceConfig = data.balance
	state.searched.append(p.task_index)
	var roll: float = state.rng.randf()
	var who: String = leader_name(p, data)
	if roll < b.search_chances[0]:
		state.events.add(state.hour, "%s vasculhou um prédio: nada de útil." % who, false)
	elif roll < b.search_chances[0] + b.search_chances[1]:
		var kinds: Array[ResourceType.Kind] = ResourceType.all()
		var kind: ResourceType.Kind = kinds[state.rng.randi_range(0, kinds.size() - 1)]
		var room: float = maxf(0.0, capacity(p.members.size(), b) - load_of(p.supplies))
		var amount: float = minf(state.rng.randi_range(b.search_resource_range.x, b.search_resource_range.y), floorf(room))
		p.supplies.set_amount(kind, p.supplies.amount(kind) + amount)
		var found: String = "%d de %s" % [roundi(amount), ResourceType.display_name(kind).to_lower()] if amount > 0.0 \
				else "suprimentos, mas a mochila está cheia"
		state.events.add(state.hour, "%s vasculhou um prédio: %s." % [who, found], false)
	elif roll < b.search_chances[0] + b.search_chances[1] + b.search_chances[2]:
		p.survivors += 1
		state.events.add(state.hour, "%s achou um sobrevivente escondido; ele vai junto até a base." % who, true)
	else:
		var pack := PackState.new()
		pack.id = state.next_pack_id
		state.next_pack_id += 1
		pack.region = data.city.region_kinds[_region_at(data, p.tile)]
		pack.count = state.rng.randi_range(b.search_infected_range.x, b.search_infected_range.y)
		pack.tile = p.tile
		pack.ambush = true
		state.packs.append(pack)
		state.world.version += 1
		state.events.add(state.hour, "Infectados saíram do prédio que %s vasculhava!" % who, true)


## Persegue uma horda ou um bando (ADR-067). Devolve se o alvo existe e há caminho.
static func pursue(state: GameState, data: GameData, kind: StringName, id: int) -> bool:
	var p: PartyState = state.party
	p.pursue_kind = kind
	p.pursue_id = id
	p.returning = false
	if not _follow(state, data, p):
		p.pursue_kind = &""
		return false
	return true


## Posição do alvo da perseguição (Vector2.INF se ele não existe mais).
static func pursuit_tile(state: GameState, data: GameData, kind: StringName, id: int) -> Vector2:
	if kind == &"pack":
		var pack: PackState = PackRules.pack(state, id)
		return pack.tile if pack != null else Vector2.INF
	for h: HordeState in state.hordes:
		if h.id == id:
			return horde_tile(h, data)
	return Vector2.INF


## Refaz o caminho até o alvo perseguido (a cada hora; o alvo anda).
static func _follow(state: GameState, data: GameData, p: PartyState) -> bool:
	if p.pursue_kind == &"":
		return false
	var at: Vector2 = pursuit_tile(state, data, p.pursue_kind, p.pursue_id)
	if at == Vector2.INF:
		p.pursue_kind = &""
		return false
	var goal: Vector2i = CityPaths.nearest_road(data.city, Vector2i(floori(at.x), floori(at.y)))
	var from: Vector2i = _current_tile(p)
	if goal == Vector2i(-1, -1):
		return false
	p.path = CityPaths.find(data.city, from, goal, BlockRules.tiles(state))
	return not p.path.is_empty() or from == goal


## Recua sem lutar: volta até party_retreat_tiles pisos pelo caminho feito.
static func retreat(state: GameState, data: GameData) -> void:
	var p: PartyState = state.party
	var back := PackedVector2Array()
	var here := Vector2(_current_tile(p))
	for i: int in range(p.trail.size() - 1, -1, -1):
		if p.trail[i] == here and back.is_empty():
			continue
		back.append(p.trail[i])
		if back.size() >= data.balance.party_retreat_tiles:
			break
	var post_attack: bool = p.contact_kind == &"post_horde" or p.contact_kind == &"post_raid"
	p.contact_kind = &""
	p.contact_id = -1
	p.contact_region = &""
	if post_attack:
		state.events.add(state.hour, "%s deixou a guarnição defender o posto sozinha." % leader_name(p, data), false)
		return
	p.path = back
	p.returning = false
	state.events.add(state.hour, "%s recuou sem lutar." % leader_name(p, data), false)


## Aplica o resultado de uma batalha tática (ADR-064).
static func apply_battle(state: GameState, data: GameData, battle: BattleState) -> void:
	var p: PartyState = state.party
	p.contact_kind = &""
	p.contact_id = -1
	p.contact_region = &""
	var dead: Dictionary[int, bool] = {}
	for u: BattleUnit in battle.units:
		if u.kind == BattleUnit.Kind.SOLDIER and u.dead:
			dead[u.soldier_id] = true
	var post: PostState = PostRules.post_at(state, battle.post_id) if battle.post_id != &"" else null
	if post != null:
		var kept: Array[SoldierState] = []
		for s: SoldierState in post.garrison:
			if not dead.has(s.id):
				kept.append(s)
		post.garrison = kept
		# a munição da batalha veio do grupo e do posto; o que sobrou volta primeiro ao grupo
		var party_ammo: float = p.supplies.amount(ResourceType.Kind.AMMO)
		post.stock.set_amount(ResourceType.Kind.AMMO, maxf(0.0, battle.ammo - party_ammo))
		battle.ammo = minf(battle.ammo, party_ammo)
	var alive: Array[SoldierState] = []
	for s: SoldierState in p.members:
		if not dead.has(s.id):
			alive.append(s)
	p.members = alive
	p.supplies.set_amount(ResourceType.Kind.AMMO, maxf(0.0, battle.ammo))
	var foe: String
	if battle.enemy == BattleState.Enemy.LOCATION:
		var loc: LocationDefinition = data.world.location(battle.location_id)
		foe = "os infectados de %s" % loc.display_name
		var region: RegionState = state.world.region(loc.region_id)
		region.infected = maxf(0.0, region.infected - battle.kills)
		var site: LocationState = state.world.location(battle.location_id)
		site.stock = site.stock.sub(battle.looted)
		p.supplies = p.supplies.add(battle.looted)
		if battle.outcome == BattleState.Outcome.VICTORY:
			p.cleared_location = battle.location_id
		if not battle.looted.is_zero():
			state.events.add(state.hour, "Saque em %s: %s." % [loc.display_name, battle.looted.describe_whole()], false)
		state.world.version += 1
	elif battle.enemy == BattleState.Enemy.HORDE:
		foe = "uma horda"
		for h: HordeState in state.hordes.duplicate():
			if h.id == battle.horde_id:
				h.count = maxf(0.0, h.count - battle.kills)
				h.target = maxf(0.0, h.target - battle.kills)
				if h.count < 1.0:
					state.hordes.erase(h)
					state.events.add(state.hour, "A horda foi destruída pelo grupo do herói.", true)
	elif battle.enemy == BattleState.Enemy.PACK:
		foe = "um bando errante"
		var pack: PackState = PackRules.pack(state, battle.horde_id)
		if pack != null:
			pack.count = maxf(0.0, pack.count - battle.kills)
			if pack.count < 1.0:
				PackRules.remove(state, data, pack)
				state.events.add(state.hour, "O bando errante foi destruído.", false)
	elif battle.raid_id >= 0:
		foe = "a incursão rebelde"
		for r: RaidState in state.raids.duplicate():
			if r.id == battle.raid_id:
				r.soldiers = maxi(0, r.soldiers - battle.kills)
				if r.soldiers <= 0:
					state.raids.erase(r)
					state.events.add(state.hour, "A incursão rebelde foi destruída.", false)
		state.world.version += 1
	else:
		foe = "os rebeldes"
		var region: RegionState = state.world.region(battle.region_id)
		region.faction_soldiers = maxi(0, region.faction_soldiers - battle.kills)
		state.world.version += 1
	for s: SoldierState in p.members:
		s.add_history(state.hour, "Lutou contra %s ao lado do herói." % foe)
	var result: String = {BattleState.Outcome.VICTORY: "vitória", BattleState.Outcome.RETREAT: "recuo",
			BattleState.Outcome.WIPED: "grupo derrotado"}.get(battle.outcome, "fim")
	state.events.add(state.hour, "Batalha contra %s (%s): %d abates, %d soldado(s) mortos." % [foe, result,
			battle.kills, battle.fallen.size()], battle.outcome != BattleState.Outcome.VICTORY)
	if post != null and post.garrison.is_empty():
		PostDefense.fall(state, data, post, foe)
	if battle.hero_fallen and p.hero != &"":
		state.fallen_hero = p.hero
		state.fallen_tile = battle.hero_fallen_at
		state.fallen_until = state.hour + data.balance.hero_rescue_hours
		state.events.add(state.hour, "%s caiu ferido. Um grupo de resgate tem %d h para buscá-lo." % [
				leader_name(p, data), data.balance.hero_rescue_hours], true)
		p.hero = &""
	if p.hero == &"" and p.members.is_empty():
		for h: StringName in p.carried:
			state.fallen_hero = h if state.fallen_hero == &"" else state.fallen_hero
		state.party = null
	elif p.hero == &"":
		move_to(state, data, home_tile(data), true)


## Defender o posto atacado: o grupo vai até a entrada dele antes da batalha.
static func move_to_post(state: GameState, data: GameData, post_id: StringName) -> void:
	var p: PartyState = state.party
	p.tile = Vector2(CityPaths.nearest_road(data.city, data.world.location(post_id).position)) + Vector2(0.5, 0.5)
	p.path.clear()
	p.region = _region_at(data, p.tile)


## Local com estoque onde o grupo está parado (&"" se nenhum).
static func location_here(state: GameState, data: GameData) -> StringName:
	var p: PartyState = state.party
	if p == null or data.city == null or p.is_moving():
		return &""
	var here: Vector2i = _current_tile(p)
	for l: LocationDefinition in data.world.locations:
		if l.id != data.world.home_location and CityPaths.nearest_road(data.city, l.position) == here:
			return l.id
	return &""


## Grupo passando perto do herói caído: ele se junta ao grupo.
static func _try_rescue(state: GameState, data: GameData, p: PartyState) -> void:
	if state.fallen_hero == &"" or p.tile.distance_to(state.fallen_tile) > RESCUE_REACH:
		return
	var hero: StringName = state.fallen_hero
	state.fallen_hero = &""
	state.fallen_until = -1
	if p.hero == &"":
		p.hero = hero
	else:
		p.carried.append(hero)
	state.events.add(state.hour, "%s foi resgatado." % data.heroes[hero].display_name, true)


static func _tick_fallen(state: GameState, data: GameData) -> void:
	if state.fallen_hero == &"" or state.hour < state.fallen_until:
		return
	var name: String = data.heroes[state.fallen_hero].display_name if data.heroes.has(state.fallen_hero) else "O herói"
	state.fallen_hero = &""
	state.fallen_until = -1
	state.events.add(state.hour, "%s não foi resgatado a tempo e morreu." % name, true)


static func _current_tile(p: PartyState) -> Vector2i:
	return Vector2i(floori(p.tile.x), floori(p.tile.y))


static func _region_at(data: GameData, tile: Vector2) -> int:
	var c: CityLayout = data.city
	var x: int = clampi(floori(tile.x), 0, c.size.x - 1)
	var y: int = clampi(floori(tile.y), 0, c.size.y - 1)
	return c.region[c.index(x, y)]
