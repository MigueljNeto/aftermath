class_name FinishBattleCommand
extends Command
## Aplica o resultado da batalha tática terminada (ADR-064). A interface depois passa 1 hora.

var battle: BattleState


func _init(finished: BattleState) -> void:
	battle = finished


func validate(state: GameState, _data: GameData) -> String:
	if state.party == null:
		return "o grupo do herói não está fora"
	if battle == null or not battle.is_over():
		return "a batalha não terminou"
	return ""


func apply(state: GameState, data: GameData) -> void:
	PartyRules.apply_battle(state, data, battle)
