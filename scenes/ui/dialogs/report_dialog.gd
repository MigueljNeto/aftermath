class_name ReportDialog
extends Control
## Relatório simples de uma expedição que terminou (voltou ou foi perdida), Fase 4b-1.
## Abre quando a expedição termina; não pausa o tempo. Com várias, uma de cada vez.
## O histórico completo dos relatórios fica na aba Relatórios da Central de Operações.
## Fechar marca o relatório como visto (ExpeditionState.report_seen, salvo com a
## partida): um relatório não visto reaparece depois de carregar (J1).

const WIDTH: float = 600.0

var _session: GameSession
## Expedições encerradas, ainda não vistas, esperando a vez (a aberta não fica aqui).
var _queue: Array[int] = []
var _expedition_id: int = -1
var _content: VBoxContainer
var _title: Label
var _summary: Label
var _diary: Label


func _ready() -> void:
	_content = ModalFrame.build(self, WIDTH)
	var header := HBoxContainer.new()
	_title = ModalFrame.label("", 22, Color.WHITE, false)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "Fechar"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_report)
	header.add_child(_title)
	header.add_child(close)
	_summary = ModalFrame.label("")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 200)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_diary = ModalFrame.label("", 12, Fmt.COLOR_MUTED)
	_diary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_diary)
	for node: Control in [header, _summary, HSeparator.new(), ModalFrame.label("Diário", 14), scroll]:
		_content.add_child(node)
	visible = false


func setup(session: GameSession) -> void:
	_session = session
	session.session_started.connect(_reset)
	session.changed.connect(_check)
	_reset()


## Expedição cujo relatório está aberto (-1 = nenhum).
func expedition_id() -> int:
	return _expedition_id


func summary_text() -> String:
	return _summary.text


func close_report() -> void:
	var e: ExpeditionState = ExpeditionQueries.expedition(_session.state(), _expedition_id) \
			if _expedition_id >= 0 and _session.simulation != null else null
	if e != null:
		e.report_seen = true
	_expedition_id = -1
	visible = false
	_show_next()


func _reset() -> void:
	_queue.clear()
	_expedition_id = -1
	visible = false
	_check()


func _check() -> void:
	if _session.simulation == null:
		return
	for e: ExpeditionState in _session.state().expeditions:
		if not e.is_active() and not e.report_seen and e.id != _expedition_id and not e.id in _queue:
			_queue.append(e.id)
	if not visible:
		_show_next()


func _show_next() -> void:
	if _queue.is_empty():
		return
	var next_id: int = _queue.pop_front()
	var e: ExpeditionState = ExpeditionQueries.expedition(_session.state(), next_id)
	var data: GameData = _session.data
	var world: WorldState = _session.state().world
	_expedition_id = e.id
	var lost: bool = e.phase == ExpeditionState.Phase.LOST
	_title.text = "%s %s" % [ExpeditionText.title(e), "perdida" if lost else "voltou"]
	_title.add_theme_color_override("font_color", Fmt.COLOR_BAD if lost else Palette.TEXT_BRIGHT)
	_summary.text = "\n".join(ExpeditionText.report_summary(e, data, world))
	_diary.text = "\n".join(e.report.lines)
	visible = true
