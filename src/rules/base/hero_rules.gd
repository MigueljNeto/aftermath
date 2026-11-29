class_name HeroRules
extends RefCounted
## Heróis na base (ADR-060): cada um dá o bônus do seu elo à sua frente. Por ora só a
## frente &"troops": a eficácia dos soldados na defesa da base, somada à da patente.


## O que cada frente melhora, para a interface.
const ROLE_TEXT: Dictionary[StringName, String] = {
	&"troops": "eficácia dos soldados na defesa da base",
}


static func bonus(def: HeroDefinition, b: BalanceConfig) -> float:
	return b.hero_tier_bonus[def.tier]


## Heróis da base com definição conhecida.
static func at_base(state: GameState, data: GameData) -> Array[HeroDefinition]:
	var out: Array[HeroDefinition] = []
	for id: StringName in state.base.heroes:
		if data.heroes.has(id):
			out.append(data.heroes[id])
	return out


## "+50% de eficácia dos soldados na defesa da base".
static func effect_text(def: HeroDefinition, b: BalanceConfig) -> String:
	return "+%d%% de %s" % [roundi(bonus(def, b) * 100.0), ROLE_TEXT.get(def.role, String(def.role))]


static func troop_bonus(state: GameState, data: GameData) -> float:
	var total: float = 0.0
	for def: HeroDefinition in at_base(state, data):
		if def.role == &"troops":
			total += bonus(def, data.balance)
	return total


## Herói resgatado: entra na base (cada um só uma vez). Devolve se entrou.
static func join(state: GameState, data: GameData, id: StringName) -> bool:
	if not data.heroes.has(id) or id in state.base.heroes:
		return false
	state.base.heroes.append(id)
	return true
