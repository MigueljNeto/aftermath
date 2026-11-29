class_name PostRules
extends RefCounted
## Locais ocupados (ADR-066): ocupar depois de vencer a batalha do local, guarnição,
## civis produzindo o recurso do local e o sustento de quem está no posto.

## Recurso produzido por tipo de local (os demais não podem ser ocupados por ora).
const RESOURCE_BY_TYPE: Dictionary[StringName, ResourceType.Kind] = {
	&"supermarket": ResourceType.Kind.FOOD, &"fuel_station": ResourceType.Kind.FUEL,
	&"abandoned_hospital": ResourceType.Kind.MEDICINE, &"industrial_district": ResourceType.Kind.MATERIALS,
}
const MAX_LEVEL: int = 3


static func post_at(state: GameState, location_id: StringName) -> PostState:
	for p: PostState in state.posts:
		if p.location_id == location_id:
			return p
	return null


static func can_hold(data: GameData, location_id: StringName) -> bool:
	var loc: LocationDefinition = data.world.location(location_id)
	return loc != null and RESOURCE_BY_TYPE.has(loc.type_id)


static func resource_of(data: GameData, location_id: StringName) -> ResourceType.Kind:
	return RESOURCE_BY_TYPE[data.world.location(location_id).type_id]


## Limite de postos: 1 + nível do Centro logístico.
static func limit(state: GameState) -> int:
	return 1 + state.base.facility_level(BaseQueries.LOGISTICS)


static func slots(post: PostState, b: BalanceConfig) -> int:
	return b.post_civilian_slots[clampi(post.level, 1, b.post_civilian_slots.size()) - 1]


static func daily_production(post: PostState, b: BalanceConfig) -> float:
	return mini(post.civilians, slots(post, b)) * b.post_production_per_civilian


## Comida por dia de quem está no posto.
static func daily_food(post: PostState, b: BalanceConfig) -> float:
	return b.soldier_upkeep.food * post.garrison.size() + b.civilian_upkeep.food * post.civilians


static func occupy(state: GameState, data: GameData, location_id: StringName, soldier_ids: Array[int],
		bag: ResourceBag) -> PostState:
	var post := PostState.new()
	post.location_id = location_id
	post.founded_hour = state.hour
	post.escort = data.balance.convoy_escort
	post.next_convoy_hour = state.hour + data.balance.convoy_interval_days * 24
	state.posts.append(post)
	transfer(state, post, soldier_ids, [], bag, ResourceBag.new())
	state.party.cleared_location = &""
	state.world.version += 1
	state.events.add(state.hour, "%s ocupado: %d soldados de guarnição." % [data.world.location(location_id).display_name,
			post.garrison.size()], true)
	return post


## Troca entre o grupo do herói e o posto: soldados e recursos para o posto e de volta.
## Posto sem guarnição é abandonado (os civis voltam para a base).
static func transfer(state: GameState, post: PostState, to_post: Array[int], to_party: Array[int],
		bag_to_post: ResourceBag, bag_to_party: ResourceBag) -> void:
	var party: PartyState = state.party
	for id: int in to_post:
		for s: SoldierState in party.members:
			if s.id == id:
				party.members.erase(s)
				post.garrison.append(s)
				break
	for id: int in to_party:
		for s: SoldierState in post.garrison:
			if s.id == id:
				post.garrison.erase(s)
				party.members.append(s)
				break
	party.supplies = party.supplies.sub(bag_to_post).add(bag_to_party)
	post.stock = post.stock.add(bag_to_post).sub(bag_to_party)
	if post.garrison.is_empty():
		abandon(state, post)


static func abandon(state: GameState, post: PostState) -> void:
	state.base.population += post.civilians
	state.posts.erase(post)
	state.world.version += 1
	state.events.add(state.hour, "Posto abandonado: %d civis voltaram para a base." % post.civilians, true)


## Uma hora: produção dos civis e sustento de todos (fome como nas expedições).
static func tick(state: GameState, data: GameData) -> void:
	var b: BalanceConfig = data.balance
	for post: PostState in state.posts.duplicate():
		var kind: ResourceType.Kind = resource_of(data, post.location_id)
		post.stock.set_amount(kind, post.stock.amount(kind) + daily_production(post, b) / 24.0)
		var food: float = daily_food(post, b) / 24.0
		var have: float = post.stock.amount(ResourceType.Kind.FOOD)
		post.stock.set_amount(ResourceType.Kind.FOOD, maxf(0.0, have - food))
		if have >= food:
			post.starving_hours = 0
			continue
		post.starving_hours += 1
		if post.starving_hours % b.famine_interval_hours != 0:
			continue
		var soldiers: int = PopulationRules.loss_of(post.garrison.size(), b.famine_loss)
		var civilians: int = PopulationRules.loss_of(post.civilians, b.famine_loss)
		for _i: int in soldiers:
			post.garrison.remove_at(state.rng.randi_range(0, post.garrison.size() - 1))
		post.civilians -= civilians
		state.events.add(state.hour, "Fome no posto %s: %d soldados e %d civis morreram." % [
				data.world.location(post.location_id).display_name, soldiers, civilians], true)
		if post.garrison.is_empty():
			abandon(state, post)
