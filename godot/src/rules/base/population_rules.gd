class_name PopulationRules
extends RefCounted
## Chegada de sobreviventes e fome. Go: tickRefugees e tickFamine (internal/sim/tick.go).


## Chega 1 sobrevivente por intervalo, se houver comida e vaga no abrigo.
static func tick_refugees(state: GameState, data: GameData, food_out: bool) -> void:
	var base: BaseState = state.base
	if food_out or base.population >= BaseQueries.housing_capacity(base, data):
		base.refugee_hours = 0
		return
	base.refugee_hours += 1
	if base.refugee_hours >= data.balance.refugee_interval_hours:
		base.refugee_hours = 0
		base.population += 1


## A cada intervalo sem comida morre uma fração (mínimo 1) dos civis e dos soldados.
## Os soldados que morrem são sorteados com o RNG da partida (determinístico).
static func tick_famine(state: GameState, data: GameData, food_out: bool) -> void:
	var base: BaseState = state.base
	if not food_out:
		base.famine_hours = 0
		return
	base.famine_hours += 1
	if base.famine_hours % data.balance.famine_interval_hours != 0:
		return
	var civilians: int = loss_of(base.population, data.balance.famine_loss)
	base.population -= civilians
	var soldiers: int = loss_of(base.soldiers.size(), data.balance.famine_loss)
	for _i: int in soldiers:
		base.soldiers.remove_at(state.rng.randi_range(0, base.soldiers.size() - 1))
	state.events.add(state.hour,
			"Fome na base: %d sobreviventes e %d soldados morreram." % [civilians, soldiers], true)


## Perda por fome: `fraction` de n, arredondada, no mínimo 1 (se houver alguém). Go: lossOf.
static func loss_of(n: int, fraction: float) -> int:
	if n == 0:
		return 0
	return maxi(1, roundi(n * fraction))
