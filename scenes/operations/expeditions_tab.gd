class_name ExpeditionsTab
extends HBoxContainer
## Aba Expedições: as em andamento (primeiro as que esperam decisão) e as
## encerradas. Ações: ver no mapa, recuar e abrir o relatório.

signal map_requested(expedition_id: int)
signal report_requested(expedition_id: int)

var _session: GameSession
var _selected: int = -1
var _list: ItemList
var _empty: CenterContainer
var _detail: Control
var _title: Label
var _subtitle: Label
var _body: Label
var _map_button: Button
var _recall_button: Button
var _report_button: Button
var _reason: Label


func _ready() -> void:
	name = "Expedições"
	add_theme_constant_override("separation", 12)
	_list = OpsUi.item_list()
	_list.item_selected.connect(func(i: int) -> void:
		_selected = _list.get_item_metadata(i)
		_show_detail())
	add_child(_list)
	var box: VBoxContainer = OpsUi.detail_column(self)
	_detail = box.get_parent()
	_empty = OpsUi.empty_state(&"soldier", "Nenhuma expedição",
			"Escolha um local no mapa global e envie soldados pelo painel dele. " +
			"As expedições em andamento e os relatórios de volta aparecem aqui.")
	add_child(_empty)
	_title = ModalFrame.label("", 20, Color.WHITE, false)
	_subtitle = ModalFrame.label("", 0, Palette.AMBER)
	_subtitle.add_theme_font_override("font", UiTheme.bold())
	_body = ModalFrame.label("")
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_map_button = OpsUi.button("MapButton", "Ver no mapa")
	_map_button.pressed.connect(func() -> void: map_requested.emit(_selected))
	_recall_button = OpsUi.button("RecallButton", "Recuar")
	_recall_button.pressed.connect(recall)
	_report_button = OpsUi.button("ReportButton", "Ver relatório")
	_report_button.pressed.connect(func() -> void: report_requested.emit(_selected))
	for b: Button in [_map_button, _recall_button, _report_button]:
		actions.add_child(b)
	_reason = ModalFrame.label("", 0, Fmt.COLOR_BAD)
	for node: Control in [_title, _subtitle, _body, actions, _reason]:
		box.add_child(node)


func setup(session: GameSession) -> void:
	_session = session


## Expedições na ordem da lista: as que esperam decisão, as outras em andamento e as
## encerradas (mais recentes primeiro).
func ordered() -> Array[ExpeditionState]:
	var state: GameState = _session.state()
	var out: Array[ExpeditionState] = ExpeditionQueries.pending(state)
	for e: ExpeditionState in ExpeditionQueries.active(state):
		if not e in out:
			out.append(e)
	out.append_array(ExpeditionQueries.finished(state))
	return out


func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	var data: GameData = _session.data
	_list.clear()
	for e: ExpeditionState in ordered():
		var i: int = _list.add_item("%s · %s" % [ExpeditionText.title(e), _short_status(e, data)])
		_list.set_item_metadata(i, e.id)
		if e.pending_event != &"" or e.phase == ExpeditionState.Phase.LOST:
			_list.set_item_custom_fg_color(i, Fmt.COLOR_BAD)
		elif not e.is_active():
			_list.set_item_custom_fg_color(i, Fmt.COLOR_MUTED)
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


func detail_text() -> String:
	return _body.text


func recall() -> String:
	var why: String = _session.apply(RecallExpeditionCommand.new(_selected))
	refresh()
	return why


func _short_status(e: ExpeditionState, data: GameData) -> String:
	if e.pending_event != &"":
		return "esperando decisão"
	match e.phase:
		ExpeditionState.Phase.RETURNED:
			return "voltou"
		ExpeditionState.Phase.LOST:
			return "perdida"
		ExpeditionState.Phase.RETURNING:
			return "voltando · ≈ %d h" % ExpeditionQueries.remaining_hours(e, data)
	return "%d soldados · volta em ≈ %d h" % [e.members.size(), ExpeditionQueries.remaining_hours(e, data)]


func _show_detail() -> void:
	var e: ExpeditionState = ExpeditionQueries.expedition(_session.state(), _selected)
	_empty.visible = _list.item_count == 0
	_list.visible = not _empty.visible
	_detail.visible = not _empty.visible
	for node: Control in [_title, _subtitle, _body, _map_button, _recall_button, _report_button, _reason]:
		node.visible = e != null
	if e == null:
		return
	var data: GameData = _session.data
	var world: WorldState = _session.state().world
	_title.text = ExpeditionText.title(e)
	_subtitle.text = ExpeditionText.phase(e, data, world)
	var lines: PackedStringArray = ExpeditionText.status_lines(e, data, world)
	lines.insert(1, "Destino: %s" % ExpeditionText.destination_name(e, data, world))
	if e.is_active() and not e.report.lines.is_empty():
		lines.append("")
		lines.append("Últimos registros:")
		lines.append_array(e.report.lines.slice(maxi(0, e.report.lines.size() - 8)))
	_body.text = "\n".join(lines)
	_map_button.visible = e.is_active()
	_report_button.visible = not e.is_active()
	var recall_reason: String = _session.check(RecallExpeditionCommand.new(e.id))
	_recall_button.visible = e.is_active() and e.phase != ExpeditionState.Phase.RETURNING
	_recall_button.disabled = recall_reason != ""
	_reason.text = Fmt.sentence(recall_reason) if _recall_button.visible else ""
	_reason.visible = _reason.text != ""
