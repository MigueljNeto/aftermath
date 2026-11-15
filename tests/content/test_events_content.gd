extends GdUnitTestSuite
## Os 16 acontecimentos e as 3 pistas aprovados (docs/proposta-expedicoes-fase4.md).


func test_quantidade_e_ids() -> void:
	var data: GameData = Fixtures.data()
	assert_int(data.events.size()).override_failure_message("Q13: 15–20 acontecimentos").is_between(15, 20)
	var ids: Dictionary = {}
	for ev: EventDefinition in data.events:
		ids[ev.id] = true
		assert_str(ev.title).is_not_empty()
		assert_str(ev.text).is_not_empty()
		assert_array(ev.options).is_not_empty()
		for o: EventOption in ev.options:
			assert_str(o.label).is_not_empty()
	assert_int(ids.size()).is_equal(data.events.size())
	for file: String in ResourceLoader.list_directory(GameData.EVENTS_DIR):
		if file.ends_with(".tres"):
			var ev: EventDefinition = load(GameData.EVENTS_DIR.path_join(file))
			assert_str(String(ev.id)).is_equal(file.get_basename())


func test_um_acontecimento_de_chegada_por_tipo_de_local() -> void:
	var data: GameData = Fixtures.data()
	for t: LocationTypeDefinition in data.world.location_types:
		if t.id == &"military_base":
			continue
		assert_object(EventRunner.arrival_event(t.id, data)).override_failure_message("sem chegada para %s" % t.id).is_not_null()
	for ev: EventDefinition in data.events:
		if ev.trigger == EventDefinition.Trigger.ARRIVAL:
			assert_object(data.world.location_type(ev.location_type)).is_not_null()


func test_situacoes() -> void:
	var data: GameData = Fixtures.data()
	for situation: StringName in [EventDefinition.FOOD_OUT, EventDefinition.AMMO_OUT, EventDefinition.HALF_LOST]:
		assert_object(EventRunner.situation_event(situation, data)).is_not_null()


func test_viagem_seis_e_emboscada_so_perto_dos_rebeldes() -> void:
	var travel: int = 0
	for ev: EventDefinition in Fixtures.data().events:
		if ev.trigger == EventDefinition.Trigger.TRAVEL:
			travel += 1
			assert_bool(ev.near_rebels_only).is_equal(ev.id == &"v2_rebel_ambush")
	assert_int(travel).is_equal(6)


func test_pistas() -> void:
	var data: GameData = Fixtures.data()
	assert_int(data.clues.size()).is_equal(3)
	for c: ClueDefinition in data.clues:
		assert_str(c.text).is_not_empty()
