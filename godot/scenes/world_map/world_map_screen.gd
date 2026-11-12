class_name WorldMapScreen
extends Node2D
## Mapa global (ADR-021): desenhado a partir de WorldDefinition + WorldState, sem
## uma cena por região. Regiões coloridas pela infecção, borda pela facção,
## rotas visíveis com duração e perigo, e locais com marcadores provisórios.

## O jogador selecionou algo: kind = &"region", &"location", &"expedition" (id = número
## da expedição) ou &"" (nada).
signal selected(kind: StringName, id: StringName)

## Pixels por tile da cidade do Go e canto superior esquerdo do mapa na tela.
const SCALE: float = 6.0
const ORIGIN := Vector2(24, 72)
const MARKER_RADIUS: float = 11.0
## Marcador de expedição: meio lado do losango e distância acima do local onde está parada.
const EXPEDITION_SIZE: float = 10.0
const EXPEDITION_LIFT: float = 24.0
const EXPEDITION_COLOR := Color(1, 0.85, 0.35)
const EXPEDITION_PENDING_COLOR := Color(1, 0.4, 0.3)

## Fundo em pixel art da cidade (tools/pixel_art.py): 3 px por tile, desenhado em escala.
const BACKGROUND: Texture2D = preload("res://assets/world/world_map.png")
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


func setup(session: GameSession) -> void:
	_session = session
	session.changed.connect(func() -> void: _dirty = true)
	session.session_started.connect(func() -> void: _dirty = true)
	queue_redraw()


func _process(_delta: float) -> void:
	if _dirty:
		_dirty = false
		queue_redraw()


## Ponto da tela (local a este nó) para uma posição em tiles.
static func to_screen(tile: Vector2) -> Vector2:
	return ORIGIN + tile * SCALE


func _world() -> WorldDefinition:
	return _session.data.world


func _state() -> WorldState:
	return _session.state().world


## Região sob o ponto (coordenadas locais); &"" se nenhuma.
func region_at(point: Vector2) -> StringName:
	for r: RegionDefinition in _world().regions:
		if _region_rect(r).has_point(point):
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


## Seleciona (kind &"" desfaz) e avisa a interface.
func select(kind: StringName, id: StringName) -> void:
	_selected_kind = kind
	_selected_id = id
	queue_redraw()
	selected.emit(kind, id)


## Seleção a partir de um clique: expedição, depois local, depois região.
func select_at(point: Vector2) -> void:
	var expedition: int = expedition_at(point)
	if expedition >= 0:
		select(&"expedition", StringName(str(expedition)))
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


func _region_rect(r: RegionDefinition) -> Rect2:
	return Rect2(to_screen(Vector2(r.bounds.position)), Vector2(r.bounds.size) * SCALE)


func _draw() -> void:
	if _session == null or _session.simulation == null:
		return
	var font: Font = ThemeDB.fallback_font
	var map_rect := Rect2(ORIGIN, Vector2(_world().size) * SCALE)
	draw_rect(map_rect.grow(6), Color(0.08, 0.09, 0.1))
	draw_texture_rect(BACKGROUND, map_rect, false)
	for r: RegionDefinition in _world().regions:
		_draw_region(r, font)
	for route: RouteDefinition in WorldQueries.visible_routes(_world(), _state()):
		_draw_route(route, font)
	for l: LocationDefinition in _world().locations:
		if WorldQueries.is_location_on_map(l.id, _world(), _state()):
			_draw_location(l, font)
	_draw_expeditions(font)


func _draw_region(r: RegionDefinition, font: Font) -> void:
	var rect: Rect2 = _region_rect(r)
	var state: RegionState = _state().region(r.id)
	var selected_now: bool = _selected_kind == &"region" and _selected_id == r.id
	if not state.is_known():
		draw_rect(rect, FOG_COLOR)
		draw_rect(rect, COLOR_BORDER, false, 1.0)
		draw_string(font, rect.get_center() + Vector2(0, 8), "?", HORIZONTAL_ALIGNMENT_CENTER, -1, 28,
				Color(0.4, 0.42, 0.46))
	else:
		var tint: Color = THREAT_COLORS[state.threat()]
		draw_rect(rect, Color(tint, THREAT_TINT_ALPHA))
		var border: Color = FACTION_COLORS[state.controller]
		draw_rect(rect, border, false, 3.0 if state.controller != Faction.Kind.NONE else 1.0)
		# Uma linha só, rente à borda de cima, para não cobrir os marcadores.
		var title_pos: Vector2 = rect.position + Vector2(7, 15)
		draw_string_outline(font, title_pos, r.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color.BLACK)
		draw_string(font, title_pos, r.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		var info: String = ThreatLevel.display_name(state.threat())
		if state.controller != Faction.Kind.NONE:
			info += " · " + Faction.display_name(state.controller)
		var info_pos: Vector2 = title_pos + Vector2(font.get_string_size(r.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 8, 0)
		draw_string_outline(font, info_pos, info, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color.BLACK)
		draw_string(font, info_pos, info, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint.lightened(0.35))
	if selected_now:
		draw_rect(rect.grow(-2), Color(1, 0.85, 0.35), false, 2.0)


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
		draw_circle(p, MARKER_RADIUS + 4.0, Color(1, 0.85, 0.35))
	draw_circle(p, MARKER_RADIUS + 1.5, Color.BLACK)
	if not state.discovered:
		draw_circle(p, MARKER_RADIUS, Color(0.3, 0.31, 0.34))
		draw_string(font, p + Vector2(-MARKER_RADIUS, 5), "?", HORIZONTAL_ALIGNMENT_CENTER, MARKER_RADIUS * 2, 14,
				Color(0.8, 0.8, 0.82))
		return
	var type: LocationTypeDefinition = _world().location_type(l.type_id)
	draw_circle(p, MARKER_RADIUS, type.marker_color)
	draw_string(font, p + Vector2(-MARKER_RADIUS, 5), type.marker_symbol, HORIZONTAL_ALIGNMENT_CENTER,
			MARKER_RADIUS * 2, 13, Color.BLACK)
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
