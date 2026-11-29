class_name BattleFigure
extends Sprite2D
## Uma figura da base (soldado, zumbi, rebelde ou morador): anda até um ponto do chão,
## age (mira ou golpeia) olhando para um alvo e cai quando morre. Só apresentação.
##
## A folha é arte do responsável em assets/characters/: quadros de 32 × 32 (zumbis) ou de
## 64 × 64 vindos de tools/sprite_import.py (mostrados pela metade, ADR-061): linhas idle/walk/work × se/ne; sw e nw são o
## espelho horizontal. O tamanho do quadro sai da largura da folha (6 colunas).

enum Mode { WALK, IDLE, WORK, DEAD }
enum Kind { SOLDIER, ZOMBIE, REBEL, RESIDENT }

const FRAME: int = 32
const ROWS: Array[String] = ["idle_se", "idle_ne", "walk_se", "walk_ne", "work_se", "work_ne"]
const FRAMES := {"idle": 2, "walk": 6, "work": 4}
const FPS: float = 8.0
const DEATH_SECONDS: float = 0.5
const CORPSE_SECONDS: float = 4.0

var kind: Kind = Kind.ZOMBIE
var mode: Mode = Mode.IDLE
## Posição no chão (mundo da base: 1 ladrilho = 32) e destino.
var ground := Vector2.ZERO
var target := Vector2.ZERO
## Para onde olha enquanto age.
var look_at_ground := Vector2.ZERO
## Unidades do mundo por segundo.
var speed: float = 30.0
## Ao chegar, passa a agir (WORK) ou fica parado (IDLE); some se `vanish_on_arrival`.
var work_on_arrival: bool = true
var vanish_on_arrival: bool = false
## Some (fica invisível, "entrou no prédio") ao chegar.
var hide_on_arrival: bool = false
## Pontos seguintes do caminho, depois de `target`.
var waypoints: Array[Vector2] = []
var layer: BattleLayer

var _anim_time: float = 0.0
var _dead_time: float = 0.0


func _init() -> void:
	centered = false
	hframes = 6
	vframes = ROWS.size()
	offset = Vector2(-16, -30) # pé da figura no ponto do chão


func setup(sheet: Texture2D, start: Vector2, owner_layer: BattleLayer) -> void:
	texture = sheet
	var k: float = float(sheet.get_width()) / float(FRAME * hframes)
	offset = Vector2(-16, -30) * k
	scale = Vector2.ONE / k
	layer = owner_layer
	ground = start
	target = start
	_anim_time = randf() * 2.0
	_place()


## Segue o caminho (lista de pontos do chão) e depois age ou fica parado.
func walk_path(points: Array[Vector2], then_work: bool = true) -> void:
	if points.is_empty():
		return
	visible = true
	waypoints = points.slice(1)
	walk_to(points[0], then_work)


func walk_to(point: Vector2, then_work: bool = true) -> void:
	target = point
	work_on_arrival = then_work
	if mode != Mode.DEAD:
		mode = Mode.WALK


func die() -> void:
	if mode == Mode.DEAD:
		return
	mode = Mode.DEAD
	_dead_time = 0.0
	frame = _row_index("idle", _facing_vector()) * hframes


func is_alive() -> bool:
	return mode != Mode.DEAD


## Ponta do cano (na camada), para os disparos.
func muzzle() -> Vector2:
	var dir: Vector2 = _facing_vector()
	return position + Vector2(14.0 * signf(dir.x if dir.x != 0.0 else 1.0), -18)


## Peito (na camada), para onde os disparos vão.
func chest() -> Vector2:
	return position + Vector2(0, -14)


func step(delta: float) -> void:
	if mode == Mode.DEAD:
		_dead_time += delta
		var t: float = clampf(_dead_time / DEATH_SECONDS, 0.0, 1.0)
		rotation = t * PI / 2.0 * (-1.0 if flip_h else 1.0)
		var fade: float = clampf((_dead_time - CORPSE_SECONDS) / 1.0, 0.0, 1.0)
		modulate = Color(0.8, 0.8, 0.8, 1.0 - fade)
		if fade >= 1.0:
			queue_free()
		return
	_anim_time += delta
	if mode == Mode.WALK:
		var to: Vector2 = target - ground
		var d: float = speed * delta
		if to.length() <= d and not waypoints.is_empty():
			ground = target
			target = waypoints.pop_front()
		elif to.length() <= d:
			ground = target
			if hide_on_arrival:
				visible = false
			if vanish_on_arrival:
				queue_free()
				return
			mode = Mode.WORK if work_on_arrival else Mode.IDLE
		else:
			ground += to.normalized() * d
	_place()
	var anim: String = "walk" if mode == Mode.WALK else ("work" if mode == Mode.WORK else "idle")
	var dir: Vector2 = _facing_vector()
	var count: int = FRAMES[anim]
	frame = _row_index(anim, dir) * hframes + int(_anim_time * FPS) % count


## O quadro atual é o do disparo (último quadro da mira).
func firing_frame() -> bool:
	return mode == Mode.WORK and frame % hframes == FRAMES["work"] - 1


func _facing_vector() -> Vector2:
	var to: Vector2 = (target - ground) if mode == Mode.WALK else (look_at_ground - ground)
	return FacilityView.iso(to)


func _row_index(anim: String, screen_dir: Vector2) -> int:
	var up: bool = screen_dir.y < 0.0
	flip_h = screen_dir.x < 0.0
	return ROWS.find("%s_%s" % [anim, "ne" if up else "se"])


func _place() -> void:
	position = BattleLayer.to_layer(ground)
