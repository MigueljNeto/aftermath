class_name DefeatDialog
extends Control
## Fim de jogo (Q9): a base caiu. Mostra o dia e um resumo, e oferece nova partida,
## carregar um save e voltar ao menu principal (J4).

signal new_game_requested
signal load_requested
signal main_menu_requested

const WIDTH: float = 520.0

var _session: GameSession
var _summary: Label


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_child(ModalFrame.label("A base caiu", 22))
	_summary = ModalFrame.label("")
	content.add_child(_summary)
	var again := Button.new()
	again.name = "NewGameButton"
	again.text = "Nova partida"
	again.theme_type_variation = &"PrimaryButton"
	again.focus_mode = Control.FOCUS_NONE
	again.pressed.connect(func() -> void: new_game_requested.emit())
	var load_button := Button.new()
	load_button.name = "LoadButton"
	load_button.text = "Carregar partida"
	load_button.focus_mode = Control.FOCUS_NONE
	load_button.pressed.connect(func() -> void: load_requested.emit())
	var main_menu := Button.new()
	main_menu.name = "MainMenuButton"
	main_menu.text = "Menu principal"
	main_menu.focus_mode = Control.FOCUS_NONE
	main_menu.pressed.connect(func() -> void: main_menu_requested.emit())
	for b: Button in [again, load_button, main_menu]:
		content.add_child(b)
	visible = false


func setup(session: GameSession) -> void:
	_session = session
	session.defeated.connect(show_defeat)
	session.session_started.connect(func() -> void:
		visible = false
		if session.is_over():
			show_defeat())


func show_defeat() -> void:
	var state: GameState = _session.state()
	var base: BaseState = state.base
	var lines: PackedStringArray = []
	lines.append("Dia %d, %02d:00." % [state.day(), state.hour_of_day()])
	if base.facility_level(&"barracks") == 0 and base.facility_level(&"shelter") == 0:
		lines.append("O Quartel e o Abrigo foram destruídos.")
	else:
		lines.append("Não restou ninguém na base.")
	lines.append("Sobreviventes: %d · soldados: %d · expedições enviadas: %d" % [base.population,
			base.soldiers.size() + ExpeditionQueries.soldiers_away(state), state.expeditions.size()])
	_summary.text = "\n".join(lines)
	visible = true


func summary_text() -> String:
	return _summary.text
