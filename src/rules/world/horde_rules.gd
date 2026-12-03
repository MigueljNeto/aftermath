class_name HordeRules
extends RefCounted
## Hordas na escala de região:
##   - uma vez por dia (06:00), a partir do dia de carência, com uma chance diária, a
##     região conhecida e sem humanos com a maior concentração elegível começa a reunir
##     uma horda. A concentração é a de uma área de 12 × 12 tiles com a densidade média da
##     região (o Go olhava 3 × 3 células de 4 tiles); a horda leva uma fração dela;
##   - uma horda por vez, com descanso depois que uma termina; regiões não descobertas
##     não formam hordas (só mandam infectados para a fronteira pela atração);
##   - a reunião dura dias, com contador visível: a horda cresce aos poucos e uma
##     expedição "Combater horda" pode enfraquecê-la; depois marcha pelas rotas até a
##     base, mais devagar que os soldados (horas da rota × velocidade dos soldados ÷
##     velocidade da horda);
##   - o alvo é o mais perto da origem pelas rotas: a base ou, com os rebeldes ativos, a
##     região deles (empate fica com a base);
##   - na base, ataca (DefenseRules soma a horda à ameaça); nos rebeldes, luta com a
##     guarnição pelas mesmas fórmulas da defesa da base (eficácia rebelde, sem pesquisa
##     nem fortificação) e o que passa da guarnição mata sobreviventes, que viram
##     infectados da região;
##   - abaixo do tamanho mínimo, se dispersa e os infectados voltam à região onde está; se
##     não for contida a tempo, desiste e volta para a origem.

## Área (em tiles) da concentração que pode virar horda. Go: 3 × 3 células de 4 tiles.
const CLUSTER_TILES: float = 144.0


## Uma hora: formação (06:00), movimento e dispersão.
static func tick(state: GameState, data: GameData) -> void:
	if state.hour_of_day() == 6:
		try_form(state, data)
	var kept: Array[HordeState] = []
	for h: HordeState in state.hordes:
		if h.phase != HordeState.Phase.FORMING and h.count < data.balance.horde_min_size:
			_dissolve(state, data, h)
			continue
		if h.phase == HordeState.Phase.ATTACKING and h.hours >= data.balance.horde_attack_hours:
			_give_up(state, data, h)
			continue
		if h.targets_post():
			var post: PostState = PostRules.post_at(state, h.target_post)
			if post == null and h.phase == HordeState.Phase.FORMING:
				_retarget_base(state, data, h)
			elif post == null:
				_overrun(state, data, h)
				continue
			elif h.phase == HordeState.Phase.ATTACKING:
				PostDefense.horde_hour(state, data, post, h)
				if PostRules.post_at(state, h.target_post) == null:
					_overrun(state, data, h)
					continue
		elif h.phase == HordeState.Phase.ATTACKING and not h.targets_base():
			_fight_rebels(state, data, h)
		_move(state, data, h)
		kept.append(h)
	state.hordes = kept


## Infectados na concentração da região que poderia virar horda.
static func cluster(region_id: StringName, state: GameState, data: GameData) -> float:
	var def: RegionDefinition = data.world.region(region_id)
	return state.world.region(region_id).infected * CLUSTER_TILES / def.area() * data.balance.horde_cluster_peak


## Região sem humanos com a maior concentração elegível e sem horda dela em andamento (&"" se nenhuma).
static func best_source(state: GameState, data: GameData) -> StringName:
	var best: StringName = &""
	var best_count: float = 0.0
	for def: RegionDefinition in data.world.regions:
		var r: RegionState = state.world.region(def.id)
		if not r.is_known() or InfectionRules.is_human(r) or _has_horde_from(state, def.id):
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
	if state.hour < b.horde_grace_days * 24 or state.hour < state.horde_rest_until or not state.hordes.is_empty():
		return null
	var source: StringName = best_source(state, data)
	if source == &"" or state.rng.randf() >= daily_chance(state, data):
		return null
	return form(state, data, source)


## Começa a reunir a horda na região contra o alvo mais perto (sem sorteio): a base, os
## rebeldes ou um posto (ADR-066; empate fica com a base, depois os rebeldes).
static func form(state: GameState, data: GameData, source: StringName) -> HordeState:
	var region: StringName = nearest_target(state, data, source)
	var post: StringName = nearest_post(state, data, source, region)
	return form_toward(state, data, source, &"" if post != &"" else region, post)


## Posto mais perto da origem que o alvo `region` (&"" = a base) pelas rotas (&"" se nenhum).
static func nearest_post(state: GameState, data: GameData, source: StringName, region: StringName) -> StringName:
	if state.posts.is_empty():
		return &""
	var start: StringName = _first_location(source, data)
	var goal: StringName = data.world.home_location if region == &"" else _first_location(region, data)
	var best_hours: int = WorldQueries.shortest_path(start, goal, data.world, data.balance)["hours"]
	var best: StringName = &""
	for post: PostState in state.posts:
		if data.world.location(post.location_id).region_id == source:
			continue
		var hours: int = WorldQueries.shortest_path(start, post.location_id, data.world, data.balance)["hours"]
		if hours >= 0 and (best_hours < 0 or hours < best_hours):
			best_hours = hours
			best = post.location_id
	return best


## Alvo mais perto da origem pelas rotas: &"" (a base) ou a região dos rebeldes, se
## eles estão ativos e chegam antes (empate fica com a base).
static func nearest_target(state: GameState, data: GameData, source: StringName) -> StringName:
	var rebels: StringName = RebelRules.home_region(state, data)
	if rebels == &"" or not RebelRules.is_awake(state) or rebels == source:
		return &""
	var start: StringName = _first_location(source, data)
	var to_base: Dictionary = WorldQueries.shortest_path(start, data.world.home_location, data.world, data.balance)
	var to_rebels: Dictionary = WorldQueries.shortest_path(start, _first_location(rebels, data), data.world, data.balance)
	var base_hours: int = to_base["hours"]
	var rebel_hours: int = to_rebels["hours"]
	if rebel_hours < 0 or (base_hours >= 0 and base_hours <= rebel_hours):
		return &""
	return rebels


## Começa a reunir a horda contra um alvo dado (&"" = a base; usado também pelos testes).
static func form_toward(state: GameState, data: GameData, source: StringName, target_region: StringName,
		target_post: StringName = &"") -> HordeState:
	var start: StringName = _first_location(source, data)
	var goal: StringName = data.world.home_location if target_region == &"" else _first_location(target_region, data)
	if target_post != &"":
		goal = target_post
	var result: Dictionary = WorldQueries.shortest_path(start, goal, data.world, data.balance)
	var path: Array[StringName] = result["path"]
	if start == &"" or goal == &"" or path.is_empty():
		return null
	var h := HordeState.new()
	h.id = state.next_horde_id
	state.next_horde_id += 1
	h.target = cluster(source, state, data) * data.balance.horde_take
	h.origin_region = source
	h.target_region = target_region
	h.target_post = target_post
	h.path = path
	state.hordes.append(h)
	state.world.version += 1
	state.events.add(state.hour, "Uma horda de ~%d infectados começa a se reunir em %s; parte contra %s em ≈ %d dias." % [
			int(h.target / 10.0) * 10, data.world.region(source).display_name, target_name(h, data),
			roundi(data.balance.horde_forming_hours / 24.0)], true)
	return h


## Alvo para os textos: "a base" ou "os rebeldes em <região>".
static func target_name(h: HordeState, data: GameData) -> String:
	if h.targets_post():
		return "o posto %s" % data.world.location(h.target_post).display_name
	if h.targets_base():
		return "a base"
	return "os rebeldes em %s" % data.world.region(h.target_region).display_name


## "à base" ou "aos rebeldes em <região>".
static func _to_target(h: HordeState, data: GameData) -> String:
	if h.targets_post():
		return "ao posto %s" % data.world.location(h.target_post).display_name
	return "à base" if h.targets_base() else "a" + target_name(h, data)


## Fração da reunião já cumprida (0..1; 1 fora da reunião).
static func gathering_progress(h: HordeState, data: GameData) -> float:
	if h.phase != HordeState.Phase.FORMING:
		return 1.0
	return clampf(float(h.hours) / data.balance.horde_forming_hours, 0.0, 1.0)


## Horda se reunindo no local (null se nenhuma).
static func gathering_at(state: GameState, location_id: StringName) -> HordeState:
	for h: HordeState in state.hordes:
		if h.phase == HordeState.Phase.FORMING and h.path[0] == location_id:
			return h
	return null


## Abates de uma expedição numa horda que se reúne: saem dela e do tamanho final.
static func hit(state: GameState, h: HordeState, kills: float) -> void:
	h.count = maxf(0.0, h.count - kills)
	h.target = maxf(0.0, h.target - kills)
	state.world.version += 1


## Horas que a horda leva num trecho (a horda anda mais devagar que os soldados).
static func leg_hours(h: HordeState, data: GameData) -> float:
	var a: StringName = h.current_location()
	var b: StringName = h.next_location()
	for r: RouteDefinition in data.world.routes_from(a):
		if r.other_end(a) == b:
			return WorldQueries.route_hours(r, data.world, data.balance) * data.balance.travel_speed / data.balance.horde_speed
	return 1.0


## Horas que faltam para a horda chegar ao alvo (0 se já está lá).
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


## Hordas atacando a base agora (as que atacam os rebeldes ficam de fora).
static func attacking(state: GameState) -> Array[HordeState]:
	var out: Array[HordeState] = []
	for h: HordeState in state.hordes:
		if h.phase == HordeState.Phase.ATTACKING and h.targets_base():
			out.append(h)
	return out


static func _move(state: GameState, data: GameData, h: HordeState) -> void:
	h.hours += 1
	match h.phase:
		HordeState.Phase.FORMING:
			_gather(state, data, h)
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
				if h.targets_base():
					state.events.add(state.hour, "A horda chegou e ataca a base!", true)
				elif h.targets_post():
					state.events.add(state.hour, "A horda chegou e ataca %s!" % target_name(h, data), true)
					PostDefense.offer(state, data, &"post_horde", h.id, h.target_post)
				else:
					state.events.add(state.hour, "A horda chegou e ataca %s." % target_name(h, data), false)
	state.world.version += 1


## Uma hora de reunião: a horda puxa infectados da origem até chegar ao tamanho final.
static func _gather(state: GameState, data: GameData, h: HordeState) -> void:
	var region: RegionState = state.world.region(h.origin_region)
	var hours_left: int = maxi(1, data.balance.horde_forming_hours - h.hours + 1)
	var take: float = minf(maxf(0.0, h.target - h.count) / hours_left, region.infected)
	h.count += take
	region.infected -= take


static func _dissolve(state: GameState, data: GameData, h: HordeState) -> void:
	var region_id: StringName = data.world.location(h.current_location()).region_id
	state.world.region(region_id).infected += h.count
	state.world.version += 1
	_rest(state, data)
	if h.phase == HordeState.Phase.ATTACKING:
		state.events.add(state.hour, "A horda que atacava %s foi contida.%s" % [target_name(h, data), _rebel_toll(h)], false)
	else:
		state.events.add(state.hour, "A horda se dispersou antes de chegar %s." % _to_target(h, data), false)


## A horda não foi contida a tempo: desiste e os infectados voltam para a origem.
static func _give_up(state: GameState, data: GameData, h: HordeState) -> void:
	state.world.region(h.origin_region).infected += h.count
	state.world.version += 1
	_rest(state, data)
	state.events.add(state.hour, "A horda desistiu do ataque %s e voltou para %s.%s" % [
			_to_target(h, data), data.world.region(h.origin_region).display_name, _rebel_toll(h)], false)


## Uma hora de luta contra a guarnição rebelde (fórmulas de DefenseRules.tick).
static func _fight_rebels(state: GameState, data: GameData, h: HordeState) -> void:
	var b: BalanceConfig = data.balance
	var region: RegionState = state.world.region(h.target_region)
	var f: float = region.faction_soldiers * RebelRules.efficiency(data)
	var kills: float = minf(h.count, f * b.kills_per_soldier)
	h.count -= kills
	var over: float = maxf(0.0, h.count - f)
	h.soldier_loss_acc += over * b.soldier_loss_rate * (1.0 - 0.5 * b.rebel_training)
	while h.soldier_loss_acc >= 1.0 and region.faction_soldiers > 0:
		h.soldier_loss_acc -= 1.0
		region.faction_soldiers -= 1
		h.rebels_killed += 1
	h.survivor_loss_acc += over * b.soldier_loss_rate
	while h.survivor_loss_acc >= 1.0 and region.survivors > 0:
		h.survivor_loss_acc -= 1.0
		region.survivors -= 1
		region.infected += 1.0
		h.survivors_lost += 1
	state.world.version += 1


## Resumo das baixas rebeldes para o aviso do fim do ataque ("" se o alvo era a base).
static func _rebel_toll(h: HordeState) -> String:
	if h.targets_base():
		return ""
	return " Rebeldes perderam %d soldado(s) e %d sobrevivente(s)." % [h.rebels_killed, h.survivors_lost]


## O posto alvo deixou de existir antes da marcha: a horda vai contra a base.
static func _retarget_base(state: GameState, data: GameData, h: HordeState) -> void:
	var result: Dictionary = WorldQueries.shortest_path(h.path[0], data.world.home_location, data.world, data.balance)
	var path: Array[StringName] = result["path"]
	h.target_post = &""
	if not path.is_empty():
		h.path = path


## Posto tomado ou desaparecido: a horda se espalha pela região onde está.
static func _overrun(state: GameState, data: GameData, h: HordeState) -> void:
	var region_id: StringName = data.world.location(h.current_location()).region_id
	state.world.region(region_id).infected += h.count
	state.world.version += 1
	_rest(state, data)
	state.events.add(state.hour, "A horda se espalhou por %s." % data.world.region(region_id).display_name, false)


static func _rest(state: GameState, data: GameData) -> void:
	state.horde_rest_until = state.hour + data.balance.horde_rest_days * 24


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
