class_name VictoryDialog
extends Control
## Vitória: a zona segura foi estabelecida. Mostra o dia e um resumo, e oferece
## continuar jogando, nova partida e voltar ao menu principal.

signal new_game_requested
signal main_menu_requested

const WIDTH: float = 520.0

var _session: GameSession
var _summary: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_child(ModalFrame.label("Zona segura estabelecida", 22))
	_summary = ModalFrame.label("")
	content.add_child(_summary)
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
	for b: Button in [keep, again, main_menu]:
		content.add_child(b)
	visible = false


func setup(session: GameSession) -> void:
	_session = session
	session.won.connect(show_victory)
	session.session_started.connect(func() -> void: visible = false)


func show_victory() -> void:
	var state: GameState = _session.state()
	var data: GameData = _session.data
	var base: BaseState = state.base
	var lines: PackedStringArray = []
	lines.append("Dia %d, %02d:00." % [state.day(), state.hour_of_day()])
	lines.append("%d de %d regiões com infecção baixa por %d dias seguidos." % [
			VictoryRules.safe_count(state, data), data.world.regions.size(), data.world.safe_hold_days])
	lines.append("Sobreviventes: %d · soldados: %d · expedições enviadas: %d" % [base.population,
			base.soldiers.size() + ExpeditionQueries.soldiers_away(state), state.expeditions.size()])
	_summary.text = "\n".join(lines)
	visible = true


func summary_text() -> String:
	return _summary.text
