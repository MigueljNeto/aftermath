class_name PostScreen
extends Node2D
## Cena do posto ocupado (ADR-066, parte 4): terreno pequeno no estilo da base com o marco
## do local (peça da cidade) no meio e estruturas de guarnição por nível (arte de
## tools/iso_art.py): nível 1 sacos de areia e caixas, nível 2 barracas e cerca, nível 3
## torres de vigia, portão e postes. Soldados da guarnição fazem a ronda e os civis
## trabalham perto do marco. Só apresentação.

signal back_requested

const SIZE: int = 12
const TERRAIN_ATLAS: Texture2D = preload("res://assets/base/tiles/base_terrain_iso.png")
## Índices do atlas do chão (ordem de TERRAIN em tools/iso_art.py; 5 colunas).
const GRASS: Array[int] = [0, 1]
const DIRT: Array[int] = [2, 3, 9]
const CONCRETE: Array[int] = [4, 5]
const FPS: float = 8.0
const ROWS: Dictionary = {"idle": 0, "walk": 2, "work": 4}
const COUNTS: Dictionary = {"idle": 2, "walk": 6, "work": 4}
const WORKERS: Array[String] = ["worker_1", "worker_2", "worker_3", "worker_4"]
const MAX_SOLDIERS: int = 8
const MAX_CIVILIANS: int = 10
## Estruturas por nível: [peça de decoração, piso do canto sul da área].
const LEVEL_DECOR: Array[Array] = [
	[["sandbags_x", Vector2(4, 9.2)], ["sandbags_x", Vector2(5, 9.2)], ["sandbags_y", Vector2(9.2, 5)],
			["sandbags_y", Vector2(9.2, 6)], ["crates", Vector2(8.5, 3.5)], ["post_flag", Vector2(3, 9)],
			["campfire", Vector2(8, 8)], ["barrels", Vector2(2.5, 3.5)]],
	[["tent", Vector2(2.5, 6.5)], ["tent", Vector2(2.5, 8.2)], ["fence_x", Vector2(1, 11)],
			["fence_x", Vector2(5, 11)], ["fence_y", Vector2(11, 1)], ["fence_y", Vector2(11, 5)],
			["generator", Vector2(9.5, 2.5)], ["jeep", Vector2(8.5, 10)]],
	[["watchtower", Vector2(1.6, 1.6)], ["watchtower", Vector2(10.6, 10.6)], ["gate", Vector2(10.6, 9.4)],
			["lamp", Vector2(6, 9.6)], ["lamp", Vector2(9.6, 6)], ["truck", Vector2(6.5, 2)]],
]

var _session: GameSession
var _location: StringName
var _ground: Node2D
var _objects: Node2D
var _figures: Array[Dictionary] = []
var _anim: float = 0.0
var _rng := RandomNumberGenerator.new()
var _built_level: int = -1
var _built_people := Vector2i(-1, -1)
var _hud: PanelContainer
var _info: Label
var _title: Label

@onready var _camera: PanZoomCamera = $Camera


static func create() -> PostScreen:
	var screen := PostScreen.new()
	screen.name = "PostScreen"
	var cam := PanZoomCamera.new()
	cam.name = "Camera"
	cam.enabled = false
	screen.add_child(cam)
	return screen


func _ready() -> void:
	visible = false
	_ground = Node2D.new()
	_ground.name = "Ground"
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	_objects = Node2D.new()
	_objects.name = "Objects"
	_objects.y_sort_enabled = true
	add_child(_objects)
	var corner: Vector2 = CityLayout.to_screen(Vector2(0, SIZE))
	var right: Vector2 = CityLayout.to_screen(Vector2(SIZE, 0))
	var bottom: Vector2 = CityLayout.to_screen(Vector2(SIZE, SIZE))
	_camera.bounds = Rect2(corner.x - 64, -160, right.x - corner.x + 128, bottom.y + 220)
	_camera.zoom_min = 1.0
	_camera.zoom_max = 2.5


func setup(session: GameSession, hud_layer: Node) -> void:
	_session = session
	session.changed.connect(_refresh)
	_hud = PanelContainer.new()
	_hud.name = "PostHud"
	_hud.visible = false
	_hud.position = Vector2(12, 108)
	_hud.custom_minimum_size = Vector2(320, 0)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	_hud.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	_title = ModalFrame.label("", 16, Palette.AMBER, false)
	box.add_child(_title)
	_info = ModalFrame.label("", 13)
	box.add_child(_info)
	var back := Button.new()
	back.name = "BackButton"
	back.text = "Voltar ao mapa"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: back_requested.emit())
	box.add_child(back)
	hud_layer.add_child(_hud)


func location() -> StringName:
	return _location


func open(location_id: StringName) -> void:
	_location = location_id
	_built_level = -1
	_built_people = Vector2i(-1, -1)
	visible = true
	_hud.visible = true
	_camera.enabled = true
	_camera.zoom = Vector2(1.6, 1.6)
	_camera.position = CityLayout.to_screen(Vector2(SIZE / 2.0, SIZE / 2.0))
	_camera.clamp_to_bounds()
	_refresh()


func close() -> void:
	visible = false
	_camera.enabled = false
	if _hud != null:
		_hud.visible = false


func _refresh() -> void:
	if not visible or _session == null:
		return
	var post: PostState = PostRules.post_at(_session.state(), _location)
	if post == null:
		back_requested.emit()
		return
	var people := Vector2i(mini(post.garrison.size(), MAX_SOLDIERS), mini(post.civilians, MAX_CIVILIANS))
	if post.level != _built_level or people != _built_people:
		_build(post, people)
	var b: BalanceConfig = _session.data.balance
	var kind: ResourceType.Kind = PostRules.resource_of(_session.data, _location)
	_title.text = "POSTO · " + _session.data.world.location(_location).display_name.to_upper()
	var lines: PackedStringArray = [
		"Nível %d de %d" % [post.level, PostRules.MAX_LEVEL],
		"Guarnição: %d · civis: %d / %d" % [post.garrison.size(), post.civilians, PostRules.slots(post, b)],
		"Produção: %s de %s por dia" % [("%.1f" % PostRules.daily_production(post, b)).replace(".", ","),
				ResourceType.display_name(kind).to_lower()],
		"Estoque: %s" % Fmt.cost(post.stock),
	]
	var convoy: ExpeditionState = ConvoyRules.active_for(_session.state(), _location)
	lines.append("Comboio a caminho." if convoy != null else
			"Próximo comboio em %d h." % maxi(0, post.next_convoy_hour - _session.state().hour))
	_info.text = "\n".join(lines)


func _build(post: PostState, people: Vector2i) -> void:
	_built_level = post.level
	_built_people = people
	_rng.seed = hash(String(_location))
	for child: Node in _objects.get_children():
		_objects.remove_child(child)
		child.queue_free()
	_figures.clear()
	_ground.queue_redraw()
	var kit: CityKit = CityKit.load_default()
	var type_id: StringName = _session.data.world.location(_location).type_id
	if kit.landmark_for.has(type_id):
		var piece: CityKit.Piece = kit.piece(kit.landmark_for[type_id])
		var at := Vector2(SIZE / 2.0 - piece.foot.x / 2.0, SIZE / 2.0 - piece.foot.y / 2.0)
		var sprite := Sprite2D.new()
		sprite.texture = load(kit.sprite_path(piece.name))
		sprite.centered = false
		sprite.offset = -piece.anchor
		sprite.position = CityLayout.to_screen(at + Vector2(piece.foot))
		_objects.add_child(sprite)
	for level: int in mini(post.level, LEVEL_DECOR.size()):
		for item: Array in LEVEL_DECOR[level]:
			var item_name: String = item[0]
			var foot: Vector2 = item[1]
			_add_decor(item_name, foot)
	for i: int in people.x:
		_add_figure("sergeant", true)
	for i: int in people.y:
		_add_figure(WORKERS[i % WORKERS.size()], false)


func _add_decor(item_name: String, south_corner: Vector2) -> void:
	var path: String = "res://assets/base/decor/%s.png" % item_name
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = Vector2(-tex.get_width() / 2.0, -tex.get_height())
	sprite.position = CityLayout.to_screen(south_corner)
	_objects.add_child(sprite)


## Soldados andam pela borda do terreno (ronda); civis entre pontos perto do marco.
func _add_figure(sheet_name: String, soldier: bool) -> void:
	var path: String = "res://assets/characters/%s.png" % sheet_name
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.hframes = 6
	s.vframes = 6
	var k: float = float(tex.get_width()) / (32.0 * 6.0)
	s.offset = Vector2(-16, -30) * k
	s.scale = Vector2.ONE / k
	_objects.add_child(s)
	var start: Vector2 = _spot(soldier)
	_figures.append({"sprite": s, "pos": start, "target": _spot(soldier), "soldier": soldier,
			"wait": _rng.randf_range(0.0, 3.0), "phase": _rng.randi_range(0, 5)})


func _spot(soldier: bool) -> Vector2:
	if soldier:
		var t: float = _rng.randf()
		var edge: int = _rng.randi_range(0, 3)
		var lo: float = 1.5
		var hi: float = SIZE - 1.5
		match edge:
			0:
				return Vector2(lerpf(lo, hi, t), lo)
			1:
				return Vector2(hi, lerpf(lo, hi, t))
			2:
				return Vector2(lerpf(lo, hi, t), hi)
			_:
				return Vector2(lo, lerpf(lo, hi, t))
	var a: float = _rng.randf() * TAU
	var r: float = _rng.randf_range(2.6, 3.6)
	return Vector2(SIZE / 2.0, SIZE / 2.0) + Vector2(cos(a), sin(a)) * r


func _process(delta: float) -> void:
	if not visible:
		return
	_anim += delta
	for f: Dictionary in _figures:
		var s: Sprite2D = f["sprite"]
		var pos: Vector2 = f["pos"]
		var target: Vector2 = f["target"]
		var wait: float = f["wait"]
		var soldier: bool = f["soldier"]
		var anim: String = "idle"
		var dir: Vector2 = target - pos
		if wait > 0.0:
			f["wait"] = wait - delta
			anim = "idle" if soldier else "work"
		elif pos.distance_to(target) < 0.05:
			f["target"] = _spot(soldier)
			f["wait"] = _rng.randf_range(1.5, 5.0)
		else:
			pos = pos.move_toward(target, delta * 0.8)
			f["pos"] = pos
			anim = "walk"
		var screen_dir: Vector2 = CityLayout.to_screen(dir) if dir.length_squared() > 0.0001 else Vector2(1, 0.5)
		s.position = CityLayout.to_screen(pos)
		s.flip_h = screen_dir.x < 0.0
		var row: int = ROWS[anim] + (0 if screen_dir.y >= 0.0 else 1)
		var phase: int = f["phase"]
		s.frame = row * 6 + (int(_anim * FPS) + phase) % COUNTS[anim]


func _draw_ground() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(_location)) + 7
	var level: int = maxi(1, _built_level)
	for y: int in SIZE:
		for x: int in SIZE:
			var center := Vector2(x + 0.5, y + 0.5)
			var d: float = center.distance_to(Vector2(SIZE / 2.0, SIZE / 2.0))
			var pick: Array[int] = GRASS
			if d < 2.2 + level * 0.6:
				pick = CONCRETE if level >= 2 else DIRT
			elif d < 4.0 + level * 0.5:
				pick = DIRT
			var idx: int = pick[rng.randi_range(0, pick.size() - 1)]
			var src := Rect2((idx % 5) * 64, (idx / 5) * 32, 64, 32)
			_ground.draw_texture_rect_region(TERRAIN_ATLAS, Rect2(CityLayout.to_screen(Vector2(x, y)) - Vector2(32, 0),
					Vector2(64, 32)), src)
