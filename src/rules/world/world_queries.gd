class_name WorldQueries
extends RefCounted
## Consultas puras sobre o mapa global (não alteram o estado).


## Duração do trecho: distância em linha reta ÷ velocidade de viagem, em horas
## inteiras (velocidade do Go: UnitSpeed = 2,5 tiles/h). Mínimo de 1 h.
static func route_hours(route: RouteDefinition, world: WorldDefinition, balance: BalanceConfig) -> int:
	var a: LocationDefinition = world.location(route.from_id)
	var b: LocationDefinition = world.location(route.to_id)
	var distance: float = Vector2(a.position).distance_to(Vector2(b.position))
	return maxi(1, roundi(distance / balance.travel_speed))


## Perigo do trecho: o maior nível de infecção das regiões que ele toca.
static func route_danger(route: RouteDefinition, world: WorldDefinition, state: WorldState) -> ThreatLevel.Level:
	var a: RegionState = state.region(world.location(route.from_id).region_id)
	var b: RegionState = state.region(world.location(route.to_id).region_id)
	return maxi(a.threat(), b.threat()) as ThreatLevel.Level


## Uma rota é visível quando pelo menos uma das pontas foi descoberta.
static func is_route_visible(route: RouteDefinition, state: WorldState) -> bool:
	return state.location(route.from_id).discovered or state.location(route.to_id).discovered


static func visible_routes(world: WorldDefinition, state: WorldState) -> Array[RouteDefinition]:
	var out: Array[RouteDefinition] = []
	for r: RouteDefinition in world.routes:
		if is_route_visible(r, state):
			out.append(r)
	return out


## Um local aparece no mapa se foi descoberto ou se uma rota visível chega a ele
## (aparece como "local desconhecido").
static func is_location_on_map(location_id: StringName, world: WorldDefinition, state: WorldState) -> bool:
	if state.location(location_id).discovered:
		return true
	for r: RouteDefinition in world.routes_from(location_id):
		if is_route_visible(r, state):
			return true
	return false


## Caminho mais curto (Dijkstra) entre dois locais. `known_only` restringe às rotas
## visíveis. Devolve {"hours": int, "path": Array[StringName]}, ou hours = -1 se não há caminho.
static func shortest_path(from_id: StringName, to_id: StringName, world: WorldDefinition,
		balance: BalanceConfig, state: WorldState = null, known_only: bool = false) -> Dictionary:
	var dist: Dictionary[StringName, int] = {from_id: 0}
	var previous: Dictionary[StringName, StringName] = {}
	var done: Dictionary[StringName, bool] = {}
	while true:
		# O grafo é pequeno (dezenas de locais): busca linear do próximo nó basta.
		var current: StringName = &""
		var best: int = -1
		for id: StringName in dist:
			if not done.has(id) and (best < 0 or dist[id] < best or (dist[id] == best and String(id) < String(current))):
				current = id
				best = dist[id]
		if best < 0 or current == to_id:
			break
		done[current] = true
		for r: RouteDefinition in world.routes_from(current):
			if known_only and not is_route_visible(r, state):
				continue
			var next: StringName = r.other_end(current)
			var candidate: int = best + route_hours(r, world, balance)
			if not dist.has(next) or candidate < dist[next]:
				dist[next] = candidate
				previous[next] = current
	if not dist.has(to_id):
		return {"hours": -1, "path": [] as Array[StringName]}
	var path: Array[StringName] = [to_id]
	while path[0] != from_id:
		path.push_front(previous[path[0]])
	return {"hours": dist[to_id], "path": path}
