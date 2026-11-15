class_name UiTheme
extends RefCounted
## Tema da interface (estilo militar tático), montado em código a partir da Palette.
## Salvo em assets/ui/theme.tres por tools/build_theme.gd e usado como tema do projeto
## (gui/theme/custom): o HUD fica em CanvasLayer, que não herda o tema da janela.
##
## Variações de tipo (theme_type_variation):
##   TitleLabel    título de painel ou janela (claro, maior; use com uppercase)
##   SectionLabel  título de seção (âmbar, pequeno; use com uppercase)
##   AccentLabel   subtítulo em âmbar (nível, fase)
##   MutedLabel    texto secundário
##   BadLabel      motivo de recusa, aviso
##   ModalPanel    painel de janela modal (borda âmbar no topo)
##   PrimaryButton ação principal (âmbar cheio)

const FONT_SIZE: int = 15


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_SIZE
	_labels(t)
	_panels(t)
	_buttons(t)
	_tabs(t)
	_lists(t)
	_inputs(t)
	_misc(t)
	return t


static func box(bg: Color, border: Color = Color.TRANSPARENT, width: int = 0, margin: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(0)
	sb.anti_aliasing = false
	if margin > 0:
		sb.set_content_margin_all(margin)
	return sb


static func _labels(t: Theme) -> void:
	t.set_color(&"font_color", &"Label", Palette.TEXT)
	t.set_color(&"font_shadow_color", &"Label", Color.TRANSPARENT)
	_variation(t, &"TitleLabel", &"Label", {&"font_color": Palette.TEXT_BRIGHT}, 19)
	_variation(t, &"SectionLabel", &"Label", {&"font_color": Palette.AMBER}, 13)
	_variation(t, &"AccentLabel", &"Label", {&"font_color": Palette.AMBER}, 0)
	_variation(t, &"MutedLabel", &"Label", {&"font_color": Palette.MUTED}, 13)
	_variation(t, &"BadLabel", &"Label", {&"font_color": Palette.BAD}, 13)


static func _variation(t: Theme, name: StringName, base: StringName, colors: Dictionary, size: int) -> void:
	t.set_type_variation(name, base)
	for key: StringName in colors:
		var c: Color = colors[key]
		t.set_color(key, name, c)
	if size > 0:
		t.set_font_size(&"font_size", name, size)


static func _panels(t: Theme) -> void:
	var panel: StyleBoxFlat = box(Palette.PANEL, Palette.BORDER, 1, 6)
	t.set_stylebox(&"panel", &"PanelContainer", panel)
	t.set_stylebox(&"panel", &"Panel", panel)
	t.set_type_variation(&"ModalPanel", &"PanelContainer")
	# StyleBoxFlat tem uma só cor de borda: âmbar escuro, mais grossa no topo.
	var modal: StyleBoxFlat = box(Palette.PANEL, Palette.AMBER_DIM, 1, 6)
	modal.border_width_top = 3
	modal.shadow_color = Color(0, 0, 0, 0.5)
	modal.shadow_size = 12
	t.set_stylebox(&"panel", &"ModalPanel", modal)
	var tooltip: StyleBoxFlat = box(Palette.PANEL, Palette.AMBER_DIM, 1, 6)
	t.set_stylebox(&"panel", &"TooltipPanel", tooltip)
	t.set_color(&"font_color", &"TooltipLabel", Palette.TEXT)
	t.set_stylebox(&"panel", &"PopupMenu", tooltip)


static func _buttons(t: Theme) -> void:
	var normal: StyleBoxFlat = box(Palette.RAISED, Palette.BORDER, 1)
	normal.set_content_margin_all(6)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Palette.RAISED_HOVER
	hover.border_color = Palette.AMBER
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Palette.AMBER_DIM
	pressed.border_color = Palette.AMBER
	var disabled: StyleBoxFlat = normal.duplicate()
	disabled.bg_color = Palette.PANEL
	disabled.border_color = Palette.BORDER_DIM
	for type: StringName in [&"Button", &"OptionButton", &"MenuButton"]:
		t.set_stylebox(&"normal", type, normal)
		t.set_stylebox(&"hover", type, hover)
		t.set_stylebox(&"pressed", type, pressed)
		t.set_stylebox(&"hover_pressed", type, pressed)
		t.set_stylebox(&"disabled", type, disabled)
		t.set_stylebox(&"focus", type, StyleBoxEmpty.new())
		t.set_color(&"font_color", type, Palette.TEXT)
		t.set_color(&"font_hover_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_pressed_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_hover_pressed_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_focus_color", type, Palette.TEXT)
		t.set_color(&"font_disabled_color", type, Palette.DISABLED)
	t.set_type_variation(&"PrimaryButton", &"Button")
	var primary: StyleBoxFlat = normal.duplicate()
	primary.bg_color = Palette.AMBER
	primary.border_color = Palette.AMBER
	var primary_hover: StyleBoxFlat = primary.duplicate()
	primary_hover.bg_color = Palette.AMBER.lightened(0.15)
	var primary_pressed: StyleBoxFlat = primary.duplicate()
	primary_pressed.bg_color = Palette.AMBER.darkened(0.2)
	t.set_stylebox(&"normal", &"PrimaryButton", primary)
	t.set_stylebox(&"hover", &"PrimaryButton", primary_hover)
	t.set_stylebox(&"pressed", &"PrimaryButton", primary_pressed)
	t.set_stylebox(&"hover_pressed", &"PrimaryButton", primary_pressed)
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color",
			&"font_focus_color"]:
		t.set_color(key, &"PrimaryButton", Palette.ON_AMBER)
	# CheckBox: sem caixa de fundo, só o ícone e o texto.
	for key: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		t.set_stylebox(key, &"CheckBox", StyleBoxEmpty.new())
	t.set_icon(&"unchecked", &"CheckBox", check_icon(false, false))
	t.set_icon(&"checked", &"CheckBox", check_icon(true, false))
	t.set_icon(&"unchecked_disabled", &"CheckBox", check_icon(false, true))
	t.set_icon(&"checked_disabled", &"CheckBox", check_icon(true, true))
	t.set_color(&"font_color", &"CheckBox", Palette.TEXT)
	t.set_color(&"font_hover_color", &"CheckBox", Palette.TEXT_BRIGHT)
	t.set_color(&"font_pressed_color", &"CheckBox", Palette.TEXT_BRIGHT)
	t.set_color(&"font_hover_pressed_color", &"CheckBox", Palette.TEXT_BRIGHT)


## Ícone de caixa de seleção (16 px, pixel art): moldura cáqui; marcada = âmbar com ✓.
static func check_icon(checked: bool, disabled: bool) -> ImageTexture:
	const N: int = 16
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var frame: Color = Palette.DISABLED if disabled else (Palette.AMBER if checked else Palette.MUTED)
	var fill: Color = Palette.BG_DEEP
	if checked:
		fill = Palette.AMBER_DIM if disabled else Palette.AMBER
	for y: int in range(1, N - 1):
		for x: int in range(1, N - 1):
			var edge: bool = x == 1 or y == 1 or x == N - 2 or y == N - 2
			img.set_pixel(x, y, frame if edge else fill)
	if checked:
		var mark: Array[Vector2i] = [Vector2i(4, 8), Vector2i(5, 9), Vector2i(6, 10), Vector2i(7, 9), Vector2i(8, 8),
				Vector2i(9, 7), Vector2i(10, 6), Vector2i(11, 5)]
		for p: Vector2i in mark:
			img.set_pixel(p.x, p.y, Palette.ON_AMBER)
			img.set_pixel(p.x, p.y + 1, Palette.ON_AMBER)
	return ImageTexture.create_from_image(img)


static func _tabs(t: Theme) -> void:
	var selected: StyleBoxFlat = box(Palette.PANEL, Palette.AMBER, 0)
	selected.border_width_top = 2
	selected.set_content_margin_all(6)
	selected.content_margin_left = 14
	selected.content_margin_right = 14
	var unselected: StyleBoxFlat = selected.duplicate()
	unselected.bg_color = Palette.BG_DEEP
	unselected.border_color = Palette.BORDER_DIM
	var hovered: StyleBoxFlat = unselected.duplicate()
	hovered.bg_color = Palette.RAISED
	t.set_stylebox(&"tab_selected", &"TabContainer", selected)
	t.set_stylebox(&"tab_unselected", &"TabContainer", unselected)
	t.set_stylebox(&"tab_hovered", &"TabContainer", hovered)
	t.set_stylebox(&"tab_disabled", &"TabContainer", unselected)
	t.set_stylebox(&"tab_focus", &"TabContainer", StyleBoxEmpty.new())
	var panel: StyleBoxFlat = box(Palette.PANEL, Palette.BORDER_DIM, 0, 10)
	panel.border_width_top = 1
	t.set_stylebox(&"panel", &"TabContainer", panel)
	t.set_stylebox(&"tabbar_background", &"TabContainer", StyleBoxEmpty.new())
	t.set_color(&"font_selected_color", &"TabContainer", Palette.AMBER)
	t.set_color(&"font_unselected_color", &"TabContainer", Palette.MUTED)
	t.set_color(&"font_hovered_color", &"TabContainer", Palette.TEXT_BRIGHT)


static func _lists(t: Theme) -> void:
	var panel: StyleBoxFlat = box(Palette.BG_DEEP, Palette.BORDER_DIM, 1, 4)
	var selected: StyleBoxFlat = box(Palette.RAISED_HOVER, Palette.AMBER, 0)
	selected.border_width_left = 3
	var hovered: StyleBoxFlat = box(Palette.RAISED)
	for type: StringName in [&"ItemList", &"Tree"]:
		t.set_stylebox(&"panel", type, panel)
		t.set_stylebox(&"focus", type, StyleBoxEmpty.new())
		t.set_stylebox(&"selected", type, selected)
		t.set_stylebox(&"selected_focus", type, selected)
		t.set_stylebox(&"hovered", type, hovered)
		t.set_color(&"font_color", type, Palette.TEXT)
		t.set_color(&"font_selected_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_hovered_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"guide_color", type, Palette.BORDER_DIM)
	t.set_stylebox(&"cursor", &"ItemList", StyleBoxEmpty.new())
	t.set_stylebox(&"cursor_unfocused", &"ItemList", StyleBoxEmpty.new())
	t.set_stylebox(&"cursor", &"Tree", StyleBoxEmpty.new())
	t.set_stylebox(&"cursor_unfocused", &"Tree", StyleBoxEmpty.new())
	t.set_constant(&"v_separation", &"ItemList", 6)
	t.set_constant(&"draw_guides", &"Tree", 1)
	var header: StyleBoxFlat = box(Palette.RAISED, Palette.BORDER_DIM, 0, 4)
	header.border_width_bottom = 1
	t.set_stylebox(&"title_button_normal", &"Tree", header)
	t.set_stylebox(&"title_button_hover", &"Tree", header)
	t.set_stylebox(&"title_button_pressed", &"Tree", header)
	t.set_color(&"title_button_color", &"Tree", Palette.AMBER)


static func _inputs(t: Theme) -> void:
	var normal: StyleBoxFlat = box(Palette.BG_DEEP, Palette.BORDER, 1, 4)
	var focus: StyleBoxFlat = normal.duplicate()
	focus.border_color = Palette.AMBER
	t.set_stylebox(&"normal", &"LineEdit", normal)
	t.set_stylebox(&"focus", &"LineEdit", focus)
	t.set_stylebox(&"read_only", &"LineEdit", normal)
	t.set_color(&"font_color", &"LineEdit", Palette.TEXT_BRIGHT)
	t.set_color(&"caret_color", &"LineEdit", Palette.AMBER)
	t.set_color(&"selection_color", &"LineEdit", Palette.AMBER_DIM)


static func _misc(t: Theme) -> void:
	var line := StyleBoxLine.new()
	line.color = Palette.BORDER_DIM
	line.thickness = 1
	t.set_stylebox(&"separator", &"HSeparator", line)
	var vline: StyleBoxLine = line.duplicate()
	vline.vertical = true
	t.set_stylebox(&"separator", &"VSeparator", vline)
	t.set_stylebox(&"background", &"ProgressBar", box(Palette.BG_DEEP, Palette.BORDER, 1))
	t.set_stylebox(&"fill", &"ProgressBar", box(Palette.AMBER))
	t.set_color(&"font_color", &"ProgressBar", Palette.TEXT_BRIGHT)
	for type: StringName in [&"VScrollBar", &"HScrollBar"]:
		var track: StyleBoxFlat = box(Palette.BG_DEEP)
		track.set_content_margin_all(3)
		t.set_stylebox(&"scroll", type, track)
		t.set_stylebox(&"scroll_focus", type, track)
		t.set_stylebox(&"grabber", type, box(Palette.BORDER))
		t.set_stylebox(&"grabber_highlight", type, box(Palette.AMBER_DIM))
		t.set_stylebox(&"grabber_pressed", type, box(Palette.AMBER))
