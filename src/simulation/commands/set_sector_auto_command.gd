class_name SetSectorAutoCommand
extends Command
## Liga ou desliga a distribuição automática dos soldados pelos lados (ADR-059). Ligar
## redistribui na hora pela demanda atual.

var on: bool


func _init(turn_on: bool) -> void:
	on = turn_on


func validate(_state: GameState, _data: GameData) -> String:
	return ""


func apply(state: GameState, data: GameData) -> void:
	if state.base.sector_auto == on:
		return
	state.base.sector_auto = on
	if on:
		SectorRules.redistribute(state, data)
		state.base.sector_plan = SectorRules.plan(state, data)
