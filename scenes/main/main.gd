extends Node
## Cena raiz. Cria a partida, liga as telas e o HUD à sessão, troca entre as
## telas (Base, Mapa global e Central de Operações) e trata os atalhos globais.
## Salvar e carregar: menu de pausa (Esc ou botão Menu), F5/F9 (rápido),
## salvamento automático diário e ao fechar a janela.
## Tela inicial: aparece ao abrir o jogo sem opções; o menu de pausa e a janela de
## derrota voltam a ela.
## Opções de linha de comando: ver CommandLineOptions.

const MIN_WINDOW_SIZE := Vector2i(1200, 720)
const SCREENSHOT_FRAMES: int = 10

var _screen: StringName = ScreenTabs.BASE
## Abrir na tela inicial (sem opções de validação). Os testes desligam antes de
## adicionar a cena (Fixtures.main_scene).
var show_title: bool = true
## Partida nova com semente aleatória (sem opções de validação). Os testes desligam
## para a partida ser reproduzível.
var random_seed: bool = true

@onready var _session: GameSession = $GameSession
@onready var _base_screen: BaseScreen = $BaseScreen
@onready var _map_screen: WorldMapScreen = $WorldMapScreen
@onready var _top_bar: Control = %TopBar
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
@onready var _pause_menu: PauseMenu = %PauseMenu
@onready var _save_dialog: SaveDialog = %SaveDialog
@onready var _confirm: ConfirmDialog = %ConfirmDialog
var _party_launcher: PartyLauncher
var _contact_dialog: ContactDialog
var _battle_hud: BattleHud
var _post_dialog: PostDialog
var _post_screen: PostScreen
@onready var _notice: NoticeLabel = %NoticeLabel
@onready var _title: TitleScreen = %TitleScreen
## Nova partida começa com a introdução guiada (os testes a desligam).
@export var tutorial_enabled: bool = true
## Nova partida numa cidade procedural de semente aleatória (ADR-049); falso = mundo fixo.
@export var procedural_city: bool = true
var _goal := GoalPanel.new()
var _defense := DefenseBanner.new()
var _tutorial := TutorialPanel.new()
var _victory := VictoryDialog.new()


func _ready() -> void:
	get_window().min_size = MIN_WINDOW_SIZE
	($Background/Fill as ColorRect).color = Palette.BG_DEEP
	var options := CommandLineOptions.parse(OS.get_cmdline_user_args())
	var random: bool = random_seed and not options.validation
	_session.start_new_game(GameData.load_default(), randi() if random else options.seed_value)
	if options.city >= 0:
		_session.start_city_game(options.city, options.seed_value)
	if options.load_slot != "":
		var load_error: String = _session.load_game(options.load_slot)
		if load_error != "":
			push_warning("--load %s: %s" % [options.load_slot, load_error])
	_base_screen.setup(_session)
	_map_screen.setup(_session)
	_resource_bar.setup(_session)
	_time_panel.setup(_session)
	_facility_panel.setup(_session)
	_world_panel.setup(_session)
	_event_feed.setup(_session)
	_report_dialog.setup(_session)
	_planner.setup(_session)
	_party_launcher = PartyLauncher.new()
	_party_launcher.name = "PartyLauncher"
	_planner.add_sibling(_party_launcher)
	_party_launcher.setup(_session)
	_post_screen = PostScreen.create()
	_map_screen.add_sibling(_post_screen)
	_post_screen.setup(_session, _planner.get_parent())
	_post_screen.back_requested.connect(func() -> void: show_screen(ScreenTabs.MAP))
	_post_dialog = PostDialog.new()
	_post_dialog.name = "PostDialog"
	_planner.add_sibling(_post_dialog)
	_post_dialog.setup(_session)
	_battle_hud = BattleHud.new()
	_battle_hud.name = "BattleHud"
	_planner.add_sibling(_battle_hud)
	_contact_dialog = ContactDialog.new()
	_contact_dialog.name = "ContactDialog"
	_planner.add_sibling(_contact_dialog)
	_decision_dialog.setup(_session)
	_operations.setup(_session)
	_defeat.setup(_session)
	_defeat.new_game_requested.connect(_new_game)
	_defeat.load_requested.connect(func() -> void: _save_dialog.open(SaveDialog.Mode.LOAD, false))
	_defeat.main_menu_requested.connect(open_title)
	_goal.name = "GoalPanel"
	_top_bar.add_sibling(_goal)
	_goal.setup(_session)
	_victory.name = "VictoryDialog"
	_defeat.add_sibling(_victory)
	_victory.setup(_session)
	_defense.name = "DefenseBanner"
	_goal.add_sibling(_defense)
	_defense.setup(_session)
	_tutorial.name = "TutorialPanel"
	_goal.add_sibling(_tutorial)
	_tutorial.setup(_session, self)
	_victory.new_game_requested.connect(_new_game)
	_victory.main_menu_requested.connect(open_title)
	_title.setup(_session)
	_title.continue_requested.connect(func(slot: String) -> void:
		var reason: String = _session.load_game(slot)
		if reason != "":
			_notice.show_message("Não foi possível carregar: " + reason, true)
			_title.refresh()
		else:
			_after_load("Partida carregada"))
	_title.new_game_requested.connect(_new_game)
	_title.load_requested.connect(func() -> void: _save_dialog.open(SaveDialog.Mode.LOAD, false))
	_title.quit_requested.connect(func() -> void: get_tree().quit())
	_pause_menu.main_menu_requested.connect(func() -> void:
		_session.autosave()
		open_title())
	_pause_menu.setup(_session)
	_save_dialog.setup(_session, _confirm)
	_time_panel.menu_requested.connect(_pause_menu.open)
	_pause_menu.save_requested.connect(func() -> void: _save_dialog.open(SaveDialog.Mode.SAVE))
	_pause_menu.load_requested.connect(func() -> void: _save_dialog.open(SaveDialog.Mode.LOAD))
	_pause_menu.new_game_requested.connect(func() -> void:
		_confirm.ask("Nova partida?", "O progresso não salvo da partida atual será perdido.",
				"Nova partida", _new_game))
	_pause_menu.quit_requested.connect(quit_game)
	_save_dialog.loaded.connect(func(_slot: String) -> void: _after_load("Partida carregada"))
	_session.saved.connect(func(slot: String) -> void:
		_notice.show_message("Partida salva (%s)" % _slot_name(slot)))
	_session.save_failed.connect(func(_slot: String, reason: String) -> void:
		_notice.show_message("Falha ao salvar: " + reason, true))
	_operations.map_requested.connect(func(id: int) -> void:
		show_screen(ScreenTabs.MAP)
		_map_screen.select_and_focus(&"expedition", StringName(str(id))))
	_world_panel.expedition_requested.connect(_planner.open)
	_world_panel.party_requested.connect(_party_launcher.open)
	_world_panel.post_requested.connect(_post_dialog.open)
	_world_panel.post_view_requested.connect(open_post_screen)
	_world_panel.location_battle_requested.connect(func(id: StringName) -> void:
		if _session.check(EnterLocationCommand.new(id)) == "":
			_start_battle(BattleState.Enemy.LOCATION, -1, &"", id))
	_session.contact_required.connect(func() -> void: _contact_dialog.open(_session))
	_session.session_started.connect(func() -> void:
		_contact_dialog.visible = false
		_battle_hud.visible = false
		if _map_screen.battle_active():
			_map_screen.end_battle()
		_contact_dialog.open.call_deferred(_session))
	_contact_dialog.answered.connect(_on_contact_answered)
	_map_screen.battle_view().finished.connect(_battle_hud.show_result)
	_battle_hud.continue_requested.connect(_end_battle)
	_party_launcher.launched.connect(func() -> void:
		show_screen(ScreenTabs.MAP)
		_map_screen.select(&"party", &"party"))
	_planner.launched.connect(func(id: int) -> void:
		show_screen(ScreenTabs.MAP)
		_map_screen.select_and_focus(&"expedition", StringName(str(id))))
	_base_screen.facility_selected.connect(_facility_panel.show_facility)
	_facility_panel.closed.connect(func() -> void: _base_screen.select(&""))
	_map_screen.selected.connect(_world_panel.show_selection)
	_world_panel.closed.connect(func() -> void: _map_screen.select(&"", &""))
	_screen_tabs.screen_requested.connect(show_screen)
	_prepare(options)
	if options.save_slot != "":
		var save_error: String = _session.save_game(options.save_slot)
		if save_error != "":
			push_warning("--save %s: %s" % [options.save_slot, save_error])
	if options.menu or options.saves_mode != "":
		_pause_menu.open()
	if options.saves_mode != "":
		_save_dialog.open(SaveDialog.Mode.SAVE if options.saves_mode == "save" else SaveDialog.Mode.LOAD)
	match options.dialog:
		"victory":
			_victory.show_victory()
		"defeat":
			_defeat.show_defeat()
		"confirm":
			_confirm.ask("Apagar save?", "Slot 1 (Dia 2, 14:00) será apagado. Não dá para desfazer.", "Apagar",
					func() -> void: pass)
	# Depois das opções: as horas simuladas por --hours não geram saves automáticos, e
	# capturas de tela (validação) nunca gravam nos saves do jogador.
	_session.autosave_enabled = options.screenshot == ""
	if options.title or (show_title and not options.validation):
		open_title()
	if options.screenshot != "":
		_take_screenshot(options.screenshot)


func _notification(what: int) -> void:
	# Aprovado (S4): fechar a janela salva no rodízio automático. Na tela inicial não há
	# partida em jogo (a de fundo é nova ou já foi salva ao voltar ao menu).
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _session != null and not _title.visible:
		_session.autosave()


## Sai do jogo pelo menu, com o salvamento automático de quando se fecha a janela.
func quit_game() -> void:
	_session.autosave()
	get_tree().quit()


## Mostra a tela inicial (o tempo para; o HUD da partida some).
func open_title() -> void:
	_pause_menu.dismiss()
	_save_dialog.close()
	_confirm.close()
	_session.set_speed(0)
	_close_panels()
	_set_hud_visible(false)
	_title.open()


func _close_title() -> void:
	_title.close()
	_set_hud_visible(true)


func _set_hud_visible(on: bool) -> void:
	for node: Control in [_top_bar, _resource_bar, _screen_tabs, _time_panel]:
		node.visible = on
	_event_feed.visible = on and _screen != ScreenTabs.OPS
	_goal.visible = on and _screen != ScreenTabs.OPS
	_defense.set_hud_visible(on)


func _close_panels() -> void:
	_planner.close()
	_party_launcher.close()
	_base_screen.select(&"")
	_map_screen.select(&"", &"")


func _new_game() -> void:
	_pause_menu.dismiss()
	_close_title()
	var seed_value: int = randi() if random_seed else CommandLineOptions.DEFAULT_SEED
	if procedural_city:
		_session.start_city_game(randi() if random_seed else seed_value, seed_value)
	else:
		_session.start_new_game(GameData.load_default(), seed_value)
	if tutorial_enabled:
		_session.state().tutorial_step = 0
	show_screen(ScreenTabs.BASE)


func base_selected() -> StringName:
	return _base_screen.selected()


func hud_visible() -> bool:
	return _time_panel.visible


## O que a introdução destaca em cada passo (TutorialPanel).
func tutorial_targets(step_id: String) -> Array:
	match step_id:
		"barracks":
			return [_base_screen.view(&"barracks")]
		"recruit":
			return [_facility_panel.get_node("%RecruitButton")]
		"upgrade":
			return [_base_screen.view(&"farm"), _facility_panel.get_node("%UpgradeButton")]
		"time":
			return [_time_panel.get_node("%PauseButton")]
		"map":
			return [_screen_tabs.get_node("%MapButton")]
		"expedition":
			return [_world_panel.get_node("%ActionButton"), _planner.find_child("SendButton", true, false)]
		"ops":
			return [_screen_tabs.get_node("%OpsButton")]
	return []


## Depois de trocar a partida: fecha menu, tela inicial e painéis e avisa.
func _after_load(message: String) -> void:
	_close_title()
	_pause_menu.dismiss()
	_close_panels()
	_notice.show_message(message)


static func _slot_name(slot: String) -> String:
	match SaveCatalog.kind_of(slot):
		SaveCatalog.Kind.AUTO:
			return "automático"
		SaveCatalog.Kind.QUICK:
			return "rápido"
	return "slot " + slot.trim_prefix("manual_")


## Salvamento rápido (F5).
func quick_save() -> void:
	var reason: String = _session.save_game(SaveCatalog.QUICK_SLOT)
	if reason != "":
		_notice.show_message(reason, true)


## Carregamento rápido (F9), com confirmação.
func quick_load() -> void:
	if not _session.saves.entry(SaveCatalog.QUICK_SLOT).is_loadable():
		_notice.show_message("Não há salvamento rápido.", true)
		return
	_confirm.ask("Carregar o salvamento rápido?", "O progresso não salvo da partida atual será perdido.",
			"Carregar", func() -> void:
				var reason: String = _session.load_game(SaveCatalog.QUICK_SLOT)
				if reason != "":
					_notice.show_message("Não foi possível carregar: " + reason, true)
				else:
					_after_load("Salvamento rápido carregado"))


## Há uma janela do menu aberta (tela inicial, menu de pausa, saves ou confirmação)?
func menu_open() -> bool:
	return _title.visible or _pause_menu.visible or _save_dialog.visible or _confirm.visible


func title_open() -> bool:
	return _title.visible


## Esc: fecha o que estiver aberto, do mais alto para o mais baixo; sem nada aberto,
## abre o menu de pausa.
func _cancel() -> void:
	if _confirm.visible:
		_confirm.close()
	elif _save_dialog.visible:
		_save_dialog.close()
	elif _title.visible:
		pass # a tela inicial só fecha por uma das opções
	elif _pause_menu.visible:
		_pause_menu.close()
	elif _planner.visible:
		_planner.close()
	elif _party_launcher.visible:
		_party_launcher.close()
	elif _post_dialog.visible:
		_post_dialog.close()
	elif _post_screen.visible:
		show_screen(ScreenTabs.MAP)
	elif _report_dialog.visible:
		_report_dialog.close_report()
	elif _base_screen.selected() != &"" or _map_screen.selected_kind() != &"":
		_base_screen.select(&"")
		_map_screen.select(&"", &"")
	else:
		_pause_menu.open()


## Mostra a tela pedida (ScreenTabs.BASE, MAP ou OPS) e fecha os painéis das outras.
func show_screen(screen: StringName) -> void:
	if _session.battle != null and screen != ScreenTabs.MAP:
		return # a batalha fica no mapa até terminar
	_post_screen.close()
	_screen = screen
	var on_map: bool = screen == ScreenTabs.MAP
	var on_base: bool = screen == ScreenTabs.BASE
	var on_ops: bool = screen == ScreenTabs.OPS
	_base_screen.visible = on_base
	_map_screen.visible = on_map
	_operations.visible = on_ops
	_event_feed.visible = not on_ops # a aba Acontecimentos mostra o registro completo
	_goal.visible = not on_ops and _resource_bar.visible # cobriria as abas da Central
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
	for id: StringName in options.heroes:
		if not HeroRules.join(_session.state(), data, id):
			push_warning("--hero %s: herói inexistente ou já na base" % id)
	for id: StringName in options.explore:
		if not DiscoveryRules.explore_location(id, data.world, _session.state().world):
			push_warning("--explore %s: local inexistente ou já conhecido" % id)
	if options.reveal_all:
		DiscoveryRules.reveal_all(data.world, _session.state().world)
	for id: StringName in options.launch:
		_report(_launch(id), "--launch %s" % id)
	if options.party != &"":
		_report(_launch_party(options.party), "--party %s" % options.party)
	if options.attack != "":
		_start_attack(options.attack)
	for _i: int in options.hours:
		if options.choose >= 0:
			for e: ExpeditionState in ExpeditionQueries.pending(_session.state()):
				_report(_choose(e, options.choose), "--choose %d" % options.choose)
		_session.simulation.tick()
	_base_screen.day_night().snap() # sem transição depois de simular as horas
	if options.attack != "":
		_base_screen.battle().sync()
		_base_screen.battle().settle()
	_session.changed.emit() # abre decisões e relatórios como no jogo, depois das horas simuladas
	if options.dismiss_reports:
		while _report_dialog.visible:
			_report_dialog.close_report()
	_session.set_speed(options.speed)
	show_screen(options.screen)
	if options.tutorial > 0:
		_session.state().tutorial_step = mini(options.tutorial, TutorialPanel.STEPS.size()) - 1
	if options.zoom != 1.0:
		_base_screen.zoom_at(options.zoom, get_viewport().get_visible_rect().size / 2.0)
		if options.screen == ScreenTabs.MAP:
			_map_screen.zoom_to(options.zoom)
	if options.ops_tab >= 0:
		_operations.show_tab(options.ops_tab as OperationsScreen.Tab)
	if options.select != &"":
		_base_screen.select(options.select)
	if options.select_map != &"":
		var kind: StringName = &"region" if data.world.region(options.select_map) != null else &"location"
		_map_screen.select_and_focus(kind, options.select_map)
	if options.plan != &"":
		_planner.open(options.plan)
	if options.party != &"" and _session.state().party != null:
		_map_screen.select_and_focus(&"party", &"party")
		if options.battle_seconds >= 0.0 and not options.occupy:
			_capture_battle(options.battle_seconds)
		elif options.occupy:
			var party: PartyState = _session.state().party
			party.cleared_location = options.party
			var ids: Array[int] = []
			for soldier: SoldierState in party.members.slice(0, 3):
				ids.append(soldier.id)
			_report(_session.apply(OccupyLocationCommand.new(options.party, ids, ResourceBag.new())), "--occupy")
			var post: PostState = PostRules.post_at(_session.state(), options.party)
			if post != null:
				post.civilians = 8
			_map_screen.select_and_focus(&"location", options.party)
			if options.post_view and post != null:
				post.level = 3
				open_post_screen.call_deferred(options.party)
			if options.battle_seconds >= 0.0 and post != null:
				_capture_battle(options.battle_seconds, options.party)
		elif options.enter_seconds >= 0.0:
			var reason: String = _session.check(EnterLocationCommand.new(options.party))
			_report(reason, "--enter")
			if reason == "":
				_start_battle(BattleState.Enemy.LOCATION, -1, &"", options.party)
				_run_capture_battle(options.enter_seconds)


func _capture_battle(seconds: float, post_id: StringName = &"") -> void:
	var state: GameState = _session.state()
	var h := HordeState.new()
	h.id = state.next_horde_id
	state.next_horde_id += 1
	h.count = 120.0
	h.target = 120.0
	h.path = [_session.data.world.home_location]
	h.origin_region = _session.data.world.location(_session.data.world.home_location).region_id
	h.target_post = post_id
	state.hordes.append(h)
	_start_battle(BattleState.Enemy.HORDE, h.id, &"", &"", post_id)
	_run_capture_battle(seconds)


func _run_capture_battle(seconds: float) -> void:
	for _i: int in roundi(seconds / BattleState.STEP):
		BattleRules.step(_session.battle, _session.data)
	_map_screen.battle_view().paused = true
	if _session.battle.is_over():
		_battle_hud.show_result()


func _on_contact_answered(fight: bool) -> void:
	var p: PartyState = _session.state().party
	if p == null:
		return
	var horde: bool = p.contact_kind == &"horde" or p.contact_kind == &"post_horde"
	var defend: bool = p.contact_kind == &"post_horde" or p.contact_kind == &"post_raid"
	var enemy: BattleState.Enemy = BattleState.Enemy.HORDE if horde else BattleState.Enemy.REBELS
	if p.contact_kind == &"pack":
		enemy = BattleState.Enemy.PACK
	var enemy_id: int = p.contact_id
	var region_id: StringName = &"" if defend else p.contact_region
	var post_id: StringName = p.contact_region if defend else &""
	_report(_session.apply(ResolveContactCommand.new(fight)), "contato")
	if fight:
		_start_battle(enemy, enemy_id, region_id, &"", post_id)


func _start_battle(enemy: BattleState.Enemy, horde_id: int, region_id: StringName, location_id: StringName = &"",
		post_id: StringName = &"") -> void:
	_close_panels()
	show_screen(ScreenTabs.MAP)
	var b: BattleState = _session.start_battle(enemy, horde_id, region_id, location_id, post_id)
	_map_screen.start_battle(b)
	_battle_hud.begin(_session, _map_screen.battle_view())


func _end_battle() -> void:
	_report(_session.finish_battle(), "fim da batalha")
	_battle_hud.visible = false
	_map_screen.end_battle()
	if _session.state().party != null:
		_map_screen.select_and_focus(&"party", &"party")


## Mostra a cena do posto no lugar do mapa (a aba Mapa continua marcada).
func open_post_screen(location_id: StringName) -> void:
	if PostRules.post_at(_session.state(), location_id) == null:
		return
	_close_panels()
	_map_screen.visible = false
	(_map_screen.get_node("Camera") as Camera2D).enabled = false
	_post_screen.open(location_id)


## Sai com o grupo do herói (padrões da janela) e manda andar até o local.
func _launch_party(destination: StringName) -> String:
	var heroes: Array[StringName] = _session.state().base.heroes
	if heroes.is_empty():
		return "nenhum herói na base (use --hero)"
	var loc: LocationDefinition = _session.data.world.location(destination)
	if loc == null:
		return "local inexistente"
	_party_launcher.open(heroes[0])
	var reason: String = _party_launcher.send()
	_party_launcher.close()
	if reason != "":
		return reason
	return _session.apply(MovePartyCommand.new(loc.position))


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
	if event.is_action_pressed("ui_cancel"):
		_cancel()
		get_viewport().set_input_as_handled()
		return
	if menu_open():
		return # com o menu aberto, os atalhos do jogo ficam parados
	if event.is_action_pressed("quick_save"):
		quick_save()
	elif event.is_action_pressed("quick_load"):
		quick_load()
	elif event.is_action_pressed("time_toggle_pause"):
		_session.toggle_pause()
	elif event.is_action_pressed("time_faster"):
		_session.faster()
	elif event.is_action_pressed("time_slower"):
		_session.slower()
	elif event.is_action_pressed("screen_toggle"):
		show_screen(ScreenTabs.next(_screen))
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


## --attack: horda e/ou incursão já atacando a base (validação visual do combate).
func _start_attack(who: String) -> void:
	var state: GameState = _session.state()
	var data: GameData = _session.data
	if who != "raid":
		var h: HordeState = HordeRules.form_toward(state, data, &"hospital", &"")
		if h != null:
			h.count = h.target
			h.position_index = h.path.size() - 1
			h.phase = HordeState.Phase.ATTACKING
	if who != "horde":
		state.rebels_awake_hour = state.hour
		var r: RaidState = RebelRules.launch(state, data, 20)
		if r != null:
			r.position_index = r.path.size() - 1
			r.phase = RaidState.Phase.ATTACKING
	_session.changed.emit()
