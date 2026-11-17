class_name BuilderStrategy
extends BalanceStrategy
## Construtor: restaura e melhora instalações por prioridade (a de menor nível primeiro;
## empate pela ordem) e recruta quando há vaga. Sem expedições.

const PRIORITY: Array[StringName] = [&"farm", &"shelter", &"fortification", &"barracks",
		&"workshop", &"logistics", &"research"]


func id() -> String:
	return "construtor"


func routine(sim: Simulation) -> void:
	try_upgrade(sim, PRIORITY)
	try_recruit(sim)
