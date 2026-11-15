class_name FacilityView
extends Node2D
## Representa uma instalação na tela da base (ADR-020). É instanciada pelo mapa
## do Tiled (objeto de classe `instance` com a propriedade `facility_id`, ADR-026)
## e mostra o visual do nível atual, a obra em andamento e a seleção.

## Área da instalação no mapa: 6×4 tiles de 32 px.
const SIZE := Vector2(192, 128)
const COLOR_SELECTED := Color(1.0, 0.85, 0.35)
const COLOR_HOVER := Color(1.0, 1.0, 1.0, 0.5)

var facility_id: StringName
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

@onready var _sprite: Sprite2D = $Sprite
@onready var _name_label: Label = $NameLabel
@onready var _progress: ProgressBar = $BuildProgress


func _ready() -> void:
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


## Área ocupada, em coordenadas globais (para o clique).
func footprint() -> Rect2:
	return Rect2(global_position, SIZE)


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


func _draw() -> void:
	if selected:
		draw_rect(Rect2(Vector2.ZERO, SIZE).grow(-1), COLOR_SELECTED, false, 2.0)
	elif hovered:
		draw_rect(Rect2(Vector2.ZERO, SIZE).grow(-1), COLOR_HOVER, false, 1.0)
