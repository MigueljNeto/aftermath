class_name DefeatDialog
extends Control
## Fim de jogo: a base caiu. Mostra o dia e um resumo, e oferece nova partida,
## carregar um save e voltar ao menu principal.

signal new_game_requested
signal load_requested
signal main_menu_requested

const WIDTH: float = 560.0

var _session: GameSession
var _top: EndSummary
var _summary: String = ""


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_theme_constant_override("separation", 12)
	_top = EndSummary.new("A base caiu", &"skull", Palette.BAD)
	content.add_child(_top)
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
	content.add_child(EndSummary.buttons([main_menu, load_button, again]))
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
	var reason: String = "O Quartel e o Abrigo foram destruídos." \
			if base.facility_level(&"barracks") == 0 and base.facility_level(&"shelter") == 0 \
			else "Não restou ninguém na base."
	var soldiers: int = base.soldiers.size() + ExpeditionQueries.soldiers_away(state)
	_summary = "\n".join(["Dia %d, %02d:00." % [state.day(), state.hour_of_day()], reason,
			"Sobreviventes: %d · soldados: %d · expedições enviadas: %d" % [base.population, soldiers,
			state.expeditions.size()]])
	_top.show_summary(state, reason, [[&"people", "Sobreviventes", str(base.population), ""],
			[&"soldier", "Soldados", str(soldiers), ""], [&"objective", "Expedições", str(state.expeditions.size()), ""]])
	visible = true


func summary_text() -> String:
	return _summary
