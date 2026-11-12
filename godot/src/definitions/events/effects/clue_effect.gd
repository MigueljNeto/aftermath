class_name ClueEffect
extends EventEffect
## Chance de encontrar uma pista ainda não encontrada (Q10).

@export_range(0.0, 1.0) var chance: float = 1.0


func apply(ctx: EffectContext) -> void:
	if chance < 1.0 and ctx.expedition.rng.randf() >= chance:
		ctx.note("Nada de útil nos registros.")
		return
	for clue: ClueDefinition in ctx.data.clues:
		if not clue.id in ctx.state.clues:
			ctx.state.clues.append(clue.id)
			ctx.expedition.report.clues.append(clue.id)
			ctx.note("Pista encontrada: %s" % clue.text)
			return
	ctx.note("Nada que já não se soubesse.")


func describe() -> String:
	return "pista" if chance >= 1.0 else "%d%% de chance de pista" % roundi(chance * 100.0)
