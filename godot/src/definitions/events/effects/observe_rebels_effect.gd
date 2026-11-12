class_name ObserveRebelsEffect
extends EventEffect
## Registra quantos soldados os rebeldes têm na região atual.


func apply(ctx: EffectContext) -> void:
	var region: RegionState = ctx.state.world.region(ExpeditionQueries.current_region(ctx.expedition, ctx.data))
	ctx.note("Os rebeldes têm cerca de %d soldados aqui." % region.faction_soldiers)


func describe() -> String:
	return "informação sobre os rebeldes"
