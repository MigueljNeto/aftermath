class_name BaseScreen
extends Node2D
## Tela da base: o mapa isométrico (Tiled → TileMapLayer) com uma
## FacilityView por instalação. Seleciona instalações com o clique; não contém regras.

## Instalação selecionada (&"" = nenhuma).
signal facility_selected(facility_id: StringName)

## Limites do zoom (repassados à PanZoomCamera; 1 = o mapa inteiro cabe na tela).
const ZOOM_MIN: float = 1.0
const ZOOM_MAX: float = 2.5
## Retângulo do mapa na tela (20 × 20 ladrilhos de 64 × 32), para limitar a câmera.
const MAP_RECT := Rect2(0, 0, 1280, 640)

var _views: Array[FacilityView] = []
var _selected: StringName = &""
## Luzes de postes e fogueiras do mapa (ligadas pelo DayNight).
var _decor_lights: Array[CanvasItem] = []
var _decor_glows: Array[PointLight2D] = []
## Trechos da cerca (Sprite2D → "x" ou "y"), trocados pelo nível das fortificações (5d).
var _fences: Dictionary[Sprite2D, String] = {}
var _wall_level: int = -1
var _session: GameSession
var _battle: BattleLayer
var _residents: ResidentsLayer
var _effects: BattleEffects

@onready var _camera: PanZoomCamera = $Camera
@onready var _day_night: DayNight = $DayNight


func _ready() -> void:
	_camera.bounds = MAP_RECT
	_camera.zoom_min = ZOOM_MIN
	_camera.zoom_max = ZOOM_MAX


func setup(session: GameSession) -> void:
	_views.clear()
	_collect_views(self)
	for v: FacilityView in _views:
		v.setup(session)
	_session = session
	if _decor_glows.is_empty():
		_add_decor_lights(self)
	if not session.changed.is_connected(_refresh_walls):
		session.changed.connect(_refresh_walls)
		session.session_started.connect(_refresh_walls)
	_wall_level = -1
	_refresh_walls()
	if not _day_night.night_changed.is_connected(_on_night_changed):
		_day_night.night_changed.connect(_on_night_changed)
	_day_night.setup(session)
	if _battle == null:
		_effects = BattleEffects.new()
		add_child(_effects)
		_battle = BattleLayer.new()
		$Map/objects.add_child(_battle)
	_battle.setup(session, _effects)
	if _residents == null:
		_residents = ResidentsLayer.new()
		$Map/objects.add_child(_residents)
	_residents.setup(session, self)


func battle() -> BattleLayer:
	return _battle


func residents() -> ResidentsLayer:
	return _residents


func effects() -> BattleEffects:
	return _effects


func day_night() -> DayNight:
	return _day_night


## Luzes dos itens de decoração (para testes): halos criados.
func decor_glows() -> Array[PointLight2D]:
	return _decor_glows


## Visual da cerca para o nível das fortificações: tela (0–1), muro (2), muro com arame (3).
static func wall_texture_path(level: int, along: String) -> String:
	if level >= 3:
		return "res://assets/base/decor/wall3_%s.png" % along
	if level == 2:
		return "res://assets/base/decor/wall2_%s.png" % along
	return "res://assets/base/decor/fence_%s.png" % along


## Nível de cerca mostrado agora (para testes).
func wall_level() -> int:
	return _wall_level


func _refresh_walls() -> void:
	if _session == null or _session.simulation == null:
		return
	var level: int = _session.state().base.facility_level(DefenseRules.FORTIFICATION)
	if level == _wall_level:
		return
	_wall_level = level
	for sprite: Sprite2D in _fences:
		var tex: Texture2D = load(wall_texture_path(level, _fences[sprite]))
		sprite.texture = tex
		sprite.offset = Vector2(0, -tex.get_height() / 2.0) # pé da imagem no ponto do objeto


func _on_night_changed(amount: float) -> void:
	for v: FacilityView in _views:
		v.set_night(amount)
	for l: CanvasItem in _decor_lights:
		l.visible = amount > 0.0
		l.modulate = Color(1, 1, 1, amount)
	for g: PointLight2D in _decor_glows:
		g.enabled = amount > 0.0
		g.energy = 0.6 * amount


## Postes ganham a máscara de luz e um halo; fogueiras, um halo alaranjado.
func _add_decor_lights(node: Node) -> void:
	for child: Node in node.get_children():
		if child is Sprite2D and child.get_parent() is not FacilityView:
			var sprite: Sprite2D = child
			var path: String = sprite.texture.resource_path if sprite.texture != null else ""
			if path.ends_with("decor/lamp.png"):
				var mask := Sprite2D.new()
				mask.texture = NightLights.lights_for(sprite.texture)
				mask.centered = sprite.centered
				mask.offset = sprite.offset
				mask.material = NightLights.additive_material()
				mask.visible = false
				sprite.add_child(mask)
				_decor_lights.append(mask)
				var glow: PointLight2D = NightLights.glow(Color(1.0, 0.8, 0.5), 0.8)
				glow.position = Vector2(0, -6)
				sprite.add_child(glow)
				_decor_glows.append(glow)
			elif path.ends_with("decor/fence_x.png") or path.ends_with("decor/fence_y.png"):
				_fences[sprite] = "x" if path.ends_with("_x.png") else "y"
			elif path.ends_with("decor/campfire.png"):
				var fire: PointLight2D = NightLights.glow(Color(1.0, 0.55, 0.25), 0.8)
				fire.position = Vector2(0, -4)
				sprite.add_child(fire)
				_decor_glows.append(fire)
		_add_decor_lights(child)


func views() -> Array[FacilityView]:
	return _views


func view(facility_id: StringName) -> FacilityView:
	for v: FacilityView in _views:
		if v.facility_id == facility_id:
			return v
	return null


func selected() -> StringName:
	return _selected


## Seleciona (ou, com &"", desfaz a seleção) e avisa a interface.
func select(facility_id: StringName) -> void:
	_selected = facility_id
	for v: FacilityView in _views:
		v.selected = v.facility_id == facility_id
	facility_selected.emit(facility_id)


## Instalação no ponto (coordenadas globais); &"" se nenhuma.
func facility_at(point: Vector2) -> StringName:
	for v: FacilityView in _views:
		if v.visible and v.contains(point):
			return v.facility_id
	return &""


## Aproxima (fator > 1) ou afasta mantendo fixo o ponto da tela (ver PanZoomCamera).
func zoom_at(factor: float, screen_point: Vector2) -> void:
	_camera.zoom_at(factor, screen_point)


func zoom() -> float:
	return _camera.zoom.x


## Move a vista pelo arrasto (em pixels da tela).
func pan(screen_delta: Vector2) -> void:
	_camera.pan(screen_delta)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		var hovered: StringName = facility_at(_to_world(motion.position))
		for v: FacilityView in _views:
			v.hovered = v.facility_id == hovered
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			select(facility_at(_to_world(button.position)))
			get_viewport().set_input_as_handled()


## Posição do evento (na tela) para coordenadas globais da cena, pela câmera atual.
func _to_world(screen_point: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_point


func _collect_views(node: Node) -> void:
	for child: Node in node.get_children():
		if child is FacilityView:
			var v: FacilityView = child
			_views.append(v)
		_collect_views(child)
