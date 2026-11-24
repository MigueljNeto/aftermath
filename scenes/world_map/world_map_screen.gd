class_name WorldMapScreen
extends Node2D
## Mapa global: desenhado a partir de WorldDefinition + WorldState, sem
## uma cena por região. Isométrico (etapa 3 da repaginação): regiões em losango
## coloridas pela infecção, borda pela facção, rotas visíveis com duração e perigo,
## locais com ícone por tipo. Zoom e arrasto pela PanZoomCamera.

## O jogador selecionou algo: kind = &"region", &"location", &"expedition" ou &"horde"
## (id = número) ou &"" (nada).
signal selected(kind: StringName, id: StringName)

## Projeção: 1 ladrilho do mundo = K px em x e K/2 em y (iso 2:1); ORIGIN = canto norte
## do mundo (ladrilho 0, 0) na cena.
const K: float = 8.0
const ORIGIN := Vector2(408, 110)
const MARKER_RADIUS: float = 11.0
## Marcador de expedição: meio lado do losango e distância acima do local onde está parada.
const EXPEDITION_SIZE: float = 10.0
const EXPEDITION_LIFT: float = 24.0
const EXPEDITION_COLOR := Color(1, 0.85, 0.35)
const EXPEDITION_PENDING_COLOR := Color(1, 0.4, 0.3)
## Marcador de horda: raio cresce com o tamanho.
const HORDE_COLOR := Color(0.85, 0.18, 0.15)
## Marcador de incursão rebelde.
const RAID_COLOR := Color(0.6, 0.12, 0.12)

## Fundo isométrico da cidade (tools/iso_art.py, sem escala: pixel a pixel) e o pixel
## dele que corresponde ao canto norte do mundo (iso_art.world_origin).
const BACKGROUND: Texture2D = preload("res://assets/world/world_map_iso.png")
const BACKGROUND_ORIGIN := Vector2(392, 56)
## Ícones dos tipos de local (tools/iso_art.py): res://assets/world/icons/<tipo>.png.
const ICON_DIR: String = "res://assets/world/icons/"
## Espaço à direita do mapa reservado ao painel (a câmera deixa o mapa à esquerda).
const PANEL_ROOM: float = 380.0
## Névoa sobre regiões desconhecidas e tinta (pela infecção) sobre as conhecidas.
const FOG_COLOR := Color(0.07, 0.08, 0.09, 0.9)
const THREAT_TINT_ALPHA: float = 0.16

const COLOR_BORDER := Color(0.32, 0.33, 0.36)
const FACTION_COLORS: Array[Color] = [Color(0.45, 0.46, 0.5), Color(0.35, 0.55, 0.95), Color(0.9, 0.3, 0.3)]
const THREAT_COLORS: Array[Color] = [Color(0.45, 0.7, 0.4), Color(0.85, 0.75, 0.3), Color(0.92, 0.5, 0.2), Color(0.85, 0.2, 0.2)]

var _session: GameSession
var _dirty: bool = false
var _selected_kind: StringName = &""
var _selected_id: StringName = &""
var _icons: Dictionary[StringName, Texture2D] = {}

@onready var _camera: PanZoomCamera = $Camera


func _ready() -> void:
	var r: Rect2 = map_rect()
	_camera.bounds = Rect2(r.position, r.size + Vector2(PANEL_ROOM, 0))
	_camera.zoom_min = 1.0
	_camera.zoom_max = 3.0
	_camera.clamp_to_bounds.call_deferred()


func setup(session: GameSession) -> void:
	_session = session
	session.changed.connect(func() -> void: _dirty = true)
	session.session_started.connect(func() -> void: _dirty = true)
	queue_redraw()


func _process(_delta: float) -> void:
	if _dirty:
		_dirty = false
		queue_redraw()


## Ponto da cena (local a este nó) para uma posição em ladrilhos do mundo.
static func to_screen(tile: Vector2) -> Vector2:
	return ORIGIN + Vector2(tile.x - tile.y, (tile.x + tile.y) / 2.0) * (K / 2.0)


## Retângulo (na cena) ocupado pelo fundo do mapa.
func map_rect() -> Rect2:
	return Rect2(ORIGIN - BACKGROUND_ORIGIN, BACKGROUND.get_size())


## Losango de um retângulo em ladrilhos (cantos N, L, S, O) na cena.
static func tile_diamond(rect: Rect2) -> PackedVector2Array:
	var p: Vector2 = rect.position
	var e: Vector2 = rect.end
	return PackedVector2Array([to_screen(p), to_screen(Vector2(e.x, p.y)), to_screen(e), to_screen(Vector2(p.x, e.y))])


func _world() -> WorldDefinition:
	return _session.data.world


func _state() -> WorldState:
	return _session.state().world


## Região sob o ponto (coordenadas locais); &"" se nenhuma.
func region_at(point: Vector2) -> StringName:
	for r: RegionDefinition in _world().regions:
		if Geometry2D.is_point_in_polygon(point, _region_poly(r)):
			return r.id
	return &""


## Local visível sob o ponto; &"" se nenhum.
func location_at(point: Vector2) -> StringName:
	for l: LocationDefinition in _world().locations:
		if WorldQueries.is_location_on_map(l.id, _world(), _state()) \
				and to_screen(Vector2(l.position)).distance_to(point) <= MARKER_RADIUS + 2.0:
			return l.id
	return &""


## Posições (na tela) dos marcadores das expedições ativas: ID → ponto. Parada num
## local, fica acima do marcador do local; várias no mesmo ponto ficam lado a lado.
func expedition_points() -> Dictionary[int, Vector2]:
	var out: Dictionary[int, Vector2] = {}
	var used: Dictionary[Vector2i, int] = {}
	for e: ExpeditionState in ExpeditionQueries.active(_session.state()):
		var p: Vector2 = to_screen(ExpeditionQueries.map_position(e, _session.data))
		if e.next_location() == &"" or e.leg_progress <= 0.0:
			p.y -= EXPEDITION_LIFT
		var key := Vector2i(roundi(p.x), roundi(p.y))
		var k: int = used.get(key, 0)
		used[key] = k + 1
		out[e.id] = p + Vector2(k * (EXPEDITION_SIZE * 2.0 + 4.0), 0)
	return out


## Expedição sob o ponto; -1 se nenhuma.
func expedition_at(point: Vector2) -> int:
	var points: Dictionary[int, Vector2] = expedition_points()
	for id: int in points:
		if points[id].distance_to(point) <= EXPEDITION_SIZE + 3.0:
			return id
	return -1


## Tipo do que está selecionado (&"" = nada).
func selected_kind() -> StringName:
	return _selected_kind


## Seleciona (kind &"" desfaz) e avisa a interface.
func select(kind: StringName, id: StringName) -> void:
	_selected_kind = kind
	_selected_id = id
	queue_redraw()
	selected.emit(kind, id)


## Seleção a partir de um clique: expedição, horda, local, região.
func select_at(point: Vector2) -> void:
	var expedition: int = expedition_at(point)
	if expedition >= 0:
		select(&"expedition", StringName(str(expedition)))
		return
	var horde: int = horde_at(point)
	if horde >= 0:
		select(&"horde", StringName(str(horde)))
		return
	var raid: int = raid_at(point)
	if raid >= 0:
		select(&"raid", StringName(str(raid)))
		return
	var loc: StringName = location_at(point)
	if loc != &"":
		select(&"location", loc)
		return
	var region: StringName = region_at(point)
	select(&"region" if region != &"" else &"", region)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _session == null:
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			select_at(get_local_mouse_position())
			get_viewport().set_input_as_handled()


func _region_poly(r: RegionDefinition) -> PackedVector2Array:
	return tile_diamond(Rect2(r.bounds))


func _icon(type_id: StringName) -> Texture2D:
	if not _icons.has(type_id):
		var path: String = ICON_DIR + String(type_id) + ".png"
		_icons[type_id] = load(path) if ResourceLoader.exists(path) else null
	return _icons[type_id]


func _draw() -> void:
	if _session == null or _session.simulation == null:
		return
	var font: Font = ThemeDB.fallback_font
	draw_texture(BACKGROUND, ORIGIN - BACKGROUND_ORIGIN)
	for r: RegionDefinition in _world().regions:
		_draw_region(r, font)
	for route: RouteDefinition in WorldQueries.visible_routes(_world(), _state()):
		_draw_route(route, font)
	for l: LocationDefinition in _world().locations:
		if WorldQueries.is_location_on_map(l.id, _world(), _state()):
			_draw_location(l, font)
	_draw_hordes(font)
	_draw_raids(font)
	_draw_expeditions(font)


## Posições (na cena) das hordas: ID → ponto (acima do local quando parada).
func horde_points() -> Dictionary[int, Vector2]:
	var out: Dictionary[int, Vector2] = {}
	for h: HordeState in _session.state().hordes:
		var p: Vector2 = to_screen(HordeRules.map_position(h, _session.data))
		if h.phase != HordeState.Phase.MARCHING:
			p.y -= EXPEDITION_LIFT
		out[h.id] = p
	return out


## Posições (na cena) das incursões: ID → ponto (acima do local quando parada).
func raid_points() -> Dictionary[int, Vector2]:
	var out: Dictionary[int, Vector2] = {}
	for r: RaidState in _session.state().raids:
		var p: Vector2 = to_screen(RebelRules.map_position(r, _session.data))
		if r.phase == RaidState.Phase.ATTACKING or r.leg_progress <= 0.0:
			p.y -= EXPEDITION_LIFT
		out[r.id] = p + Vector2(EXPEDITION_SIZE * 2.5, 0)
	return out


## Incursão sob o ponto; -1 se nenhuma.
func raid_at(point: Vector2) -> int:
	var points: Dictionary[int, Vector2] = raid_points()
	for id: int in points:
		if points[id].distance_to(point) <= EXPEDITION_SIZE + 3.0:
			return id
	return -1


func _draw_raids(font: Font) -> void:
	var points: Dictionary[int, Vector2] = raid_points()
	for r: RaidState in _session.state().raids:
		if r.phase != RaidState.Phase.ATTACKING:
			for i: int in range(r.position_index, r.path.size() - 1):
				var a: Vector2 = to_screen(Vector2(_world().location(r.path[i]).position))
				var b: Vector2 = to_screen(Vector2(_world().location(r.path[i + 1]).position))
				draw_dashed_line(a, b, Color(RAID_COLOR, 0.9), 2.0, 4.0)
		var p: Vector2 = points[r.id]
		var s: float = EXPEDITION_SIZE + 1.0
		var selected_now: bool = _selected_kind == &"raid" and _selected_id == StringName(str(r.id))
		var diamond := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)])
		if selected_now:
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s - 4), p + Vector2(s + 4, 0),
					p + Vector2(0, s + 4), p + Vector2(-s - 4, 0)]), Palette.AMBER)
		draw_colored_polygon(diamond, RAID_COLOR)
		draw_polyline(diamond + PackedVector2Array([diamond[0]]), Color.BLACK, 1.5)
		draw_string(font, p + Vector2(-s, 4), str(r.soldiers), HORIZONTAL_ALIGNMENT_CENTER, s * 2.0, 11, Color.WHITE)


## Raio do marcador da horda (cresce com o tamanho, como HordeRadius do Go).
static func horde_radius(count: float) -> float:
	return 8.0 + sqrt(maxf(count, 0.0)) * 0.35


## Horda sob o ponto; -1 se nenhuma.
func horde_at(point: Vector2) -> int:
	var points: Dictionary[int, Vector2] = horde_points()
	for h: HordeState in _session.state().hordes:
		var size: float = maxf(h.count, h.target) if h.phase == HordeState.Phase.FORMING else h.count
		if points[h.id].distance_to(point) <= horde_radius(size) + 2.0:
			return h.id
	return -1


func _draw_hordes(font: Font) -> void:
	var points: Dictionary[int, Vector2] = horde_points()
	for h: HordeState in _session.state().hordes:
		if h.phase == HordeState.Phase.MARCHING:
			for i: int in range(h.position_index, h.path.size() - 1):
				var a: Vector2 = to_screen(Vector2(_world().location(h.path[i]).position))
				var b: Vector2 = to_screen(Vector2(_world().location(h.path[i + 1]).position))
				draw_dashed_line(a, b, Color(HORDE_COLOR, 0.8), 2.0, 5.0)
	for h: HordeState in _session.state().hordes:
		var p: Vector2 = points[h.id]
		var forming: bool = h.phase == HordeState.Phase.FORMING
		var r: float = horde_radius(maxf(h.count, h.target) if forming else h.count)
		var selected_now: bool = _selected_kind == &"horde" and _selected_id == StringName(str(h.id))
		if selected_now:
			draw_circle(p, r + 4.0, Palette.AMBER)
		draw_circle(p, r + 1.5, Color.BLACK)
		var label: String = "~%d" % (int(h.count / 10.0) * 10)
		if forming:
			# Reunião: disco esmaecido com o arco do progresso (contador visível).
			var progress: float = HordeRules.gathering_progress(h, _session.data)
			draw_circle(p, r, Color(HORDE_COLOR, 0.35))
			draw_arc(p, r - 2.0, -PI / 2.0, -PI / 2.0 + TAU * progress, 32, Palette.AMBER, 3.0)
			label = "%d%%" % roundi(progress * 100.0)
		else:
			draw_circle(p, r, Color(HORDE_COLOR, 0.85))
		draw_string_outline(font, p + Vector2(-30, 4), label, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, 4, Color.BLACK)
		draw_string(font, p + Vector2(-30, 4), label, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color.WHITE)


func _draw_region(r: RegionDefinition, font: Font) -> void:
	var poly: PackedVector2Array = _region_poly(r)
	var closed: PackedVector2Array = poly + PackedVector2Array([poly[0]])
	var center: Vector2 = (poly[0] + poly[2]) / 2.0
	var state: RegionState = _state().region(r.id)
	var selected_now: bool = _selected_kind == &"region" and _selected_id == r.id
	if not state.is_known():
		draw_colored_polygon(poly, FOG_COLOR)
		draw_polyline(closed, COLOR_BORDER, 1.0)
		draw_string(font, center + Vector2(-20, 10), "?", HORIZONTAL_ALIGNMENT_CENTER, 40, 28, Color(0.4, 0.42, 0.46))
	else:
		var tint: Color = THREAT_COLORS[state.threat()]
		draw_colored_polygon(poly, Color(tint, THREAT_TINT_ALPHA))
		var border: Color = FACTION_COLORS[state.controller]
		draw_polyline(closed, border, 3.0 if state.controller != Faction.Kind.NONE else 1.0)
		# Nome e informação logo abaixo do canto norte, centralizados.
		var title_pos: Vector2 = poly[0] + Vector2(-120, 22)
		draw_string_outline(font, title_pos, r.display_name, HORIZONTAL_ALIGNMENT_CENTER, 240, 13, 4, Color.BLACK)
		draw_string(font, title_pos, r.display_name, HORIZONTAL_ALIGNMENT_CENTER, 240, 13, Color.WHITE)
		var info: String = ThreatLevel.display_name(state.threat())
		if state.controller != Faction.Kind.NONE:
			info += " · " + Faction.display_name(state.controller)
		var info_pos: Vector2 = title_pos + Vector2(0, 14)
		draw_string_outline(font, info_pos, info, HORIZONTAL_ALIGNMENT_CENTER, 240, 11, 4, Color.BLACK)
		draw_string(font, info_pos, info, HORIZONTAL_ALIGNMENT_CENTER, 240, 11, tint.lightened(0.35))
	if selected_now:
		draw_polyline(closed, Palette.AMBER, 2.0)


func _draw_route(route: RouteDefinition, font: Font) -> void:
	var a: Vector2 = to_screen(Vector2(_world().location(route.from_id).position))
	var b: Vector2 = to_screen(Vector2(_world().location(route.to_id).position))
	var danger: ThreatLevel.Level = WorldQueries.route_danger(route, _world(), _state())
	var color: Color = THREAT_COLORS[danger]
	draw_line(a, b, Color(0, 0, 0, 0.6), 5.0)
	draw_line(a, b, color, 2.0)
	var hours: String = "%d h" % WorldQueries.route_hours(route, _world(), _session.data.balance)
	var mid: Vector2 = (a + b) / 2.0 + Vector2(0, 4)
	draw_string_outline(font, mid, hours, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, 4, Color.BLACK)
	draw_string(font, mid, hours, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, color.lightened(0.4))


func _draw_location(l: LocationDefinition, font: Font) -> void:
	var p: Vector2 = to_screen(Vector2(l.position))
	var state: LocationState = _state().location(l.id)
	var selected_now: bool = _selected_kind == &"location" and _selected_id == l.id
	if selected_now:
		draw_circle(p, MARKER_RADIUS + 4.0, Palette.AMBER)
	draw_circle(p, MARKER_RADIUS + 1.5, Color.BLACK)
	var type: LocationTypeDefinition = _world().location_type(l.type_id)
	draw_circle(p, MARKER_RADIUS, Palette.PANEL)
	draw_arc(p, MARKER_RADIUS - 1.0, 0.0, TAU, 24, type.marker_color if state.discovered else COLOR_BORDER, 2.0)
	var icon: Texture2D = _icon(l.type_id if state.discovered else &"unknown")
	if icon != null:
		draw_texture(icon, p - icon.get_size() / 2.0)
	else:
		draw_string(font, p + Vector2(-MARKER_RADIUS, 5), type.marker_symbol if state.discovered else "?",
				HORIZONTAL_ALIGNMENT_CENTER, MARKER_RADIUS * 2, 13, Color.WHITE)
	if not state.discovered:
		return
	var label_pos: Vector2 = p + Vector2(-120, MARKER_RADIUS + 14)
	draw_string_outline(font, label_pos, l.display_name, HORIZONTAL_ALIGNMENT_CENTER, 240, 12, 4, Color.BLACK)
	draw_string(font, label_pos, l.display_name, HORIZONTAL_ALIGNMENT_CENTER, 240, 12, Color.WHITE)


func _draw_expeditions(font: Font) -> void:
	var points: Dictionary[int, Vector2] = expedition_points()
	for e: ExpeditionState in ExpeditionQueries.active(_session.state()):
		# Trajeto da expedição, por baixo do marcador.
		for i: int in e.path.size() - 1:
			var a: Vector2 = to_screen(Vector2(_world().location(e.path[i]).position))
			var b: Vector2 = to_screen(Vector2(_world().location(e.path[i + 1]).position))
			draw_dashed_line(a, b, Color(EXPEDITION_COLOR, 0.7), 2.0, 6.0)
	for e: ExpeditionState in ExpeditionQueries.active(_session.state()):
		var p: Vector2 = points[e.id]
		var pending: bool = e.pending_event != &""
		var selected_now: bool = _selected_kind == &"expedition" and _selected_id == StringName(str(e.id))
		var s: float = EXPEDITION_SIZE
		var diamond := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)])
		if selected_now:
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s - 4), p + Vector2(s + 4, 0),
					p + Vector2(0, s + 4), p + Vector2(-s - 4, 0)]), Color.WHITE)
		draw_colored_polygon(diamond, EXPEDITION_PENDING_COLOR if pending else EXPEDITION_COLOR)
		draw_polyline(diamond + PackedVector2Array([diamond[0]]), Color.BLACK, 1.5)
		var label: String = "!" if pending else str(e.id)
		draw_string(font, p + Vector2(-s, 4), label, HORIZONTAL_ALIGNMENT_CENTER, s * 2.0, 11, Color.BLACK)
