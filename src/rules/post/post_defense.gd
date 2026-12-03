class_name PostDefense
extends RefCounted
## Ataques a postos (ADR-066): a guarnição luta com as fórmulas da defesa da base (sem
## setores, fortificação, pesquisa nem atendimento médico); cada ruptura mata
## post_breach_civilian_loss dos civis; sem guarnição o posto cai (civis e estoque perdidos).


## Uma hora de horda atacando o posto.
static func horde_hour(state: GameState, data: GameData, post: PostState, h: HordeState) -> void:
	var b: BalanceConfig = data.balance
	var has_ammo: bool = post.stock.amount(ResourceType.Kind.AMMO) > 0.0
	var f: float = ExpeditionCombat.force(post.garrison, has_ammo, b)
	var kills: float = minf(h.count, f * b.kills_per_soldier)
	h.count -= kills
	if has_ammo:
		post.stock.set_amount(ResourceType.Kind.AMMO, maxf(0.0, post.stock.amount(ResourceType.Kind.AMMO) - kills * b.ammo_per_kill))
	var left: float = h.count
	var training: float = ExpeditionQueries.average_training(post.garrison)
	post.loss_acc += maxf(0.0, left - f) * b.soldier_loss_rate * (1.0 - 0.5 * training)
	var breach: float = left - f * b.breach_ratio
	if breach > 0.0:
		post.damage_acc += breach / b.breach_per_damage
	_settle(state, data, post, "a horda")


## Uma hora de incursão rebelde atacando o posto (fórmulas de RebelRules._fight).
static func raid_hour(state: GameState, data: GameData, post: PostState, r: RaidState) -> void:
	var b: BalanceConfig = data.balance
	var defense: float = ExpeditionCombat.force(post.garrison, post.stock.amount(ResourceType.Kind.AMMO) > 0.0, b)
	var attack: float = r.soldiers * RebelRules.efficiency(data)
	var ammo: float = post.stock.amount(ResourceType.Kind.AMMO)
	post.stock.set_amount(ResourceType.Kind.AMMO, maxf(0.0, ammo - b.ammo_per_fight_hour * post.garrison.size()))
	r.loss_acc += defense * b.human_kill_rate
	while r.loss_acc >= 1.0 and r.soldiers > 0:
		r.loss_acc -= 1.0
		r.soldiers -= 1
	post.loss_acc += attack * b.human_kill_rate
	var excess: float = attack - defense * b.capture_ratio
	if excess > 0.0:
		post.capture_acc += excess / b.capture_per_force
		while post.capture_acc >= 1.0:
			post.capture_acc -= 1.0
			_loot(state, data, post)
			post.damage_acc += b.damage_per_level
	_settle(state, data, post, "os rebeldes")


## Baixas inteiras, rupturas e queda.
static func _settle(state: GameState, data: GameData, post: PostState, foe: String) -> void:
	var b: BalanceConfig = data.balance
	var name: String = data.world.location(post.location_id).display_name
	var dead: Array[String] = []
	while post.loss_acc >= 1.0 and not post.garrison.is_empty():
		post.loss_acc -= 1.0
		var s: SoldierState = post.garrison[state.rng.randi_range(0, post.garrison.size() - 1)]
		post.garrison.erase(s)
		dead.append(s.full_name())
	if not dead.is_empty():
		state.events.add(state.hour, "Posto %s: %d soldado(s) morto(s) contra %s: %s." % [name, dead.size(), foe,
				", ".join(dead)], true)
	while post.damage_acc >= b.damage_per_level:
		post.damage_acc -= b.damage_per_level
		var lost: int = mini(post.civilians, maxi(1, roundi(post.civilians * b.post_breach_civilian_loss)))
		if lost > 0:
			post.civilians -= lost
			state.events.add(state.hour, "Ruptura no posto %s: %d civis mortos." % [name, lost], true)
	state.world.version += 1
	if post.garrison.is_empty():
		fall(state, data, post, foe)


static func fall(state: GameState, data: GameData, post: PostState, foe: String) -> void:
	state.posts.erase(post)
	state.world.version += 1
	state.events.add(state.hour, "O posto %s caiu diante de %s: %d civis e o estoque foram perdidos." % [
			data.world.location(post.location_id).display_name, foe, post.civilians], true)


## Saque rebelde no posto: como na base (fração de alimentos e munição, com teto).
static func _loot(state: GameState, data: GameData, post: PostState) -> void:
	var b: BalanceConfig = data.balance
	for kind: ResourceType.Kind in [ResourceType.Kind.FOOD, ResourceType.Kind.AMMO]:
		var have: float = post.stock.amount(kind)
		var take: float = minf(b.loot_max, have * b.loot_fraction)
		post.stock.set_amount(kind, have - take)
		state.rebel_stock.set_amount(kind, state.rebel_stock.amount(kind) + take)


## Ataque começando num posto: com o grupo do herói a até post_defend_tiles pisos e sem
## outro contato, o jogo pausa e oferece defender (kind &"post_horde" ou &"post_raid").
static func offer(state: GameState, data: GameData, kind: StringName, enemy_id: int, post_id: StringName) -> void:
	var p: PartyState = state.party
	if p == null or data.city == null or p.has_contact():
		return
	var road: Vector2i = CityPaths.nearest_road(data.city, data.world.location(post_id).position)
	if (Vector2(road) + Vector2(0.5, 0.5)).distance_to(p.tile) > data.balance.post_defend_tiles:
		return
	p.contact_kind = kind
	p.contact_id = enemy_id
	p.contact_region = post_id
	p.path.clear()
	p.returning = false
