class_name LaunchExpeditionCommand
extends Command
## Envia uma expedição: soldados escolhidos e suprimentos saem da base.

const ERR_DESTINATION: String = "destino inválido"
const ERR_HOME: String = "a expedição já está na base"
const ERR_NO_ROUTE: String = "não há rota conhecida até o destino"
const ERR_SOLDIER: String = "soldado indisponível"
const ERR_DUPLICATE: String = "soldado repetido"
const ERR_NEGATIVE: String = "suprimentos inválidos"
const ERR_NO_HORDE: String = "não há horda se reunindo neste local"

var destination: StringName
var objective: ExpeditionState.Objective
var soldier_ids: Array[int] = []
var supplies: ResourceBag


func _init(dest: StringName, obj: ExpeditionState.Objective, soldiers: Array[int], bag: ResourceBag) -> void:
	destination = dest
	objective = obj
	soldier_ids = soldiers
	supplies = bag


func validate(state: GameState, data: GameData) -> String:
	var world: WorldDefinition = data.world
	if world.location(destination) == null:
		return ERR_DESTINATION
	if destination == world.home_location:
		return ERR_HOME
	var path: Dictionary = WorldQueries.shortest_path(world.home_location, destination, world, data.balance,
			state.world, true)
	var hours: int = path["hours"]
	if hours < 0:
		return ERR_NO_ROUTE
	var minimum: int = data.balance.min_expedition
	if soldier_ids.size() < minimum:
		return "a expedição precisa de pelo menos %d soldados" % minimum
	var seen: Dictionary[int, bool] = {}
	for id: int in soldier_ids:
		if seen.has(id):
			return ERR_DUPLICATE
		seen[id] = true
		var found: bool = false
		for s: SoldierState in state.base.soldiers:
			found = found or s.id == id
		if not found:
			return ERR_SOLDIER
	if objective == ExpeditionState.Objective.STRIKE and HordeRules.gathering_at(state, destination) == null:
		return ERR_NO_HORDE
	if not supplies.covers(ResourceBag.new()):
		return ERR_NEGATIVE
	return Command.affordable(state.base.stock, supplies)


func apply(state: GameState, data: GameData) -> void:
	ExpeditionRules.launch(state, data, destination, objective, soldier_ids, supplies)
