class_name VictoryDialog
extends Control
## Vitória: a zona segura foi estabelecida. Mostra o dia e um resumo, e oferece
## continuar jogando, nova partida e voltar ao menu principal.

signal new_game_requested
signal main_menu_requested

const WIDTH: float = 620.0

var _session: GameSession
var _top: EndSummary
var _summary: String = ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_theme_constant_override("separation", 12)
	_top = EndSummary.new("Zona segura estabelecida", &"objective", Palette.AMBER)
	content.add_child(_top)
	var keep := Button.new()
	keep.name = "ContinueButton"
	keep.text = "Continuar jogando"
	keep.theme_type_variation = &"PrimaryButton"
	keep.focus_mode = Control.FOCUS_NONE
	keep.pressed.connect(func() -> void: visible = false)
	var again := Button.new()
	again.name = "NewGameButton"
	again.text = "Nova partida"
	again.focus_mode = Control.FOCUS_NONE
	again.pressed.connect(func() -> void: new_game_requested.emit())
	var main_menu := Button.new()
	main_menu.name = "MainMenuButton"
	main_menu.text = "Menu principal"
	main_menu.focus_mode = Control.FOCUS_NONE
	main_menu.pressed.connect(func() -> void: main_menu_requested.emit())
	content.add_child(ModalFrame.label("A partida continua se você quiser seguir jogando.", 12, Palette.MUTED))
	content.add_child(EndSummary.buttons([main_menu, again, keep]))
	visible = false


func setup(session: GameSession) -> void:
	_session = session
	session.won.connect(show_victory)
	session.session_started.connect(func() -> void: visible = false)


func show_victory() -> void:
	var state: GameState = _session.state()
	var data: GameData = _session.data
	var base: BaseState = state.base
	var safe: int = VictoryRules.safe_count(state, data)
	var reason: String = "%d de %d regiões com infecção baixa por %d dias seguidos." % [
			safe, data.world.regions.size(), data.world.safe_hold_days]
	var soldiers: int = base.soldiers.size() + ExpeditionQueries.soldiers_away(state)
	_summary = "\n".join(["Dia %d, %02d:00." % [state.day(), state.hour_of_day()], reason,
			"Sobreviventes: %d · soldados: %d · expedições enviadas: %d" % [base.population, soldiers,
			state.expeditions.size()]])
	_top.show_summary(state, reason, [[&"objective", "Regiões seguras", str(safe), "/ %d" % data.world.regions.size()],
			[&"people", "Sobreviventes", str(base.population), ""], [&"soldier", "Soldados", str(soldiers), ""],
			[&"clock", "Expedições", str(state.expeditions.size()), ""]])
	visible = true


func summary_text() -> String:
	return _summary
