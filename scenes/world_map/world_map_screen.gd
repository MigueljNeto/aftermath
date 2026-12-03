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
const PARTY_COLOR := Color(0.35, 0.85, 1.0)
const PACK_COLOR := Color(0.62, 0.3, 0.18)
const BATTLE_ZOOM: float = 2.0
const BATTLE_ZOOM_MAX: float = 3.0
## Grupos no mapa desenhados com os bonecos do combate da base (folhas de 6×6 quadros de 32 ou 64 px, desenhados em 32).
const FIGURE_FRAME: int = 32
const FIGURE_FPS: float = 8.0
const FIGURE_ROWS: Dictionary = {"idle": 0, "walk": 2, "work": 4}
const FIGURE_COUNTS: Dictionary = {"idle": 2, "walk": 6, "work": 4}
const FIGURE_SPOTS: Array[Vector2] = [Vector2(0, 0), Vector2(-9, -4), Vector2(9, -4), Vector2(-9, 5),
		Vector2(9, 5), Vector2(0, -9), Vector2(0, 9), Vector2(-18, 0), Vector2(18, 0), Vector2(-17, -9),
		Vector2(17, 9), Vector2(-17, 9)]
const SOLDIERS_MAX_FIGURES: int = 5
const RAID_SOLDIERS_PER_FIGURE: int = 4
const RAID_MAX_FIGURES: int = 6
## Incursão atacando fica ao lado da horda que também ataca a base.
const RAID_SIDE_OFFSET: float = 52.0
const HORDE_INFECTED_PER_FIGURE: float = 80.0
const HORDE_MIN_FIGURES: int = 3
const HORDE_MAX_FIGURES: int = 12
const ZOMBIE_SHEETS: Array[String] = ["zombie_1", "zombie_2", "zombie_3", "zombie_4"]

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
## Cidade procedural: zoom ao abrir (perto da base) e máximo.
const CITY_ZOOM_START: float = 0.5
const CITY_ZOOM_MAX: float = 1.5
## Afastado além disto (escala das marcações), nomes de locais e horas das rotas somem.
const DETAIL_SCALE_MAX: float = 4.0
const FACTION_COLORS: Array[Color] = [Color(0.45, 0.46, 0.5), Color(0.35, 0.55, 0.95), Color(0.9, 0.3, 0.3)]
const THREAT_COLORS: Array[Color] = [Color(0.45, 0.7, 0.4), Color(0.85, 0.75, 0.3), Color(0.92, 0.5, 0.2), Color(0.85, 0.2, 0.2)]

var _session: GameSession
var _dirty: bool = false
var _selected_kind: StringName = &""
var _selected_id: StringName = &""
var _icons: Dictionary[StringName, Texture2D] = {}
var _figure_sheets: Dictionary[String, Texture2D] = {}
var _figure_tick: int = -1
## Cidade procedural (ADR-049): desenhada atrás das marcações; null = mundo fixo (imagem).
var _city: CityLayout
var _battle_view: BattleView
## Sprites das ruas bloqueadas na camada de objetos da cidade (piso → sprite) (ADR-068).
var _block_sprites: Dictionary[Vector2i, Sprite2D] = {}
const BLOCK_PIECES: Array[String] = ["barrier", "rubble", "car"]
## Câmera antes da batalha (posição, zoom, limites, zoom máximo).
var _saved_camera: Array = []
var _city_view: CityView
## Escala das marcações (1 / zoom na cidade): tamanho constante na tela.
var _u: float = 1.0
## Por região (índice da cidade): retângulos em pisos (névoa e tinta) e bordas (pares de pontos).
var _region_rects: Dictionary[int, Array] = {}
var _region_edges: Dictionary[int, PackedVector2Array] = {}
var _region_center: Dictionary[int, Vector2] = {}

@onready var _camera: PanZoomCamera = $Camera


func _ready() -> void:
	var r: Rect2 = map_rect()
	_camera.bounds = Rect2(r.position, r.size + Vector2(PANEL_ROOM, 0))
	_camera.zoom_min = 1.0
	_camera.zoom_max = 3.0
	_camera.right_clicked.connect(func() -> void:
		if battle_active():
			_battle_view.order_at(get_local_mouse_position())
		else:
			order_party(get_local_mouse_position()))
	_battle_view = BattleView.new()
	_battle_view.name = "Battle"
	_battle_view.visible = false
	add_child(_battle_view)
	_camera.clamp_to_bounds.call_deferred()


func setup(session: GameSession) -> void:
	_session = session
	_battle_view.setup(session, self)
	session.changed.connect(func() -> void: _dirty = true)
	session.session_started.connect(func() -> void:
		_use_city(_session.city)
		_dirty = true)
	_use_city(session.city)
	queue_redraw()


func _process(_delta: float) -> void:
	var u: float = 1.0 / _camera.zoom.x if _city != null else 1.0
	var tick: int = int(Time.get_ticks_msec() / 1000.0 * FIGURE_FPS)
	var party_walking: bool = _session != null and _session.simulation != null and _session.state().party != null \
			and _session.state().party.is_moving()
	if party_walking:
		_dirty = true
	if tick != _figure_tick and _session != null and _session.simulation != null and _has_groups():
		_figure_tick = tick
		_dirty = true
	if not is_equal_approx(u, _u):
		_u = u
		_dirty = true
	if _dirty:
		_dirty = false
		queue_redraw()


## Troca o fundo: a cidade procedural (desenhada pelo CityView) ou a imagem do mundo fixo.
func _use_city(city: CityLayout) -> void:
	if city == _city:
		return
	_city = city
	if _city_view != null:
		remove_child(_city_view)
		_city_view.queue_free()
		_city_view = null
	_region_rects.clear()
	_region_edges.clear()
	_region_center.clear()
	if city == null:
		_u = 1.0
		var r: Rect2 = map_rect()
		_camera.bounds = Rect2(r.position, r.size + Vector2(PANEL_ROOM, 0))
		_camera.zoom_min = 1.0
		_camera.zoom_max = 3.0
		_camera.zoom = Vector2.ONE
		_camera.clamp_to_bounds.call_deferred()
		return
	_block_sprites.clear()
	_city_view = CityView.new()
	_city_view.name = "City"
	_city_view.show_behind_parent = true
	add_child(_city_view)
	move_child(_city_view, 0)
	_city_view.build(city, CityKit.load_default())
	_index_regions(city)
	var area: Rect2 = _city_view.bounds(city)
	var screen: Vector2 = get_viewport_rect().size
	var fit: float = minf((screen.x - PANEL_ROOM) / area.size.x, (screen.y - _camera.top_margin) / area.size.y)
	_camera.bounds = Rect2(area.position, area.size + Vector2(PANEL_ROOM / fit, 0))
	_camera.zoom_min = fit
	_camera.zoom_max = CITY_ZOOM_MAX
	var home: LocationDefinition = _world().location(_world().home_location) if _session != null else null
	_camera.zoom = Vector2(CITY_ZOOM_START, CITY_ZOOM_START)
	_camera.position = CityLayout.to_screen(Vector2(home.position)) if home != null else area.get_center()
	_camera.clamp_to_bounds.call_deferred()
	_u = 1.0 / _camera.zoom.x


## Retângulos e bordas de cada região da cidade (uma vez por cidade).
func _index_regions(city: CityLayout) -> void:
	var sums: Dictionary[int, Vector3] = {}
	for y: int in city.size.y:
		var x: int = 0
		while x < city.size.x:
			var r: int = city.region[city.index(x, y)]
			var x0: int = x
			while x < city.size.x and city.region[city.index(x, y)] == r:
				x += 1
			if not _region_rects.has(r):
				_region_rects[r] = []
				_region_edges[r] = PackedVector2Array()
			_region_rects[r].append(Rect2i(x0, y, x - x0, 1))
			var acc: Vector3 = sums[r] if sums.has(r) else Vector3.ZERO
			sums[r] = acc + Vector3((x0 + x) / 2.0 * (x - x0), (y + 0.5) * (x - x0), x - x0)
	for y: int in city.size.y:
		for x: int in city.size.x:
			var r: int = city.region[city.index(x, y)]
			if x + 1 >= city.size.x or city.region[city.index(x + 1, y)] != r:
				_region_edges[r].append_array([Vector2(x + 1, y), Vector2(x + 1, y + 1)])
			if x == 0 or city.region[city.index(x - 1, y)] != r:
				_region_edges[r].append_array([Vector2(x, y), Vector2(x, y + 1)])
			if y + 1 >= city.size.y or city.region[city.index(x, y + 1)] != r:
				_region_edges[r].append_array([Vector2(x, y + 1), Vector2(x + 1, y + 1)])
			if y == 0 or city.region[city.index(x, y - 1)] != r:
				_region_edges[r].append_array([Vector2(x, y), Vector2(x + 1, y)])
	for r: int in sums:
		_region_center[r] = Vector2(sums[r].x, sums[r].y) / maxf(1.0, sums[r].z)
	# retângulos de 1 linha → junta linhas iguais seguidas (menos polígonos)
	for r: int in _region_rects:
		var merged: Array[Rect2i] = []
		for item: Variant in _region_rects[r]:
			var rect: Rect2i = item
			var joined: bool = false
			for i: int in merged.size():
				var m: Rect2i = merged[i]
				if m.position.x == rect.position.x and m.size.x == rect.size.x and m.end.y == rect.position.y:
					merged[i] = Rect2i(m.position, Vector2i(m.size.x, m.size.y + 1))
					joined = true
					break
			if not joined:
				merged.append(rect)
		_region_rects[r] = merged


## Ponto da cena para uma posição em pisos/ladrilhos do mundo atual.
func tile_to_scene(tile: Vector2) -> Vector2:
	return CityLayout.to_screen(tile) if _city != null else to_screen(tile)


## Pisos da cidade sob um ponto da cena (só no modo cidade).
func scene_to_tile(point: Vector2) -> Vector2:
	return Vector2((point.x / 32.0 + point.y / 16.0) / 2.0, (point.y / 16.0 - point.x / 32.0) / 2.0)


## Pontos (na cena) do trecho entre dois locais: pelas ruas na cidade, reto no mundo fixo.
func leg_points(from_id: StringName, to_id: StringName) -> PackedVector2Array:
	var out := PackedVector2Array()
	if _city != null:
		for r: RouteDefinition in _world().routes_from(from_id):
			if r.other_end(from_id) == to_id and r.street_path.size() > 1:
				var path: PackedVector2Array = r.street_path.duplicate()
				if r.from_id != from_id:
					path.reverse()
				out.append(tile_to_scene(Vector2(_world().location(from_id).position)))
				for t: Vector2 in path:
					out.append(tile_to_scene(t + Vector2(0.5, 0.5)))
				out.append(tile_to_scene(Vector2(_world().location(to_id).position)))
				return out
	out.append(tile_to_scene(Vector2(_world().location(from_id).position)))
	out.append(tile_to_scene(Vector2(_world().location(to_id).position)))
	return out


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
	if _city != null:
		var t := Vector2i(scene_to_tile(point).floor())
		if not _city.inside(t.x, t.y):
			return &""
		return _city.region_kinds[_city.region[_city.index(t.x, t.y)]]
	for r: RegionDefinition in _world().regions:
		if Geometry2D.is_point_in_polygon(point, _region_poly(r)):
			return r.id
	return &""


## Local visível sob o ponto; &"" se nenhum.
func location_at(point: Vector2) -> StringName:
	for l: LocationDefinition in _world().locations:
		if WorldQueries.is_location_on_map(l.id, _world(), _state()) \
				and tile_to_scene(Vector2(l.position)).distance_to(point) <= (MARKER_RADIUS + 2.0) * _u:
			return l.id
	return &""


## Posições (na tela) dos marcadores das expedições ativas: ID → ponto. Parada num
## local, fica acima do marcador do local; várias no mesmo ponto ficam lado a lado.
func expedition_points() -> Dictionary[int, Vector2]:
	var out: Dictionary[int, Vector2] = {}
	var used: Dictionary[Vector2i, int] = {}
	for e: ExpeditionState in ExpeditionQueries.active(_session.state()):
		var p: Vector2 = tile_to_scene(ExpeditionQueries.map_position(e, _session.data))
		var hours: int = ExpeditionQueries.leg_hours(e, _session.data)
		if _city != null and e.next_location() != &"" and hours > 0:
			p = on_leg(e.current_location(), e.next_location(), e.leg_progress / hours)
		if e.next_location() == &"" or e.leg_progress <= 0.0:
			p.y -= EXPEDITION_LIFT * _u
		var key := Vector2i(roundi(p.x), roundi(p.y))
		var k: int = used.get(key, 0)
		used[key] = k + 1
		out[e.id] = p + Vector2(k * (EXPEDITION_SIZE * 2.0 + 4.0) * _u, 0)
	return out


## Expedição sob o ponto; -1 se nenhuma.
func expedition_at(point: Vector2) -> int:
	var points: Dictionary[int, Vector2] = expedition_points()
	for id: int in points:
		if points[id].distance_to(point) <= (EXPEDITION_SIZE + 3.0) * _u:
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


## Seleciona e leva a vista até o item (seleção vinda de outra tela; o clique não move).
func select_and_focus(kind: StringName, id: StringName) -> void:
	select(kind, id)
	var at := Vector2.ZERO
	var found: bool = false
	match kind:
		&"location":
			var l: LocationDefinition = _world().location(id)
			if l != null:
				at = tile_to_scene(Vector2(l.position))
				found = true
		&"expedition":
			var pts: Dictionary[int, Vector2] = expedition_points()
			if pts.has(String(id).to_int()):
				at = pts[String(id).to_int()]
				found = true
		&"party":
			if _city != null and _session.state().party != null:
				at = tile_to_scene(party_tile())
				found = true
		&"region":
			if _city != null:
				var i: int = _city.region_kinds.find(id)
				if i >= 0 and _region_center.has(i):
					at = tile_to_scene(_region_center[i])
					found = true
	if found and _city != null:
		_camera.position = at + Vector2(PANEL_ROOM / 2.0, 0) / _camera.zoom.x
		_camera.clamp_to_bounds()
		_dirty = true


## Zoom do mapa (validação: --zoom com --screen map), centrado na vista atual.
func zoom_to(z: float) -> void:
	_camera.zoom_at(z / _camera.zoom.x, get_viewport_rect().size / 2.0)
	_dirty = true


## Seleção a partir de um clique: expedição, horda, local, região.
func select_at(point: Vector2) -> void:
	if party_at(point):
		select(&"party", &"party")
		return
	var pack: int = pack_at(point)
	if pack >= 0:
		select(&"pack", StringName(str(pack)))
		return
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
	if not is_visible_in_tree() or _session == null or battle_active():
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
	_sync_blocks()
	if battle_active():
		return
	var font: Font = ThemeDB.fallback_font
	if _city == null:
		draw_texture(BACKGROUND, ORIGIN - BACKGROUND_ORIGIN)
		for r: RegionDefinition in _world().regions:
			_draw_region(r, font)
	else:
		for i: int in _city.region_kinds.size():
			_draw_city_region(i, font)
	for route: RouteDefinition in WorldQueries.visible_routes(_world(), _state()):
		_draw_route(route, font)
	for l: LocationDefinition in _world().locations:
		if WorldQueries.is_location_on_map(l.id, _world(), _state()):
			_draw_location(l, font)
	_draw_hordes(font)
	_draw_raids(font)
	_draw_expeditions(font)
	_draw_posts(font)
	_draw_blocks()
	_draw_packs(font)
	_draw_party(font)
	_draw_fallen_hero(font)


func battle_active() -> bool:
	return _battle_view != null and _battle_view.active()


func battle_view() -> BattleView:
	return _battle_view


## Entra na batalha: a câmera fecha no recorte e as marcações do mapa somem.
func start_battle(b: BattleState) -> void:
	select(&"", &"")
	_saved_camera = [_camera.position, _camera.zoom, _camera.bounds, _camera.zoom_max]
	var r: Rect2i = b.rect
	var pts: Array[Vector2] = [tile_to_scene(Vector2(r.position)), tile_to_scene(Vector2(r.end.x, r.position.y)),
			tile_to_scene(Vector2(r.end)), tile_to_scene(Vector2(r.position.x, r.end.y))]
	var box := Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		box = box.expand(p)
	_camera.bounds = box.grow(64.0)
	_camera.zoom_max = BATTLE_ZOOM_MAX
	_camera.zoom = Vector2(BATTLE_ZOOM, BATTLE_ZOOM)
	_camera.position = box.get_center()
	_camera.clamp_to_bounds()
	_battle_view.begin(b, _city_view.objects)
	_dirty = true


func end_battle() -> void:
	_battle_view.end()
	if _saved_camera.size() == 4:
		_camera.bounds = _saved_camera[2]
		_camera.zoom_max = _saved_camera[3]
		_camera.zoom = _saved_camera[1]
		_camera.position = _saved_camera[0]
		_camera.clamp_to_bounds()
	_dirty = true


## Ordem de mover o grupo do herói até a rua mais perto do ponto (botão direito).
## Devolve "" ou o motivo da recusa.
func order_party(point: Vector2) -> String:
	if _session == null or _session.simulation == null or _city == null or _session.state().party == null:
		return "o grupo do herói não está fora"
	var tile: Vector2 = scene_to_tile(point)
	var reason: String
	var pack: int = pack_at(point)
	var horde: int = horde_at(point)
	if pack >= 0:
		reason = _session.apply(PursueCommand.new(&"pack", pack))
	elif horde >= 0:
		reason = _session.apply(PursueCommand.new(&"horde", horde))
	else:
		reason = _session.apply(MovePartyCommand.new(Vector2i(floori(tile.x), floori(tile.y))))
	if reason == "":
		select(&"party", &"party")
	return reason


## Posição do grupo em pisos para desenhar: avança pelo caminho a fração da hora em curso.
func party_tile() -> Vector2:
	var p: PartyState = _session.state().party
	var at: Vector2 = p.tile
	var budget: float = _session.data.balance.travel_speed * _session.clock.fraction()
	if p.supplies.amount(ResourceType.Kind.FUEL) <= 0.0:
		budget *= 0.5
	for step: Vector2 in p.path:
		var next: Vector2 = step + Vector2(0.5, 0.5)
		var d: float = at.distance_to(next)
		if d >= budget:
			return at.move_toward(next, budget)
		at = next
		budget -= d
	return at


func party_at(point: Vector2) -> bool:
	if _city == null or _session == null or _session.simulation == null or _session.state().party == null:
		return false
	return tile_to_scene(party_tile()).distance_to(point) <= (EXPEDITION_SIZE + 6.0) * _u


## Ruas bloqueadas: uma peça do kit da cidade por bloqueio (barreira, entulho ou carro),
## dentro da camada de objetos para os prédios a cobrirem como cobrem o resto.
func _sync_blocks() -> void:
	if _city_view == null or _city_view.objects == null:
		return
	var live: Dictionary[Vector2i, bool] = {}
	var kit: CityKit = CityKit.load_default()
	for b: BlockState in _session.state().blocks:
		live[b.tile] = true
		if _block_sprites.has(b.tile):
			continue
		var options: PackedStringArray = kit.props.get(StringName(BLOCK_PIECES[b.kind]), PackedStringArray())
		if options.is_empty():
			continue
		var piece: CityKit.Piece = kit.piece(options[(b.tile.x * 7 + b.tile.y) % options.size()])
		var sprite := Sprite2D.new()
		sprite.texture = load(kit.sprite_path(piece.name))
		sprite.centered = false
		sprite.offset = -piece.anchor
		sprite.position = CityLayout.to_screen(Vector2(b.tile) + Vector2(piece.foot))
		sprite.modulate = Color(1.0, 0.85, 0.8)
		_city_view.objects.add_child(sprite)
		_block_sprites[b.tile] = sprite
	for tile: Vector2i in _block_sprites.keys():
		if not live.has(tile):
			_block_sprites[tile].queue_free()
			_block_sprites.erase(tile)


## Aviso sobre cada rua bloqueada (triângulo âmbar com "!", tamanho constante na tela).
func _draw_blocks() -> void:
	for b: BlockState in _session.state().blocks:
		if not _state().region(_city.region_kinds[_city.region[_city.index(b.tile.x, b.tile.y)]]).is_known():
			continue
		var at: Vector2 = tile_to_scene(Vector2(b.tile) + Vector2(0.5, 0.5)) + Vector2(0, -22) * _u
		_mark(at)
		var tri := PackedVector2Array([Vector2(0, -9), Vector2(8, 5), Vector2(-8, 5)])
		draw_colored_polygon(tri, Palette.AMBER)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color.BLACK, 1.5)
		draw_line(Vector2(0, -4), Vector2(0, 1), Color.BLACK, 2.0)
		draw_circle(Vector2(0, 3.2), 1.1, Color.BLACK)
		_unmark()


## Posição de um bando para desenhar: avança pelo caminho a fração da hora em curso.
func pack_scene(p: PackState) -> Vector2:
	var at: Vector2 = p.tile
	var budget: float = _session.data.balance.horde_speed * _session.clock.fraction()
	for step: Vector2 in p.path:
		var next: Vector2 = step + Vector2(0.5, 0.5)
		var d: float = at.distance_to(next)
		if d >= budget:
			return tile_to_scene(at.move_toward(next, budget))
		at = next
		budget -= d
	return tile_to_scene(at)


func pack_at(point: Vector2) -> int:
	if _city == null or _session == null or _session.simulation == null:
		return -1
	for p: PackState in _session.state().packs:
		if _state().region(p.region).is_known() and pack_scene(p).distance_to(point) <= (EXPEDITION_SIZE + 6.0) * _u:
			return p.id
	return -1


## Bandos errantes (só em regiões conhecidas): grupo de zumbis com o tamanho.
func _draw_packs(font: Font) -> void:
	for p: PackState in _session.state().packs:
		if not _state().region(p.region).is_known():
			continue
		var at: Vector2 = pack_scene(p)
		var dir := Vector2(1, 0.5)
		if not p.path.is_empty():
			var to: Vector2 = tile_to_scene(p.path[0] + Vector2(0.5, 0.5)) - at
			if to.length_squared() > 0.01:
				dir = to
		var selected_now: bool = _selected_kind == &"pack" and _selected_id == StringName(str(p.id))
		var figures: int = clampi(roundi(p.count / 15.0), 2, 4)
		_draw_group(at, ZOMBIE_SHEETS, figures, "walk" if not p.path.is_empty() else "idle", dir, PACK_COLOR,
				selected_now, Palette.AMBER)
		_draw_tag(at, ("! " if p.chasing else "") + str(roundi(p.count)), PACK_COLOR, Color.WHITE, font)


## Postos ocupados: bandeira sobre o local com o tamanho da guarnição.
func _draw_posts(font: Font) -> void:
	for post: PostState in _session.state().posts:
		var l: LocationDefinition = _world().location(post.location_id)
		var at: Vector2 = tile_to_scene(Vector2(l.position)) + Vector2(14, -18) * _u
		_mark(at)
		draw_line(Vector2(0, 0), Vector2(0, -18), Color(0.85, 0.85, 0.8), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(1, -18), Vector2(13, -14), Vector2(1, -10)]), PARTY_COLOR)
		_unmark()
		_draw_tag(at + Vector2(0, -30) * _u, str(post.garrison.size()), PARTY_COLOR, Color.BLACK, font)


## Herói caído esperando resgate: marca vermelha com as horas que faltam.
func _draw_fallen_hero(font: Font) -> void:
	var state: GameState = _session.state()
	if state.fallen_hero == &"" or _city == null:
		return
	var at: Vector2 = tile_to_scene(state.fallen_tile)
	_mark(at)
	_ellipse(Vector2(0, 4), 12.0, 0.5, Color(0.9, 0.15, 0.1, 0.5))
	draw_line(Vector2(-6, -12), Vector2(6, 0), Color(0.95, 0.2, 0.15), 3.0)
	draw_line(Vector2(6, -12), Vector2(-6, 0), Color(0.95, 0.2, 0.15), 3.0)
	_unmark()
	_draw_tag(at, "%d h" % maxi(0, state.fallen_until - state.hour), Color(0.9, 0.15, 0.1), Color.WHITE, font)


func _draw_party(font: Font) -> void:
	var p: PartyState = _session.state().party
	if p == null or _city == null:
		return
	var at: Vector2 = party_tile()
	if p.is_moving():
		var pts := PackedVector2Array([tile_to_scene(at)])
		for step: Vector2 in p.path:
			pts.append(tile_to_scene(step + Vector2(0.5, 0.5)))
		if pts.size() > 1:
			_dashed(pts, Color(PARTY_COLOR, 0.8), 2.0, 6.0)
	var dir := Vector2(1, 0.5)
	if p.is_moving():
		var next: Vector2 = tile_to_scene(p.path[0] + Vector2(0.5, 0.5)) - tile_to_scene(at)
		if next.length_squared() > 0.01:
			dir = next
	var selected_now: bool = _selected_kind == &"party"
	var hero: HeroDefinition = _session.data.heroes.get(p.hero)
	var lead: String = hero.sheet if hero != null else ""
	var figures: int = clampi(p.members.size() + 1, 1, SOLDIERS_MAX_FIGURES)
	_draw_group(tile_to_scene(at), ["sergeant"], figures, "walk" if p.is_moving() else "idle", dir, PARTY_COLOR,
			selected_now, Color.WHITE, lead)
	_draw_tag(tile_to_scene(at), str(p.members.size() + 1), PARTY_COLOR, Color.BLACK, font)


## Posições (na cena) das hordas: ID → ponto (acima do local quando parada).
func horde_points() -> Dictionary[int, Vector2]:
	var out: Dictionary[int, Vector2] = {}
	for h: HordeState in _session.state().hordes:
		var p: Vector2 = tile_to_scene(HordeRules.map_position(h, _session.data))
		if _city != null and h.phase == HordeState.Phase.MARCHING and h.next_location() != &"":
			p = on_leg(h.current_location(), h.next_location(), h.leg_progress / HordeRules.leg_hours(h, _session.data))
		if h.phase != HordeState.Phase.MARCHING:
			p.y -= EXPEDITION_LIFT * _u
		out[h.id] = p
	return out


## Posições (na cena) das incursões: ID → ponto (acima do local quando parada).
func raid_points() -> Dictionary[int, Vector2]:
	var out: Dictionary[int, Vector2] = {}
	for r: RaidState in _session.state().raids:
		var p: Vector2 = tile_to_scene(RebelRules.map_position(r, _session.data))
		if _city != null and r.phase != RaidState.Phase.ATTACKING and r.next_location() != &"":
			p = on_leg(r.current_location(), r.next_location(), r.leg_progress / RebelRules.leg_hours(r, _session.data))
		if r.phase == RaidState.Phase.ATTACKING or r.leg_progress <= 0.0:
			p.y -= EXPEDITION_LIFT * _u
		out[r.id] = p + Vector2(RAID_SIDE_OFFSET * _u if r.phase == RaidState.Phase.ATTACKING else 0.0, 0)
	return out


## Incursão sob o ponto; -1 se nenhuma.
func raid_at(point: Vector2) -> int:
	var points: Dictionary[int, Vector2] = raid_points()
	for id: int in points:
		if points[id].distance_to(point) <= (EXPEDITION_SIZE + 3.0) * _u:
			return id
	return -1


func _draw_raids(font: Font) -> void:
	var points: Dictionary[int, Vector2] = raid_points()
	for r: RaidState in _session.state().raids:
		if r.phase != RaidState.Phase.ATTACKING:
			for i: int in range(r.position_index, r.path.size() - 1):
				_dashed(leg_points(r.path[i], r.path[i + 1]), Color(RAID_COLOR, 0.9), 2.0, 4.0)
		var selected_now: bool = _selected_kind == &"raid" and _selected_id == StringName(str(r.id))
		var figures: int = clampi(ceili(r.soldiers / float(RAID_SOLDIERS_PER_FIGURE)), 1, RAID_MAX_FIGURES)
		var anim: String = "work" if r.phase == RaidState.Phase.ATTACKING else ("walk" if r.leg_progress > 0.0 else "idle")
		var dir: Vector2 = _heading(r.path, r.position_index, r.leg_progress / maxf(RebelRules.leg_hours(r, _session.data), 0.001))
		if r.phase == RaidState.Phase.RETURNING:
			dir = -dir
		_draw_group(points[r.id], ["rebel"], figures, anim, dir, RAID_COLOR, selected_now, Palette.AMBER)
		_draw_tag(points[r.id], str(r.soldiers), RAID_COLOR, Color.WHITE, font)


## Raio do marcador da horda (cresce com o tamanho, como HordeRadius do Go).
static func horde_radius(count: float) -> float:
	return 8.0 + sqrt(maxf(count, 0.0)) * 0.35


## Horda sob o ponto; -1 se nenhuma.
func horde_at(point: Vector2) -> int:
	var points: Dictionary[int, Vector2] = horde_points()
	for h: HordeState in _session.state().hordes:
		var size: float = maxf(h.count, h.target) if h.phase == HordeState.Phase.FORMING else h.count
		if points[h.id].distance_to(point) <= (horde_radius(size) + 2.0) * _u:
			return h.id
	return -1


func _draw_hordes(font: Font) -> void:
	var points: Dictionary[int, Vector2] = horde_points()
	for h: HordeState in _session.state().hordes:
		if h.phase == HordeState.Phase.MARCHING:
			for i: int in range(h.position_index, h.path.size() - 1):
				_dashed(leg_points(h.path[i], h.path[i + 1]), Color(HORDE_COLOR, 0.8), 2.0, 5.0)
	for h: HordeState in _session.state().hordes:
		var forming: bool = h.phase == HordeState.Phase.FORMING
		var size: float = maxf(h.count, h.target) if forming else h.count
		var selected_now: bool = _selected_kind == &"horde" and _selected_id == StringName(str(h.id))
		var label: String = "~%d" % (int(h.count / 10.0) * 10)
		if forming:
			# Reunião: o bando se junta dentro do arco do progresso (contador visível).
			var progress: float = HordeRules.gathering_progress(h, _session.data)
			_mark(points[h.id])
			var r: float = horde_radius(size)
			draw_circle(Vector2.ZERO, r, Color(HORDE_COLOR, 0.2))
			draw_arc(Vector2.ZERO, r, -PI / 2.0, -PI / 2.0 + TAU * progress, 32, Palette.AMBER, 3.0)
			_unmark()
			label = "%d%%" % roundi(progress * 100.0)
		var figures: int = clampi(roundi(h.count / HORDE_INFECTED_PER_FIGURE), HORDE_MIN_FIGURES, HORDE_MAX_FIGURES)
		var anim: String = "idle"
		if h.phase == HordeState.Phase.MARCHING:
			anim = "walk"
		elif h.phase == HordeState.Phase.ATTACKING:
			anim = "work"
		var dir: Vector2 = _heading(h.path, h.position_index, h.leg_progress / maxf(HordeRules.leg_hours(h, _session.data), 0.001))
		_draw_group(points[h.id], ZOMBIE_SHEETS, figures, anim, dir, HORDE_COLOR, selected_now, Palette.AMBER)
		_draw_tag(points[h.id], label, HORDE_COLOR, Color.WHITE, font)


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
	var pts: PackedVector2Array = leg_points(route.from_id, route.to_id)
	var danger: ThreatLevel.Level = WorldQueries.route_danger(route, _world(), _state())
	var color: Color = THREAT_COLORS[danger]
	draw_polyline(pts, Color(0, 0, 0, 0.6), 5.0 * _u)
	draw_polyline(pts, color, 2.0 * _u)
	if _u > DETAIL_SCALE_MAX:
		return
	var hours: String = "%d h" % WorldQueries.route_hours(route, _world(), _session.data.balance)
	_mark(pts[pts.size() / 2] if pts.size() > 2 else (pts[0] + pts[1]) / 2.0)
	var mid := Vector2(0, 4)
	draw_string_outline(font, mid, hours, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, 4, Color.BLACK)
	draw_string(font, mid, hours, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, color.lightened(0.4))
	_unmark()


## Ponto a uma fração (0..1) do trecho entre dois locais, medida ao longo das ruas.
func on_leg(from_id: StringName, to_id: StringName, t: float) -> Vector2:
	var pts: PackedVector2Array = leg_points(from_id, to_id)
	var total: float = 0.0
	for i: int in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var left: float = clampf(t, 0.0, 1.0) * total
	for i: int in pts.size() - 1:
		var seg: float = pts[i].distance_to(pts[i + 1])
		if left <= seg:
			return pts[i].lerp(pts[i + 1], left / maxf(seg, 0.001))
		left -= seg
	return pts[pts.size() - 1]


## Desenha as marcações em volta da origem, com tamanho constante na tela.
func _mark(at: Vector2) -> void:
	draw_set_transform(at, 0.0, Vector2(_u, _u))


func _unmark() -> void:
	draw_set_transform(Vector2.ZERO)


func _dashed(pts: PackedVector2Array, color: Color, width: float, dash: float) -> void:
	for i: int in pts.size() - 1:
		draw_dashed_line(pts[i], pts[i + 1], color, width * _u, dash * _u)


## Região da cidade: névoa se desconhecida, tinta pela infecção, borda pela facção.
func _draw_city_region(i: int, font: Font) -> void:
	var def: RegionDefinition = _world().region(_city.region_kinds[i])
	if def == null:
		return
	var state: RegionState = _state().region(def.id)
	var known: bool = state.is_known()
	var fill: Color = FOG_COLOR if not known else Color(THREAT_COLORS[state.threat()], THREAT_TINT_ALPHA)
	var rects: Array = _region_rects[i] if _region_rects.has(i) else []
	for item: Variant in rects:
		var rect: Rect2i = item
		draw_colored_polygon(_diamond(Rect2(rect)), fill)
	var edges := PackedVector2Array()
	var tiles: PackedVector2Array = _region_edges[i] if _region_edges.has(i) else PackedVector2Array()
	for t: Vector2 in tiles:
		edges.append(tile_to_scene(t))
	var selected_now: bool = _selected_kind == &"region" and _selected_id == def.id
	var border: Color = FACTION_COLORS[state.controller] if known else COLOR_BORDER
	var width: float = 3.0 if known and state.controller != Faction.Kind.NONE else 1.5
	draw_multiline(edges, Palette.AMBER if selected_now else border, (2.5 if selected_now else width) * _u)
	var center: Vector2 = _region_center[i] if _region_center.has(i) else Vector2.ZERO
	_mark(tile_to_scene(center))
	if not known:
		draw_string(font, Vector2(-20, 10), "?", HORIZONTAL_ALIGNMENT_CENTER, 40, 28, Color(0.4, 0.42, 0.46))
	else:
		var tint: Color = THREAT_COLORS[state.threat()]
		draw_string_outline(font, Vector2(-120, 0), def.display_name, HORIZONTAL_ALIGNMENT_CENTER, 240, 15, 5, Color.BLACK)
		draw_string(font, Vector2(-120, 0), def.display_name, HORIZONTAL_ALIGNMENT_CENTER, 240, 15, Color.WHITE)
		var info: String = ThreatLevel.display_name(state.threat())
		if state.controller != Faction.Kind.NONE:
			info += " · " + Faction.display_name(state.controller)
		draw_string_outline(font, Vector2(-120, 16), info, HORIZONTAL_ALIGNMENT_CENTER, 240, 12, 4, Color.BLACK)
		draw_string(font, Vector2(-120, 16), info, HORIZONTAL_ALIGNMENT_CENTER, 240, 12, tint.lightened(0.35))
	_unmark()


func _diamond(rect: Rect2) -> PackedVector2Array:
	var p: Vector2 = rect.position
	var e: Vector2 = rect.end
	return PackedVector2Array([tile_to_scene(p), tile_to_scene(Vector2(e.x, p.y)), tile_to_scene(e), tile_to_scene(Vector2(p.x, e.y))])


func _draw_location(l: LocationDefinition, font: Font) -> void:
	_mark(tile_to_scene(Vector2(l.position)))
	var p := Vector2.ZERO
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
	if state.discovered and (_u <= DETAIL_SCALE_MAX or selected_now):
		var label_pos: Vector2 = p + Vector2(-120, MARKER_RADIUS + 15)
		# Plaqueta escura atrás do nome: legível sobre a arte carregada da cidade.
		var w: float = font.get_string_size(l.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
		var plate := Rect2(p.x - w / 2.0, label_pos.y - 12.0, w, 16.0)
		draw_rect(plate, Color(Palette.PANEL, 0.88))
		draw_rect(plate, Palette.EDGE_DARK, false, 1.0)
		draw_string(font, label_pos, l.display_name, HORIZONTAL_ALIGNMENT_CENTER, 240, 12, Palette.TEXT_BRIGHT)
	var o: OpportunityState = _session.state().opportunity
	if o != null and o.location_id == l.id:
		# Carga do Comando Central: anel âmbar e o prazo acima do marcador.
		draw_arc(p, MARKER_RADIUS + 6.0, 0.0, TAU, 32, Palette.AMBER, 2.5)
		var text: String = "Carga · %d h" % OpportunityRules.hours_left(_session.state())
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
		var box := Rect2(-w / 2.0, -MARKER_RADIUS - 26.0, w, 15.0)
		draw_rect(box.grow(1.0), Color.BLACK)
		draw_rect(box, Palette.AMBER)
		draw_string(font, Vector2(-w / 2.0, box.position.y + 12.0), text, HORIZONTAL_ALIGNMENT_CENTER, w, 11, Color.BLACK)
	_unmark()


func _draw_expeditions(font: Font) -> void:
	var points: Dictionary[int, Vector2] = expedition_points()
	for e: ExpeditionState in ExpeditionQueries.active(_session.state()):
		# Trajeto da expedição, por baixo do marcador.
		for i: int in e.path.size() - 1:
			_dashed(leg_points(e.path[i], e.path[i + 1]), Color(EXPEDITION_COLOR, 0.7), 2.0, 6.0)
	for e: ExpeditionState in ExpeditionQueries.active(_session.state()):
		var pending: bool = e.pending_event != &""
		var selected_now: bool = _selected_kind == &"expedition" and _selected_id == StringName(str(e.id))
		var hours: int = ExpeditionQueries.leg_hours(e, _session.data)
		var moving: bool = e.next_location() != &"" and e.leg_progress > 0.0 and not pending
		var figures: int = clampi(e.members.size(), 1, SOLDIERS_MAX_FIGURES)
		var dir: Vector2 = _heading(e.path, e.position_index, e.leg_progress / maxf(hours, 0.001))
		var color: Color = EXPEDITION_PENDING_COLOR if pending else EXPEDITION_COLOR
		_draw_group(points[e.id], ["sergeant"], figures, "walk" if moving else "idle", dir, color, selected_now, Color.WHITE)
		_draw_tag(points[e.id], "!" if pending else str(e.id), color, Color.BLACK, font)


## Há grupos animados no mapa (expedições, hordas ou incursões).
func _has_groups() -> bool:
	var state: GameState = _session.state()
	return not state.hordes.is_empty() or not state.raids.is_empty() or state.party != null or not state.packs.is_empty() \
			or not ExpeditionQueries.active(state).is_empty()


## Direção na tela de quem está no trecho `index` do caminho, a uma fração `t` dele.
func _heading(path: Array[StringName], index: int, t: float) -> Vector2:
	if index < 0 or index >= path.size() - 1:
		return Vector2(1, 0.5)
	var a: Vector2 = on_leg(path[index], path[index + 1], clampf(t, 0.0, 0.95))
	var b: Vector2 = on_leg(path[index], path[index + 1], clampf(t, 0.0, 0.95) + 0.05)
	return b - a if a.distance_squared_to(b) > 0.0001 else Vector2(1, 0.5)


## Grupo de bonecos em volta de `at` (tamanho constante na tela), com uma mancha
## da cor do grupo no chão e, se selecionado, um contorno.
func _draw_group(at: Vector2, sheets: Array[String], count: int, anim: String, dir: Vector2,
		color: Color, selected_now: bool, ring: Color, lead: String = "") -> void:
	var spots: Array[Vector2] = FIGURE_SPOTS.slice(0, count)
	var reach: float = 6.0
	for o: Vector2 in spots:
		reach = maxf(reach, absf(o.x) + 7.0)
	_mark(at)
	var ground := Vector2(0, 8)
	if selected_now:
		_ellipse(ground, reach + 3.0, 0.5, ring)
	_ellipse(ground, reach, 0.5, Color(0, 0, 0, 0.55))
	_ellipse(ground, reach - 1.5, 0.5, Color(color, 0.45))
	_unmark()
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	var row: int = FIGURE_ROWS[anim] + (0 if dir.y >= 0.0 else 1)
	var flip: bool = dir.x < 0.0
	var now: float = Time.get_ticks_msec() / 1000.0 * FIGURE_FPS
	for i: int in spots.size():
		var o: Vector2 = spots[i]
		var name: String = lead if lead != "" and o == Vector2.ZERO else sheets[(i * 7 + roundi(o.x)) % sheets.size()]
		var sheet: Texture2D = _figure_sheet(name)
		if sheet == null:
			continue
		var col: int = (int(now) + i * 3) % FIGURE_COUNTS[anim]
		draw_set_transform(at + (o + ground) * _u, 0.0, Vector2(-_u if flip else _u, _u))
		var cell: float = sheet.get_width() / 6.0 # 32 ou 64 px (ADR-061), desenhado sempre em 32
		var src := Rect2(col * cell, row * cell, cell, cell)
		draw_texture_rect_region(sheet, Rect2(-FIGURE_FRAME / 2.0, -FIGURE_FRAME + 4.0, FIGURE_FRAME, FIGURE_FRAME), src)
	_unmark()


## Etiqueta pequena embaixo do grupo (número, porcentagem ou "!").
func _draw_tag(at: Vector2, text: String, fill: Color, ink: Color, font: Font) -> void:
	_mark(at)
	var w: float = maxf(16.0, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8.0)
	var box := Rect2(-w / 2.0, 14.0, w, 13.0)
	draw_rect(box.grow(1.0), Color.BLACK)
	draw_rect(box, fill)
	draw_string(font, Vector2(-w / 2.0, 24.0), text, HORIZONTAL_ALIGNMENT_CENTER, w, 10, ink)
	_unmark()


func _ellipse(center: Vector2, radius: float, squash: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for k: int in 20:
		var a: float = TAU * k / 20.0
		pts.append(center + Vector2(cos(a) * radius, sin(a) * radius * squash))
	draw_colored_polygon(pts, color)


func _figure_sheet(name: String) -> Texture2D:
	if not _figure_sheets.has(name):
		var path: String = "res://assets/characters/%s.png" % name
		_figure_sheets[name] = load(path) if ResourceLoader.exists(path) else null
	return _figure_sheets[name]
