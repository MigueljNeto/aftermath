class_name TransferPostCommand
extends Command
## Troca soldados e recursos entre o grupo do herói e um posto onde ele está (ADR-066).
## Tirar toda a guarnição abandona o posto.

var location_id: StringName
var to_post: Array[int] = []
var to_party: Array[int] = []
var bag_to_post: ResourceBag
var bag_to_party: ResourceBag


func _init(id: StringName, soldiers_in: Array[int], soldiers_out: Array[int], bag_in: ResourceBag,
		bag_out: ResourceBag) -> void:
	location_id = id
	to_post = soldiers_in
	to_party = soldiers_out
	bag_to_post = bag_in
	bag_to_party = bag_out


func validate(state: GameState, data: GameData) -> String:
	var p: PartyState = state.party
	var post: PostState = PostRules.post_at(state, location_id)
	if p == null or post == null or PartyRules.location_here(state, data) != location_id:
		return "o grupo precisa estar parado no posto"
	var reason: String = check_soldiers(to_post, p.members)
	if reason == "":
		reason = check_soldiers(to_party, post.garrison)
	if reason != "":
		return reason
	var left: int = post.garrison.size() + to_post.size() - to_party.size()
	if left > 0 and left < data.balance.post_min_garrison:
		return "a guarnição precisa de pelo menos %d soldados (ou nenhum, para abandonar)" % data.balance.post_min_garrison
	if p.members.size() - to_post.size() + to_party.size() > data.balance.party_max_soldiers:
		return "o grupo leva no máximo %d soldados" % data.balance.party_max_soldiers
	if not bag_to_post.covers(ResourceBag.new()) or not bag_to_party.covers(ResourceBag.new()):
		return "quantidades inválidas"
	if not p.supplies.covers(bag_to_post):
		return "o grupo não leva esses suprimentos"
	if not post.stock.covers(bag_to_party):
		return "o posto não tem esses recursos"
	var load: float = PartyRules.load_of(p.supplies) - PartyRules.load_of(bag_to_post) + PartyRules.load_of(bag_to_party)
	var room: float = PartyRules.capacity(p.members.size() - to_post.size() + to_party.size(), data.balance)
	if load > room + 0.001:
		return "a mochila do grupo leva no máximo %d" % roundi(room)
	return ""


func apply(state: GameState, _data: GameData) -> void:
	PostRules.transfer(state, PostRules.post_at(state, location_id), to_post, to_party, bag_to_post, bag_to_party)


static func check_soldiers(ids: Array[int], pool: Array[SoldierState]) -> String:
	var seen: Dictionary[int, bool] = {}
	for id: int in ids:
		if seen.has(id):
			return "soldado repetido"
		seen[id] = true
		var found: bool = false
		for s: SoldierState in pool:
			found = found or s.id == id
		if not found:
			return "soldado indisponível"
	return ""
