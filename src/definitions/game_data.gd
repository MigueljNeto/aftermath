class_name GameData
extends RefCounted
## Conjunto de definições usado por uma partida: balanceamento, cenário e tipos
## de instalação. As regras recebem GameData; o estado guarda só IDs.

const DEFAULT_BALANCE: String = "res://data/balance/balance_config.tres"
const DEFAULT_SCENARIO: String = "res://data/scenarios/default.tres"
const FACILITIES_DIR: String = "res://data/facilities"
const DEFAULT_WORLD: String = "res://data/world/world.tres"
const EVENTS_DIR: String = "res://data/events"
const CLUES_DIR: String = "res://data/clues"
const HEROES_DIR: String = "res://data/heroes"

var balance: BalanceConfig
var scenario: ScenarioDefinition
var world: WorldDefinition
var events: Array[EventDefinition] = []
var clues: Array[ClueDefinition] = []
var _facilities: Dictionary[StringName, FacilityDefinition] = {}
var heroes: Dictionary[StringName, HeroDefinition] = {}
## Cidade procedural da partida (null no mundo fixo): o grupo do herói anda pelas ruas dela.
var city: CityLayout = null


## Carrega as definições padrão de res://data.
static func load_default() -> GameData:
	var data := GameData.new()
	data.balance = load(DEFAULT_BALANCE)
	data.scenario = load(DEFAULT_SCENARIO)
	data.world = load(DEFAULT_WORLD)
	for file: String in ResourceLoader.list_directory(FACILITIES_DIR):
		if file.ends_with(".tres"):
			var def: FacilityDefinition = load(FACILITIES_DIR.path_join(file))
			data.add_facility(def)
	for file: String in ResourceLoader.list_directory(EVENTS_DIR):
		if file.ends_with(".tres"):
			var ev: EventDefinition = load(EVENTS_DIR.path_join(file))
			data.events.append(ev)
	for file: String in ResourceLoader.list_directory(CLUES_DIR):
		if file.ends_with(".tres"):
			var clue: ClueDefinition = load(CLUES_DIR.path_join(file))
			data.clues.append(clue)
	for file: String in ResourceLoader.list_directory(HEROES_DIR):
		if file.ends_with(".tres"):
			var hero: HeroDefinition = load(HEROES_DIR.path_join(file))
			data.heroes[hero.id] = hero
	return data


func add_facility(def: FacilityDefinition) -> void:
	_facilities[def.id] = def


## Definição pelo ID; null se não existir.
func facility(id: StringName) -> FacilityDefinition:
	return _facilities.get(id)


func event(id: StringName) -> EventDefinition:
	for e: EventDefinition in events:
		if e.id == id:
			return e
	return null


func clue(id: StringName) -> ClueDefinition:
	for c: ClueDefinition in clues:
		if c.id == id:
			return c
	return null


func facility_ids() -> Array[StringName]:
	return _facilities.keys()
