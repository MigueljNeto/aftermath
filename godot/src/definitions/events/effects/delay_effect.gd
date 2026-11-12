class_name DelayEffect
extends EventEffect
## A expedição fica parada por algumas horas (o desgaste continua).

@export var hours: int = 1


func apply(ctx: EffectContext) -> void:
	ctx.expedition.wait_hours += hours


func describe() -> String:
	return "+%d h" % hours
