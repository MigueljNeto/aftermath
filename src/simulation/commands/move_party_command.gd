class_name MovePartyCommand
extends Command
## Manda o grupo do herói andar até um piso da cidade (a rua mais perto do ponto escolhido).

var target: Vector2i


func _init(tile: Vector2i) -> void:
	target = tile


func validate(state: GameState, data: GameData) -> String:
	if state.party == null or data.city == null:
		return "o grupo do herói não está fora"
	var road: Vector2i = CityPaths.nearest_road(data.city, target)
	if road == Vector2i(-1, -1):
		return "não há rua perto deste ponto"
	var from := Vector2i(floori(state.party.tile.x), floori(state.party.tile.y))
	if road != from and CityPaths.find(data.city, from, road, BlockRules.tiles(state)).is_empty():
		return "não há caminho pelas ruas até este ponto"
	return ""


func apply(state: GameState, data: GameData) -> void:
	state.party.pursue_kind = &""
	PartyRules.move_to(state, data, CityPaths.nearest_road(data.city, target))
