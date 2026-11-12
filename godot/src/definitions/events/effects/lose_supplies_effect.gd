class_name LoseSuppliesEffect
extends EventEffect
## Perde uma fração de todos os suprimentos levados.

@export_range(0.0, 1.0) var fraction: float = 0.5


func apply(ctx: EffectContext) -> void:
	ctx.expedition.supplies = ctx.expedition.supplies.scale(1.0 - fraction)
	ctx.note("A expedição entregou %d%% dos suprimentos." % roundi(fraction * 100.0))


func describe() -> String:
	return "perde %d%% dos suprimentos" % roundi(fraction * 100.0)
