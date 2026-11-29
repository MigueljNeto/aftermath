class_name BattleView
extends Node2D
## Batalha tática desenhada sobre a cidade do mapa global (ADR-064). As figuras são
## sprites dentro da camada de objetos da cidade (y-sort com os prédios); por cima ficam
## a borda do recorte, as barras de vida, a seleção e os tiros. Clique esquerdo seleciona
## (arrastar = caixa, Shift soma), botão direito ordena (inimigo = atacar, chão = mover).
## Espaço pausa, H segura, R recua, A seleciona todos.

signal finished

const FPS: float = 8.0
const ROWS: Dictionary = {"idle": 0, "walk": 2, "work": 4}
const COUNTS: Dictionary = {"idle": 2, "walk": 6, "work": 4}
const ZOMBIE_SHEETS: Array[String] = ["zombie_1", "zombie_2", "zombie_3", "zombie_4"]
const CORPSE_SECONDS: float = 3.0
const DRAG_MIN: float = 6.0
const PLAYER_COLOR := Color(0.35, 0.85, 1.0)
const ENEMY_COLOR := Color(0.9, 0.25, 0.2)

var battle: BattleState
var paused: bool = false
var selected: Array[int] = []
var _session: GameSession
var _map: WorldMapScreen
var _layer: Node2D
var _sprites: Dictionary[int, Sprite2D] = {}
var _corpses: Dictionary[int, float] = {}
var _sheets: Dictionary[String, Texture2D] = {}
var _acc: float = 0.0
var _anim: float = 0.0
var _drag_from := Vector2.ZERO
var _dragging: bool = false
var _marker := Vector2.ZERO
var _marker_left: float = 0.0


func setup(session: GameSession, map: WorldMapScreen) -> void:
	_session = session
	_map = map


func begin(b: BattleState, layer: Node2D) -> void:
	battle = b
	_layer = layer
	paused = false
	selected.clear()
	for u: BattleUnit in battle.player_units():
		selected.append(u.id)
	visible = true
	_sync()


func end() -> void:
	for s: Sprite2D in _sprites.values():
		if is_instance_valid(s):
			s.queue_free()
	_sprites.clear()
	_corpses.clear()
	battle = null
	visible = false


func active() -> bool:
	return battle != null


func _process(delta: float) -> void:
	if battle == null:
		return
	_anim += delta
	_marker_left = maxf(0.0, _marker_left - delta)
	if not paused and not battle.is_over():
		_acc += delta
		while _acc >= BattleState.STEP:
			_acc -= BattleState.STEP
			BattleRules.step(battle, _session.data)
			if battle.is_over():
				finished.emit()
				break
	_sync()
	queue_redraw()


# --- ordens ----------------------------------------------------------------

func order_at(point: Vector2) -> void:
	if battle == null or battle.is_over() or selected.is_empty():
		return
	var tile: Vector2 = _map.scene_to_tile(point)
	var foe: BattleUnit = BattleRules.unit_at(battle, tile)
	if foe != null and not foe.is_player():
		BattleRules.order_attack(battle, selected, foe.id)
	else:
		BattleRules.order_move(battle, selected, Vector2i(floori(tile.x), floori(tile.y)))
		_marker = point
		_marker_left = 0.6


func hold() -> void:
	if battle != null:
		BattleRules.order_hold(battle, selected)


func retreat() -> void:
	if battle != null:
		BattleRules.order_retreat(battle, selected)


func select_all() -> void:
	selected.clear()
	if battle != null:
		for u: BattleUnit in battle.player_units():
			selected.append(u.id)


func _unhandled_input(event: InputEvent) -> void:
	if battle == null or not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag_from = get_local_mouse_position()
				_dragging = true
			elif _dragging:
				_dragging = false
				_select(_drag_from, get_local_mouse_position(), mb.shift_pressed)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key: InputEventKey = event
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_SPACE:
				paused = not paused
			KEY_H:
				hold()
			KEY_R:
				retreat()
			KEY_A:
				select_all()
			_:
				return
		get_viewport().set_input_as_handled()


func _select(a: Vector2, b: Vector2, add: bool) -> void:
	if not add:
		selected.clear()
	if a.distance_to(b) < DRAG_MIN * _u():
		var u: BattleUnit = BattleRules.unit_at(battle, _map.scene_to_tile(b))
		if u != null and u.is_player() and not u.id in selected:
			selected.append(u.id)
		return
	var box := Rect2(a, Vector2.ZERO).expand(b)
	for u: BattleUnit in battle.player_units():
		if box.has_point(_map.tile_to_scene(u.pos)) and not u.id in selected:
			selected.append(u.id)


# --- desenho ---------------------------------------------------------------

func _u() -> float:
	var cam: Camera2D = _map.get_node("Camera")
	return 1.0 / cam.zoom.x


func _sync() -> void:
	for u: BattleUnit in battle.units:
		var s: Sprite2D = _sprites.get(u.id)
		if s == null:
			if not u.in_field():
				continue
			s = _make_sprite(u)
			_sprites[u.id] = s
		if u.extracted:
			s.visible = false
			continue
		s.position = _map.tile_to_scene(u.pos)
		var dir: Vector2 = CityLayout.to_screen(u.facing) if u.facing.length_squared() > 0.0001 else Vector2(1, 0.5)
		s.flip_h = dir.x < 0.0
		if u.dead:
			var t: float = _corpses.get(u.id, 0.0) + get_process_delta_time()
			_corpses[u.id] = t
			s.rotation = clampf(t / 0.4, 0.0, 1.0) * PI / 2.0 * (-1.0 if s.flip_h else 1.0)
			s.modulate = Color(0.75, 0.75, 0.75, 1.0 - clampf((t - CORPSE_SECONDS) / 1.0, 0.0, 1.0))
			if t > CORPSE_SECONDS + 1.0:
				s.visible = false
			continue
		var anim: String = "work" if u.acting > 0.0 else ("walk" if u.walking else "idle")
		var row: int = ROWS[anim] + (0 if dir.y >= 0.0 else 1)
		s.frame = row * 6 + (int(_anim * FPS) + u.id) % COUNTS[anim]
	selected = selected.filter(func(id: int) -> bool:
		var u: BattleUnit = battle.unit(id)
		return u != null and u.in_field())


func _make_sprite(u: BattleUnit) -> Sprite2D:
	var sheet_name: String
	match u.kind:
		BattleUnit.Kind.HERO:
			var hero: HeroDefinition = _session.data.heroes.get(_session.state().party.hero) if _session.state().party != null else null
			sheet_name = hero.sheet if hero != null else "sergeant"
		BattleUnit.Kind.SOLDIER:
			sheet_name = "sergeant"
		BattleUnit.Kind.REBEL:
			sheet_name = "rebel"
		_:
			sheet_name = ZOMBIE_SHEETS[u.id % ZOMBIE_SHEETS.size()]
	var tex: Texture2D = _sheet(sheet_name)
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.hframes = 6
	s.vframes = 6
	var k: float = float(tex.get_width()) / (32.0 * 6.0) if tex != null else 1.0
	s.offset = Vector2(-16, -30) * k
	s.scale = Vector2.ONE / k
	_layer.add_child(s)
	return s


func _sheet(sheet_name: String) -> Texture2D:
	if not _sheets.has(sheet_name):
		var path: String = "res://assets/characters/%s.png" % sheet_name
		_sheets[sheet_name] = load(path) if ResourceLoader.exists(path) else null
	return _sheets[sheet_name]


func _draw() -> void:
	if battle == null:
		return
	var u: float = _u()
	var r: Rect2i = battle.rect
	var corners := PackedVector2Array([_map.tile_to_scene(Vector2(r.position)),
			_map.tile_to_scene(Vector2(r.end.x, r.position.y)), _map.tile_to_scene(Vector2(r.end)),
			_map.tile_to_scene(Vector2(r.position.x, r.end.y)), _map.tile_to_scene(Vector2(r.position))])
	draw_polyline(corners, Color(1, 0.8, 0.3, 0.8), 2.0 * u)
	for c: BattleState.Crate in battle.crates:
		if c.taken:
			continue
		var at: Vector2 = _map.tile_to_scene(c.pos)
		draw_rect(Rect2(at + Vector2(-7, -10), Vector2(14, 10)), Color(0.35, 0.25, 0.12))
		draw_rect(Rect2(at + Vector2(-7, -10), Vector2(14, 10)), Color(0.9, 0.75, 0.4), false, 1.0)
		var icon: Texture2D = Icons.resource(c.kind)
		if icon != null:
			draw_texture_rect(icon, Rect2(at + Vector2(-6, -24), Vector2(12, 12)), false)
		if c.progress > 0.0:
			var t: float = c.progress / _session.data.balance.loot_seconds
			draw_arc(at + Vector2(0, -5), 10.0, -PI / 2.0, -PI / 2.0 + TAU * t, 16, Palette.AMBER, 2.0)
	for unit: BattleUnit in battle.units:
		if unit.shot_left > 0.0 and unit.in_field():
			var from: Vector2 = _map.tile_to_scene(unit.pos) + Vector2(0, -16)
			var to: Vector2 = _map.tile_to_scene(unit.shot) + Vector2(0, -12)
			draw_line(from, to, Color(1, 0.9, 0.5, 0.9), 1.0)
	for unit: BattleUnit in battle.units:
		if not unit.in_field():
			continue
		var at: Vector2 = _map.tile_to_scene(unit.pos)
		var sel: bool = unit.id in selected
		if sel:
			_ellipse(at + Vector2(0, 1), 9.0, Color(1, 1, 1, 0.9))
		if sel or unit.hp < unit.max_hp or unit.kind == BattleUnit.Kind.HERO or not unit.is_player():
			var w: float = 18.0
			var top: Vector2 = at + Vector2(-w / 2.0, -36)
			draw_rect(Rect2(top, Vector2(w, 3)), Color(0, 0, 0, 0.7))
			var color: Color = PLAYER_COLOR if unit.is_player() else ENEMY_COLOR
			if unit.kind == BattleUnit.Kind.HERO:
				color = Palette.AMBER
			draw_rect(Rect2(top, Vector2(w * unit.hp / unit.max_hp, 3)), color)
		if sel and not unit.path.is_empty() and unit.order != BattleUnit.Order.ATTACK:
			draw_line(at, _map.tile_to_scene(unit.path[unit.path.size() - 1] + Vector2(0.5, 0.5)),
					Color(PLAYER_COLOR, 0.35), 1.0 * u)
		if sel and unit.order == BattleUnit.Order.ATTACK:
			var t: BattleUnit = battle.unit(unit.target_id)
			if t != null and t.in_field():
				draw_line(at, _map.tile_to_scene(t.pos), Color(ENEMY_COLOR, 0.4), 1.0 * u)
	if _marker_left > 0.0:
		_ellipse(_marker, 10.0 * _marker_left / 0.6 + 4.0, Color(PLAYER_COLOR, _marker_left / 0.6))
	if _dragging:
		var now: Vector2 = get_local_mouse_position()
		if _drag_from.distance_to(now) >= DRAG_MIN * u:
			var box := Rect2(_drag_from, Vector2.ZERO).expand(now)
			draw_rect(box, Color(PLAYER_COLOR, 0.12))
			draw_rect(box, Color(PLAYER_COLOR, 0.8), false, 1.0 * u)


func _ellipse(center: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for k: int in 21:
		var a: float = TAU * k / 20.0
		pts.append(center + Vector2(cos(a) * radius, sin(a) * radius * 0.5))
	draw_polyline(pts, color, 1.5)
