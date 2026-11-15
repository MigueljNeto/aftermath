class_name ReportsTab
extends HBoxContainer
## Aba Relatórios: histórico das expedições encerradas, com o resumo e o diário
## completo (o mesmo conteúdo do ReportDialog).

var _session: GameSession
var _selected: int = -1
var _list: ItemList
var _empty: Label
var _title: Label
var _summary: Label
var _diary_title: Label
var _diary: Label


func _ready() -> void:
	name = "Relatórios"
	add_theme_constant_override("separation", 12)
	_list = OpsUi.item_list()
	_list.item_selected.connect(func(i: int) -> void:
		_selected = _list.get_item_metadata(i)
		_show_detail())
	add_child(_list)
	var box: VBoxContainer = OpsUi.detail_column(self)
	_empty = ModalFrame.label("Nenhuma expedição voltou ainda. Os relatórios aparecem aqui quando uma expedição termina.",
			0, Fmt.COLOR_MUTED)
	_title = ModalFrame.label("", 20, Color.WHITE, false)
	_summary = ModalFrame.label("")
	_diary_title = ModalFrame.label("Diário", 15, Color.WHITE, false)
	_diary = ModalFrame.label("", 12, Fmt.COLOR_MUTED)
	for node: Control in [_empty, _title, _summary, _diary_title, _diary]:
		box.add_child(node)


func setup(session: GameSession) -> void:
	_session = session


func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	_list.clear()
	for e: ExpeditionState in ExpeditionQueries.finished(_session.state()):
		var r: ExpeditionReport = e.report
		var lost: bool = e.phase == ExpeditionState.Phase.LOST
		var end_hour: int = r.finished_hour if r.finished_hour >= 0 else r.launched_hour
		var text: String = "%s · dia %d · %s" % [ExpeditionText.title(e), end_hour / 24 + 1,
				"perdida" if lost else "%d morto(s)" % r.deaths]
		var i: int = _list.add_item(text)
		_list.set_item_metadata(i, e.id)
		if lost:
			_list.set_item_custom_fg_color(i, Fmt.COLOR_BAD)
	var picked: Variant = OpsUi.reselect(_list, _selected)
	_selected = picked if picked != null else -1
	_show_detail()


func select(expedition_id: int) -> void:
	_selected = expedition_id
	refresh()


func selected() -> int:
	return _selected


func list() -> ItemList:
	return _list


func summary_text() -> String:
	return _summary.text


func diary_text() -> String:
	return _diary.text


func _show_detail() -> void:
	var e: ExpeditionState = ExpeditionQueries.expedition(_session.state(), _selected)
	if e != null and e.is_active():
		e = null
	_empty.visible = e == null
	for node: Control in [_title, _summary, _diary_title, _diary]:
		node.visible = e != null
	if e == null:
		return
	var lost: bool = e.phase == ExpeditionState.Phase.LOST
	_title.text = "%s %s" % [ExpeditionText.title(e), "perdida" if lost else "voltou"]
	_title.add_theme_color_override("font_color", Fmt.COLOR_BAD if lost else Palette.TEXT_BRIGHT)
	_summary.text = "\n".join(ExpeditionText.report_summary(e, _session.data, _session.state().world))
	_diary.text = "\n".join(e.report.lines)
