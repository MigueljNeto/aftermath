class_name OperationsScreen
extends Control
## Central de Operações (Fase 4b-2): tela cheia abaixo da barra superior, com as
## abas Expedições, Soldados, Relatórios, Acontecimentos e Recursos. Só lê o
## estado e envia comandos existentes (Recuar). O tempo continua correndo; a aba
## visível é atualizada uma vez por quadro quando o estado muda.

## O jogador pediu para ver a expedição no mapa global.
signal map_requested(expedition_id: int)

enum Tab { EXPEDITIONS, SOLDIERS, REPORTS, LOG, RESEARCH, RESOURCES }

const TOP: float = 80.0
const MARGIN: float = 8.0

var _session: GameSession
var _dirty: bool = true
var _tabs: TabContainer
var expeditions: ExpeditionsTab
var soldiers: SoldiersTab
var reports: ReportsTab
var log_tab: LogTab
var research: ResearchTab
var resources: ResourcesTab


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_top = TOP
	offset_left = MARGIN
	offset_right = -MARGIN
	offset_bottom = -MARGIN
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)
	_tabs = TabContainer.new()
	_tabs.name = "Tabs"
	_tabs.focus_mode = Control.FOCUS_NONE
	margin.add_child(_tabs)
	expeditions = ExpeditionsTab.new()
	soldiers = SoldiersTab.new()
	reports = ReportsTab.new()
	log_tab = LogTab.new()
	research = ResearchTab.new()
	resources = ResourcesTab.new()
	for tab: Control in [expeditions, soldiers, reports, log_tab, research, resources]:
		_tabs.add_child(tab)
	_tabs.tab_changed.connect(func(_i: int) -> void: refresh())
	expeditions.map_requested.connect(func(id: int) -> void: map_requested.emit(id))
	expeditions.report_requested.connect(show_report)
	visibility_changed.connect(func() -> void:
		if visible:
			refresh())


func setup(session: GameSession) -> void:
	_session = session
	for tab: Node in _tabs.get_children():
		tab.call(&"setup", session)
	session.changed.connect(func() -> void: _dirty = true)
	session.session_started.connect(func() -> void: _dirty = true)
	refresh()


func _process(_delta: float) -> void:
	if _dirty and is_visible_in_tree():
		refresh()


## Atualiza a aba visível.
func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	_dirty = false
	_tabs.get_current_tab_control().call(&"refresh")


func current_tab() -> Tab:
	return _tabs.current_tab as Tab


func show_tab(tab: Tab) -> void:
	_tabs.current_tab = tab
	refresh()


## Abre o relatório da expedição na aba Relatórios.
func show_report(expedition_id: int) -> void:
	_tabs.current_tab = Tab.REPORTS
	reports.select(expedition_id)


func tab_titles() -> PackedStringArray:
	var out: PackedStringArray = []
	for i: int in _tabs.get_tab_count():
		out.append(_tabs.get_tab_title(i))
	return out
