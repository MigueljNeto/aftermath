class_name ScreenTabs
extends HBoxContainer
## Troca entre as telas principais: Base, Mapa global e Central de Operações.

signal screen_requested(screen: StringName)

const BASE: StringName = &"base"
const MAP: StringName = &"map"
const OPS: StringName = &"ops"
## Ordem do atalho Tab.
const ORDER: Array[StringName] = [BASE, MAP, OPS]

@onready var _base_button: Button = %BaseButton
@onready var _map_button: Button = %MapButton
@onready var _ops_button: Button = %OpsButton


func _ready() -> void:
	_base_button.pressed.connect(func() -> void: screen_requested.emit(BASE))
	_map_button.pressed.connect(func() -> void: screen_requested.emit(MAP))
	_ops_button.pressed.connect(func() -> void: screen_requested.emit(OPS))


## Tela seguinte no atalho Tab (Base → Mapa → Central → Base).
static func next(screen: StringName) -> StringName:
	return ORDER[(ORDER.find(screen) + 1) % ORDER.size()]


## Marca a aba da tela visível (sem emitir sinal).
func mark(screen: StringName) -> void:
	_base_button.set_pressed_no_signal(screen == BASE)
	_map_button.set_pressed_no_signal(screen == MAP)
	_ops_button.set_pressed_no_signal(screen == OPS)
