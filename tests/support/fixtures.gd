class_name Fixtures
extends RefCounted
## Apoio aos testes: definições padrão, partidas prontas e atalhos de tempo.
##
## `data` desliga as regras do mundo vivo (Fase 5: deriva e crescimento dos infectados,
## contágio, defesa da base, hordas, recrutamento, incursões rebeldes e oportunidades no mapa), para os testes das Fases 1–4 medirem só o que
## testam. Testes da Fase 5 usam `live_data` / `live_sim` (as definições reais).

static var _live: GameData
static var _data: GameData


## Definições reais de res://data (carregadas uma vez).
static func live_data() -> GameData:
	if _live == null:
		_live = GameData.load_default()
	return _live


static func live_sim(seed_value: int = 1) -> Simulation:
	return Simulation.new(GameState.new_game(live_data(), seed_value), live_data())


## Definições reais com o mundo vivo desligado (padrão dos testes das Fases 1–4).
static func data() -> GameData:
	if _data == null:
		var src: GameData = live_data()
		_data = GameData.new()
		_data.balance = src.balance.duplicate(true)
		_data.balance.region_spread = 0.0
		_data.balance.region_attraction = 0.0
		_data.balance.survivor_infection = 0.0
		_data.balance.contagion_rate = 0.0
		_data.balance.base_front_share = 0.0
		_data.balance.horde_daily_chance = 0.0
		_data.balance.rebel_recruit_per_day = 0
		_data.balance.rebel_wake_day = 1000000
		_data.balance.rebel_first_raid_days = 1000000
		_data.balance.opportunity_min_days = 1000000.0
		_data.balance.opportunity_max_days = 1000000.0
		_data.scenario = src.scenario
		_data.world = src.world
		_data.events = src.events
		_data.clues = src.clues
		_data.heroes = src.heroes
		for id: StringName in src.facility_ids():
			_data.add_facility(src.facility(id))
	return _data


static func new_state(seed_value: int = 1) -> GameState:
	return GameState.new_game(data(), seed_value)


static func new_sim(seed_value: int = 1) -> Simulation:
	return Simulation.new(new_state(seed_value), data())


## Partida com estoque farto (como richBase do Go: 900 de cada; o armazém limita a 500
## no primeiro tick).
static func rich_sim(seed_value: int = 1) -> Simulation:
	var sim := new_sim(seed_value)
	sim.state.base.stock = ResourceBag.of(900, 900, 900, 900, 900)
	return sim


## Avança até a obra da instalação terminar (Go: finishConstruction).
static func finish_construction(sim: Simulation, facility_id: StringName) -> void:
	var f: FacilityState = sim.state.base.facility(facility_id)
	while f.is_under_construction():
		sim.tick()


## Ordena a melhoria/restauração e conclui a obra; devolve o motivo se recusada.
static func upgrade(sim: Simulation, facility_id: StringName) -> String:
	var reason: String = sim.apply(UpgradeFacilityCommand.new(facility_id))
	if reason == "":
		finish_construction(sim, facility_id)
	return reason


static func set_training(sim: Simulation, value: float) -> void:
	for s: SoldierState in sim.state.base.soldiers:
		s.training = value


static func set_equipment(sim: Simulation, value: float) -> void:
	for s: SoldierState in sim.state.base.soldiers:
		s.equipment = value


## JSON com precisão total, como o SaveService grava (comparações exatas de estado).
static func json(value: Variant) -> String:
	return JSON.stringify(value, "", true, true)


## Cópia das definições com outra produção do posto (como zerar o Yield nos testes do Go).
static func data_with_production(production: ResourceAmounts) -> GameData:
	var copy := GameData.new()
	copy.balance = data().balance
	copy.world = data().world
	copy.scenario = data().scenario.duplicate(true)
	copy.scenario.base_production = production
	for id: StringName in data().facility_ids():
		copy.add_facility(data().facility(id))
	return copy


## Partida sem produção do posto.
static func sim_without_production(seed_value: int = 1) -> Simulation:
	var d: GameData = data_with_production(ResourceAmounts.new())
	return Simulation.new(GameState.new_game(d, seed_value), d)


## Horas de um resultado de WorldQueries.shortest_path (-1 = sem caminho).
static func hours(result: Dictionary) -> int:
	var h: int = result["hours"]
	return h


## ResourceBag a partir de uma lista de 5 números (tabelas nos testes).
static func bag(values: Array) -> ResourceBag:
	var out := ResourceBag.new()
	for kind: ResourceType.Kind in ResourceType.all():
		var v: float = values[kind]
		out.set_amount(kind, v)
	return out


## Cópia das definições sem acontecimentos de viagem (chance zero), para testes do
## andamento das expedições sem sorteios.
static func data_without_travel_events() -> GameData:
	var copy := GameData.new()
	copy.balance = data().balance.duplicate(true)
	copy.balance.travel_event_chance = [0.0, 0.0, 0.0, 0.0]
	copy.scenario = data().scenario
	copy.world = data().world
	copy.events = data().events
	copy.clues = data().clues
	copy.heroes = data().heroes
	for id: StringName in data().facility_ids():
		copy.add_facility(data().facility(id))
	return copy


static func calm_sim(seed_value: int = 1) -> Simulation:
	var d: GameData = data_without_travel_events()
	return Simulation.new(GameState.new_game(d, seed_value), d)


## IDs dos primeiros `n` soldados da base.
static func soldier_ids(sim: Simulation, n: int) -> Array[int]:
	var ids: Array[int] = []
	for i: int in n:
		ids.append(sim.state.base.soldiers[i].id)
	return ids


## Envia uma expedição com os primeiros `n` soldados e os suprimentos sugeridos.
static func launch(sim: Simulation, destination: StringName, n: int = 6,
		objective: ExpeditionState.Objective = ExpeditionState.Objective.COLLECT) -> ExpeditionState:
	var members: Array[SoldierState] = sim.state.base.soldiers.slice(0, n)
	var est: Dictionary = ExpeditionQueries.estimate(sim.state, sim.data, destination, members, objective)
	var supplies: ResourceBag = est["supplies"]
	var reason: String = sim.apply(LaunchExpeditionCommand.new(destination, objective, soldier_ids(sim, n), supplies))
	assert(reason == "", reason)
	return sim.state.expeditions[-1]


## Avança até a expedição terminar, escolhendo a opção `choice` (ou a próxima
## disponível) em cada acontecimento. Devolve as horas simuladas.
static func run_expedition(sim: Simulation, e: ExpeditionState, choice: int = 0, limit: int = 1000) -> int:
	var hours: int = 0
	while e.is_active() and hours < limit:
		if e.pending_event != &"":
			var ev: EventDefinition = sim.data.event(e.pending_event)
			var idx: int = mini(choice, ev.options.size() - 1)
			for _i: int in ev.options.size():
				if EventRunner.is_available(ev.options[idx], e):
					break
				idx = (idx + 1) % ev.options.size()
			var reason: String = sim.apply(ChooseEventOptionCommand.new(e.id, idx))
			assert(reason == "", reason)
			continue
		sim.tick()
		hours += 1
	return hours


## Pasta de saves só do teste (dentro da pasta de saves dos testes), vazia.
static func save_dir(test_name: String) -> String:
	var path: String = "user://test_saves/" + test_name
	clear_save_dir(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


## Apaga os arquivos da pasta de saves do teste.
static func clear_save_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))


## Cena principal pronta para os testes (ainda fora da árvore): sem a tela inicial e
## com a semente padrão, como nas opções de validação.
static func main_scene() -> Node:
	var scene: PackedScene = load("res://scenes/main/main.tscn")
	var main: Node = scene.instantiate()
	main.set("show_title", false)
	main.set("random_seed", false)
	return main


## Cópia das definições reais com a configuração duplicada (para o teste mudar números
## sem afetar os outros).
static func live_copy() -> GameData:
	var src: GameData = live_data()
	var copy := GameData.new()
	copy.balance = src.balance.duplicate(true)
	copy.scenario = src.scenario
	copy.world = src.world
	copy.events = src.events
	copy.clues = src.clues
	copy.heroes = src.heroes
	for id: StringName in src.facility_ids():
		copy.add_facility(src.facility(id))
	return copy
