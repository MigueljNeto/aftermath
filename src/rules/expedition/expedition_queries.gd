class_name ExpeditionQueries
extends RefCounted
## Consultas puras sobre expedições (não alteram o estado).


static func expedition(state: GameState, id: int) -> ExpeditionState:
	for e: ExpeditionState in state.expeditions:
		if e.id == id:
			return e
	return null


static func active(state: GameState) -> Array[ExpeditionState]:
	var out: Array[ExpeditionState] = []
	for e: ExpeditionState in state.expeditions:
		if e.is_active():
			out.append(e)
	return out


## Expedições encerradas (voltaram ou foram perdidas), da mais recente para a mais antiga.
static func finished(state: GameState) -> Array[ExpeditionState]:
	var out: Array[ExpeditionState] = []
	for i: int in range(state.expeditions.size() - 1, -1, -1):
		var e: ExpeditionState = state.expeditions[i]
		if not e.is_active():
			out.append(e)
	return out


## Expedição em andamento da qual o soldado faz parte (null = está na base).
static func expedition_of(state: GameState, soldier_id: int) -> ExpeditionState:
	for e: ExpeditionState in active(state):
		for s: SoldierState in e.members:
			if s.id == soldier_id:
				return e
	return null


## Soldados fora da base (contam na capacidade do quartel).
static func soldiers_away(state: GameState) -> int:
	var n: int = 0
	for e: ExpeditionState in active(state):
		n += e.members.size()
	return n


## Expedições esperando decisão do jogador.
static func pending(state: GameState) -> Array[ExpeditionState]:
	var out: Array[ExpeditionState] = []
	for e: ExpeditionState in active(state):
		if e.pending_event != &"":
			out.append(e)
	return out


## Região onde a expedição está: no trecho, a primeira metade conta na região de
## onde saiu e a segunda na região para onde vai.
static func current_region(e: ExpeditionState, data: GameData) -> StringName:
	var next: StringName = e.next_location()
	if next != &"" and e.leg_progress * 2.0 >= leg_hours(e, data):
		return data.world.location(next).region_id
	return data.world.location(e.current_location()).region_id


## Rota do trecho atual (null se parada no destino ou na base).
static func leg_route(e: ExpeditionState, world: WorldDefinition) -> RouteDefinition:
	var next: StringName = e.next_location()
	if next == &"":
		return null
	for r: RouteDefinition in world.routes_from(e.current_location()):
		if r.other_end(e.current_location()) == next:
			return r
	return null


static func leg_hours(e: ExpeditionState, data: GameData) -> int:
	var r: RouteDefinition = leg_route(e, data.world)
	return WorldQueries.route_hours(r, data.world, data.balance) if r != null else 0


## Infectados por célula de 4×4 tiles na região (Go: combate por célula).
static func density(region_id: StringName, world_state: WorldState, data: GameData) -> float:
	var def: RegionDefinition = data.world.region(region_id)
	var cells: float = float(def.bounds.get_area()) / data.balance.cell_tiles
	return world_state.region(region_id).infected / cells


static func capacity(e: ExpeditionState, data: GameData) -> float:
	return data.balance.carry_per_soldier * e.members.size()


static func cargo_room(e: ExpeditionState, data: GameData) -> float:
	var used: float = 0.0
	for kind: ResourceType.Kind in ResourceType.all():
		used += e.cargo.amount(kind)
	return maxf(0.0, capacity(e, data) - used)


static func average_training(members: Array[SoldierState]) -> float:
	if members.is_empty():
		return 0.0
	var t: float = 0.0
	for s: SoldierState in members:
		t += s.training
	return t / members.size()


## Estimativa para planejar: horas de ida e volta (com coleta), perdas esperadas e
## suprimentos sugeridos. Usa só rotas conhecidas.
## Devolve {"hours": int (-1 sem caminho), "losses": float, "supplies": ResourceBag}.
static func estimate(state: GameState, data: GameData, destination: StringName, members: Array[SoldierState],
		objective: ExpeditionState.Objective) -> Dictionary:
	var b: BalanceConfig = data.balance
	var result: Dictionary = WorldQueries.shortest_path(data.world.home_location, destination, data.world, b,
			state.world, true)
	var hours: int = result["hours"]
	if hours < 0 or members.is_empty():
		return {"hours": -1, "losses": 0.0, "supplies": ResourceBag.new()}
	var path: Array[StringName] = result["path"]
	var n: int = members.size()
	var force: float = ExpeditionCombat.force(members, true, b)
	var training: float = average_training(members)
	var kps: float = ResearchRules.kills_per_soldier(state.base, b)
	var save: float = ResearchRules.medical_save(state.base, b)
	var losses: float = 0.0
	var kills: float = 0.0
	var travel_hours: float = 0.0
	for i: int in range(1, path.size()):
		var leg: float = 0.0
		for r: RouteDefinition in data.world.routes_from(path[i - 1]):
			if r.other_end(path[i - 1]) == path[i]:
				leg = WorldQueries.route_hours(r, data.world, b)
		travel_hours += leg * 2.0
		for region_id: StringName in [data.world.location(path[i - 1]).region_id, data.world.location(path[i]).region_id]:
			var hour: Vector2 = _hour_of_combat(density(region_id, state.world, data), force, training, b, kps)
			losses += hour.x * b.travel_attrition * leg # meia ida + meia volta
			kills += hour.y * leg
	var site_hours: float = b.collect_hours if objective == ExpeditionState.Objective.COLLECT else 0.0
	var site: Vector2 = _hour_of_combat(density(data.world.location(destination).region_id, state.world, data),
			force, training, b, kps)
	losses += site.x * b.travel_attrition * site_hours
	kills += site.y * site_hours
	var horde: HordeState = HordeRules.gathering_at(state, destination)
	if objective == ExpeditionState.Objective.STRIKE and horde != null:
		# Contra o tamanho final da horda (pessimista: ela cresce até a chegada), com desgaste integral.
		site_hours = b.horde_strike_hours
		var left: float = horde.target
		for _i: int in b.horde_strike_hours:
			var fight: Vector2 = _hour_of_combat(left, force, training, b, kps)
			fight.x = maxf(0.0, left - fight.y - force) * b.field_loss_rate * (1.0 - 0.5 * training) if left > 0.0 else 0.0
			left = maxf(0.0, left - fight.y)
			losses += fight.x
			kills += fight.y
	var total_hours: float = travel_hours + site_hours
	var days: float = total_hours / 24.0
	var upkeep: ResourceBag = b.soldier_upkeep.to_bag().scale(n * days)
	var supplies := ResourceBag.new()
	supplies.set_amount(ResourceType.Kind.FOOD, upkeep.amount(ResourceType.Kind.FOOD))
	supplies.set_amount(ResourceType.Kind.AMMO, upkeep.amount(ResourceType.Kind.AMMO) + kills * b.ammo_per_kill)
	supplies.set_amount(ResourceType.Kind.FUEL, b.fuel_per_soldier_hour * n * travel_hours)
	supplies.set_amount(ResourceType.Kind.MEDICINE, losses * save * b.medicine_per_soldier)
	supplies = supplies.scale(1.0 + b.supply_margin)
	for kind: ResourceType.Kind in ResourceType.all():
		supplies.set_amount(kind, ceilf(supplies.amount(kind)))
	return {"hours": roundi(total_hours), "losses": losses * (1.0 - save), "supplies": supplies}


## Uma hora de combate de campo (Go) contra `here` infectados: (perdas, abates).
static func _hour_of_combat(here: float, force: float, training: float, b: BalanceConfig, kills_per_soldier: float) -> Vector2:
	if here <= b.clear_below:
		return Vector2.ZERO
	var kills: float = minf(here, force * kills_per_soldier)
	var excess: float = maxf(0.0, here - kills - force)
	return Vector2(excess * b.field_loss_rate * (1.0 - 0.5 * training), kills)


## Horas do trecho entre path[i] e path[i + 1].
static func path_leg_hours(path: Array[StringName], i: int, data: GameData) -> int:
	for r: RouteDefinition in data.world.routes_from(path[i]):
		if r.other_end(path[i]) == path[i + 1]:
			return WorldQueries.route_hours(r, data.world, data.balance)
	return 0


## Horas que faltam até a volta à base, sem acontecimentos futuros e com combustível
## (estimativa para a interface). 0 se a expedição já terminou.
static func remaining_hours(e: ExpeditionState, data: GameData) -> int:
	if not e.is_active():
		return 0
	var round_trip: int = 0
	for i: int in e.path.size() - 1:
		round_trip += path_leg_hours(e.path, i, data)
	var left: float = e.wait_hours
	match e.phase:
		ExpeditionState.Phase.OUTBOUND:
			left += leg_hours(e, data) - e.leg_progress
			for i: int in range(e.position_index + 1, e.path.size() - 1):
				left += path_leg_hours(e.path, i, data)
			left += _site_hours(e, data) + round_trip
		ExpeditionState.Phase.AT_DESTINATION:
			left += _site_hours(e, data) + round_trip
		ExpeditionState.Phase.RETURNING:
			left += leg_hours(e, data) - e.leg_progress
			for i: int in range(0, e.position_index - 1):
				left += path_leg_hours(e.path, i, data)
	return ceili(left)


## Horas de trabalho no destino ainda por fazer.
static func _site_hours(e: ExpeditionState, data: GameData) -> int:
	if e.collection_settled:
		return e.site_hours_left
	var loc: LocationDefinition = data.world.location(e.destination)
	var lootable: bool = data.world.location_type(loc.type_id).lootable
	return data.balance.collect_hours if e.objective == ExpeditionState.Objective.COLLECT and lootable else 0


## Posição da expedição no mapa, em tiles: entre o último local alcançado e o
## próximo, conforme o progresso do trecho.
static func map_position(e: ExpeditionState, data: GameData) -> Vector2:
	var here: Vector2 = Vector2(data.world.location(e.current_location()).position)
	var next: StringName = e.next_location()
	var hours: int = leg_hours(e, data)
	if next == &"" or hours <= 0:
		return here
	var there: Vector2 = Vector2(data.world.location(next).position)
	return here.lerp(there, clampf(e.leg_progress / hours, 0.0, 1.0))


## Soldados da base ordenados do mais preparado ao menos (eficácia do Go com munição).
static func most_prepared(soldiers: Array[SoldierState], b: BalanceConfig) -> Array[SoldierState]:
	var out: Array[SoldierState] = soldiers.duplicate()
	out.sort_custom(func(a: SoldierState, c: SoldierState) -> bool:
		var ea: float = ExpeditionCombat.efficiency(a.training, a.equipment, true, b)
		var ec: float = ExpeditionCombat.efficiency(c.training, c.equipment, true, b)
		return ea > ec if not is_equal_approx(ea, ec) else a.id < c.id)
	return out
