class_name BattleLayer
extends Node2D
## Combate visível na tela da base: zumbis das hordas (e alguns da fronteira) avançam até
## a cerca, rebeldes param do lado de fora e atiram, soldados correm do Quartel para o
## lado atacado e atiram de volta. As quantidades seguem a simulação (figuras = parte
## representativa), quem morre cai; quem desiste ou recua vai embora. Prédio que perde
## nível pega fogo. Só apresentação: lê o estado, não muda nada. Pausado, congela.
##
## Fica dentro da camada `objects` do mapa (y-sort junto com os prédios).

## Uma figura para cada tantos infectados da horda; teto de figuras por grupo.
const INFECTED_PER_FIGURE: float = 10.0
const MAX_FIGURES: int = 40
const MAX_DEFENDERS: int = 12
const MAX_AMBIENT: int = 3
## Infectados na fronteira por zumbi rondando a cerca.
const FRONT_PER_FIGURE: float = 25.0
const SYNC_SECONDS: float = 0.25
const FIRE_SECONDS: float = 25.0
## Canto norte do mapa na camada (mapa isométrico 20 × 20 de 64 × 32).
const MAP_ORIGIN := Vector2(640, 0)
## Linhas no mundo da base (0..640): cerca, onde os zumbis param, onde os rebeldes atiram,
## postos dos soldados e onde as figuras surgem.
const EDGE: float = 640.0
const ZOMBIE_LINE: float = 22.0
const REBEL_LINE: float = 8.0
const POST_LINE: float = 62.0
const SPAWN_LINE: float = -24.0
const BARRACKS_DOOR := Vector2(230, 140)
const SHEETS := {
	BattleFigure.Kind.SOLDIER: ["sergeant"],
	BattleFigure.Kind.ZOMBIE: ["zombie_1", "zombie_2", "zombie_3", "zombie_4"],
	BattleFigure.Kind.REBEL: ["rebel"],
}

var _session: GameSession
var _effects: BattleEffects
var _decals: BattleEffects.Decals
var _zombies: Array[BattleFigure] = []
var _ambient: Array[BattleFigure] = []
var _rebels: Array[BattleFigure] = []
var _soldiers: Array[BattleFigure] = []
## Lado que cada figura de soldado guarda (ADR-059).
var _figure_side: Dictionary[BattleFigure, int] = {}
var _shot_timers: Dictionary[BattleFigure, float] = {}
var _sync_left: float = 0.0
var _horde_side: int = 1
var _raid_side: int = 1
var _last_hordes: Array[HordeState] = []
var _raid_returning: bool = false
var _levels: Dictionary[StringName, int] = {}
var _sheets: Dictionary[String, Texture2D] = {}
var _rng := RandomNumberGenerator.new()
var _audio: BattleAudio
var _moan_left: float = 0.0


## Mundo da base (chão) → coordenadas da camada.
static func to_layer(ground: Vector2) -> Vector2:
	return MAP_ORIGIN + FacilityView.iso(ground)


## Zumbis das hordas que atacam (representativos).
static func horde_figures(state: GameState) -> int:
	var n: float = 0.0
	for h: HordeState in HordeRules.attacking(state):
		n += h.count
	return mini(MAX_FIGURES, ceili(n / INFECTED_PER_FIGURE))


## Zumbis rondando a cerca (a pressão da fronteira).
static func ambient_figures(state: GameState, data: GameData) -> int:
	return mini(MAX_AMBIENT, floori(DefenseRules.front_threat(state, data) / FRONT_PER_FIGURE))


## Rebeldes atacando a base (um por soldado, com teto).
static func rebel_figures(state: GameState) -> int:
	var n: int = 0
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING:
			n += r.soldiers
	return mini(MAX_FIGURES, n)


## Soldados nas posições: todos os disponíveis (com teto) num ataque; dois na ronda.
static func defender_figures(state: GameState, data: GameData) -> int:
	var available: int = state.base.soldiers.size()
	if horde_figures(state) > 0 or rebel_figures(state) > 0:
		return mini(MAX_DEFENDERS, available)
	if ambient_figures(state, data) > 0:
		return mini(2, available)
	return 0


## Lado da base por onde chega quem vem pelo caminho (BaseLayout, usado pelas regras).
static func side_from_path(path: Array[StringName], data: GameData) -> int:
	return BaseLayout.side_from_path(path, data)


## Ponto no mundo da base a `depth` da borda do lado, na posição `t` ao longo dele.
static func side_point(side: int, depth: float, t: float) -> Vector2:
	match side:
		0:
			return Vector2(t, depth)
		1:
			return Vector2(EDGE - depth, t)
		2:
			return Vector2(t, EDGE - depth)
		_:
			return Vector2(depth, t)


func setup(session: GameSession, effects: BattleEffects) -> void:
	_session = session
	_effects = effects
	_rng.seed = 2026
	y_sort_enabled = true
	if _decals == null:
		_decals = BattleEffects.Decals.new()
		add_child(_decals)
	if _audio == null:
		_audio = BattleAudio.new()
		add_child(_audio)
	clear()
	if not session.session_started.is_connected(clear):
		session.session_started.connect(clear)


## Remove todas as figuras e efeitos (nova partida ou carregamento).
func clear() -> void:
	for f: BattleFigure in _all():
		f.queue_free()
	_zombies.clear()
	_ambient.clear()
	_rebels.clear()
	_soldiers.clear()
	_figure_side.clear()
	_shot_timers.clear()
	_levels.clear()
	_last_hordes.clear()
	if _audio != null:
		_audio.stop_all()
	if _effects != null:
		_effects.clear()
	if _decals != null:
		_decals.clear()


## Põe cada figura no destino, já agindo (capturas de tela).
func settle() -> void:
	for f: BattleFigure in _all():
		if f.is_alive() and f.mode == BattleFigure.Mode.WALK and not f.vanish_on_arrival:
			f.ground = f.target
			f.mode = BattleFigure.Mode.WORK if f.work_on_arrival else BattleFigure.Mode.IDLE
			f.step(0.0)


func decals() -> BattleEffects.Decals:
	return _decals


func figures(kind: BattleFigure.Kind) -> Array[BattleFigure]:
	var out: Array[BattleFigure] = []
	for f: BattleFigure in _all():
		if f.kind == kind and f.is_alive():
			out.append(f)
	return out


func _process(delta: float) -> void:
	if _session == null or _session.simulation == null:
		return
	var paused: bool = _session.clock.is_paused()
	if _effects != null:
		_effects.paused = paused
	if _audio != null:
		_audio.set_muted(paused or not is_visible_in_tree())
	if paused:
		return
	_sync_left -= delta
	if _sync_left <= 0.0:
		_sync_left = SYNC_SECONDS
		sync()
	for f: BattleFigure in _all():
		if is_instance_valid(f):
			f.step(delta)
	_prune()
	_shoot(delta)
	_moan(delta)


## Acerta as figuras com o estado atual (chamado a cada SYNC_SECONDS; público para testes).
func sync() -> void:
	var state: GameState = _session.state()
	var data: GameData = _session.data
	_sync_hordes(state, data)
	_sync_group(_ambient, ambient_figures(state, data), BattleFigure.Kind.ZOMBIE, _rng.randi_range(0, 3), false)
	_sync_raids(state, data)
	_sync_defenders(state, data)
	_watch_damage(state)


func _sync_hordes(state: GameState, data: GameData) -> void:
	var attacking: Array[HordeState] = HordeRules.attacking(state)
	if not attacking.is_empty():
		_horde_side = side_from_path(attacking[0].path, data)
		_last_hordes = attacking
		_sync_group(_zombies, horde_figures(state), BattleFigure.Kind.ZOMBIE, _horde_side, false)
		return
	# acabou: se desistiu (atacou até o limite), vai embora; se foi contida, cai
	var gave_up: bool = false
	for h: HordeState in _last_hordes:
		gave_up = gave_up or h.hours >= data.balance.horde_attack_hours - 1
	for z: BattleFigure in _zombies:
		if z.is_alive():
			if gave_up:
				_leave(z)
			else:
				_kill(z)
	_zombies.clear()
	_last_hordes.clear()


func _sync_raids(state: GameState, data: GameData) -> void:
	var attacking: RaidState = null
	var returning: bool = false
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING:
			attacking = r
		elif r.phase == RaidState.Phase.RETURNING:
			returning = true
	if attacking != null:
		_raid_side = side_from_path(attacking.path, data)
		_sync_group(_rebels, rebel_figures(state), BattleFigure.Kind.REBEL, _raid_side, true)
		return
	for r: BattleFigure in _rebels:
		if r.is_alive():
			if returning:
				_leave(r)
			else:
				_kill(r)
	_rebels.clear()


func _sync_defenders(state: GameState, data: GameData) -> void:
	var want: int = defender_figures(state, data)
	var alive: Array[BattleFigure] = _alive(_soldiers)
	if want == 0:
		for s: BattleFigure in alive:
			s.vanish_on_arrival = true
			s.walk_to(BARRACKS_DOOR, false)
		_soldiers.clear()
		_figure_side.clear()
		return
	while alive.size() > want:
		var s: BattleFigure = alive.pop_back()
		_kill(s)
		_soldiers.erase(s)
		_figure_side.erase(s)
	while alive.size() < want:
		var s: BattleFigure = _spawn(BattleFigure.Kind.SOLDIER, BARRACKS_DOOR + Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-6, 6)))
		s.speed = 70.0
		_soldiers.append(s)
		alive.append(s)
	for f: BattleFigure in _figure_side.keys():
		if not f in alive:
			_figure_side.erase(f)
	_assign_sides(alive, defender_sides(state, want))
	var per_side: Array[Array] = [[], [], [], []]
	for s: BattleFigure in alive:
		per_side[_figure_side[s]].append(s)
	for side: int in BaseLayout.SIDES:
		var group: Array = per_side[side]
		for i: int in group.size():
			var s: BattleFigure = group[i]
			var t: float = lerpf(110.0, 530.0, (i + 0.5) / group.size())
			var post: Vector2 = side_point(side, POST_LINE, t)
			if s.target.distance_to(post) > 1.0:
				s.walk_to(post)
			s.look_at_ground = side_point(side, SPAWN_LINE, t)


## Figuras de soldado por lado: na ronda, todas no lado com mais soldados; no ataque, na
## proporção de quem guarda cada lado (os que estão a caminho já contam no destino).
static func defender_sides(state: GameState, figures: int) -> Array[int]:
	var have: Array[int] = SectorRules.counts(state.base)
	var weights: Array[float] = []
	for n: int in have:
		weights.append(float(n))
	if not DefenseRules.under_attack(state):
		var best: int = have.find(have.max())
		weights = [0.0, 0.0, 0.0, 0.0]
		weights[best] = 1.0
	return SectorRules.targets(weights, figures)


## Mantém o lado das figuras que já estão nele; as que sobram vão para onde falta.
func _assign_sides(alive: Array[BattleFigure], want: Array[int]) -> void:
	var have: Array[int] = [0, 0, 0, 0]
	var loose: Array[BattleFigure] = []
	for s: BattleFigure in alive:
		var side: int = _figure_side.get(s, -1)
		if side >= 0 and have[side] < want[side]:
			have[side] += 1
		else:
			loose.append(s)
	for s: BattleFigure in loose:
		for side: int in BaseLayout.SIDES:
			if have[side] < want[side]:
				_figure_side[s] = side
				have[side] += 1
				break


## Ajusta um grupo de inimigos ao número desejado: surgem de fora e avançam; os que
## sobram caem (abatidos).
func _sync_group(group: Array[BattleFigure], want: int, kind: BattleFigure.Kind, side: int, shooter: bool) -> void:
	var alive: Array[BattleFigure] = _alive(group)
	while alive.size() > want:
		var f: BattleFigure = alive.pop_at(_rng.randi_range(0, alive.size() - 1))
		_kill(f)
		group.erase(f)
	while alive.size() < want:
		var t: float = _rng.randf_range(90.0, 550.0)
		var f: BattleFigure = _spawn(kind, side_point(side, SPAWN_LINE - _rng.randf_range(0.0, 80.0), t))
		f.speed = 55.0 if shooter else _rng.randf_range(14.0, 24.0)
		f.walk_to(side_point(side, REBEL_LINE if shooter else ZOMBIE_LINE, t))
		f.look_at_ground = side_point(side, POST_LINE + 40.0, t)
		group.append(f)
		alive.append(f)


func _spawn(kind: BattleFigure.Kind, at: Vector2) -> BattleFigure:
	var f := BattleFigure.new()
	f.kind = kind
	var names: Array = SHEETS[kind]
	var name: String = names[_rng.randi_range(0, names.size() - 1)]
	f.setup(_sheet(name), at, self)
	f.look_at_ground = at
	add_child(f)
	return f


func _kill(f: BattleFigure) -> void:
	if not f.is_alive():
		return
	var shooter: BattleFigure = _nearest(f, _alive(_soldiers) if f.kind != BattleFigure.Kind.SOLDIER else _enemies())
	if shooter != null and _effects != null:
		_effects.tracer(shooter.muzzle(), f.chest())
		_sound(_shot_kind(shooter), shooter.position)
	_sound(&"morte_zumbi" if f.kind == BattleFigure.Kind.ZOMBIE else &"morte_humano", f.position)
	f.die()
	_decals.blood(f.position, f.kind == BattleFigure.Kind.ZOMBIE)


func _leave(f: BattleFigure) -> void:
	var back: Vector2 = f.ground + (f.ground - Vector2(EDGE / 2.0, EDGE / 2.0)).normalized() * 160.0
	f.vanish_on_arrival = true
	f.speed *= 1.5
	f.walk_to(back, false)


func _shoot(delta: float) -> void:
	if _effects == null:
		return
	var shooters: Array[BattleFigure] = []
	shooters.append_array(_alive(_soldiers))
	shooters.append_array(_alive(_rebels))
	for s: BattleFigure in shooters:
		if s.mode != BattleFigure.Mode.WORK:
			continue
		var left: float = _shot_timers.get(s, _rng.randf_range(0.2, 1.0)) - delta
		if left <= 0.0:
			var foes: Array[BattleFigure] = _alive(_soldiers) if s.kind == BattleFigure.Kind.REBEL else _enemies()
			var target: BattleFigure = _nearest(s, foes)
			if target != null:
				s.look_at_ground = target.ground
				_effects.tracer(s.muzzle(), target.chest() + Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-6, 4)))
				_sound(_shot_kind(s), s.position)
				_sound(&"impacto", target.position, 0.4)
			left = _rng.randf_range(0.5, 1.4)
		_shot_timers[s] = left


## Zumbis vivos gemem e rosnam de tempos em tempos: os da horda mais vezes (e mais
## quanto maior a horda), os que só rondam a cerca de vez em quando.
func _moan(delta: float) -> void:
	if _audio == null:
		return
	var horde: Array[BattleFigure] = _alive(_zombies)
	var zombies: Array[BattleFigure] = horde.duplicate()
	zombies.append_array(_alive(_ambient))
	if zombies.is_empty():
		return
	_moan_left -= delta
	if _moan_left > 0.0:
		return
	var rng: RandomNumberGenerator = _audio.rng
	if horde.is_empty():
		_moan_left = rng.randf_range(4.0, 9.0)
	else:
		_moan_left = rng.randf_range(1.0, 3.0) / sqrt(maxf(1.0, horde.size() / 4.0))
	var z: BattleFigure = zombies[rng.randi_range(0, zombies.size() - 1)]
	_sound(&"zumbi_gemido" if rng.randf() < 0.7 else &"zumbi_grunhido", z.position)


func _shot_kind(shooter: BattleFigure) -> StringName:
	return &"tiro_rebelde" if shooter.kind == BattleFigure.Kind.REBEL else &"tiro_soldado"


func _sound(kind: StringName, at: Vector2, chance: float = 1.0) -> void:
	if _audio != null:
		_audio.play(kind, at, chance)


func audio() -> BattleAudio:
	return _audio


func _watch_damage(state: GameState) -> void:
	var under_attack: bool = not _alive(_zombies).is_empty() or not _alive(_rebels).is_empty() \
			or state.base.last_breach_warning >= state.hour - 1
	for f: FacilityState in state.base.facilities:
		var before: int = _levels.get(f.id, f.level)
		if f.level < before and under_attack and _effects != null:
			var v: FacilityView = _view(f.id)
			if v != null:
				_effects.fire(v.position - FacilityView.iso(v.foot) / 2.0 - Vector2(0, 24), FIRE_SECONDS)
		_levels[f.id] = f.level


func _view(id: StringName) -> FacilityView:
	var screen: Node = get_parent()
	while screen != null and screen is not BaseScreen:
		screen = screen.get_parent()
	return (screen as BaseScreen).view(id) if screen != null else null


func _enemies() -> Array[BattleFigure]:
	var out: Array[BattleFigure] = []
	out.append_array(_alive(_zombies))
	out.append_array(_alive(_ambient))
	out.append_array(_alive(_rebels))
	return out


func _nearest(from: BattleFigure, pool: Array[BattleFigure]) -> BattleFigure:
	var best: BattleFigure = null
	var best_d: float = INF
	for f: BattleFigure in pool:
		var d: float = f.ground.distance_squared_to(from.ground)
		if d < best_d:
			best_d = d
			best = f
	return best


func _alive(group: Array[BattleFigure]) -> Array[BattleFigure]:
	var out: Array[BattleFigure] = []
	for f: BattleFigure in group:
		if is_instance_valid(f) and f.is_alive():
			out.append(f)
	return out


func _all() -> Array[BattleFigure]:
	var out: Array[BattleFigure] = []
	for c: Node in get_children():
		if c is BattleFigure and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _prune() -> void:
	for group: Array[BattleFigure] in [_zombies, _ambient, _rebels, _soldiers]:
		var kept: Array[BattleFigure] = []
		for f: BattleFigure in group:
			if is_instance_valid(f) and not f.is_queued_for_deletion():
				kept.append(f)
		group.assign(kept)
	for f: BattleFigure in _shot_timers.keys():
		if not is_instance_valid(f) or not f.is_alive():
			_shot_timers.erase(f)


func _sheet(name: String) -> Texture2D:
	if not _sheets.has(name):
		_sheets[name] = load("res://assets/characters/%s.png" % name)
	return _sheets[name]
