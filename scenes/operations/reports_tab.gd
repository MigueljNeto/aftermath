class_name ReportsTab
extends HBoxContainer
## Aba Relatórios: histórico das expedições encerradas, com o resumo e o diário
## completo (o mesmo conteúdo do ReportDialog).

var _session: GameSession
var _selected: int = -1
var _list: ItemList
var _empty: CenterContainer
var _detail: Control
var _title: Label
var _view: ReportView


func _ready() -> void:
	name = "Relatórios"
	add_theme_constant_override("separation", 12)
	_list = OpsUi.item_list()
	_list.item_selected.connect(func(i: int) -> void:
		_selected = _list.get_item_metadata(i)
		_show_detail())
	add_child(_list)
	var box: VBoxContainer = OpsUi.detail_column(self)
	_detail = box.get_parent()
	_empty = OpsUi.empty_state(&"info", "Nenhum relatório",
			"Quando uma expedição volta ou se perde, o relatório dela fica guardado aqui, com o resumo e o diário completo.")
	add_child(_empty)
	_title = OpsUi.label("", &"TitleLabel")
	_title.uppercase = true
	_view = ReportView.new()
	box.add_child(_title)
	box.add_child(_view)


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
	return _view.summary_text()


func diary_text() -> String:
	return _view.diary_text()


func _show_detail() -> void:
	var e: ExpeditionState = ExpeditionQueries.expedition(_session.state(), _selected)
	if e != null and e.is_active():
		e = null
	_empty.visible = _list.item_count == 0
	_list.visible = not _empty.visible
	_detail.visible = not _empty.visible and e != null
	if e == null:
		return
	var lost: bool = e.phase == ExpeditionState.Phase.LOST
	_title.text = "%s %s" % [ExpeditionText.title(e), "perdida" if lost else "voltou"]
	_title.add_theme_color_override("font_color", Fmt.COLOR_BAD if lost else Palette.TEXT_BRIGHT)
	_view.show_report(e, _session.data, _session.state().world)
