class_name BalancedStrategy
extends BalanceStrategy
## Equilibrado: o Construtor + uma expedição por vez + pesquisa (Tratamento de campo →
## Estudo das hordas → Munição de alto impacto → Vacina). O Centro de pesquisa entra na
## lista de obras logo depois do Quartel (no fim, nunca dava tempo de pesquisar).

const PRIORITY: Array[StringName] = [&"farm", &"shelter", &"fortification", &"barracks",
		&"research", &"workshop", &"logistics"]

const RESEARCH: Array[StringName] = [&"field_care", &"horde_study", &"hollow_point", &"vaccine"]


func id() -> String:
	return "equilibrado"


func routine(sim: Simulation) -> void:
	try_upgrade(sim, PRIORITY)
	try_recruit(sim)
	try_research(sim, RESEARCH)
	try_expedition(sim, 1)
