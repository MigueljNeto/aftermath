class_name SectionTitle
extends HBoxContainer
## Título de seção de painel: rótulo âmbar em maiúsculas seguido de uma linha.

@export var title: String = "":
	set(value):
		title = value
		if _label != null:
			_label.text = value.to_upper()

var _label: Label


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	_label = Label.new()
	_label.theme_type_variation = &"SectionLabel"
	_label.text = title.to_upper()
	add_child(_label)
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(line)


static func make(text: String) -> SectionTitle:
	var s := SectionTitle.new()
	s.title = text
	return s
