extends GdUnitTestSuite
## Baixas estimadas por opção (OptionEstimate), mostradas no diálogo de decisão.

var _sim: Simulation
var _e: ExpeditionState


func before_test() -> void:
	_sim = Fixtures.calm_sim(3)
	DiscoveryRules.reveal_all(_sim.data.world, _sim.state.world)
	_e = Fixtures.launch(_sim, &"central_hospital", 5)
	# Parada no hospital (Complexo Hospitalar, densidade crítica).
	_e.position_index = _e.path.size() - 1
	_e.phase = ExpeditionState.Phase.AT_DESTINATION
	_e.arrival_done = true


func _estimate(event_id: StringName, option: int) -> float:
	_e.pending_event = event_id
	return OptionEstimate.losses(_sim.state, _sim.data, _e.id, option)


## Perdas reais acumuladas (mortes + fração ainda não convertida).
func _lost() -> float:
	return _e.report.deaths + _e.loss_acc


func test_hospital_investigar_e_letal_para_cinco_novos() -> void:
	var investigate: float = _estimate(&"l1_hospital", 0)
	var medicine_only: float = _estimate(&"l1_hospital", 1)
	var avoid: float = _estimate(&"l1_hospital", 2)
	assert_float(investigate).is_greater(3.5)
	assert_float(medicine_only).is_between(0.0, 0.5)
	assert_float(avoid).is_equal(0.0)


func test_nao_altera_o_estado() -> void:
	_e.pending_event = &"l1_hospital"
	var before: String = Fixtures.json(_sim.state.to_dict())
	OptionEstimate.all_losses(_sim.state, _sim.data, _e.id)
	assert_str(Fixtures.json(_sim.state.to_dict())).is_equal(before)


func test_bate_com_o_resultado_real_de_um_combate() -> void:
	var estimated: float = _estimate(&"v6_blocked_street", 1) # forçar passagem: combate 1×
	var before: float = _lost()
	assert_str(_sim.apply(ChooseEventOptionCommand.new(_e.id, 1))).is_empty()
	assert_float(_lost() - before).is_equal_approx(estimated, 0.001)


func test_espera_conta_o_desgaste_da_viagem() -> void:
	var wait_six: float = _estimate(&"v6_blocked_street", 0) # +6 h parados no hospital
	var wait_four: float = _estimate(&"v1_infected_ahead", 1) # contornar: +4 h
	assert_float(wait_six).is_greater(0.0)
	assert_float(wait_four).is_equal_approx(wait_six * 4.0 / 6.0, 0.02)
	# Seis horas parado custam o mesmo que seis horas de desgaste de verdade.
	var before: float = _lost()
	_e.wait_hours = 0
	for _i: int in 6:
		var region: StringName = ExpeditionQueries.current_region(_e, _sim.data)
		ExpeditionCombat.field_hour(EffectContext.make(_sim.state, _sim.data, _e), region,
				ExpeditionQueries.density(region, _sim.state.world, _sim.data), _sim.data.balance.travel_attrition)
	assert_float(_lost() - before).is_equal_approx(wait_six, 0.001)


func test_chance_entra_pelo_valor_esperado() -> void:
	var search: float = _estimate(&"v3_abandoned_vehicle", 0) # +2 h e 30% de combate 1×
	var fight: float = _estimate(&"v6_blocked_street", 1) # combate 1×
	var wait_two: float = _estimate(&"v6_blocked_street", 0) * 2.0 / 6.0
	assert_float(search).is_equal_approx(wait_two + 0.3 * fight, 0.05)


func test_sem_decisao_pendente() -> void:
	_e.pending_event = &""
	assert_float(OptionEstimate.losses(_sim.state, _sim.data, _e.id, 0)).is_equal(0.0)
	assert_array(OptionEstimate.all_losses(_sim.state, _sim.data, _e.id)).is_empty()
