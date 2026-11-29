extends GdUnitTestSuite
## FacilityPanel: o que o jogador vê e os botões habilitados pela mesma validação
## dos comandos.

var _session: GameSession
var _panel: FacilityPanel


func before_test() -> void:
	_session = auto_free(GameSession.new())
	_session.start_new_game(Fixtures.data(), 1)
	var scene: PackedScene = load("res://scenes/ui/panels/facility_panel.tscn")
	_panel = auto_free(scene.instantiate())
	add_child(_panel)
	_panel.setup(_session)


func _label(name: String) -> Label:
	return _panel.get_node("%" + name) as Label


func _button(name: String) -> Button:
	return _panel.get_node("%" + name) as Button


func test_comeca_fechado_e_abre_com_a_instalacao() -> void:
	assert_bool(_panel.visible).is_false()
	_panel.show_facility(&"barracks")
	assert_bool(_panel.visible).is_true()
	assert_str(_label("Title").text).is_equal("Quartel")
	assert_str(_label("LevelLabel").text).is_equal("Nível 1 de 5")
	assert_str("\n".join(_panel.effects_lines())).contains("Capacidade de soldados: 40 → 60")
	assert_str("\n".join(_panel.details_lines())).contains("Soldados: 24 de 40")


func test_melhorar_pelo_botao() -> void:
	_panel.show_facility(&"shelter")
	var button: Button = _button("UpgradeButton")
	assert_str(button.text).is_equal("Melhorar para o nível 2")
	assert_bool(button.disabled).is_false()
	button.pressed.emit()
	assert_bool(_session.state().base.facility(&"shelter").is_under_construction()).is_true()
	assert_bool(_label("BuildLabel").is_visible_in_tree()).is_true()
	assert_str(_label("BuildLabel").text).is_equal("Em obras (nível 1 → 2): faltam 24 h")
	assert_bool(button.disabled).override_failure_message("uma obra por vez").is_true()
	assert_str(_label("UpgradeReason").text).is_equal("Já há uma obra em andamento.")


func test_sem_recursos_desabilita_e_explica() -> void:
	_session.state().base.stock = ResourceBag.new()
	_panel.show_facility(&"shelter")
	assert_bool(_button("UpgradeButton").disabled).is_true()
	assert_str(_label("UpgradeReason").text).starts_with("Recursos insuficientes: faltam 20 de alimentos")


func test_instalacao_inoperante_mostra_restaurar() -> void:
	_panel.show_facility(&"workshop")
	assert_str(_label("LevelLabel").text).is_equal("Inoperante: precisa ser restaurada")
	assert_str(_button("UpgradeButton").text).is_equal("Restaurar")
	assert_str((_panel.get_node("%CostRow") as Control).tooltip_text).contains("60 materiais, 20 combustível")
	assert_str("\n".join(_panel.effects_lines())).contains("Soldados equipados por dia: 0 → 3")


func test_recrutar_so_no_quartel() -> void:
	_panel.show_facility(&"shelter")
	assert_bool((_panel.get_node("%RecruitBox") as Control).visible).is_false()
	_panel.show_facility(&"barracks")
	var recruit: Button = _button("RecruitButton")
	assert_bool(recruit.is_visible_in_tree()).is_true()
	assert_str(recruit.text).is_equal("Recrutar 5 (10 alimentos, 5 materiais, 2 munição)")
	recruit.pressed.emit()
	assert_int(_session.state().base.recruit_queue.size()).is_equal(1)
	assert_bool(recruit.disabled).is_true()
	assert_str(_label("RecruitReason").text).is_equal("A fila de recrutamento está cheia.")


func test_atualiza_quando_o_estado_muda() -> void:
	_panel.show_facility(&"shelter")
	_session.simulation.advance_hours(12) # chega 1 sobrevivente
	_panel.refresh()
	assert_str("\n".join(_panel.details_lines())).contains("Sobreviventes: 181 de 200")


func test_fechar() -> void:
	_panel.show_facility(&"barracks")
	var closed: Array[bool] = []
	_panel.closed.connect(func() -> void: closed.append(true))
	_button("CloseButton").pressed.emit()
	assert_bool(_panel.visible).is_false()
	assert_array(closed).has_size(1)
