class_name CombatRebelsEffect
extends EventEffect
## Combate contra um grupo rebelde (Go: grupo mínimo de incursão; recuam ao perder metade).


func apply(ctx: EffectContext) -> void:
	ExpeditionCombat.fight_rebels(ctx)


func describe() -> String:
	return "combate contra rebeldes"
