extends GdUnitTestSuite
## SaveCatalog e as partes do SaveService do J1: resumo (`meta`), gravação atômica,
## slots, rodízio do automático, saves antigos e corrompidos.

const DIR_NAME: String = "catalog"

var _catalog: SaveCatalog


func before_test() -> void:
	_catalog = SaveCatalog.new()
	_catalog.service.dir = Fixtures.save_dir(DIR_NAME)


func after_test() -> void:
	Fixtures.clear_save_dir(_catalog.service.dir)


func _write(slot: String, hour: int, saved_at_ms: int) -> void:
	var s := Fixtures.new_state(1)
	s.hour = hour
	var meta: Dictionary = SaveCatalog.meta_for(s, SaveCatalog.kind_of(slot))
	meta["saved_at_ms"] = saved_at_ms
	assert_int(_catalog.service.save_slot(slot, s, meta)).is_equal(OK)


func test_slots_aprovados() -> void:
	assert_array(SaveCatalog.manual_slots()).is_equal(["manual_1", "manual_2", "manual_3", "manual_4", "manual_5"])
	assert_array(SaveCatalog.auto_slots()).is_equal(["auto_1", "auto_2", "auto_3"])
	assert_int(SaveCatalog.all_slots().size()).is_equal(9)
	assert_int(SaveCatalog.kind_of("quick")).is_equal(SaveCatalog.Kind.QUICK)
	assert_int(SaveCatalog.kind_of("auto_2")).is_equal(SaveCatalog.Kind.AUTO)
	assert_int(SaveCatalog.kind_of("manual_4")).is_equal(SaveCatalog.Kind.MANUAL)


func test_sem_saves() -> void:
	assert_array(_catalog.existing_by_date()).is_empty()
	assert_object(_catalog.latest()).is_null()
	assert_str(_catalog.next_auto_slot()).is_equal("auto_1")
	var e: SaveCatalog.Entry = _catalog.entry("manual_1")
	assert_bool(e.exists).is_false()
	assert_bool(e.is_loadable()).is_false()


func test_salvar_grava_o_resumo() -> void:
	var s := Fixtures.new_state(1)
	s.hour = 24 * 4 + 13
	s.base.population = 42
	assert_str(_catalog.save("manual_2", s)).is_empty()
	var e: SaveCatalog.Entry = _catalog.entry("manual_2")
	assert_bool(e.is_loadable()).is_true()
	assert_int(e.day()).is_equal(5)
	assert_int(e.hour_of_day()).is_equal(13)
	assert_int(e.survivors).is_equal(42)
	assert_int(e.soldiers).is_equal(s.base.soldiers.size())
	assert_int(e.saved_at_ms).is_greater(0)
	var restored: GameState = _catalog.load_state("manual_2")
	assert_str(Fixtures.json(restored.to_dict())).is_equal(Fixtures.json(s.to_dict()))


func test_meta_e_ignorado_ao_carregar() -> void:
	var service := SaveService.new()
	var s := Fixtures.new_state(3)
	var text: String = service.serialize(s, {"kind": "manual", "hour": 999})
	assert_str(text).contains("\"meta\"")
	var restored: GameState = service.deserialize(text)
	assert_str(Fixtures.json(restored.to_dict())).is_equal(Fixtures.json(s.to_dict()))


func test_lista_do_mais_recente_ao_mais_antigo() -> void:
	_write("manual_1", 10, 1000)
	_write("auto_2", 20, 3000)
	_write("quick", 30, 2000)
	var slots: Array[String] = []
	for e: SaveCatalog.Entry in _catalog.existing_by_date():
		slots.append(e.slot)
	assert_array(slots).is_equal(["auto_2", "quick", "manual_1"])
	assert_str(_catalog.latest().slot).is_equal("auto_2")


func test_rodizio_do_automatico() -> void:
	_write("auto_1", 10, 3000)
	assert_str(_catalog.next_auto_slot()).is_equal("auto_2") # primeiro vazio
	_write("auto_2", 20, 1000)
	_write("auto_3", 30, 2000)
	assert_str(_catalog.next_auto_slot()).is_equal("auto_2") # o mais antigo


func test_save_antigo_sem_resumo() -> void:
	var s := Fixtures.new_state(1)
	s.hour = 50
	assert_int(_catalog.service.save_slot("manual_3", s)).is_equal(OK) # sem meta, como antes do J1
	var e: SaveCatalog.Entry = _catalog.entry("manual_3")
	assert_bool(e.is_loadable()).is_true()
	assert_int(e.day()).is_equal(3)
	assert_int(e.soldiers).is_equal(-1)
	assert_int(e.saved_at_ms).is_greater(0) # data do arquivo


func test_arquivo_corrompido_aparece_sem_travar_a_lista() -> void:
	_write("manual_1", 10, 1000)
	var file := FileAccess.open(_catalog.service.path_for("manual_2"), FileAccess.WRITE)
	file.store_string("{isto não é json")
	file.close()
	var e: SaveCatalog.Entry = _catalog.entry("manual_2")
	assert_bool(e.exists).is_true()
	assert_bool(e.corrupt).is_true()
	assert_bool(e.is_loadable()).is_false()
	assert_int(_catalog.existing_by_date().size()).is_equal(2)
	assert_str(_catalog.latest().slot).is_equal("manual_1")


func test_apagar() -> void:
	_write("manual_1", 10, 1000)
	assert_str(_catalog.delete("manual_1")).is_empty()
	assert_bool(_catalog.entry("manual_1").exists).is_false()
	assert_str(_catalog.delete("manual_1")).is_empty() # apagar o que não existe não é erro


func test_gravacao_atomica_nao_deixa_temporario() -> void:
	_write("manual_1", 10, 1000)
	_write("manual_1", 20, 2000) # sobrescreve
	assert_int(_catalog.entry("manual_1").hour).is_equal(20)
	for file: String in DirAccess.get_files_at(_catalog.service.dir):
		assert_bool(file.ends_with(".tmp")).override_failure_message("sobrou " + file).is_false()


func test_falha_ao_gravar_informa_o_motivo() -> void:
	var service := SaveService.new()
	var err: Error = service.save_to("user://test_saves/pasta_que_nao_existe/x.json", Fixtures.new_state(1))
	assert_int(err).is_not_equal(OK)
	assert_str(service.last_error).contains("não foi possível gravar")


func test_relatorio_visto_vai_no_save() -> void:
	var e := ExpeditionState.new()
	assert_bool(e.report_seen).is_false()
	e.report_seen = true
	assert_bool(ExpeditionState.from_dict(e.to_dict()).report_seen).is_true()
	e.report_seen = false
	assert_bool(ExpeditionState.from_dict(e.to_dict()).report_seen).is_false()
	var old: Dictionary = e.to_dict()
	old.erase("report_seen") # save de antes do J1
	assert_bool(ExpeditionState.from_dict(old).report_seen).is_true()
