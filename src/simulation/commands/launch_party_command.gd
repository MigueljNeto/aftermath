class_name LaunchPartyCommand
extends Command
## O herói sai da base com até 10 soldados e a mochila (ADR-063), na cidade procedural.

var hero: StringName
var soldier_ids: Array[int] = []
var supplies: ResourceBag


func _init(hero_id: StringName, soldiers: Array[int], bag: ResourceBag) -> void:
	hero = hero_id
	soldier_ids = soldiers
	supplies = bag


func validate(state: GameState, data: GameData) -> String:
	if data.city == null:
		return "o grupo do herói só anda na cidade procedural"
	if state.party != null:
		return "o grupo do herói já está fora"
	if hero == &"":
		if state.fallen_hero == &"":
			return "o grupo precisa de um herói"
		if soldier_ids.is_empty():
			return "o grupo de resgate precisa de pelo menos 1 soldado"
	elif not hero in state.base.heroes or not data.heroes.has(hero):
		return "herói indisponível"
	if soldier_ids.size() > data.balance.party_max_soldiers:
		return "o grupo leva no máximo %d soldados" % data.balance.party_max_soldiers
	var seen: Dictionary[int, bool] = {}
	for id: int in soldier_ids:
		if seen.has(id):
			return "soldado repetido"
		seen[id] = true
		var found: bool = false
		for s: SoldierState in state.base.soldiers:
			found = found or s.id == id
		if not found:
			return "soldado indisponível"
	if not supplies.covers(ResourceBag.new()):
		return "suprimentos inválidos"
	var room: float = PartyRules.capacity(soldier_ids.size(), data.balance)
	if PartyRules.load_of(supplies) > room + 0.001:
		return "a mochila do grupo leva no máximo %d" % roundi(room)
	if PartyRules.home_tile(data) == Vector2i(-1, -1):
		return "a base não tem saída para a rua"
	return Command.affordable(state.base.stock, supplies)


func apply(state: GameState, data: GameData) -> void:
	PartyRules.launch(state, data, hero, soldier_ids, supplies)
