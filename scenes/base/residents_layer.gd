class_name ResidentsLayer
extends Node2D
## Moradores da base (H1): Sargento, Médica, Cozinheira, Mecânico e a turma de trabalho
## seguem uma rotina por hora do dia — acordar, trabalhar, comer na fogueira, descansar e
## dormir — andando pelas ruas entre as portas dos prédios. Num ataque, todos se abrigam.
## Só apresentação: a rotina sai da hora e do estado, sem nada salvo nem efeito na economia.
##
## Fica dentro da camada `objects` do mapa (y-sort junto com os prédios).

## Ruas da base no mundo (centro das faixas de asfalto do mapa) e o cruzamento.
const ROAD_X: float = 304.0
const ROAD_Y: float = 336.0
const CROSS := Vector2(ROAD_X, ROAD_Y)
const CAMPFIRE := Vector2(512, 224)
const VEHICLE_YARD := Vector2(472, 484)
## Onde a turma trabalha na Horta: a faixa de terra na frente dos canteiros (dentro da
## área, a imagem da Horta cobriria as figuras).
const FARM_ROWS: Array[Vector2] = [Vector2(436, 144), Vector2(486, 140), Vector2(536, 146), Vector2(462, 168)]
const GATE_POSTS: Array[Vector2] = [Vector2(566, 300), Vector2(590, 400)]
## Distância da porta até a parede do prédio.
const DOOR_GAP: float = 14.0
const SYNC_SECONDS: float = 0.25
const WORKERS_MAX: int = 4
## Civis por membro da turma mostrado.
const PEOPLE_PER_WORKER: int = 40
## Rotina: horas de dormir, refeições e descanso (o resto do dia, trabalho).
const SLEEP_FROM: int = 22
const WAKE: int = 6
const MEALS: Array[int] = [12, 19]
const REST_FROM: int = 20
const CAST: Array[Dictionary] = [
	{"id": "sergeant", "role": &"guard"},
	{"id": "medic", "role": &"medic"},
	{"id": "cook", "role": &"cook"},
	{"id": "mechanic", "role": &"mechanic"},
	{"id": "worker_1", "role": &"worker"},
	{"id": "worker_2", "role": &"worker"},
	{"id": "worker_3", "role": &"worker"},
	{"id": "worker_4", "role": &"worker"},
]

var _session: GameSession
var _screen: BaseScreen
var _figures: Array[BattleFigure] = []
## Papel de cada figura: o do CAST e, depois dele, &"hero" para cada herói da base.
var _roles: Array[StringName] = []
var _hero_ids: Array[StringName] = []
## Atividade atual de cada morador (chave), para só mudar o caminho quando ela muda.
var _keys: Array[String] = []
var _sync_left: float = 0.0
var _snap: bool = true


## Mundo da base (chão) a partir das coordenadas da camada (inverso de BattleLayer.to_layer).
static func to_ground(layer_point: Vector2) -> Vector2:
	var p: Vector2 = layer_point - BattleLayer.MAP_ORIGIN
	return Vector2(p.y + p.x / 2.0, p.y - p.x / 2.0)


## Ponto da rua mais próximo e em qual rua (&"x" vertical, &"y" horizontal).
static func road_point(p: Vector2) -> Array:
	if absf(p.x - ROAD_X) <= absf(p.y - ROAD_Y):
		return [Vector2(ROAD_X, p.y), &"x"]
	return [Vector2(p.x, ROAD_Y), &"y"]


## Caminho de `from` até `to` pelas ruas: sai para a rua, segue (passando pelo cruzamento
## se trocar de rua) e entra no destino.
static func path(from: Vector2, to: Vector2) -> Array[Vector2]:
	if from.distance_to(to) < 48.0:
		return [to]
	var a: Array = road_point(from)
	var b: Array = road_point(to)
	var pa: Vector2 = a[0]
	var pb: Vector2 = b[0]
	var out: Array[Vector2] = [pa]
	if a[1] != b[1]:
		out.append(CROSS)
	out.append(pb)
	out.append(to)
	return out


static func path_length(from: Vector2, points: Array[Vector2]) -> float:
	var total: float = 0.0
	var at: Vector2 = from
	for p: Vector2 in points:
		total += at.distance_to(p)
		at = p
	return total


## Porta de uma instalação (mundo): o meio do lado da frente (leste ou sul) mais perto de
## uma rua. Nos lados de trás a imagem do prédio cobriria a figura.
static func door_of(view: FacilityView) -> Vector2:
	var south: Vector2 = to_ground(view.position)
	var mid: Vector2 = south - view.foot / 2.0
	var options: Array[Vector2] = [
		Vector2(south.x + DOOR_GAP, mid.y), Vector2(mid.x, south.y + DOOR_GAP)]
	var best: Vector2 = options[0]
	var best_d: float = INF
	for o: Vector2 in options:
		var d: float = minf(absf(o.x - ROAD_X), absf(o.y - ROAD_Y))
		if d < best_d:
			best_d = d
			best = o
	return best


## Lugar ao redor da fogueira (para comer ou descansar), por posição na roda.
static func campfire_seat(slot: int) -> Vector2:
	var angle: float = TAU * slot / 8.0 + 0.4
	return CAMPFIRE + Vector2(cos(angle), sin(angle)) * 26.0


static func under_attack(state: GameState) -> bool:
	if not HordeRules.attacking(state).is_empty():
		return true
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING:
			return true
	return false


func setup(session: GameSession, screen: BaseScreen) -> void:
	_session = session
	_screen = screen
	y_sort_enabled = true
	if _figures.is_empty():
		for c: Dictionary in CAST:
			var sheet_id: String = c["id"]
			var role: StringName = c["role"]
			_add_figure(sheet_id, role)
	if not session.session_started.is_connected(_on_session_started):
		session.session_started.connect(_on_session_started)
	_on_session_started()


func _add_figure(sheet_id: String, role: StringName) -> void:
	var f := BattleFigure.new()
	f.kind = BattleFigure.Kind.RESIDENT
	var sheet: Texture2D = load("res://assets/characters/%s.png" % sheet_id)
	f.setup(sheet, CROSS, null)
	f.visible = false
	add_child(f)
	_figures.append(f)
	_roles.append(role)
	_keys.append("")


## Uma figura para cada herói da base que ainda não tem (ADR-060). Heróis não saem da
## lista de figuras; o que deixa a base fica ausente (dentro do Quartel).
func _sync_heroes(state: GameState) -> void:
	for def: HeroDefinition in HeroRules.at_base(state, _session.data):
		if def.id in _hero_ids:
			continue
		_hero_ids.append(def.id)
		_add_figure(def.sheet, &"hero")


func residents() -> Array[BattleFigure]:
	return _figures


## Moradores à vista (fora dos prédios).
func visible_residents() -> Array[BattleFigure]:
	var out: Array[BattleFigure] = []
	for f: BattleFigure in _figures:
		if f.visible:
			out.append(f)
	return out


## Chave da atividade atual do morador i (para testes).
func activity_key(i: int) -> String:
	return _keys[i]


func _on_session_started() -> void:
	_snap = true
	for i: int in _keys.size():
		_keys[i] = ""


func _process(delta: float) -> void:
	if _session == null or _session.simulation == null:
		return
	if _snap:
		sync()
	if _session.clock.is_paused():
		return
	_sync_left -= delta
	if _sync_left <= 0.0:
		_sync_left = SYNC_SECONDS
		sync()
	for f: BattleFigure in _figures:
		if f.visible:
			f.step(delta)


## Dá a cada morador a atividade da hora (público para testes). Na primeira vez depois de
## começar ou carregar, põe cada um direto no lugar.
func sync() -> void:
	var state: GameState = _session.state()
	_sync_heroes(state)
	var worker_slot: int = 0
	for i: int in _figures.size():
		var role: StringName = _roles[i]
		var slot: int = worker_slot if role == &"worker" else i
		if role == &"hero":
			var hero_id: StringName = _hero_ids[i - CAST.size()]
			slot = i if hero_id in state.base.heroes else -1
		if role == &"worker":
			worker_slot += 1
		var act: Dictionary = activity(role, slot, state)
		var key: String = act["key"]
		if key == _keys[i]:
			continue
		_keys[i] = key
		_apply(_figures[i], act)
	_snap = false


## Atividade de um morador agora: chave, lugar, se age lá (anima o trabalho), se entra no
## prédio (some) e para onde olha.
func activity(role: StringName, slot: int, state: GameState) -> Dictionary:
	var hour: int = state.hour_of_day()
	var home: StringName = &"barracks" if role in [&"guard", &"hero"] else &"shelter"
	if not _present(role, slot, state):
		return {"key": "absent", "place": _door(home), "inside": true, "work": false, "look": CAMPFIRE}
	if under_attack(state):
		return {"key": "shelter", "place": _door(home), "inside": true, "work": false, "look": CAMPFIRE}
	if hour >= SLEEP_FROM or hour < WAKE:
		return {"key": "sleep", "place": _door(home), "inside": true, "work": false, "look": CAMPFIRE}
	var cooking: bool = role == &"cook" and (hour + 1 in MEALS or hour in MEALS)
	if cooking:
		return {"key": "cook", "place": CAMPFIRE + Vector2(-16, 14), "inside": false, "work": true, "look": CAMPFIRE}
	if hour in MEALS or hour >= REST_FROM:
		var seat: Vector2 = campfire_seat(slot)
		return {"key": "fire", "place": seat, "inside": false, "work": false, "look": CAMPFIRE}
	if hour == WAKE:
		var by_door: Vector2 = _door(home) + Vector2(0, 10 + slot * 6)
		return {"key": "wake", "place": by_door, "inside": false, "work": false, "look": CAMPFIRE}
	return _work(role, slot, state, hour)


func _work(role: StringName, slot: int, state: GameState, hour: int) -> Dictionary:
	match role:
		&"guard":
			var post: Vector2 = GATE_POSTS[hour % 2]
			return {"key": "patrol%d" % (hour % 2), "place": post, "inside": false, "work": true,
					"look": post + Vector2(80, 0)}
		&"medic":
			if state.base.facility_level(&"shelter") > 0:
				var d: Vector2 = _door(&"shelter")
				return {"key": "clinic", "place": d + Vector2(6, 0), "inside": false, "work": true, "look": d + Vector2(40, 20)}
		&"hero":  # na frente do Quartel, falando no rádio
			var hq: Vector2 = _door(&"barracks") + Vector2(10, 12)
			return {"key": "command", "place": hq, "inside": false, "work": true, "look": CROSS}
		&"cook":
			return {"key": "prep", "place": CAMPFIRE + Vector2(-16, 14), "inside": false, "work": true, "look": CAMPFIRE}
		&"mechanic":
			var shop: Vector2 = _door(&"workshop") if state.base.facility_level(&"workshop") > 0 else VEHICLE_YARD
			return {"key": "repair", "place": shop, "inside": false, "work": true, "look": shop + Vector2(30, 10)}
		&"worker":
			var site: StringName = _construction(state)
			if site == &"":  # na plantação, espalhados
				var row: Vector2 = FARM_ROWS[slot % FARM_ROWS.size()]
				return {"key": "work_farm", "place": row, "inside": false, "work": true, "look": row + Vector2(20, 10)}
			var where: Vector2 = _door(site)
			var spot: Vector2 = where + _along_front(site) * (slot - 1.5) * 16.0
			return {"key": "work_%s" % site, "place": spot, "inside": false, "work": true,
					"look": where + (where - CROSS).normalized() * -40.0}
	return {"key": "idle", "place": campfire_seat(slot), "inside": false, "work": false, "look": CAMPFIRE}


func _present(role: StringName, slot: int, state: GameState) -> bool:
	if role == &"guard":
		return not state.base.soldiers.is_empty()
	if role == &"hero":
		return slot >= 0
	if role == &"worker":
		return slot < mini(WORKERS_MAX, state.base.population / PEOPLE_PER_WORKER)
	return state.base.population >= 10


## Instalação em obra (a turma trabalha nela); &"" se nenhuma.
func _construction(state: GameState) -> StringName:
	for f: FacilityState in state.base.facilities:
		if f.build_hours_left > 0:
			return f.id
	return &""


func _door(id: StringName) -> Vector2:
	var v: FacilityView = _screen.view(id) if _screen != null else null
	return door_of(v) if v != null else CROSS


## Direção ao longo do lado da porta, para a turma se espalhar sem entrar no prédio.
func _along_front(id: StringName) -> Vector2:
	var v: FacilityView = _screen.view(id) if _screen != null else null
	if v == null:
		return Vector2(0, 1)
	return Vector2(0, 1) if door_of(v).x > to_ground(v.position).x else Vector2(1, 0)


func _apply(f: BattleFigure, act: Dictionary) -> void:
	var place: Vector2 = act["place"]
	var inside: bool = act["inside"]
	var work: bool = act["work"]
	f.look_at_ground = act["look"]
	f.hide_on_arrival = inside
	if _snap or not f.visible and inside:
		f.ground = place
		f.target = place
		f.waypoints.clear()
		f.visible = not inside
		f.mode = BattleFigure.Mode.WORK if work else BattleFigure.Mode.IDLE
		f.step(0.0)
		return
	var route: Array[Vector2] = path(f.ground, place)
	var hours_per_second: float = GameClock.HOURS_PER_SECOND[_session.clock.speed()]
	var seconds: float = 0.8 / maxf(hours_per_second, 0.5)
	f.speed = clampf(path_length(f.ground, route) / seconds, 40.0, 120.0)
	f.walk_path(route, work)
