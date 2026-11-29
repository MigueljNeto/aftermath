class_name EnterLocationCommand
extends Command
## Entrar no local onde o grupo do herói está (ADR-065). Só valida: a interface abre a
## batalha do local e o resultado vem por FinishBattleCommand.

var location_id: StringName


func _init(id: StringName) -> void:
	location_id = id


func validate(state: GameState, data: GameData) -> String:
	var p: PartyState = state.party
	if p == null or data.city == null:
		return "o grupo do herói não está fora"
	if p.has_contact():
		return "responda primeiro ao contato"
	if PartyRules.location_here(state, data) != location_id:
		return "o grupo precisa estar parado na entrada do local"
	if PostRules.post_at(state, location_id) != null:
		return "o local é um posto seu"
	var type: LocationTypeDefinition = data.world.location_type(data.world.location(location_id).type_id)
	if not type.lootable:
		return "não há o que saquear aqui"
	if state.world.location(location_id).stock.is_zero():
		return "o local já foi esvaziado"
	if PartyRules.load_of(p.supplies) >= PartyRules.capacity(p.members.size(), data.balance) - 0.5:
		return "a mochila está cheia"
	return ""
