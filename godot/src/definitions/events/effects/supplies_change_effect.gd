class_name SuppliesChangeEffect
extends EventEffect
## Muda os suprimentos levados (ex.: −5 alimentos para um sobrevivente).

@export var amounts: ResourceAmounts


func apply(ctx: EffectContext) -> void:
	var bag: ResourceBag = ctx.expedition.supplies.add(amounts.to_bag())
	for kind: ResourceType.Kind in ResourceType.all():
		bag.set_amount(kind, maxf(0.0, bag.amount(kind)))
	ctx.expedition.supplies = bag


func describe() -> String:
	var parts: PackedStringArray = []
	var bag: ResourceBag = amounts.to_bag()
	for kind: ResourceType.Kind in ResourceType.all():
		var v: float = bag.amount(kind)
		if v != 0.0:
			parts.append("%s%d %s" % ["+" if v > 0 else "−", absi(roundi(v)), ResourceType.display_name(kind).to_lower()])
	return ", ".join(parts)
