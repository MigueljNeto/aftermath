extends GdUnitTestSuite
## Interface do mundo vivo (Fase 5b): hordas no mapa, defesa na Central e derrota.

var _main: Node
var _session: GameSession


func before_test() -> void:
	var scene: PackedScene = load("res://scenes/main/main.tscn")
	_main = auto_free(scene.instantiate())
	add_child(_main)
	_session = _main.get_node("GameSession")


func test_horda_aparece_no_mapa_e_abre_o_painel() -> void:
	var h: HordeState = HordeRules.form(_session.state(), _session.data, &"hospital")
	var map: WorldMapScreen = _main.get_node("WorldMapScreen")
	_main.call(&"show_screen", ScreenTabs.MAP)
	var p: Vector2 = map.horde_points()[h.id]
	assert_int(map.horde_at(p)).is_equal(h.id)
	map.select_at(p)
	var panel: WorldPanel = _main.get_node("%WorldPanel")
	assert_str((panel.get_node("%Title") as Label).text).is_equal("Horda")
	var body: String = (panel.get_node("%Body") as Label).text
	assert_str(body).contains("Origem: Complexo Hospitalar")
	assert_str(body).contains("Chega à base em ≈ ")


func test_central_mostra_a_defesa_e_a_horda() -> void:
	HordeRules.form(_session.state(), _session.data, &"hospital")
	var ops: OperationsScreen = _main.get_node("%OperationsScreen")
	_main.call(&"show_screen", ScreenTabs.OPS)
	ops.show_tab(OperationsScreen.Tab.SOLDIERS)
	var lines: String = "\n".join(ops.soldiers.defense_lines())
	assert_str(lines).contains("Defesa da base: força ")
	assert_str(lines).contains("de Complexo Hospitalar: chega em ≈ ")
	_session.state().base.stock.set_amount(ResourceType.Kind.AMMO, 0.0)
	assert_str("\n".join(ops.soldiers.defense_lines())).contains("Sem munição")


func test_derrota_para_o_tempo_e_oferece_nova_partida() -> void:
	var state: GameState = _session.state()
	state.base.facility(&"barracks").level = 0
	state.base.facility(&"shelter").level = 0
	_session.set_speed(1)
	_session.simulation.tick()
	var dialog: DefeatDialog = _main.get_node("%DefeatDialog")
	assert_bool(state.defeated).is_true()
	assert_bool(dialog.visible).is_true()
	assert_str(dialog.summary_text()).contains("O Quartel e o Abrigo foram destruídos.")
	assert_bool(_session.clock.is_paused()).is_true()
	_session.set_speed(2)
	assert_bool(_session.clock.is_paused()).override_failure_message("sem tempo depois da derrota").is_true()
	(dialog.find_child("NewGameButton", true, false) as Button).pressed.emit()
	assert_bool(_session.state().defeated).is_false()
	assert_bool(dialog.visible).is_false()
	assert_int(_session.state().day()).is_equal(1)


func test_incursao_aparece_no_mapa_na_central_e_no_painel() -> void:
	var raid: RaidState = RebelRules.launch(_session.state(), _session.data, 16)
	var map: WorldMapScreen = _main.get_node("WorldMapScreen")
	_main.call(&"show_screen", ScreenTabs.MAP)
	var p: Vector2 = map.raid_points()[raid.id]
	map.select_at(p)
	var panel: WorldPanel = _main.get_node("%WorldPanel")
	assert_str((panel.get_node("%Title") as Label).text).is_equal("Incursão rebelde")
	assert_str((panel.get_node("%Body") as Label).text).contains("Soldados: 16 de 16")
	var ops: OperationsScreen = _main.get_node("%OperationsScreen")
	assert_str("\n".join(ops.soldiers.defense_lines())).contains("Incursão rebelde com 16 soldados: chega em ≈ ")
	_session.state().rebel_stock.set_amount(ResourceType.Kind.FOOD, 30.0)
	DiscoveryRules.reveal_all(_session.data.world, _session.state().world)
	map.select(&"region", &"outskirts")
	assert_str((panel.get_node("%Body") as Label).text).contains("Saque guardado: 30 alimentos")


func test_cerca_vira_muro_com_a_fortificacao() -> void:
	var base_screen: BaseScreen = _main.get_node("BaseScreen")
	assert_int(base_screen.wall_level()).is_equal(0)
	_session.state().base.facility(&"fortification").level = 2
	_session.changed.emit()
	assert_int(base_screen.wall_level()).is_equal(2)
	var walls: int = 0
	for node: Node in base_screen.find_children("*", "Sprite2D", true, false):
		var sprite: Sprite2D = node
		if sprite.texture != null and sprite.texture.resource_path.ends_with("wall2_x.png"):
			walls += 1
	assert_int(walls).is_greater(0)
	assert_str(BaseScreen.wall_texture_path(3, "y")).ends_with("wall3_y.png")


func test_aba_pesquisa_inicia_projeto() -> void:
	var ops: OperationsScreen = _main.get_node("%OperationsScreen")
	_main.call(&"show_screen", ScreenTabs.OPS)
	ops.show_tab(OperationsScreen.Tab.RESEARCH)
	assert_str(ops.research.summary_text()).contains("Centro de pesquisa inoperante")
	assert_str(ops.research.start(ResearchRules.VACCINE)).is_equal("é preciso um centro de pesquisa pronto")
	_session.state().base.facility(&"research").level = 1
	ops.research.refresh()
	assert_str(ops.research.start(ResearchRules.VACCINE)).is_empty()
	assert_str(ops.research.row_status(ResearchRules.VACCINE)).contains("Em andamento: 0,0 de 30,0 pontos")
	assert_str(ops.research.summary_text()).contains("3,0 pontos por dia")
