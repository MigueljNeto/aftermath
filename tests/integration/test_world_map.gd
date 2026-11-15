extends GdUnitTestSuite
## Mapa global e painel: seleção e o que o jogador vê.

var _session: GameSession
var _map: WorldMapScreen
var _panel: WorldPanel


func before_test() -> void:
	_session = auto_free(GameSession.new())
	_session.start_new_game(Fixtures.data(), 1)
	var map_scene: PackedScene = load("res://scenes/world_map/world_map_screen.tscn")
	_map = auto_free(map_scene.instantiate())
	add_child(_map)
	_map.setup(_session)
	var panel_scene: PackedScene = load("res://scenes/ui/panels/world_panel.tscn")
	_panel = auto_free(panel_scene.instantiate())
	add_child(_panel)
	_panel.setup(_session)
	_map.selected.connect(_panel.show_selection)


func _point(location: StringName) -> Vector2:
	return WorldMapScreen.to_screen(Vector2(_session.data.world.location(location).position))


func _body() -> String:
	return (_panel.get_node("%Body") as Label).text


func _title() -> String:
	return (_panel.get_node("%Title") as Label).text


func test_clique_em_local_tem_prioridade() -> void:
	assert_str(String(_map.location_at(_point(&"forward_post")))).is_equal("forward_post")
	assert_str(String(_map.region_at(_point(&"forward_post")))).is_equal("military")
	_map.select_at(_point(&"forward_post"))
	assert_str(_title()).is_equal("Posto Avançado")
	assert_str(_body()).contains("Sua base.")


func test_local_escondido_nao_e_clicavel() -> void:
	assert_str(String(_map.location_at(_point(&"rebel_stronghold")))).is_empty()


func test_local_desconhecido_mostra_o_caminho() -> void:
	_map.select_at(_point(&"central_hospital"))
	assert_str(_title()).is_equal("Local desconhecido")
	assert_str(_body()).contains("Da base: 17 h (só ida)")
	assert_str(_body()).contains("Caminho: Posto Avançado → ?")
	assert_str(_body()).contains("Perigo no caminho: Crítica")


func test_local_conhecido_mostra_recursos() -> void:
	_map.select_at(_point(&"avenue_fuel_station"))
	assert_str(_title()).is_equal("Posto de combustível da avenida")
	assert_str(_body()).contains("Recursos disponíveis: 240 combustível")
	assert_str(_body()).contains("Da base: 7 h")


func test_regiao_desconhecida_e_conhecida() -> void:
	var hospital_center: Vector2 = WorldMapScreen.to_screen(Vector2(65, 90))
	_map.select_at(hospital_center)
	assert_str(_title()).is_equal("Região desconhecida")
	DiscoveryRules.explore_location(&"central_hospital", _session.data.world, _session.state().world)
	_panel.refresh()
	assert_str(_title()).is_equal("Complexo Hospitalar")
	assert_str(_body()).contains("Infectados (estimativa): 6.604")
	assert_str(_body()).contains("Locais conhecidos: 1 de 2")


func test_clique_fora_fecha() -> void:
	_map.select_at(_point(&"forward_post"))
	_map.select_at(Vector2(5, 5))
	assert_bool(_panel.visible).is_false()


func test_milhar() -> void:
	assert_str(Fmt.thousands(6604)).is_equal("6.604")
	assert_str(Fmt.thousands(900)).is_equal("900")
	assert_str(Fmt.thousands(1234567)).is_equal("1.234.567")
