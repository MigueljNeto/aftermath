class_name ResolveContactCommand
extends Command
## Resposta ao contato do grupo do herói: lutar (a interface abre a batalha) ou recuar.

var fight: bool


func _init(should_fight: bool) -> void:
	fight = should_fight


func validate(state: GameState, data: GameData) -> String:
	if state.party == null or data.city == null or not state.party.has_contact():
		return "não há contato a responder"
	return ""


func apply(state: GameState, data: GameData) -> void:
	var kind: StringName = state.party.contact_kind
	if not fight:
		PartyRules.retreat(state, data)
	elif kind == &"post_horde" or kind == &"post_raid":
		PartyRules.move_to_post(state, data, state.party.contact_region)
