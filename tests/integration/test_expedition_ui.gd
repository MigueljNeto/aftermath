extends GdUnitTestSuite
## Fase 4b-1: planejamento, diálogo de decisão, relatório, painel e marcadores.

var _session: GameSession
var _map: WorldMapScreen
var _panel: WorldPanel
var _planner: ExpeditionPlanner
var _decision: DecisionDialog
var _report: ReportDialog


func _scene(path: String) -> Node:
	var scene: PackedScene = load(path)
	var node: Node = auto_free(scene.instantiate())
	add_child(node)
	return node


func before_test() -> void:
	_session = auto_free(GameSession.new())
	_session.start_new_game(Fixtures.data_without_travel_events(), 1)
	_map = _scene("res://scenes/world_map/world_map_screen.tscn")
	_map.setup(_session)
	_panel = _scene("res://scenes/ui/panels/world_panel.tscn")
	_panel.setup(_session)
	_planner = _scene("res://scenes/ui/dialogs/expedition_planner.tscn")
	_planner.setup(_session)
	_decision = _scene("res://scenes/ui/dialogs/decision_dialog.tscn")
	_decision.setup(_session)
	_report = _scene("res://scenes/ui/dialogs/report_dialog.tscn")
	_report.setup(_session)
	_map.selected.connect(_panel.show_selection)
	_panel.expedition_requested.connect(_planner.open)


func _point(location: StringName) -> Vector2:
	return WorldMapScreen.to_screen(Vector2(_session.data.world.location(location).position))


func _action() -> Button:
	return _panel.get_node("%ActionButton")


func _launch_from_map(location: StringName) -> ExpeditionState:
	_map.select_at(_point(location))
	_action().pressed.emit()
	assert_str(_planner.send()).is_empty()
	return _session.state().expeditions[-1]


func _run_until(condition: Callable, limit: int = 300) -> void:
	for _i: int in limit:
		if condition.call():
			return
		_session.simulation.tick()


func test_painel_do_local_oferece_enviar_expedicao() -> void:
	_map.select_at(_point(&"avenue_fuel_station"))
	assert_bool(_action().visible).is_true()
	assert_bool(_action().disabled).is_false()
	_map.select_at(_point(&"forward_post"))
	assert_bool(_action().visible).is_false() # a base não tem a ação
	_session.state().base.soldiers.resize(4)
	_map.select_at(_point(&"avenue_fuel_station"))
	assert_bool(_action().disabled).is_true()
	assert_str((_panel.get_node("%ActionReason") as Label).text).is_equal("Soldados na base: 4 (mínimo 5).")


func test_planejamento_abre_com_os_mais_preparados_e_a_sugestao() -> void:
	_session.state().base.soldiers[10].training = 0.9
	_map.select_at(_point(&"avenue_fuel_station"))
	_action().pressed.emit()
	assert_bool(_planner.visible).is_true()
	var ids: Array[int] = _planner.selected_ids()
	assert_int(ids.size()).is_equal(5)
	assert_bool(_session.state().base.soldiers[10].id in ids).is_true()
	var members: Array[SoldierState] = []
	for s: SoldierState in _session.state().base.soldiers:
		if s.id in ids:
			members.append(s)
	var est: Dictionary = ExpeditionQueries.estimate(_session.state(), _session.data, &"avenue_fuel_station",
			members, ExpeditionState.Objective.COLLECT)
	var suggested: ResourceBag = est["supplies"]
	assert_float(_planner.supplies().amount(ResourceType.Kind.AMMO)).is_equal(suggested.amount(ResourceType.Kind.AMMO))
	assert_str(_planner.estimate_text()).contains("Duração: ≈ 20 h")
	assert_str(_planner.reason()).is_empty()


func test_planejamento_mostra_o_motivo_da_recusa() -> void:
	_planner.open(&"avenue_fuel_station")
	_planner.select_most_prepared(3)
	assert_str(_planner.reason()).is_equal("a expedição precisa de pelo menos 5 soldados")
	_planner.select_most_prepared(6)
	_session.state().base.stock.set_amount(ResourceType.Kind.AMMO, 0.0)
	_planner.set_supply(ResourceType.Kind.AMMO, 0.0)
	_planner.set_objective(ExpeditionState.Objective.EXPLORE)
	assert_float(_planner.supplies().amount(ResourceType.Kind.AMMO)).is_equal(0.0) # limitado ao estoque
	assert_str(_planner.estimate_text()).contains("Abaixo da sugestão: munição.")


func test_mudar_o_grupo_nao_sobrescreve_o_suprimento_editado() -> void:
	_planner.open(&"avenue_fuel_station")
	var suggested_food: float = _planner.supplies().amount(ResourceType.Kind.FOOD)
	_planner.set_supply(ResourceType.Kind.AMMO, 1.0)
	_planner.select_most_prepared(8) # outro grupo: a sugestão muda
	assert_float(_planner.supplies().amount(ResourceType.Kind.AMMO)).is_equal(1.0) # editado: mantido
	assert_float(_planner.supplies().amount(ResourceType.Kind.FOOD)).is_greater(suggested_food) # não editado: segue a sugestão
	_planner.use_suggestion()
	assert_float(_planner.supplies().amount(ResourceType.Kind.AMMO)).is_greater(1.0)
	_planner.open(&"avenue_fuel_station") # reabrir esquece as edições
	_planner.select_most_prepared(8)
	assert_float(_planner.supplies().amount(ResourceType.Kind.AMMO)).is_greater(1.0)


func test_enviar_cria_a_expedicao_e_o_marcador() -> void:
	var e: ExpeditionState = _launch_from_map(&"avenue_fuel_station")
	assert_bool(_planner.visible).is_false()
	assert_int(e.members.size()).is_equal(5)
	assert_int(_session.state().base.soldiers.size()).is_equal(24 - 5)
	assert_int(_map.expedition_at(_map.expedition_points()[e.id])).is_equal(e.id)
	_map.select_at(_map.expedition_points()[e.id])
	assert_str((_panel.get_node("%Title") as Label).text).is_equal("Expedição 1")
	assert_str((_panel.get_node("%Body") as Label).text).contains("Volta em ≈ 20 h")
	assert_str(_action().text).is_equal("Recuar")


func test_recuar_pelo_painel() -> void:
	var e: ExpeditionState = _launch_from_map(&"avenue_fuel_station")
	_session.simulation.tick()
	_session.simulation.tick()
	_map.select_at(_map.expedition_points()[e.id])
	_action().pressed.emit()
	assert_int(e.phase).is_equal(ExpeditionState.Phase.RETURNING)
	_panel.refresh() # o painel se atualiza no quadro seguinte
	assert_bool(_action().visible).is_false() # já voltando


func test_decisao_abre_mostra_baixas_e_fecha_ao_escolher() -> void:
	var e: ExpeditionState = _launch_from_map(&"avenue_fuel_station")
	_run_until(func() -> bool: return e.pending_event != &"")
	assert_str(String(e.pending_event)).is_equal("l4_fuel_station")
	assert_bool(_decision.visible).is_true()
	assert_int(_decision.expedition_id()).is_equal(e.id)
	assert_array(Array(_decision.losses_texts())).is_equal(["Baixas estimadas: nenhuma", "Baixas estimadas: nenhuma"])
	assert_str(_decision.choose(1)).is_empty()
	assert_bool(_decision.visible).is_false()
	assert_str(String(e.pending_event)).is_empty()


func test_decisao_com_combate_avisa_das_baixas() -> void:
	DiscoveryRules.reveal_all(_session.data.world, _session.state().world)
	var e: ExpeditionState = _launch_from_map(&"central_hospital")
	_run_until(func() -> bool: return e.pending_event != &"")
	var texts: PackedStringArray = _decision.losses_texts()
	assert_str(texts[0]).starts_with("Baixas estimadas: ≈ ")
	assert_str(texts[0]).ends_with("de 5 soldados (o grupo pode ser dizimado)")
	assert_str(texts[2]).is_equal("Baixas estimadas: nenhuma")


func test_decisao_tomada_por_fora_fecha_o_dialogo() -> void:
	var e: ExpeditionState = _launch_from_map(&"avenue_fuel_station")
	_run_until(func() -> bool: return e.pending_event != &"")
	_session.apply(ChooseEventOptionCommand.new(e.id, 0))
	assert_bool(_decision.visible).is_false()


func test_relatorio_ao_voltar() -> void:
	var e: ExpeditionState = _launch_from_map(&"avenue_fuel_station")
	_run_until(func() -> bool:
		if e.pending_event != &"":
			_decision.choose(0)
		return not e.is_active())
	assert_int(e.phase).is_equal(ExpeditionState.Phase.RETURNED)
	_session.changed.emit()
	assert_bool(_report.visible).is_true()
	assert_int(_report.expedition_id()).is_equal(e.id)
	assert_str(_report.summary_text()).contains("Soldados: 5 de 5 voltaram · 0 morreram")
	assert_str(_report.summary_text()).contains("Decisão — Tanques subterrâneos: Bombear à mão (+6 h)")
	_report.close_report()
	assert_bool(_report.visible).is_false()


func test_partida_carregada_nao_reabre_relatorios_ja_vistos() -> void:
	var e: ExpeditionState = _launch_from_map(&"avenue_fuel_station")
	_run_until(func() -> bool:
		if e.pending_event != &"":
			_decision.choose(0)
		return not e.is_active())
	_report.close_report()
	var copy: GameState = GameState.from_dict(_session.state().to_dict())
	_session.use_state(copy)
	assert_bool(_report.visible).is_false()


func test_partida_carregada_reabre_relatorio_nao_visto() -> void:
	# J1 (S5): salvo antes de fechar o relatório, ele volta ao carregar.
	var e: ExpeditionState = _launch_from_map(&"avenue_fuel_station")
	_run_until(func() -> bool:
		if e.pending_event != &"":
			_decision.choose(0)
		return not e.is_active())
	assert_bool(_report.visible).is_true()
	var copy: GameState = GameState.from_dict(_session.state().to_dict())
	_session.use_state(copy)
	assert_bool(_report.visible).is_true()
	assert_int(_report.expedition_id()).is_equal(e.id)
	_report.close_report()
	assert_bool(_session.state().expeditions[0].report_seen).is_true()


func test_partida_carregada_com_decisao_pendente_abre_o_dialogo() -> void:
	var e: ExpeditionState = _launch_from_map(&"avenue_fuel_station")
	_run_until(func() -> bool: return e.pending_event != &"")
	_decision.visible = false
	_session.use_state(GameState.from_dict(_session.state().to_dict()))
	assert_bool(_decision.visible).is_true()
