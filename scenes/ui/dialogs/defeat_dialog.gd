class_name DefeatDialog
extends Control
## Fim de jogo (Q9): a base caiu. Mostra o dia e um resumo, e oferece nova partida.

signal new_game_requested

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
	content.add_child(again)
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
