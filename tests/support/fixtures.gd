class_name Fixtures
extends RefCounted
## Apoio aos testes: definições padrão, partidas prontas e atalhos de tempo.

static var _data: GameData


## Definições de res://data (carregadas uma vez).
static func data() -> GameData:
	if _data == null:
		_data = GameData.load_default()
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


## Cópia das definições sem contágio na base (testes da economia da base isolada, Fase 2).
static func data_without_contagion() -> GameData:
	var copy := GameData.new()
	copy.balance = data().balance.duplicate(true)
	copy.balance.contagion_rate = 0.0
	copy.scenario = data().scenario
	copy.world = data().world
	copy.events = data().events
	copy.clues = data().clues
	for id: StringName in data().facility_ids():
		copy.add_facility(data().facility(id))
	return copy


## Partida sem contágio na base.
static func sim_without_contagion(seed_value: int = 1) -> Simulation:
	var d: GameData = data_without_contagion()
	return Simulation.new(GameState.new_game(d, seed_value), d)

