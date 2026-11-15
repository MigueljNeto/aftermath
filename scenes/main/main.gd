extends Node
## Cena raiz. Cria a partida, liga as telas e o HUD à sessão, troca entre as
## telas (Base, Mapa global e Central de Operações) e trata os atalhos globais.
## Opções de linha de comando: ver CommandLineOptions.

const MIN_WINDOW_SIZE := Vector2i(1200, 720)
const SCREENSHOT_FRAMES: int = 10

var _screen: StringName = ScreenTabs.BASE

@onready var _session: GameSession = $GameSession
@onready var _base_screen: BaseScreen = $BaseScreen
@onready var _map_screen: WorldMapScreen = $WorldMapScreen
@onready var _resource_bar: ResourceBar = %ResourceBar
@onready var _screen_tabs: ScreenTabs = %ScreenTabs
@onready var _time_panel: TimePanel = %TimePanel
@onready var _facility_panel: FacilityPanel = %FacilityPanel
@onready var _world_panel: WorldPanel = %WorldPanel
@onready var _event_feed: EventFeed = %EventFeed
@onready var _report_dialog: ReportDialog = %ReportDialog
@onready var _planner: ExpeditionPlanner = %ExpeditionPlanner
@onready var _decision_dialog: DecisionDialog = %DecisionDialog
@onready var _operations: OperationsScreen = %OperationsScreen
@onready var _defeat: DefeatDialog = %DefeatDialog


func _ready() -> void:
	get_window().min_size = MIN_WINDOW_SIZE
	($Background/Fill as ColorRect).color = Palette.BG_DEEP
	var options := CommandLineOptions.parse(OS.get_cmdline_user_args())
	_session.start_new_game(GameData.load_default(), options.seed_value)
	_base_screen.setup(_session)
	_map_screen.setup(_session)
	_resource_bar.setup(_session)
	_time_panel.setup(_session)
	_facility_panel.setup(_session)
	_world_panel.setup(_session)
	_event_feed.setup(_session)
	_report_dialog.setup(_session)
	_planner.setup(_session)
	_decision_dialog.setup(_session)
	_operations.setup(_session)
	_defeat.setup(_session)
	_defeat.new_game_requested.connect(func() -> void:
		_session.start_new_game(_session.data, randi())
		show_screen(ScreenTabs.BASE))
	_operations.map_requested.connect(func(id: int) -> void:
		show_screen(ScreenTabs.MAP)
		_map_screen.select(&"expedition", StringName(str(id))))
	_world_panel.expedition_requested.connect(_planner.open)
	_planner.launched.connect(func(id: int) -> void:
		show_screen(ScreenTabs.MAP)
		_map_screen.select(&"expedition", StringName(str(id))))
	_base_screen.facility_selected.connect(_facility_panel.show_facility)
	_facility_panel.closed.connect(func() -> void: _base_screen.select(&""))
	_map_screen.selected.connect(_world_panel.show_selection)
	_world_panel.closed.connect(func() -> void: _map_screen.select(&"", &""))
	_screen_tabs.screen_requested.connect(show_screen)
	_prepare(options)
	if options.screenshot != "":
		_take_screenshot(options.screenshot)


## Mostra a tela pedida (ScreenTabs.BASE, MAP ou OPS) e fecha os painéis das outras.
func show_screen(screen: StringName) -> void:
	_screen = screen
	var on_map: bool = screen == ScreenTabs.MAP
	var on_base: bool = screen == ScreenTabs.BASE
	var on_ops: bool = screen == ScreenTabs.OPS
	_base_screen.visible = on_base
	_map_screen.visible = on_map
	_operations.visible = on_ops
	_event_feed.visible = not on_ops # a aba Acontecimentos mostra o registro completo
	(_map_screen.get_node("Camera") as Camera2D).enabled = on_map
	(_base_screen.get_node("Camera") as Camera2D).enabled = on_base
	if not on_base:
		_base_screen.select(&"")
	if not on_map:
		_map_screen.select(&"", &"")
	_screen_tabs.mark(screen)


func current_screen() -> StringName:
	return _screen


## Ordens e simulação antes de mostrar (validação automatizada).
func _prepare(options: CommandLineOptions) -> void:
	for id: StringName in options.levels:
		var f: FacilityState = _session.state().base.facility(id)
		if f == null:
			push_warning("--level %s: instalação inexistente" % id)
		else:
			f.level = options.levels[id]
	if not options.levels.is_empty():
		_session.changed.emit()
	for id: StringName in options.upgrades:
		_report(_session.apply(UpgradeFacilityCommand.new(id)), "--upgrade %s" % id)
	if options.recruit:
		_report(_session.apply(RecruitCommand.new()), "--recruit")
	var data: GameData = _session.data
	for id: StringName in options.explore:
		if not DiscoveryRules.explore_location(id, data.world, _session.state().world):
			push_warning("--explore %s: local inexistente ou já conhecido" % id)
	if options.reveal_all:
		DiscoveryRules.reveal_all(data.world, _session.state().world)
	for id: StringName in options.launch:
		_report(_launch(id), "--launch %s" % id)
	for _i: int in options.hours:
		if options.choose >= 0:
			for e: ExpeditionState in ExpeditionQueries.pending(_session.state()):
				_report(_choose(e, options.choose), "--choose %d" % options.choose)
		_session.simulation.tick()
	_base_screen.day_night().snap() # sem transição depois de simular as horas
	if options.dismiss_reports:
		_session.changed.emit() # enfileira os relatórios das expedições que voltaram
		while _report_dialog.visible:
			_report_dialog.close_report()
	_session.set_speed(options.speed)
	show_screen(options.screen)
	if options.zoom != 1.0:
		_base_screen.zoom_at(options.zoom, get_viewport().get_visible_rect().size / 2.0)
	if options.ops_tab >= 0:
		_operations.show_tab(options.ops_tab as OperationsScreen.Tab)
	if options.select != &"":
		_base_screen.select(options.select)
	if options.select_map != &"":
		var kind: StringName = &"region" if data.world.region(options.select_map) != null else &"location"
		_map_screen.select(kind, options.select_map)
	if options.plan != &"":
		_planner.open(options.plan)


## Responde com a opção `index` (ou a próxima disponível) ao acontecimento pendente.
func _choose(e: ExpeditionState, index: int) -> String:
	var ev: EventDefinition = _session.data.event(e.pending_event)
	var idx: int = mini(index, ev.options.size() - 1)
	for _i: int in ev.options.size():
		if EventRunner.is_available(ev.options[idx], e):
			break
		idx = (idx + 1) % ev.options.size()
	return _session.apply(ChooseEventOptionCommand.new(e.id, idx))


## Envia uma expedição (Recolher) com os mais preparados e a sugestão de suprimentos,
## como a janela de planejamento faria sem mudanças.
func _launch(destination: StringName) -> String:
	_planner.open(destination)
	var reason: String = _planner.send()
	_planner.close()
	return reason


func _report(reason: String, option: String) -> void:
	if reason != "":
		push_warning("%s recusado: %s" % [option, reason])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("time_toggle_pause"):
		_session.toggle_pause()
	elif event.is_action_pressed("time_faster"):
		_session.faster()
	elif event.is_action_pressed("time_slower"):
		_session.slower()
	elif event.is_action_pressed("screen_toggle"):
		show_screen(ScreenTabs.next(_screen))
	elif event.is_action_pressed("ui_cancel"):
		_planner.close()
		_base_screen.select(&"")
		_map_screen.select(&"", &"")
	else:
		return
	get_viewport().set_input_as_handled()


func _take_screenshot(path: String) -> void:
	for _i: int in SCREENSHOT_FRAMES:
		await get_tree().process_frame
	var err: Error = get_viewport().get_texture().get_image().save_png(path)
	if err != OK:
		push_error("não foi possível salvar a captura em %s: %s" % [path, error_string(err)])
	get_tree().quit(0 if err == OK else 1)
