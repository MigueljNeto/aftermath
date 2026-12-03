class_name BattleEffects
extends Node2D
## Efeitos do combate desenhados por cima da base: rastros de tiro, clarões, fogo e fumaça
## nos prédios danificados. Manchas de sangue ficam no chão (BattleDecals). Pausado, congela.

const BULLET_SPEED: float = 1400.0
const TAIL_LENGTH: float = 30.0
const FLASH_SECONDS: float = 0.07
const SMOKE_SECONDS: float = 0.5
const SPARK_SECONDS: float = 0.18
const CORE_COLOR := Color(1.0, 0.97, 0.86)
const TRACER_COLOR := Color(1.0, 0.8, 0.4)
const FLASH_COLOR := Color(1.0, 0.7, 0.28)
const SMOKE_COLOR := Color(0.78, 0.75, 0.7)

var paused: bool = false:
	set(value):
		paused = value
		for p: CPUParticles2D in _fires:
			p.speed_scale = 0.0 if value else 1.0

var _shots: Array[Shot] = []
var _sparks: Array[Spark] = []
var _rng := RandomNumberGenerator.new()
var _fires: Dictionary[CPUParticles2D, float] = {}


func _init() -> void:
	z_index = 20


func clear() -> void:
	_shots.clear()
	_sparks.clear()
	for p: CPUParticles2D in _fires:
		p.queue_free()
	_fires.clear()
	queue_redraw()


## Disparo: clarão e fumaça no cano, projétil com cauda até o alvo e faíscas no impacto.
func tracer(from: Vector2, to: Vector2) -> void:
	_shots.append(Shot.new(from, to))
	queue_redraw()


func tracer_count() -> int:
	return _shots.size()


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
	if not _shots.is_empty() or not _sparks.is_empty():
		_advance_shots(delta)
		queue_redraw()
	for p: CPUParticles2D in _fires.keys():
		_fires[p] -= delta
		if _fires[p] <= 0.0:
			_fires.erase(p)
			p.emitting = false
			get_tree().create_timer(3.0).timeout.connect(p.queue_free)


func _advance_shots(delta: float) -> void:
	var kept: Array[Shot] = []
	for shot: Shot in _shots:
		shot.age += delta
		if not shot.landed and shot.travelled() >= shot.length:
			shot.landed = true
			_burst(shot.to, -shot.dir)
		if shot.travelled() < shot.length + TAIL_LENGTH or shot.age < SMOKE_SECONDS:
			kept.append(shot)
	_shots = kept
	var alive: Array[Spark] = []
	for spark: Spark in _sparks:
		spark.age += delta
		if spark.age < SPARK_SECONDS:
			alive.append(spark)
	_sparks = alive


func _burst(at: Vector2, back: Vector2) -> void:
	for i: int in 4:
		var vel: Vector2 = back.rotated(_rng.randf_range(-1.3, 1.3)) * _rng.randf_range(50.0, 130.0)
		_sparks.append(Spark.new(at, vel))


func _draw() -> void:
	for shot: Shot in _shots:
		if shot.age < SMOKE_SECONDS:
			var t: float = shot.age / SMOKE_SECONDS
			var puff: Vector2 = shot.from + Vector2(shot.dir.x * 5.0 * t, -9.0 * t)
			draw_circle(puff, 1.5 + 3.5 * t, Color(SMOKE_COLOR, 0.3 * (1.0 - t)))
	for shot: Shot in _shots:
		var head: float = minf(shot.travelled(), shot.length)
		var tail: float = clampf(shot.travelled() - TAIL_LENGTH, 0.0, shot.length)
		if tail < shot.length:
			var pts := PackedVector2Array([shot.from + shot.dir * tail, shot.from + shot.dir * head])
			draw_polyline_colors(pts, PackedColorArray([Color(TRACER_COLOR, 0.0), Color(TRACER_COLOR, 0.45)]), 2.5)
			draw_polyline_colors(pts, PackedColorArray([Color(CORE_COLOR, 0.0), CORE_COLOR]), 1.0)
			if not shot.landed:
				draw_circle(pts[1], 1.4, CORE_COLOR)
		if shot.age < FLASH_SECONDS:
			_draw_flash(shot.from, shot.dir, 1.0 - shot.age / FLASH_SECONDS)
	for spark: Spark in _sparks:
		var k: float = 1.0 - spark.age / SPARK_SECONDS
		var at: Vector2 = spark.at + spark.vel * spark.age
		draw_line(at, at - spark.vel * 0.035, Color(TRACER_COLOR, k), 1.0)


func _draw_flash(at: Vector2, dir: Vector2, k: float) -> void:
	var side: Vector2 = dir.orthogonal()
	draw_circle(at, 2.0 + 4.0 * k, Color(FLASH_COLOR, 0.3 * k))
	draw_colored_polygon(PackedVector2Array([
		at - dir * 2.0,
		at + side * 3.0 * k,
		at + dir * (4.0 + 11.0 * k),
		at - side * 3.0 * k,
	]), Color(FLASH_COLOR, k))
	draw_line(at + side * 1.5, at + side * 5.0 * k + dir * 3.0 * k, Color(FLASH_COLOR, 0.8 * k), 1.0)
	draw_line(at - side * 1.5, at - side * 5.0 * k + dir * 3.0 * k, Color(FLASH_COLOR, 0.8 * k), 1.0)
	draw_circle(at, 1.6 * k, CORE_COLOR)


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


class Shot:
	var from: Vector2
	var to: Vector2
	var dir: Vector2
	var length: float
	var age: float = 0.0
	var landed: bool = false

	func _init(a: Vector2, b: Vector2) -> void:
		from = a
		to = b
		length = a.distance_to(b)
		dir = (b - a) / length if length > 0.0 else Vector2.RIGHT

	func travelled() -> float:
		return age * BULLET_SPEED


class Spark:
	var at: Vector2
	var vel: Vector2
	var age: float = 0.0

	func _init(p: Vector2, v: Vector2) -> void:
		at = p
		vel = v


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
