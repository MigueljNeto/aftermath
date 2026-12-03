class_name PauseMenu
extends Control
## Menu de pausa: Continuar, Salvar, Carregar, Nova partida, Menu principal e
## Sair. Abrir pausa o tempo; fechar (Continuar) retoma a velocidade de antes, se estava
## correndo.

signal save_requested
signal load_requested
signal new_game_requested
signal main_menu_requested
signal quit_requested

const WIDTH: float = 300.0

var _session: GameSession
## O tempo corria quando o menu abriu (Continuar volta a correr).
var _was_running: bool = false
var _save_button: Button
var _when: Label


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_child(ModalFrame.label("Menu", 22))
	_when = ModalFrame.label("", 13, Fmt.COLOR_MUTED, false)
	_when.name = "When"
	content.add_child(_when)
	var resume := _button("ContinueButton", "Continuar", true)
	resume.pressed.connect(close)
	_save_button = _button("SaveButton", "Salvar partida", false)
	_save_button.pressed.connect(func() -> void: save_requested.emit())
	var load_button := _button("LoadButton", "Carregar partida", false)
	load_button.pressed.connect(func() -> void: load_requested.emit())
	var new_game := _button("NewGameButton", "Nova partida", false)
	new_game.pressed.connect(func() -> void: new_game_requested.emit())
	var main_menu := _button("MainMenuButton", "Menu principal", false)
	main_menu.pressed.connect(func() -> void: main_menu_requested.emit())
	var quit := _button("QuitButton", "Sair do jogo", false)
	quit.pressed.connect(func() -> void: quit_requested.emit())
	for b: Button in [resume, _save_button, load_button, new_game, main_menu, quit]:
		content.add_child(b)
	content.add_child(ModalFrame.label("F5 salva rápido · F9 carrega o rápido", 12, Fmt.COLOR_MUTED))
	visible = false


func setup(session: GameSession) -> void:
	_session = session
	# Outra partida (carregada ou nova): Continuar não deve retomar a velocidade da anterior.
	session.session_started.connect(func() -> void: _was_running = false)


func open() -> void:
	if visible:
		return
	_was_running = not _session.clock.is_paused()
	if _was_running:
		_session.toggle_pause()
	_save_button.disabled = _session.is_over()
	_save_button.tooltip_text = "A partida terminou." if _session.is_over() else ""
	var hour: int = _session.state().hour
	_when.text = "Dia %d · %02d:00 · tempo pausado" % [hour / 24 + 1, hour % 24]
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	if _was_running and _session.clock.is_paused():
		_session.toggle_pause()
	_was_running = false


## Fecha sem retomar o tempo (depois de carregar ou começar outra partida).
func dismiss() -> void:
	_was_running = false
	visible = false


func _button(node_name: String, text: String, primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if primary:
		b.theme_type_variation = &"PrimaryButton"
	return b
