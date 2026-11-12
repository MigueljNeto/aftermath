class_name EconomyRules
extends RefCounted
## Aplica o saldo ao estoque, hora a hora. Go: applyEconomy (internal/sim/tick.go).

const FOOD_OUT: int = 1
const AMMO_OUT: int = 2


## Aplica 1/24 do saldo diário, limitado entre 0 e a capacidade do armazém.
## Devolve FOOD_OUT/AMMO_OUT (combináveis) quando o recurso zerou e o saldo é negativo.
static func apply_hour(state: GameState, data: GameData) -> int:
	var base: BaseState = state.base
	var hourly: ResourceBag = BaseQueries.daily_balance(base, data).net().scale(1.0 / 24.0)
	var limit: float = BaseQueries.storage_capacity(base, data)
	var shortage: int = 0
	for kind: ResourceType.Kind in ResourceType.all():
		var delta: float = hourly.amount(kind)
		var value: float = base.stock.amount(kind) + delta
		if value <= 0.0:
			value = 0.0
			if delta < 0.0:
				if kind == ResourceType.Kind.FOOD:
					shortage |= FOOD_OUT
				elif kind == ResourceType.Kind.AMMO:
					shortage |= AMMO_OUT
		base.stock.set_amount(kind, minf(value, limit))
	return shortage
