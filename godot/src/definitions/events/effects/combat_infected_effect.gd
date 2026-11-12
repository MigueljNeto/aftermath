class_name CombatInfectedEffect
extends EventEffect
## Combate contra um grupo de infectados: `multiplier` × a densidade de uma célula
## da região atual (combate 1×, 2×, 3×), resolvido pela regra de campo do Go.

@export var multiplier: float = 1.0


func apply(ctx: EffectContext) -> void:
	var region: StringName = ExpeditionQueries.current_region(ctx.expedition, ctx.data)
	var count: float = ExpeditionQueries.density(region, ctx.state.world, ctx.data) * multiplier
	ExpeditionCombat.fight_infected(ctx, region, count)


func describe() -> String:
	return "combate %s×" % str(multiplier).trim_suffix(".0")
