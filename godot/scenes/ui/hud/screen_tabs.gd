class_name ScreenTabs
extends HBoxContainer
## Troca entre as telas principais (Base e Mapa global). A Central de operações
## entra na Fase 4.

signal screen_requested(screen: StringName)

const BASE: StringName = &"base"
const MAP: StringName = &"map"

@onready var _base_button: Button = %BaseButton
@onready var _map_button: Button = %MapButton


func _ready() -> void:
	_base_button.pressed.connect(func() -> void: screen_requested.emit(BASE))
	_map_button.pressed.connect(func() -> void: screen_requested.emit(MAP))


## Marca a aba da tela visível (sem emitir sinal).
func mark(screen: StringName) -> void:
	_base_button.set_pressed_no_signal(screen == BASE)
	_map_button.set_pressed_no_signal(screen == MAP)
