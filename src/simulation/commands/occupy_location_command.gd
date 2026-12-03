class_name OccupyLocationCommand
extends Command
## Ocupa o local que o grupo do herói acabou de limpar (ADR-066), deixando soldados e
## suprimentos do grupo.

var location_id: StringName
var soldier_ids: Array[int] = []
var supplies: ResourceBag


func _init(id: StringName, soldiers: Array[int], bag: ResourceBag) -> void:
	location_id = id
	soldier_ids = soldiers
	supplies = bag


func validate(state: GameState, data: GameData) -> String:
	var p: PartyState = state.party
	if p == null or data.city == null:
		return "o grupo do herói não está fora"
	if not PostRules.can_hold(data, location_id):
		return "este tipo de local não pode ser ocupado"
	if PostRules.post_at(state, location_id) != null:
		return "o local já é um posto"
	if PartyRules.location_here(state, data) != location_id or p.cleared_location != location_id:
		return "vença primeiro a batalha deste local"
	if state.posts.size() >= PostRules.limit(state):
		return "limite de postos atingido (%d; suba o Centro logístico)" % PostRules.limit(state)
	if soldier_ids.size() < data.balance.post_min_garrison:
		return "a guarnição precisa de pelo menos %d soldados" % data.balance.post_min_garrison
	var reason: String = TransferPostCommand.check_soldiers(soldier_ids, p.members)
	if reason != "":
		return reason
	if not supplies.covers(ResourceBag.new()) or not p.supplies.covers(supplies):
		return "o grupo não leva esses suprimentos"
	return ""


func apply(state: GameState, data: GameData) -> void:
	PostRules.occupy(state, data, location_id, soldier_ids, supplies)
