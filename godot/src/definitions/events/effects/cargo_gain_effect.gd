class_name CargoGainEffect
extends EventEffect
## Um achado que vai para a carga (até a capacidade), qualquer que seja o objetivo.

@export var resource: StringName = &"fuel"
@export var min_amount: int = 10
@export var max_amount: int = 20


func apply(ctx: EffectContext) -> void:
	var kind: ResourceType.Kind = ResourceType.from_id(resource) as ResourceType.Kind
	var found: float = ctx.expedition.rng.randi_range(min_amount, max_amount)
	var room: float = ExpeditionQueries.cargo_room(ctx.expedition, ctx.data)
	var taken: float = minf(found, room)
	ctx.expedition.cargo.set_amount(kind, ctx.expedition.cargo.amount(kind) + taken)
	var name: String = ResourceType.display_name(kind).to_lower()
	if taken < found:
		ctx.note("Achado: %d de %s, mas só coube %d na carga." % [roundi(found), name, roundi(taken)])
	else:
		ctx.note("Achado: %d de %s." % [roundi(taken), name])


func describe() -> String:
	var name: String = ResourceType.display_name(ResourceType.from_id(resource) as ResourceType.Kind).to_lower()
	return "+%d a %d %s" % [min_amount, max_amount, name]
