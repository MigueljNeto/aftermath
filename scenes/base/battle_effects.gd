class_name BattleEffects
extends Node2D
## Efeitos do combate desenhados por cima da base: rastros de tiro, clarões, fogo e fumaça
## nos prédios danificados. Manchas de sangue ficam no chão (BattleDecals). Pausado, congela.

const TRACER_SECONDS: float = 0.09
const TRACER_COLOR := Color(1.0, 0.86, 0.45)
const FLASH_COLOR := Color(1.0, 0.78, 0.35)

var paused: bool = false:
	set(value):
		paused = value
		for p: CPUParticles2D in _fires:
			p.speed_scale = 0.0 if value else 1.0

## [de, até, tempo restante]
var _tracers: Array[Array] = []
var _fires: Dictionary[CPUParticles2D, float] = {}


func _init() -> void:
	z_index = 20


func clear() -> void:
	_tracers.clear()
	for p: CPUParticles2D in _fires:
		p.queue_free()
	_fires.clear()
	queue_redraw()


func tracer(from: Vector2, to: Vector2) -> void:
	_tracers.append([from, to, TRACER_SECONDS])
	queue_redraw()


func tracer_count() -> int:
	return _tracers.size()


func fire_count() -> int:
	return _fires.size()


## Fogo com fumaça no ponto por alguns segundos (reinicia se já houver fogo perto).
func fire(at: Vector2, seconds: float) -> void:
	for p: CPUParticles2D in _fires:
		if p.position.distance_to(at) < 20.0:
			_fires[p] = seconds
			return
	var flames := _particles(Color(1.0, 0.55, 0.15), Color(0.9, 0.2, 0.05, 0.0), 28, 0.7, Vector2(0, -40), 3.0)
	flames.position = at
	var smoke := _particles(Color(0.25, 0.24, 0.22, 0.75), Color(0.3, 0.3, 0.3, 0.0), 22, 2.6, Vector2(6, -22), 6.0)
	smoke.position = Vector2(0, -8)
	smoke.show_behind_parent = true
	flames.add_child(smoke)
	add_child(flames)
	_fires[flames] = seconds


func _process(delta: float) -> void:
	if paused:
		return
	if not _tracers.is_empty():
		var kept: Array[Array] = []
		for t: Array in _tracers:
			var left: float = t[2]
			t[2] = left - delta
			if left - delta > 0.0:
				kept.append(t)
		_tracers = kept
		queue_redraw()
	for p: CPUParticles2D in _fires.keys():
		_fires[p] -= delta
		if _fires[p] <= 0.0:
			_fires.erase(p)
			p.emitting = false
			get_tree().create_timer(3.0).timeout.connect(p.queue_free)


func _draw() -> void:
	for t: Array in _tracers:
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		draw_line(a, a.lerp(b, 0.85), Color(TRACER_COLOR, 0.35), 2.0)
		draw_line(a.lerp(b, 0.45), b, TRACER_COLOR, 1.0)
		draw_circle(a, 2.5, FLASH_COLOR)


func _particles(start: Color, end: Color, amount: int, life: float, gravity: Vector2, size: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(14, 4)
	p.direction = Vector2(0, -1)
	p.spread = 20.0
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 22.0
	p.gravity = gravity
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size
	var ramp := Gradient.new()
	ramp.set_color(0, start)
	ramp.set_color(1, end)
	p.color_ramp = ramp
	return p


## Manchas de sangue no chão, sob as figuras (posição muito acima no y-sort da camada).
class Decals:
	extends Node2D

	const LIFT: float = 100000.0
	const MAX_DECALS: int = 60

	var _spots: Array[Array] = []

	func _init() -> void:
		position = Vector2(0, -LIFT)

	func blood(at: Vector2, dark: bool) -> void:
		_spots.append([at + Vector2(0, LIFT), Color(0.32, 0.05, 0.04, 0.8) if dark else Color(0.45, 0.06, 0.05, 0.8)])
		if _spots.size() > MAX_DECALS:
			_spots.pop_front()
		queue_redraw()

	func clear() -> void:
		_spots.clear()
		queue_redraw()

	func count() -> int:
		return _spots.size()

	func _draw() -> void:
		for s: Array in _spots:
			var at: Vector2 = s[0]
			var c: Color = s[1]
			draw_set_transform(at, 0.0, Vector2(1.0, 0.5))
			draw_circle(Vector2.ZERO, 7.0, c)
			draw_circle(Vector2(6, 3), 3.0, c)
		draw_set_transform(Vector2.ZERO)
