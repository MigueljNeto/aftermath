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


## Cabeçalho da janela: título (e subtítulo âmbar opcional) à esquerda e o botão X.
## Devolve o botão de fechar ("CloseButton").
static func header(content: VBoxContainer, title: Label, on_close: Callable, subtitle: Label = null) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	titles.add_child(title)
	if subtitle != null:
		titles.add_child(subtitle)
	row.add_child(titles)
	var close := Button.new()
	close.name = "CloseButton"
	close.theme_type_variation = &"IconButton"
	close.icon = Icons.texture(&"close")
	close.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.custom_minimum_size = Vector2(30, 30)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Fechar (Esc)"
	close.pressed.connect(on_close)
	row.add_child(close)
	content.add_child(row)
	return close


## Fichas de recursos (ícone + quantidade inteira) dos tipos com valor; "nada" se vazio.
static func resource_chips(bag: ResourceBag, muted: bool = false) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	flow.add_theme_constant_override("v_separation", 4)
	for kind: ResourceType.Kind in ResourceType.all():
		var v: float = bag.amount(kind)
		if v <= 0.0:
			continue
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		chip.tooltip_text = ResourceType.display_name(kind)
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.add_child(Icons.rect(Icons.resource(kind)))
		var l := Label.new()
		l.text = "<1" if v < 1.0 - 1e-9 else str(floori(v + 1e-9))
		l.theme_type_variation = &"MutedLabel" if muted else &"ValueLabel"
		l.add_theme_font_size_override("font_size", 15)
		chip.add_child(l)
		flow.add_child(chip)
	if flow.get_child_count() == 0:
		var none := Label.new()
		none.text = "nada"
		none.theme_type_variation = &"MutedLabel"
		flow.add_child(none)
	return flow
