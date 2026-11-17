class_name BalancedStrategy
extends BalanceStrategy
## Equilibrado: o Construtor + uma expedição por vez + pesquisa (Tratamento de campo →
## Estudo das hordas → Munição de alto impacto → Vacina).

const RESEARCH: Array[StringName] = [&"field_care", &"horde_study", &"hollow_point", &"vaccine"]


func id() -> String:
	return "equilibrado"


func routine(sim: Simulation) -> void:
	try_upgrade(sim, BuilderStrategy.PRIORITY)
	try_recruit(sim)
	try_research(sim, RESEARCH)
	try_expedition(sim, 1)
