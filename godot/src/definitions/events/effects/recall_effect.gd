class_name RecallEffect
extends EventEffect
## A expedição desiste do objetivo e volta para a base.


func apply(ctx: EffectContext) -> void:
	ExpeditionRules.turn_back(ctx.expedition, ctx.data)
	ctx.note("A expedição volta para a base.")


func describe() -> String:
	return "volta para a base"
