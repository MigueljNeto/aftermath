class_name ModalFrame
extends RefCounted
## Monta a moldura das janelas modais (fundo escurecido que bloqueia cliques +
## painel centralizado). Devolve a caixa onde vai o conteúdo.


static func build(root: Control, width: float) -> VBoxContainer:
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"ModalPanel"
	panel.custom_minimum_size = Vector2(width, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	margin.add_child(content)
	return content


## Rótulo. `color` = Color.WHITE usa a cor do tema. Tamanhos de título viram as
## variações do tema, em maiúsculas: 18 ou mais → TitleLabel; 14 a 17 → SectionLabel.
static func label(text: String, size: int = 0, color: Color = Color.WHITE, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	if size >= 18:
		l.theme_type_variation = &"TitleLabel"
		l.uppercase = true
	elif size >= 14:
		l.theme_type_variation = &"SectionLabel"
		l.uppercase = true
	elif size > 0:
		l.add_theme_font_size_override("font_size", size)
	if color != Color.WHITE:
		l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
