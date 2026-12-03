class_name ConfirmDialog
extends Control
## Pergunta de confirmação: título, texto e dois botões. Fica acima das outras
## janelas; `ask` guarda a ação e a executa só se o jogador confirmar.

const WIDTH: float = 440.0

var _title: Label
var _text: Label
var _confirm: Button
var _on_confirm: Callable


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_theme_constant_override("separation", 12)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(Icons.rect(Icons.texture(&"info")))
	_title = ModalFrame.label("", 18, Color.WHITE, false)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_title)
	_text = ModalFrame.label("")
	_text.theme_type_variation = &"MutedLabel"
	_text.add_theme_font_size_override("font_size", 15)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	var cancel := Button.new()
	cancel.name = "CancelButton"
	cancel.text = "Cancelar"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(close)
	_confirm = Button.new()
	_confirm.name = "ConfirmButton"
	_confirm.theme_type_variation = &"PrimaryButton"
	_confirm.focus_mode = Control.FOCUS_NONE
	_confirm.pressed.connect(_confirmed)
	buttons.add_child(cancel)
	buttons.add_child(_confirm)
	for node: Control in [head, _text, buttons]:
		content.add_child(node)
	visible = false


## Mostra a pergunta; `on_confirm` roda se o jogador confirmar.
func ask(title: String, text: String, confirm_text: String, on_confirm: Callable) -> void:
	_title.text = title
	_text.text = text
	_confirm.text = confirm_text
	_on_confirm = on_confirm
	visible = true


func close() -> void:
	_on_confirm = Callable()
	visible = false


func _confirmed() -> void:
	var action: Callable = _on_confirm
	close()
	if action.is_valid():
		action.call()
