class_name RevealNearbyEffect
extends EventEffect
## Revela um local ainda desconhecido de uma região vizinha à atual.


func apply(ctx: EffectContext) -> void:
	var world: WorldDefinition = ctx.data.world
	var here: RegionDefinition = world.region(ExpeditionQueries.current_region(ctx.expedition, ctx.data))
	var candidates: Array[StringName] = []
	for neighbor: StringName in here.neighbors:
		for l: LocationDefinition in world.locations_in(neighbor):
			if not ctx.state.world.location(l.id).discovered:
				candidates.append(l.id)
	if candidates.is_empty():
		ctx.note("O sinal leva a um lugar já conhecido.")
		return
	var chosen: StringName = candidates[ctx.expedition.rng.randi_range(0, candidates.size() - 1)]
	DiscoveryRules.explore_location(chosen, world, ctx.state.world)
	ctx.expedition.report.discovered.append(chosen)
	ctx.note("O sinal revelou: %s." % world.location(chosen).display_name)


func describe() -> String:
	return "revela um local vizinho"
