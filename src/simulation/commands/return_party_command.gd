class_name ReturnPartyCommand
extends Command
## Manda o grupo do herói voltar pelas ruas e entrar na base.


func validate(state: GameState, data: GameData) -> String:
	if state.party == null or data.city == null:
		return "o grupo do herói não está fora"
	if state.party.returning:
		return "o grupo já está voltando"
	var from := Vector2i(floori(state.party.tile.x), floori(state.party.tile.y))
	var home: Vector2i = PartyRules.home_tile(data)
	if from != home and CityPaths.find(data.city, from, home, BlockRules.tiles(state)).is_empty():
		return "não há caminho pelas ruas até a base"
	return ""


func apply(state: GameState, data: GameData) -> void:
	state.party.pursue_kind = &""
	state.party.task_kind = &""
	PartyRules.move_to(state, data, PartyRules.home_tile(data), true)
	if not state.party.is_moving():
		PartyRules.enter_base(state, data, state.party)
