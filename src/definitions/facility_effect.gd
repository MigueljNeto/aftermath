class_name FacilityEffect
extends Resource
## Efeito de uma instalação que cresce com o nível: valor = base + per_level × nível.
## Todos os efeitos do projeto Go têm essa forma (internal/sim/balance.go e
## facilities_ext.go). Uma instalação inoperante (nível 0) não tem efeito.

enum Format { INTEGER, PERCENT }

## Identificador que as regras consultam (ver FacilityEffect.Stat).
@export var stat: StringName
## Texto exibido no painel da instalação.
@export var label: String
@export var base: float = 0.0
@export var per_level: float = 0.0
@export var format: Format = Format.INTEGER

## Efeitos que as regras da base consultam. Uma definição com outro `stat`
## é recusada pelo teste de conteúdo.
const SOLDIER_CAPACITY: StringName = &"soldier_capacity"
const TRAINING_BONUS: StringName = &"training_bonus"
const HOUSING_CAPACITY: StringName = &"housing_capacity"
const CONTAGION_PROTECTION: StringName = &"contagion_protection"
const EQUIP_PER_DAY: StringName = &"equip_per_day"
const STORAGE_BONUS: StringName = &"storage_bonus"
const RATIONING: StringName = &"rationing"
## Fase 5d: pontos de pesquisa por dia (Centro de pesquisa) e fortificações.
const RESEARCH_PER_DAY: StringName = &"research_per_day"
const DEFENSE_LOSS_CUT: StringName = &"defense_loss_cut"
const BREACH_RESISTANCE: StringName = &"breach_resistance"
const HUMAN_DAMAGE_CUT: StringName = &"human_damage_cut"
## Produção diária de um recurso: "production_" + ID do recurso (ResourceType.id_of),
## por exemplo &"production_food". Ver production_stat().
const PRODUCTION_PREFIX: String = "production_"
const KNOWN_STATS: Array[StringName] = [SOLDIER_CAPACITY, TRAINING_BONUS, HOUSING_CAPACITY,
		CONTAGION_PROTECTION, EQUIP_PER_DAY, STORAGE_BONUS, RATIONING,
		RESEARCH_PER_DAY, DEFENSE_LOSS_CUT, BREACH_RESISTANCE, HUMAN_DAMAGE_CUT,
		&"production_food", &"production_materials", &"production_fuel",
		&"production_medicine", &"production_ammo"]


## ID do efeito de produção diária do recurso.
static func production_stat(kind: ResourceType.Kind) -> StringName:
	return StringName(PRODUCTION_PREFIX + String(ResourceType.id_of(kind)))


func value_at(level: int) -> float:
	if level < 1:
		return 0.0
	return base + per_level * level


static func make(stat_id: StringName, text: String, base_value: float, per: float,
		fmt: Format = Format.INTEGER) -> FacilityEffect:
	var e := FacilityEffect.new()
	e.stat = stat_id
	e.label = text
	e.base = base_value
	e.per_level = per
	e.format = fmt
	return e
