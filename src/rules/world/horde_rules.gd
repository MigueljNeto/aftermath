class_name HordeRules
extends RefCounted
## Hordas (Fase 5b; Go: internal/sim/hordes.go) na escala de região:
##   - uma vez por dia (06:00), a partir do dia de carência, com uma chance diária, a
##     região sem humanos com a maior concentração elegível forma uma horda. A
##     concentração é a de uma área de 12 × 12 tiles com a densidade média da região
##     (o Go olhava 3 × 3 células de 4 tiles); a horda leva uma fração dela;
##   - reúne-se por algumas horas e marcha pelas rotas até a base, mais devagar que os
##     soldados (horas da rota × velocidade dos soldados ÷ velocidade da horda);
##   - na base, ataca (DefenseRules soma a horda à ameaça); abaixo do tamanho mínimo, se
##     dispersa e os infectados voltam à região onde está.

## Área (em tiles) da concentração que pode virar horda. Go: 3 × 3 células de 4 tiles.
const CLUSTER_TILES: float = 144.0


## Uma hora: formação (06:00), movimento e dispersão.
static func tick(state: GameState, data: GameData) -> void:
	if state.hour_of_day() == 6:
		try_form(state, data)
	var kept: Array[HordeState] = []
	for h: HordeState in state.hordes:
		if h.count < data.balance.horde_min_size:
			_dissolve(state, data, h)
			continue
		_move(state, data, h)
		kept.append(h)
	state.hordes = kept


## Infectados na concentração da região que poderia virar horda.
static func cluster(region_id: StringName, state: GameState, data: GameData) -> float:
	var def: RegionDefinition = data.world.region(region_id)
	return state.world.region(region_id).infected * CLUSTER_TILES / def.bounds.get_area() * data.balance.horde_cluster_peak


## Região sem humanos com a maior concentração elegível e sem horda dela em andamento (&"" se nenhuma).
static func best_source(state: GameState, data: GameData) -> StringName:
	var best: StringName = &""
	var best_count: float = 0.0
	for def: RegionDefinition in data.world.regions:
		var r: RegionState = state.world.region(def.id)
		if InfectionRules.is_human(r) or _has_horde_from(state, def.id):
			continue
		var c: float = cluster(def.id, state, data)
		if c >= data.balance.horde_min_cluster and c > best_count:
			best = def.id
			best_count = c
	return best


## Chance diária de formar horda (a pesquisa "Estudo das hordas" a reduz na Fase 5d).
static func daily_chance(state: GameState, data: GameData) -> float:
	return data.balance.horde_daily_chance * ResearchRules.horde_chance_factor(state.base)


static func try_form(state: GameState, data: GameData) -> HordeState:
	var b: BalanceConfig = data.balance
	if state.hour < b.horde_grace_days * 24:
		return null
	var source: StringName = best_source(state, data)
	if source == &"" or state.rng.randf() >= daily_chance(state, data):
		return null
	return form(state, data, source)


## Forma a horda na região (sem sorteio; usado também pelos testes).
static func form(state: GameState, data: GameData, source: StringName) -> HordeState:
	var start: StringName = _first_location(source, data)
	var home: StringName = data.world.home_location
	var result: Dictionary = WorldQueries.shortest_path(start, home, data.world, data.balance)
	var path: Array[StringName] = result["path"]
	if start == &"" or path.is_empty():
		return null
	var region: RegionState = state.world.region(source)
	var take: float = cluster(source, state, data) * data.balance.horde_take
	region.infected -= take
	var h := HordeState.new()
	h.id = state.next_horde_id
	state.next_horde_id += 1
	h.count = take
	h.origin_region = source
	h.path = path
	state.hordes.append(h)
	state.world.version += 1
	state.events.add(state.hour, "Uma horda de ~%d infectados se forma em %s e ameaça a base." % [
			int(take / 10.0) * 10, data.world.region(source).display_name], true)
	return h


## Horas que a horda leva num trecho (a horda anda mais devagar que os soldados).
static func leg_hours(h: HordeState, data: GameData) -> float:
	var a: StringName = h.current_location()
	var b: StringName = h.next_location()
	for r: RouteDefinition in data.world.routes_from(a):
		if r.other_end(a) == b:
			return WorldQueries.route_hours(r, data.world, data.balance) * data.balance.travel_speed / data.balance.horde_speed
	return 1.0


## Horas que faltam para a horda chegar à base (0 se já está lá).
static func hours_to_base(h: HordeState, data: GameData) -> float:
	if h.phase == HordeState.Phase.ATTACKING:
		return 0.0
	var total: float = maxf(0.0, data.balance.horde_forming_hours - h.hours) if h.phase == HordeState.Phase.FORMING else 0.0
	var probe := HordeState.new()
	probe.path = h.path
	for i: int in range(h.position_index, h.path.size() - 1):
		probe.position_index = i
		total += leg_hours(probe, data)
	return total - h.leg_progress


## Posição (em tiles do mundo) para o mapa.
static func map_position(h: HordeState, data: GameData) -> Vector2:
	var here := Vector2(data.world.location(h.current_location()).position)
	var next: StringName = h.next_location()
	if next == &"" or h.phase != HordeState.Phase.MARCHING:
		return here
	var there := Vector2(data.world.location(next).position)
	return here.lerp(there, clampf(h.leg_progress / leg_hours(h, data), 0.0, 1.0))


## Hordas atacando a base agora.
static func attacking(state: GameState) -> Array[HordeState]:
	var out: Array[HordeState] = []
	for h: HordeState in state.hordes:
		if h.phase == HordeState.Phase.ATTACKING:
			out.append(h)
	return out


static func _move(state: GameState, data: GameData, h: HordeState) -> void:
	h.hours += 1
	match h.phase:
		HordeState.Phase.FORMING:
			if h.hours >= data.balance.horde_forming_hours:
				h.phase = HordeState.Phase.MARCHING
				h.hours = 0
		HordeState.Phase.MARCHING:
			h.leg_progress += 1.0
			while h.next_location() != &"" and h.leg_progress >= leg_hours(h, data):
				h.leg_progress -= leg_hours(h, data)
				h.position_index += 1
			if h.next_location() == &"":
				h.leg_progress = 0.0
				h.phase = HordeState.Phase.ATTACKING
				h.hours = 0
				state.events.add(state.hour, "A horda chegou e ataca a base!", true)
	state.world.version += 1


static func _dissolve(state: GameState, data: GameData, h: HordeState) -> void:
	var region_id: StringName = data.world.location(h.current_location()).region_id
	state.world.region(region_id).infected += h.count
	state.world.version += 1
	if h.phase == HordeState.Phase.ATTACKING:
		state.events.add(state.hour, "A horda que atacava a base foi contida.", false)


static func _has_horde_from(state: GameState, region_id: StringName) -> bool:
	for h: HordeState in state.hordes:
		if h.origin_region == region_id:
			return true
	return false


static func _first_location(region_id: StringName, data: GameData) -> StringName:
	for l: LocationDefinition in data.world.locations:
		if l.region_id == region_id:
			return l.id
	return &""
