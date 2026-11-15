class_name EffectContext
extends RefCounted
## O que um efeito de acontecimento pode ver e alterar.

var state: GameState
var data: GameData
var expedition: ExpeditionState


static func make(game_state: GameState, game_data: GameData, exp: ExpeditionState) -> EffectContext:
	var ctx := EffectContext.new()
	ctx.state = game_state
	ctx.data = game_data
	ctx.expedition = exp
	return ctx


## Registra uma linha no relatório da expedição.
func note(text: String) -> void:
	expedition.report.add_line(state.hour, text)
