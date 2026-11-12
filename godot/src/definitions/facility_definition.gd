class_name FacilityDefinition
extends Resource
## Tipo de instalação da base (DEFINIÇÃO, ADR-020). O estado de cada instalação
## (nível, obra) fica em FacilityState, que referencia esta definição pelo `id`.
##
## Fórmulas do Go (internal/sim/facility.go), com o nível 0 = inoperante (Q4):
##   custo de L → L+1    = base_cost × max(L, 1)
##   duração da obra     = horas por nível (BalanceConfig) × max(L, 1)
##   manutenção diária   = upkeep_per_level × L
## Restaurar (0 → 1) custa e dura o mesmo que o BuildFacility do Go.

## Chave estável (save e mapa da base). Não renomeie.
@export var id: StringName
@export var display_name: String
@export_multiline var description: String
@export_range(1, 10) var max_level: int = 5
@export var base_cost: ResourceAmounts
@export var upkeep_per_level: ResourceAmounts
@export var effects: Array[FacilityEffect] = []
## Visual de cada nível; índice = nível (0 = inoperante/em ruínas).
@export var level_textures: Array[Texture2D] = []


func upgrade_cost(level: int) -> ResourceBag:
	return base_cost.to_bag().scale(maxi(level, 1))


func build_hours(level: int, balance: BalanceConfig) -> int:
	return balance.build_hours_per_level * maxi(level, 1)


func upkeep(level: int) -> ResourceBag:
	return upkeep_per_level.to_bag().scale(level)


## Valor do efeito no nível (0 se a instalação não tem esse efeito).
func effect(stat: StringName, level: int) -> float:
	for e: FacilityEffect in effects:
		if e.stat == stat:
			return e.value_at(level)
	return 0.0


func texture_for(level: int) -> Texture2D:
	if level_textures.is_empty():
		return null
	return level_textures[clampi(level, 0, level_textures.size() - 1)]
