class_name SetDefenseOrderCommand
extends Command
## Liga ou desliga uma ordem de defesa (ADR-057): só se liga durante um ataque à base.

const ORDERS: Dictionary[StringName, String] = {
	&"focus_fire": "Fogo concentrado",
	&"shelter_civilians": "Civis recolhidos ao abrigo",
	&"floodlights": "Holofotes",
}

var order: StringName
var on: bool


func _init(order_id: StringName, turn_on: bool) -> void:
	order = order_id
	on = turn_on


func validate(state: GameState, _data: GameData) -> String:
	if not ORDERS.has(order):
		return "ordem desconhecida"
	if on and not DefenseRules.under_attack(state):
		return "só durante um ataque à base"
	return ""


func apply(state: GameState, _data: GameData) -> void:
	var current: Variant = state.base.get(order)
	if current is bool and current == on:
		return
	state.base.set(order, on)
	state.events.add(state.hour, "%s: %s." % [ORDERS[order], "ordem dada" if on else "ordem suspensa"], false)
