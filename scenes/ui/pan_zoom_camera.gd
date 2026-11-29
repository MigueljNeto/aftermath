class_name PanZoomCamera
extends Camera2D
## Câmera das telas de mapa (base e mapa global): roda do mouse aproxima ou afasta
## mirando no cursor; botão direito ou do meio arrasta a vista. O centro fica limitado
## a `bounds` (coordenadas da cena). Só reage enquanto o pai está visível.

## Retângulo do conteúdo (na cena) dentro do qual a vista pode andar.
@export var bounds := Rect2(0, 0, 1280, 640)
@export var zoom_min: float = 1.0
@export var zoom_max: float = 2.5
@export var zoom_step: float = 1.15
## Folga em cima (a barra superior cobre essa faixa da tela).
@export var top_margin: float = 80.0

const RIGHT_CLICK_SLOP: float = 6.0

var _dragging: bool = false
## Arrasto do botão direito desde que foi apertado (pixels); clique curto = ordem.
var _right_moved: float = 0.0

## Botão direito apertado e solto quase sem arrastar (ordem no mapa).
signal right_clicked


func _parent_visible() -> bool:
	var p: CanvasItem = get_parent() as CanvasItem
	return p == null or p.is_visible_in_tree()


## Ponto da tela → coordenadas da cena, com a câmera atual.
func screen_to_scene(screen_point: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_point


## Aproxima (fator > 1) ou afasta mantendo fixo o ponto da tela `screen_point`.
func zoom_at(factor: float, screen_point: Vector2) -> void:
	var before: Vector2 = screen_to_scene(screen_point)
	var z: float = clampf(zoom.x * factor, zoom_min, zoom_max)
	zoom = Vector2(z, z)
	force_update_scroll()
	position += before - screen_to_scene(screen_point)
	clamp_to_bounds()


## Move a vista pelo arrasto (em pixels da tela).
func pan(screen_delta: Vector2) -> void:
	position -= screen_delta / zoom.x
	clamp_to_bounds()


## Mantém a vista dentro de `bounds` (se o conteúdo cabe, centraliza).
func clamp_to_bounds() -> void:
	var half: Vector2 = get_viewport_rect().size / (2.0 * zoom.x)
	var lo: Vector2 = bounds.position + half - Vector2(0, top_margin / zoom.x)
	var hi: Vector2 = bounds.end - half
	var center: Vector2 = bounds.get_center() - Vector2(0, top_margin / (2.0 * zoom.x))
	position = Vector2(
			clampf(position.x, lo.x, hi.x) if lo.x <= hi.x else center.x,
			clampf(position.y, lo.y, hi.y) if lo.y <= hi.y else center.y)
	force_update_scroll()


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or not _parent_visible():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_at(zoom_step if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / zoom_step, mb.position)
			get_viewport().set_input_as_handled()
		elif mb.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = mb.pressed
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_right_moved = 0.0
				elif _right_moved < RIGHT_CLICK_SLOP:
					right_clicked.emit()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var motion: InputEventMouseMotion = event
		_right_moved += motion.relative.length()
		pan(motion.relative)
		get_viewport().set_input_as_handled()
