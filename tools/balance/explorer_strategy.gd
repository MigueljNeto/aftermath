class_name ExplorerStrategy
extends BalanceStrategy
## Explorador: até 2 expedições ao mesmo tempo, sem obras, recrutamento ou pesquisa.

const MAX_ACTIVE: int = 2


func id() -> String:
	return "explorador"


func routine(sim: Simulation) -> void:
	try_expedition(sim, MAX_ACTIVE)
