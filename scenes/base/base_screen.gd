class_name BaseScreen
extends Node2D
## Tela da base: o mapa isométrico (Tiled → TileMapLayer, ADR-026/036) com uma
## FacilityView por instalação. Seleciona instalações com o clique; não contém regras.

## Instalação selecionada (&"" = nenhuma).
signal facility_selected(facility_id: StringName)

## Zoom da câmera (1 = o mapa inteiro cabe na tela).
const ZOOM_MIN: float = 1.0
const ZOOM_MAX: float = 2.5
const ZOOM_STEP: float = 1.15
## Retângulo do mapa na tela (20 × 20 ladrilhos de 64 × 32), para limitar a câmera.
const MAP_RECT := Rect2(0, 0, 1280, 640)

var _views: Array[FacilityView] = []
var _selected: StringName = &""
var _dragging: bool = false

@onready var _camera: Camera2D = $Camera


func setup(session: GameSession) -> void:
	_views.clear()
	_collect_views(self)
	for v: FacilityView in _views:
		v.setup(session)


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


## Aproxima (fator > 1) ou afasta mantendo fixo o ponto da tela `screen_point`.
func zoom_at(factor: float, screen_point: Vector2) -> void:
	var before: Vector2 = _to_world(screen_point)
	var z: float = clampf(_camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	_camera.zoom = Vector2(z, z)
	_camera.force_update_scroll()
	_camera.position += before - _to_world(screen_point)
	_clamp_camera()


func zoom() -> float:
	return _camera.zoom.x


## Move a vista pelo arrasto (em pixels da tela).
func pan(screen_delta: Vector2) -> void:
	_camera.position -= screen_delta / _camera.zoom.x
	_clamp_camera()


## Mantém o centro da câmera dentro do mapa (com zoom 1, volta ao centro).
func _clamp_camera() -> void:
	var view_half: Vector2 = get_viewport_rect().size / (2.0 * _camera.zoom.x)
	var lo: Vector2 = MAP_RECT.position + view_half - Vector2(0, 80)
	var hi: Vector2 = MAP_RECT.end - view_half + Vector2(0, 40)
	var center: Vector2 = MAP_RECT.get_center() - Vector2(0, 20)
	_camera.position = Vector2(
			clampf(_camera.position.x, lo.x, hi.x) if lo.x <= hi.x else center.x,
			clampf(_camera.position.y, lo.y, hi.y) if lo.y <= hi.y else center.y)
	_camera.force_update_scroll()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and mb.pressed:
			zoom_at(ZOOM_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP, mb.position)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = mb.pressed
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion and _dragging:
		var drag: InputEventMouseMotion = event
		pan(drag.relative)
		get_viewport().set_input_as_handled()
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
