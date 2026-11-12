class_name ChanceEffect
extends EventEffect
## Aplica os efeitos internos com uma chance (sorteada com o RNG da expedição).

@export_range(0.0, 1.0) var chance: float = 0.5
@export var effects: Array[EventEffect] = []


func apply(ctx: EffectContext) -> void:
	if ctx.expedition.rng.randf() < chance:
		for e: EventEffect in effects:
			e.apply(ctx)


func describe() -> String:
	var inner: PackedStringArray = []
	for e: EventEffect in effects:
		inner.append(e.describe())
	return "%d%% de chance: %s" % [roundi(chance * 100.0), ", ".join(inner)]
