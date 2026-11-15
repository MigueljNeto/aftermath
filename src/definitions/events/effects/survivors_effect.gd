class_name SurvivorsEffect
extends EventEffect
## Sobreviventes acompanham a expedição e entram na base no retorno (se o abrigo
## comportar). Viajando, comem como soldados. Saem dos sobreviventes da região.

@export var min_count: int = 1
@export var max_count: int = 1


func apply(ctx: EffectContext) -> void:
	var region: RegionState = ctx.state.world.region(ExpeditionQueries.current_region(ctx.expedition, ctx.data))
	var n: int = ctx.expedition.rng.randi_range(min_count, max_count)
	if region.survivors > 0:
		n = mini(n, region.survivors)
		region.survivors -= n
	ctx.expedition.survivors += n
	ctx.note("%d sobrevivente(s) seguem com a expedição." % n)


func describe() -> String:
	if min_count == max_count:
		return "+%d sobrevivente(s)" % min_count
	return "+%d a %d sobreviventes" % [min_count, max_count]
