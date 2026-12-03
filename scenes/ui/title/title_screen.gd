class_name TitleScreen
extends Control
## Tela inicial: título e lema por cima da
## base escurecida; Continuar (o save mais recente), Nova partida, Carregar partida e
## Sair do jogo. Só mostra e avisa: quem age é Main.

signal continue_requested(slot: String)
signal new_game_requested
signal load_requested
signal quit_requested

const WIDTH: float = 340.0
## Escurecimento do fundo (mais forte que o das janelas).
const DIM := Color(0, 0, 0, 0.72)
const MOTTO: String = "O futuro não está definido."

var _session: GameSession
var _continue: Button
var _continue_info: Label
var _continue_slot: String = ""


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	for child: Node in get_children():
		if child is ColorRect:
			(child as ColorRect).color = DIM
	content.add_theme_constant_override("separation", 10)
	var title := ModalFrame.label("AFTERMATH", 0, Palette.AMBER, false)
	title.name = "Title"
	title.add_theme_font_override("font", UiTheme.title_font())
	title.add_theme_font_size_override("font_size", 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var motto := ModalFrame.label(MOTTO, 13, Fmt.COLOR_MUTED, false)
	motto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_continue = _button("ContinueButton", "Continuar", true)
	_continue.pressed.connect(func() -> void: continue_requested.emit(_continue_slot))
	_continue_info = ModalFrame.label("", 12, Fmt.COLOR_MUTED, false)
	_continue_info.name = "ContinueInfo"
	_continue_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var new_game := _button("NewGameButton", "Nova partida", false)
	new_game.pressed.connect(func() -> void: new_game_requested.emit())
	var load_button := _button("LoadButton", "Carregar partida", false)
	load_button.pressed.connect(func() -> void: load_requested.emit())
	var quit := _button("QuitButton", "Sair do jogo", false)
	quit.pressed.connect(func() -> void: quit_requested.emit())
	for node: Control in [title, motto, HSeparator.new(), _continue, _continue_info, new_game, load_button, quit]:
		content.add_child(node)
	visible = false


func setup(session: GameSession) -> void:
	_session = session


func open() -> void:
	refresh()
	visible = true


func close() -> void:
	visible = false


## Atualiza o Continuar a partir dos saves.
func refresh() -> void:
	var latest: SaveCatalog.Entry = _session.saves.latest()
	_continue_slot = latest.slot if latest != null else ""
	_continue.disabled = latest == null
	if latest == null:
		_continue_info.text = "Nenhuma partida salva"
		return
	var date: String = SaveDialog.real_date(latest)
	_continue_info.text = "Dia %d, %02d:00%s" % [latest.day(), latest.hour_of_day(),
			" · salvo em " + date if date != "" else ""]


## Slot que o Continuar carrega ("" = nenhum).
func continue_slot() -> String:
	return _continue_slot


func _button(node_name: String, text: String, primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if primary:
		b.theme_type_variation = &"PrimaryButton"
	return b
