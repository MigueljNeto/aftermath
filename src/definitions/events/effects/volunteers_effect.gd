class_name VolunteersEffect
extends EventEffect
## Voluntários viram soldados (sem treino nem equipamento) e se juntam à expedição.

@export var count: int = 3


func apply(ctx: EffectContext) -> void:
	var region: RegionState = ctx.state.world.region(ExpeditionQueries.current_region(ctx.expedition, ctx.data))
	var n: int = count
	if region.survivors > 0:
		n = mini(n, region.survivors)
		region.survivors -= n
	for _i: int in n:
		var s := SoldierState.make(ctx.state.base.next_soldier_id, 0.0, 0.0)
		ctx.state.base.next_soldier_id += 1
		ctx.expedition.members.append(s)
		ctx.expedition.report.member_ids.append(s.id)
	ctx.note("%d voluntário(s) se juntam à expedição como soldados." % n)


func describe() -> String:
	return "+%d soldados sem treino" % count
