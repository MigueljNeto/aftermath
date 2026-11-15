extends GdUnitTestSuite
## Fase 4b-2: Central de Operações (abas Expedições, Soldados, Relatórios,
## Acontecimentos e Recursos), dentro da cena principal.

var _main: Node
var _session: GameSession
var _ops: OperationsScreen
var _decision: DecisionDialog


func before_test() -> void:
	var scene: PackedScene = load("res://scenes/main/main.tscn")
	_main = auto_free(scene.instantiate())
	add_child(_main)
	_session = _main.get_node("GameSession")
	_session.data = Fixtures.data_without_travel_events()
	_session.use_state(GameState.new_game(_session.data, 1))
	_ops = _main.get_node("%OperationsScreen")
	_decision = _main.get_node("%DecisionDialog")
	_main.call(&"show_screen", ScreenTabs.OPS)


func _launch(destination: StringName = &"avenue_fuel_station") -> ExpeditionState:
	var planner: ExpeditionPlanner = _main.get_node("%ExpeditionPlanner")
	planner.open(destination)
	assert_str(planner.send()).is_empty()
	_main.call(&"show_screen", ScreenTabs.OPS)
	return _session.state().expeditions[-1]


func _run_until(condition: Callable, limit: int = 300) -> void:
	for _i: int in limit:
		if condition.call():
			return
		_session.simulation.tick()


func _finish(e: ExpeditionState) -> void:
	_run_until(func() -> bool:
		if e.pending_event != &"":
			_decision.choose(0)
		return not e.is_active())


func test_cinco_abas_na_ordem() -> void:
	assert_array(Array(_ops.tab_titles())).is_equal(["Expedições", "Soldados", "Relatórios", "Acontecimentos", "Pesquisa", "Recursos"])
	assert_bool(_ops.visible).is_true()
	assert_int(_ops.current_tab()).is_equal(OperationsScreen.Tab.EXPEDITIONS)


func test_botao_operacoes_abre_a_central() -> void:
	_main.call(&"show_screen", ScreenTabs.BASE)
	assert_bool(_ops.visible).is_false()
	var tabs: ScreenTabs = _main.get_node("%ScreenTabs")
	(tabs.get_node("%OpsButton") as Button).pressed.emit()
	assert_bool(_ops.visible).is_true()
	assert_bool((tabs.get_node("%OpsButton") as Button).button_pressed).is_true()
	assert_bool((tabs.get_node("%BaseButton") as Button).button_pressed).is_false()


func test_expedicoes_vazia_e_depois_com_a_enviada() -> void:
	_ops.refresh()
	assert_int(_ops.expeditions.list().item_count).is_equal(0)
	var e: ExpeditionState = _launch()
	_ops.refresh()
	assert_array(Array(OpsUi.texts(_ops.expeditions.list()))).is_equal(["Expedição 1 · 5 soldados · volta em ≈ 20 h"])
	assert_int(_ops.expeditions.selected()).is_equal(e.id)
	assert_str(_ops.expeditions.detail_text()).contains("Volta em ≈ 20 h")
	assert_str(_ops.expeditions.detail_text()).contains("Destino: Posto de combustível da avenida")


func test_esperando_decisao_vem_primeiro() -> void:
	_launch(&"avenue_fuel_station")
	var second: ExpeditionState = _launch(&"avenue_fuel_station")
	second.pending_event = &"l4_fuel_station"
	_ops.refresh()
	var texts: PackedStringArray = OpsUi.texts(_ops.expeditions.list())
	assert_str(texts[0]).is_equal("Expedição 2 · esperando decisão")
	assert_str(texts[1]).starts_with("Expedição 1 ·")
	second.pending_event = &""


func test_recuar_pela_lista() -> void:
	var e: ExpeditionState = _launch()
	_session.simulation.tick()
	_ops.refresh()
	var recall: Button = _ops.expeditions.find_child("RecallButton", true, false)
	assert_bool(recall.visible).is_true()
	assert_bool(recall.disabled).is_false()
	recall.pressed.emit()
	assert_int(e.phase).is_equal(ExpeditionState.Phase.RETURNING)
	assert_bool(recall.visible).is_false()
	assert_str(OpsUi.texts(_ops.expeditions.list())[0]).starts_with("Expedição 1 · voltando")


func test_ver_no_mapa_troca_de_tela_e_seleciona() -> void:
	var e: ExpeditionState = _launch()
	_ops.refresh()
	(_ops.expeditions.find_child("MapButton", true, false) as Button).pressed.emit()
	var screen: StringName = _main.call(&"current_screen")
	assert_str(String(screen)).is_equal("map")
	assert_bool(_ops.visible).is_false()
	var panel: WorldPanel = _main.get_node("%WorldPanel")
	assert_bool(panel.visible).is_true()
	assert_str((panel.get_node("%Title") as Label).text).is_equal("Expedição %d" % e.id)


func test_encerrada_abre_o_relatorio_na_aba_relatorios() -> void:
	var e: ExpeditionState = _launch()
	_finish(e)
	(_main.get_node("%ReportDialog") as ReportDialog).close_report()
	_ops.refresh()
	assert_str(OpsUi.texts(_ops.expeditions.list())[0]).is_equal("Expedição 1 · voltou")
	var report_button: Button = _ops.expeditions.find_child("ReportButton", true, false)
	assert_bool(report_button.visible).is_true()
	assert_bool((_ops.expeditions.find_child("RecallButton", true, false) as Button).visible).is_false()
	report_button.pressed.emit()
	assert_int(_ops.current_tab()).is_equal(OperationsScreen.Tab.REPORTS)
	assert_int(_ops.reports.selected()).is_equal(e.id)
	assert_str(_ops.reports.summary_text()).contains("Soldados: 5 de 5 voltaram · 0 morreram")
	assert_str(_ops.reports.diary_text()).contains("Retorno à base")


func test_relatorios_guardam_o_historico_mais_recente_primeiro() -> void:
	var a: ExpeditionState = _launch()
	_finish(a)
	var b: ExpeditionState = _launch()
	_finish(b)
	_ops.show_tab(OperationsScreen.Tab.REPORTS)
	var texts: PackedStringArray = OpsUi.texts(_ops.reports.list())
	assert_int(texts.size()).is_equal(2)
	assert_str(texts[0]).starts_with("Expedição 2 · dia ")
	assert_str(texts[1]).starts_with("Expedição 1 · dia ")
	assert_int(_ops.reports.selected()).is_equal(b.id)
	_ops.reports.list().item_selected.emit(1)
	assert_int(_ops.reports.selected()).is_equal(a.id)


func test_relatorio_mostra_quantidades_inteiras() -> void:
	var e: ExpeditionState = _launch()
	_finish(e)
	e.report.delivered = ResourceBag.of(0.3, 12.7, 0, 0, 0)
	_ops.show_report(e.id)
	assert_str(_ops.reports.summary_text()).contains("Entrou no estoque: <1 alimentos, 12 materiais")


func test_soldados_mostra_todos_e_onde_estao() -> void:
	var e: ExpeditionState = _launch()
	_ops.show_tab(OperationsScreen.Tab.SOLDIERS)
	var rows: Array[Dictionary] = _ops.soldiers.rows()
	assert_int(rows.size()).is_equal(24)
	var away: int = 0
	for row: Dictionary in rows:
		if row["place"] == "Expedição %d" % e.id:
			away += 1
	assert_int(away).is_equal(5)
	var first: TreeItem = _ops.soldiers.table().get_root().get_child(0)
	assert_str(first.get_text(SoldiersTab.Column.SOLDIER)).is_equal("Soldado 1")
	var s: SoldierState = rows[0]["soldier"]
	var expected: String = ("%.2f" % ExpeditionCombat.efficiency(s.training, s.equipment, true, _session.data.balance)).replace(".", ",")
	assert_str(first.get_text(SoldiersTab.Column.EFFICIENCY)).is_equal(expected)


func test_soldados_mostra_a_fila_de_recrutamento() -> void:
	_ops.show_tab(OperationsScreen.Tab.SOLDIERS)
	assert_str("\n".join(_ops.soldiers.recruit_lines())).contains("Nenhum lote em formação")
	assert_str(_session.apply(RecruitCommand.new())).is_empty()
	var lines: String = "\n".join(_ops.soldiers.recruit_lines())
	var order: RecruitOrder = _session.state().base.recruit_queue[0]
	assert_str(lines).contains("Lote 1: %d recruta(s) · prontos em %d h" % [order.soldiers, order.hours_left])


func test_acontecimentos_do_mais_novo_e_filtro_de_ruins() -> void:
	var log: GameLog = _session.state().events
	log.add(10, "Primeiro", false)
	log.add(11, "Ruim", true)
	log.add(12, "Último", false)
	_ops.show_tab(OperationsScreen.Tab.LOG)
	var texts: PackedStringArray = OpsUi.texts(_ops.log_tab.list())
	assert_str(texts[0]).is_equal("Dia 1 12:00 · Último")
	assert_str(texts[2]).is_equal("Dia 1 10:00 · Primeiro")
	_ops.log_tab.set_only_bad(true)
	assert_array(Array(OpsUi.texts(_ops.log_tab.list()))).is_equal(["Dia 1 11:00 · Ruim"])


func test_recursos_batem_com_o_saldo_diario() -> void:
	_ops.show_tab(OperationsScreen.Tab.RESOURCES)
	var base: BaseState = _session.state().base
	var balance: DailyBalance = BaseQueries.daily_balance(base, _session.data)
	var row: PackedStringArray = _ops.resources.row_texts(ResourceType.Kind.FOOD)
	assert_str(row[ResourcesTab.Column.RESOURCE]).is_equal("Alimentos")
	assert_str(row[ResourcesTab.Column.STOCK]).is_equal("%s / %s" % [Fmt.amount(base.stock.amount(ResourceType.Kind.FOOD)),
			Fmt.amount(BaseQueries.storage_capacity(base, _session.data))])
	assert_str(row[ResourcesTab.Column.PRODUCTION]).is_equal(Fmt.signed(balance.production.amount(ResourceType.Kind.FOOD)))
	assert_str(row[ResourcesTab.Column.NET]).is_equal(Fmt.signed(balance.net().amount(ResourceType.Kind.FOOD)))
	assert_str(_ops.resources.summary_text()).contains("Sobreviventes: %d de" % base.population)
	assert_str(_ops.resources.summary_text()).contains("Contágio: ≈ ")


func test_dias_ate_acabar() -> void:
	assert_str(ResourcesTab.days_left(100.0, 5.0)).is_equal("—")
	assert_str(ResourcesTab.days_left(100.0, -6.0)).is_equal("≈ 16 dias")
	assert_str(ResourcesTab.days_left(3.0, -6.0)).is_equal("menos de 1 dia")


func test_atualiza_so_quando_visivel() -> void:
	_ops.show_tab(OperationsScreen.Tab.LOG)
	_main.call(&"show_screen", ScreenTabs.BASE)
	var before: int = _ops.log_tab.list().item_count
	_session.state().events.add(20, "Novo", false)
	_session.changed.emit()
	await get_tree().process_frame
	assert_int(_ops.log_tab.list().item_count).is_equal(before) # oculta: não refaz
	_main.call(&"show_screen", ScreenTabs.OPS)
	assert_int(_ops.log_tab.list().item_count).is_equal(before + 1)


func test_opcoes_da_central() -> void:
	var opts := CommandLineOptions.parse(PackedStringArray(["--screen", "ops", "--ops-tab", "4", "--dismiss-reports"]))
	assert_bool(opts.dismiss_reports).is_true()
	assert_float(CommandLineOptions.parse(PackedStringArray(["--zoom", "2"])).zoom).is_equal(2.0)
	assert_str(String(opts.screen)).is_equal("ops")
	assert_int(opts.ops_tab).is_equal(4)
	assert_int(CommandLineOptions.parse(PackedStringArray(["--ops-tab", "9"])).ops_tab).is_equal(-1)
	assert_int(CommandLineOptions.parse(PackedStringArray(["--ops-tab", "5"])).ops_tab).is_equal(5)
