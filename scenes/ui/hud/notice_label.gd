class_name NoticeLabel
extends PanelContainer
## Aviso breve no HUD. Some sozinho depois de alguns segundos;
## não entra no registro de acontecimentos.

const SECONDS: float = 2.5

var _label: Label
var _timer: Timer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = &"Card"
	_label = Label.new()
	_label.name = "Text"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 13)
	add_child(_label)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(hide)
	add_child(_timer)
	visible = false


func show_message(text: String, bad: bool = false) -> void:
	_label.text = text
	if bad:
		_label.add_theme_color_override("font_color", Fmt.COLOR_BAD)
	else:
		_label.remove_theme_color_override("font_color")
	visible = true
	_timer.start(SECONDS)


func text() -> String:
	return _label.text
