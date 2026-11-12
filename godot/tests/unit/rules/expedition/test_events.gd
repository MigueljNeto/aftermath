extends GdUnitTestSuite
## Efeitos dos acontecimentos.

var _sim: Simulation
var _e: ExpeditionState
var _ctx: EffectContext


func before_test() -> void:
	_sim = Fixtures.calm_sim(5)
	DiscoveryRules.reveal_all(_sim.data.world, _sim.state.world)
	_e = Fixtures.launch(_sim, &"central_hospital", 8)
	_ctx = EffectContext.make(_sim.state, _sim.data, _e)


func _option(event_id: StringName, index: int) -> EventOption:
	return _sim.data.event(event_id).options[index]


func test_opcao_com_requisito_de_suprimentos() -> void:
	var give_food: EventOption = _option(&"v4_roadside_survivor", 1)
	_e.supplies.set_amount(ResourceType.Kind.FOOD, 4)
	assert_bool(EventRunner.is_available(give_food, _e)).is_false()
	_e.supplies.set_amount(ResourceType.Kind.FOOD, 5)
	assert_bool(EventRunner.is_available(give_food, _e)).is_true()


func test_escolha_aplica_e_registra() -> void:
	_e.pending_event = &"v1_infected_ahead"
	assert_str(_sim.apply(ChooseEventOptionCommand.new(_e.id, 1))).is_empty() # contornar
	assert_int(_e.wait_hours).is_equal(4)
	assert_str(String(_e.pending_event)).is_empty()
	assert_array(_e.report.decisions).contains(["Grupo de infectados à frente: Contornar"])
	assert_str(_sim.apply(ChooseEventOptionCommand.new(_e.id, 0))).is_equal("não há decisão pendente")


func test_coleta_parcial_de_um_recurso() -> void:
	_e.position_index = _e.path.size() - 1
	_e.phase = ExpeditionState.Phase.AT_DESTINATION
	(_option(&"l1_hospital", 1).effects[1] as CollectEffect).apply(_ctx) # 25% dos medicamentos
	assert_float(_e.cargo.amount(ResourceType.Kind.MEDICINE)).is_equal(35.0)
	assert_float(_e.cargo.amount(ResourceType.Kind.FOOD)).is_equal(0.0)


func test_coleta_respeita_a_carga() -> void:
	ExpeditionRules.collect(_ctx, 1.0, &"")
	var total: float = 0.0
	for kind: ResourceType.Kind in ResourceType.all():
		total += _e.cargo.amount(kind)
	assert_float(total).is_equal_approx(80.0, 1e-6) # 8 soldados × 10 (aprovado)


func test_pistas_unicas_e_em_ordem() -> void:
	var clue := ClueEffect.new()
	for _i: int in 4:
		clue.apply(_ctx)
	assert_array(_sim.state.clues).contains_exactly([&"c1_lot_code", &"c2_first_case", &"c3_same_day"])


func test_sobreviventes_e_voluntarios() -> void:
	var region: RegionState = _sim.state.world.region(&"military")
	region.survivors = 4
	var s := SurvivorsEffect.new()
	s.min_count = 10
	s.max_count = 10
	s.apply(_ctx)
	assert_int(_e.survivors).override_failure_message("limitado aos sobreviventes da região").is_equal(4)
	var v := VolunteersEffect.new()
	v.count = 3
	var size: int = _e.members.size()
	region.survivors = 10
	v.apply(_ctx)
	assert_int(_e.members.size()).is_equal(size + 3)
	assert_float(_e.members[-1].training).is_equal(0.0)


func test_perder_suprimentos_e_recuar() -> void:
	var food: float = _e.supplies.amount(ResourceType.Kind.FOOD)
	LoseSuppliesEffect.new().apply(_ctx)
	assert_float(_e.supplies.amount(ResourceType.Kind.FOOD)).is_equal_approx(food * 0.5, 1e-9)
	_e.leg_progress = 3.0
	RecallEffect.new().apply(_ctx)
	assert_int(_e.phase).is_equal(ExpeditionState.Phase.RETURNING)


func test_resumo_das_opcoes() -> void:
	assert_str(_option(&"l1_hospital", 0).summary()).is_equal("+6 h · coleta completa · pista · combate 2×")
	assert_str(_option(&"l1_hospital", 1).summary()).is_equal("+1 h · coleta de medicamentos (25%)")
	assert_str(_option(&"v3_abandoned_vehicle", 0).summary()).is_equal("+2 h · +10 a 20 combustível · 30% de chance: combate 1×")
