class_name ResearchRules
extends RefCounted
## Pesquisa (Fase 5d; Go: internal/sim/facilities_ext.go). Um projeto de cada vez; trocar
## perde o progresso. O Centro de pesquisa dá 3 pontos por dia por nível; enquanto há
## projeto, gasta 0,5 medicamento por ponto (no consumo diário, como no Go) e, sem
## medicamentos, para. Cada projeto concluído traz uma vantagem permanente.

const VACCINE: StringName = &"vaccine"
const FIELD_CARE: StringName = &"field_care"
const HOLLOW_POINT: StringName = &"hollow_point"
const HORDE_STUDY: StringName = &"horde_study"

## Projetos na ordem do Go: id → {name, effect, cost (pontos)}.
const PROJECTS: Dictionary = {
	VACCINE: {"name": "Vacina experimental", "effect": "Contágio na base −40%", "cost": 30.0},
	FIELD_CARE: {"name": "Tratamento de campo", "effect": "Feridos salvos: 35% → 55%", "cost": 30.0},
	HOLLOW_POINT: {"name": "Munição de alto impacto", "effect": "Abates contra infectados +25%", "cost": 40.0},
	HORDE_STUDY: {"name": "Estudo das hordas", "effect": "Hordas se formam 40% menos", "cost": 40.0},
}
## Efeitos (Go: contagionRate × 0,6; medicalSave 0,55; killsPerSoldier × 1,25; chance × 0,6).
const VACCINE_CONTAGION: float = 0.6
const FIELD_CARE_SAVE: float = 0.55
const HOLLOW_POINT_KILLS: float = 1.25
const HORDE_STUDY_CHANCE: float = 0.6

const RESEARCH_CENTER: StringName = &"research"


static func project_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in PROJECTS:
		out.append(id)
	return out


static func name_of(id: StringName) -> String:
	return PROJECTS[id]["name"]


static func effect_of(id: StringName) -> String:
	return PROJECTS[id]["effect"]


static func cost_of(id: StringName) -> float:
	return PROJECTS[id]["cost"]


static func is_done(base: BaseState, id: StringName) -> bool:
	return id in base.research_done


## Pontos por dia agora (0 sem projeto ou sem centro pronto).
static func rate(base: BaseState, data: GameData) -> float:
	if base.research_active == &"":
		return 0.0
	return BaseQueries.effect_total(base, data, FacilityEffect.RESEARCH_PER_DAY)


## Medicamentos por dia gastos pela pesquisa (entra no consumo diário).
static func medicine_per_day(base: BaseState, data: GameData) -> float:
	return rate(base, data) * data.balance.research_medicine_per_point


## Dias até concluir o projeto atual (-1 se parado).
static func days_left(base: BaseState, data: GameData) -> float:
	var r: float = rate(base, data)
	if r <= 0.0:
		return -1.0
	return (cost_of(base.research_active) - base.research_progress) / r


## Uma hora de pesquisa. Sem medicamentos no estoque, para.
static func tick(state: GameState, data: GameData) -> void:
	var base: BaseState = state.base
	var r: float = rate(base, data)
	if r <= 0.0 or base.stock.amount(ResourceType.Kind.MEDICINE) <= 0.0:
		return
	base.research_progress += r / 24.0
	var id: StringName = base.research_active
	if base.research_progress >= cost_of(id):
		base.research_done.append(id)
		base.research_active = &""
		base.research_progress = 0.0
		state.events.add(state.hour, "Pesquisa concluída: %s (%s)." % [name_of(id), effect_of(id)], false)


# --- efeitos nas outras regras -------------------------------------------------

static func contagion_factor(base: BaseState) -> float:
	return VACCINE_CONTAGION if is_done(base, VACCINE) else 1.0


static func medical_save(base: BaseState, b: BalanceConfig) -> float:
	return FIELD_CARE_SAVE if is_done(base, FIELD_CARE) else b.medical_save


static func kills_per_soldier(base: BaseState, b: BalanceConfig) -> float:
	return b.kills_per_soldier * (HOLLOW_POINT_KILLS if is_done(base, HOLLOW_POINT) else 1.0)


static func horde_chance_factor(base: BaseState) -> float:
	return HORDE_STUDY_CHANCE if is_done(base, HORDE_STUDY) else 1.0
