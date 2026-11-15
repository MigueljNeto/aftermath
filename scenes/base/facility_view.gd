class_name FacilityView
extends Node2D
## Representa uma instalação na tela da base (ADR-020). É instanciada pelo mapa
## do Tiled (objeto de classe `instance` com a propriedade `facility_id`, ADR-026)
## e mostra o visual do nível atual, a obra em andamento e a seleção.
##
## Mapa isométrico (ADR-036): o objeto do Tiled fica no canto norte da área de 5 × 3
## ladrilhos. No _ready o nó vai para o canto sul (FRONT), para a camada de objetos
## (y-sort) desenhar o que está na frente por cima; sprite, rótulo e contornos são
## deslocados de volta. Os números batem com tools/iso_art.py.

## Área padrão no mundo (unidades de pixel; 1 ladrilho = 32): 5 × 3 ladrilhos. Um objeto
## do Tiled pode trocar com as propriedades foot_w e foot_d (a guarita usa 96 × 32).
const FOOT := Vector2(160, 96)
## Pixel do canto norte da área dentro da imagem (iso_art.ORIGIN).
const IMAGE_ORIGIN := Vector2(112, 120)
## Altura (na tela) usada no contorno de clique: telhado, antena e anexo.
const HULL_HEIGHT: float = 70.0
const COLOR_SELECTED := Color(1.0, 0.75, 0.25)
const COLOR_HOVER := Color(1.0, 1.0, 1.0, 0.55)


## Mundo (x, y no chão) → tela, relativo ao canto norte.
static func iso(world: Vector2) -> Vector2:
	return Vector2(world.x - world.y, (world.x + world.y) / 2.0)


## Canto sul da área, relativo ao canto norte (na tela).
func front() -> Vector2:
	return iso(foot)


var facility_id: StringName
## Área desta instalação no mundo (FOOT, ou foot_w × foot_d do objeto do Tiled).
var foot: Vector2 = FOOT
var selected: bool = false:
	set(value):
		selected = value
		queue_redraw()
var hovered: bool = false:
	set(value):
		hovered = value
		queue_redraw()

var _session: GameSession
var _dirty: bool = false
var _night: float = 0.0
## Luzes da noite: janelas (imagem <nível>_lights.png somada, sem sombra) e halo no chão.
var _lights: Sprite2D
var _glow: PointLight2D

@onready var _sprite: Sprite2D = $Sprite
@onready var _name_label: Label = $NameLabel
@onready var _progress: ProgressBar = $BuildProgress


func _ready() -> void:
	var fw: Variant = get_meta(&"foot_w", 0)
	var fd: Variant = get_meta(&"foot_d", 0)
	if (fw is int or fw is float) and (fd is int or fd is float):
		var w: float = fw
		var d: float = fd
		if w > 0.0 and d > 0.0:
			foot = Vector2(w, d)
	position += front()
	_sprite.position = -front() - IMAGE_ORIGIN
	_name_label.position = Vector2(-_name_label.size.x / 2.0, 6.0)
	_progress.position = Vector2(-_progress.size.x / 2.0, -26.0)
	# Rótulo e barra de obra não escurecem à noite.
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_name_label.material = unshaded
	_progress.material = unshaded
	_lights = Sprite2D.new()
	_lights.name = "Lights"
	_lights.centered = false
	_lights.position = _sprite.position
	_lights.material = NightLights.additive_material()
	add_child(_lights)
	_glow = NightLights.glow(Color(1.0, 0.72, 0.4), 1.6)
	_glow.position = (footprint_local()[0] + footprint_local()[2]) / 2.0
	add_child(_glow)
	var meta: Variant = get_meta(&"facility_id", "")
	if meta is String or meta is StringName:
		var text: String = str(meta)
		facility_id = StringName(text)
	if facility_id == &"":
		push_error("FacilityView sem facility_id: %s" % get_path())


func setup(session: GameSession) -> void:
	_session = session
	session.changed.connect(func() -> void: _dirty = true)
	refresh()


func _process(_delta: float) -> void:
	if _dirty:
		refresh()


## Losango da área no chão (N, L, S, O), local a este nó (origem no canto sul).
func footprint_local() -> PackedVector2Array:
	var n: Vector2 = -front()
	return PackedVector2Array([n, n + iso(Vector2(foot.x, 0)), Vector2.ZERO, n + iso(Vector2(0, foot.y))])


## Contorno de clique (área no chão estendida para cima até HULL_HEIGHT), local.
func hull_local() -> PackedVector2Array:
	var f: PackedVector2Array = footprint_local()
	var up := Vector2(0, -HULL_HEIGHT)
	return PackedVector2Array([f[0] + up, f[1] + up, f[1], f[2], f[3], f[3] + up])


## O ponto (coordenadas globais) cai sobre a instalação?
func contains(point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(to_local(point), hull_local())


## Ponto bom para clicar (centro da área, em coordenadas globais).
func click_point() -> Vector2:
	var f: PackedVector2Array = footprint_local()
	return to_global((f[0] + f[2]) / 2.0)


## Atualiza o visual a partir do estado.
func refresh() -> void:
	_dirty = false
	if _session == null:
		return
	var f: FacilityState = _session.state().base.facility(facility_id)
	var def: FacilityDefinition = _session.data.facility(facility_id)
	if f == null or def == null:
		visible = false
		return
	visible = true
	_sprite.texture = def.texture_for(f.level)
	var status: String = "inoperante" if f.level == 0 else "nível %d" % f.level
	_name_label.text = "%s · %s" % [def.display_name, status]
	_progress.visible = f.is_under_construction()
	_progress.value = f.build_progress() * 100.0
	# Em obras, o prédio fica um pouco apagado.
	_sprite.modulate = Color(1, 1, 1, 0.75) if f.is_under_construction() else Color.WHITE
	_lights.texture = NightLights.lights_for(_sprite.texture)
	_update_lights()


## Intensidade das luzes da noite (0 = dia, 1 = noite), vinda do DayNight.
func set_night(amount: float) -> void:
	_night = amount
	_update_lights()


## Há luz acesa agora? (para testes)
func lights_on() -> bool:
	return _lights != null and _lights.visible and _lights.modulate.a > 0.0


func _update_lights() -> void:
	if _lights == null:
		return
	var lit: bool = _lights.texture != null and _night > 0.0
	_lights.visible = lit
	_lights.modulate = Color(1, 1, 1, _night)
	_glow.enabled = lit
	_glow.energy = 0.8 * _night


func _draw() -> void:
	if not selected and not hovered:
		return
	var f: PackedVector2Array = footprint_local()
	f.append(f[0])
	draw_polyline(f, COLOR_SELECTED if selected else COLOR_HOVER, 2.0 if selected else 1.0)
