class_name BaseScreen
extends Node2D
## Tela da base: o mapa (Tiled → TileMapLayer, ADR-026) com uma FacilityView por
## instalação. Seleciona instalações com o clique; não contém regras de jogo.

## Instalação selecionada (&"" = nenhuma).
signal facility_selected(facility_id: StringName)

var _views: Array[FacilityView] = []
var _selected: StringName = &""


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
		if v.visible and v.footprint().has_point(point):
			return v.facility_id
	return &""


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
