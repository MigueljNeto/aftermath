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
##   ValueLabel    número em destaque (barra do topo, linhas de valor)
##   SmallLabel    rótulo miúdo e apagado (capacidade, hora de um aviso)
##   TopBar        faixa de metal no topo da tela
##   BarPanel      contêiner sem moldura (dentro da TopBar)
##   Card          cartão de aviso ou dica (moldura sem rebites)
##   TopTab        aba da barra do topo (cheia de âmbar quando marcada)
##   IconButton    botão só com ícone
##
## Fontes: Chakra Petch (texto) e Saira Stencil One (títulos), em assets/ui/fonts (OFL).
## Molduras: texturas de 9 fatias de tools/ui_art.py em assets/ui/frames.

const FONT_SIZE: int = 15
const FONT_REGULAR: String = "res://assets/ui/fonts/ChakraPetch-Regular.ttf"
const FONT_BOLD: String = "res://assets/ui/fonts/ChakraPetch-SemiBold.ttf"
const FONT_TITLE: String = "res://assets/ui/fonts/SairaStencilOne-Regular.ttf"
const FRAMES: String = "res://assets/ui/frames/%s.png"


static func build() -> Theme:
	var t := Theme.new()
	var regular: Font = load(FONT_REGULAR)
	t.default_font = regular
	t.default_font_size = FONT_SIZE
	_labels(t)
	_panels(t)
	_buttons(t)
	_tabs(t)
	_lists(t)
	_inputs(t)
	_misc(t)
	return t


static func bold() -> Font:
	var font: Font = load(FONT_BOLD)
	return font


static func title_font() -> Font:
	var font: Font = load(FONT_TITLE)
	return font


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


## Moldura de 9 fatias: `edge` px de borda na textura, `h`/`v` de margem do conteúdo.
static func frame(name: String, edge: int, h: int, v: int) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	var tex: Texture2D = load(FRAMES % name)
	sb.texture = tex
	sb.set_texture_margin_all(edge)
	sb.content_margin_left = h
	sb.content_margin_right = h
	sb.content_margin_top = v
	sb.content_margin_bottom = v
	return sb


static func _labels(t: Theme) -> void:
	t.set_color(&"font_color", &"Label", Palette.TEXT)
	t.set_color(&"font_shadow_color", &"Label", Color.TRANSPARENT)
	_variation(t, &"TitleLabel", &"Label", {&"font_color": Palette.TEXT_BRIGHT}, 22)
	t.set_font(&"font", &"TitleLabel", title_font())
	_variation(t, &"SectionLabel", &"Label", {&"font_color": Palette.AMBER}, 12)
	t.set_font(&"font", &"SectionLabel", bold())
	_variation(t, &"AccentLabel", &"Label", {&"font_color": Palette.AMBER}, 0)
	_variation(t, &"MutedLabel", &"Label", {&"font_color": Palette.MUTED}, 13)
	_variation(t, &"BadLabel", &"Label", {&"font_color": Palette.BAD}, 13)
	_variation(t, &"ValueLabel", &"Label", {&"font_color": Palette.TEXT_BRIGHT}, 17)
	t.set_font(&"font", &"ValueLabel", bold())
	_variation(t, &"SmallLabel", &"Label", {&"font_color": Palette.MUTED}, 11)


static func _variation(t: Theme, name: StringName, base: StringName, colors: Dictionary, size: int) -> void:
	t.set_type_variation(name, base)
	for key: StringName in colors:
		var c: Color = colors[key]
		t.set_color(key, name, c)
	if size > 0:
		t.set_font_size(&"font_size", name, size)


static func _panels(t: Theme) -> void:
	var panel: StyleBoxTexture = frame("panel", 6, 14, 12)
	t.set_stylebox(&"panel", &"PanelContainer", panel)
	t.set_stylebox(&"panel", &"Panel", panel)
	t.set_type_variation(&"ModalPanel", &"PanelContainer")
	t.set_stylebox(&"panel", &"ModalPanel", frame("modal", 6, 14, 12))
	var card: StyleBoxTexture = frame("card", 3, 10, 6)
	t.set_type_variation(&"Card", &"PanelContainer")
	t.set_stylebox(&"panel", &"Card", card)
	t.set_stylebox(&"panel", &"TooltipPanel", card)
	t.set_color(&"font_color", &"TooltipLabel", Palette.TEXT)
	t.set_stylebox(&"panel", &"PopupMenu", card)
	t.set_type_variation(&"TopBar", &"PanelContainer")
	var bar: StyleBoxTexture = frame("topbar", 0, 8, 0)
	bar.texture_margin_bottom = 2
	t.set_stylebox(&"panel", &"TopBar", bar)
	t.set_type_variation(&"BarPanel", &"PanelContainer")
	t.set_stylebox(&"panel", &"BarPanel", StyleBoxEmpty.new())


static func _buttons(t: Theme) -> void:
	var normal: StyleBoxTexture = frame("button", 3, 12, 6)
	var hover: StyleBoxTexture = frame("button_hover", 3, 12, 6)
	var pressed: StyleBoxTexture = frame("button_pressed", 3, 12, 6)
	var disabled: StyleBoxTexture = frame("button_disabled", 3, 12, 6)
	for type: StringName in [&"Button", &"OptionButton", &"MenuButton"]:
		t.set_stylebox(&"normal", type, normal)
		t.set_stylebox(&"hover", type, hover)
		t.set_stylebox(&"pressed", type, pressed)
		t.set_stylebox(&"hover_pressed", type, pressed)
		t.set_stylebox(&"disabled", type, disabled)
		t.set_stylebox(&"focus", type, StyleBoxEmpty.new())
		t.set_font(&"font", type, bold())
		t.set_color(&"font_color", type, Palette.TEXT)
		t.set_color(&"font_hover_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_pressed_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_hover_pressed_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_focus_color", type, Palette.TEXT)
		t.set_color(&"font_disabled_color", type, Palette.DISABLED)
		t.set_color(&"icon_disabled_color", type, Color(1, 1, 1, 0.35))
	t.set_type_variation(&"PrimaryButton", &"Button")
	t.set_stylebox(&"normal", &"PrimaryButton", frame("primary", 3, 12, 8))
	t.set_stylebox(&"hover", &"PrimaryButton", frame("primary_hover", 3, 12, 8))
	t.set_stylebox(&"pressed", &"PrimaryButton", frame("primary_pressed", 3, 12, 8))
	t.set_stylebox(&"hover_pressed", &"PrimaryButton", frame("primary_pressed", 3, 12, 8))
	t.set_stylebox(&"disabled", &"PrimaryButton", frame("button_disabled", 3, 12, 8))
	t.set_font_size(&"font_size", &"PrimaryButton", 16)
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color",
			&"font_focus_color"]:
		t.set_color(key, &"PrimaryButton", Palette.ON_AMBER)
	t.set_type_variation(&"IconButton", &"Button")
	for key: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var sb: StyleBoxTexture = (t.get_stylebox(key, &"Button") as StyleBoxTexture).duplicate()
		sb.set_content_margin_all(3)
		t.set_stylebox(key, &"IconButton", sb)
	t.set_type_variation(&"TopTab", &"Button")
	var tab: StyleBoxFlat = box(Color.TRANSPARENT, Color.TRANSPARENT, 0)
	tab.content_margin_left = 12
	tab.content_margin_right = 12
	var tab_hover: StyleBoxFlat = tab.duplicate()
	tab_hover.bg_color = Palette.RAISED_HOVER
	var tab_on: StyleBoxFlat = tab.duplicate()
	tab_on.bg_color = Palette.AMBER
	t.set_stylebox(&"normal", &"TopTab", tab)
	t.set_stylebox(&"hover", &"TopTab", tab_hover)
	t.set_stylebox(&"pressed", &"TopTab", tab_on)
	t.set_stylebox(&"hover_pressed", &"TopTab", tab_on)
	t.set_color(&"font_color", &"TopTab", Palette.MUTED)
	t.set_color(&"font_hover_color", &"TopTab", Palette.TEXT_BRIGHT)
	t.set_color(&"font_pressed_color", &"TopTab", Palette.ON_AMBER)
	t.set_color(&"font_hover_pressed_color", &"TopTab", Palette.ON_AMBER)
	# CheckBox: sem caixa de fundo, só o ícone e o texto. CheckButton: interruptor.
	for type: StringName in [&"CheckBox", &"CheckButton"]:
		for key: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
			t.set_stylebox(key, type, StyleBoxEmpty.new())
		t.set_font(&"font", type, bold())
		t.set_color(&"font_color", type, Palette.TEXT)
		t.set_color(&"font_hover_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_pressed_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_hover_pressed_color", type, Palette.TEXT_BRIGHT)
		t.set_color(&"font_disabled_color", type, Palette.DISABLED)
		t.set_constant(&"h_separation", type, 8)
	t.set_icon(&"unchecked", &"CheckBox", check_icon(false, false))
	t.set_icon(&"checked", &"CheckBox", check_icon(true, false))
	t.set_icon(&"unchecked_disabled", &"CheckBox", check_icon(false, true))
	t.set_icon(&"checked_disabled", &"CheckBox", check_icon(true, true))
	for rtl: String in ["", "_mirrored"]:
		t.set_icon(&"unchecked" + rtl, &"CheckButton", switch_icon(false, false))
		t.set_icon(&"checked" + rtl, &"CheckButton", switch_icon(true, false))
		t.set_icon(&"unchecked_disabled" + rtl, &"CheckButton", switch_icon(false, true))
		t.set_icon(&"checked_disabled" + rtl, &"CheckButton", switch_icon(true, true))


## Interruptor (32 × 16 px, pixel art): trilho escuro com o pino à esquerda; ligado = âmbar à direita.
static func switch_icon(on: bool, disabled: bool) -> ImageTexture:
	const W: int = 32
	const H: int = 16
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var rail: Color = Palette.AMBER_DIM if on else Palette.BG_DEEP
	var edge: Color = Palette.BORDER_DIM if disabled else (Palette.AMBER if on else Palette.MUTED)
	for y: int in range(1, H - 1):
		for x: int in range(1, W - 1):
			var border: bool = x == 1 or y == 1 or x == W - 2 or y == H - 2
			img.set_pixel(x, y, edge if border else rail)
	var knob: Color = Palette.DISABLED if disabled else (Palette.AMBER if on else Palette.TEXT)
	var x0: int = W - 14 if on else 4
	for y: int in range(4, H - 4):
		for x: int in range(x0, x0 + 10):
			img.set_pixel(x, y, knob)
	return ImageTexture.create_from_image(img)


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
	t.set_font(&"font", &"TabContainer", bold())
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
