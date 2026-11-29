class_name StatCard
extends PanelContainer
## Cartão de número da Central: ícone, valor em destaque, unidade ao lado e legenda
## embaixo. Explicações de regra vão no `tooltip_text` do cartão.

var _value: Label
var _unit: Label
var _caption: Label


func _init(node_name: String, icon: StringName, caption: String) -> void:
	name = node_name
	theme_type_variation = &"Card"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.add_child(Icons.rect(Icons.texture(icon)))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(line)
	_value = _label(&"ValueLabel")
	_unit = _label(&"MutedLabel")
	_unit.size_flags_vertical = Control.SIZE_SHRINK_END
	line.add_child(_value)
	line.add_child(_unit)
	_caption = _label(&"SmallLabel")
	_caption.text = caption.to_upper()
	col.add_child(_caption)


func set_value(value: String, unit: String = "", color: Color = Palette.TEXT_BRIGHT) -> void:
	_value.text = value
	_value.add_theme_color_override("font_color", color)
	_unit.text = unit
	_unit.visible = unit != ""


func value_text() -> String:
	return _value.text + (" " + _unit.text if _unit.visible else "")


func _label(variation: StringName) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
