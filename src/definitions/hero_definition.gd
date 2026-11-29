class_name HeroDefinition
extends Resource
## Herói (ADR-060): personagem único, com arte própria, encontrado no mapa já com o elo.
## O elo define o tamanho do bônus (`BalanceConfig.hero_tier_bonus`) na sua frente.

enum Tier { BRONZE, SILVER, GOLD, DIAMOND, LEGENDARY }

const TIER_NAMES: Array[String] = ["Bronze", "Prata", "Ouro", "Diamante", "Lendário"]

@export var id: StringName
@export var display_name: String = ""
@export var tier: Tier = Tier.BRONZE
## Categoria soldado: vantagem nas expedições; os demais sofrem mais punição.
@export var soldier: bool = false
## Frente que o bônus melhora: &"troops" (eficácia dos soldados na defesa), &"food"...
@export var role: StringName = &"troops"
## Folha em assets/characters/<sheet>.png.
@export var sheet: String = ""


func tier_name() -> String:
	return TIER_NAMES[tier]
