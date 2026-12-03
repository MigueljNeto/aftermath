class_name InfectionRules
extends RefCounted
## Infecção dinâmica. Regras do Go
## (internal/sim/dynamics.go e combat.go) na escala de região:
##   - espalhamento: uma fração de cada região vai para as vizinhas (o total se conserva);
##   - atração: regiões sem humanos vizinhas de uma região com humanos (controle de uma
##     facção) mandam uma fração para ela, onde os infectados se acumulam e pressionam;
##   - sobreviventes dispersos das regiões sem controle viram infectados aos poucos;
##   - nível de infecção = infectados ÷ (tiles × densidade de referência);
##   - contágio na base: os infectados perto dela contaminam sobreviventes; cada caso é
##     tratado com medicamentos ou, sem eles, o sobrevivente morre e vira infectado.

const CONTAGION_WARNING_HOURS: int = 24


## Uma hora de infecção no mundo e de contágio na base.
static func tick(state: GameState, data: GameData) -> void:
	_move_infected(state, data)
	_infect_survivors(state, data)
	refresh_levels(state, data)
	tick_contagion(state, data)
	state.world.version += 1


## A região tem humanos (controle de uma facção)?
static func is_human(region: RegionState) -> bool:
	return region.controller != Faction.Kind.NONE


static func _move_infected(state: GameState, data: GameData) -> void:
	var b: BalanceConfig = data.balance
	var next: Dictionary[StringName, float] = {}
	for def: RegionDefinition in data.world.regions:
		next[def.id] = 0.0
	for def: RegionDefinition in data.world.regions:
		var r: RegionState = state.world.region(def.id)
		var n: float = r.infected
		if n <= 0.0:
			continue
		var stay: float = n
		if not def.neighbors.is_empty():
			var out: float = n * b.region_spread
			for nb: StringName in def.neighbors:
				next[nb] += out / def.neighbors.size()
			stay -= out
		if not is_human(r):
			var target: StringName = _human_neighbor(def, state)
			if target != &"":
				var move: float = n * b.region_attraction
				next[target] += move
				stay -= move
		next[def.id] += stay
	for id: StringName in next:
		state.world.region(id).infected = next[id]


## Primeira vizinha (na ordem da definição) com humanos; &"" se nenhuma.
static func _human_neighbor(def: RegionDefinition, state: GameState) -> StringName:
	for nb: StringName in def.neighbors:
		if is_human(state.world.region(nb)):
			return nb
	return &""


static func _infect_survivors(state: GameState, data: GameData) -> void:
	for def: RegionDefinition in data.world.regions:
		var r: RegionState = state.world.region(def.id)
		if is_human(r) or r.survivors <= 0:
			continue
		r.survivor_acc += r.survivors * data.balance.survivor_infection
		while r.survivor_acc >= 1.0 and r.survivors > 0:
			r.survivor_acc -= 1.0
			r.survivors -= 1
			r.infected += 1.0


## Recalcula o nível de infecção de cada região a partir dos infectados (Go: refreshInfection).
static func refresh_levels(state: GameState, data: GameData) -> void:
	for def: RegionDefinition in data.world.regions:
		var r: RegionState = state.world.region(def.id)
		r.infection = minf(1.0, r.infected / (def.area() * data.balance.max_infected_per_tile))


## Região da base (onde fica o local de origem das expedições).
static func base_region(data: GameData) -> StringName:
	return data.world.location(data.world.home_location).region_id


## Infectados perto da base (Go: ZoneThreat dentro de ThreatRadius).
static func infected_near_base(state: GameState, data: GameData) -> float:
	return state.world.region(base_region(data)).infected * data.balance.base_threat_share * base_area_scale(data)


## Fator de área da região da base: 1 no mundo fixo; a perto da base conta a densidade.
static func base_area_scale(data: GameData) -> float:
	var def: RegionDefinition = data.world.region(base_region(data))
	return data.balance.base_region_ref_area / maxf(1.0, def.area()) if def != null else 1.0


## Casos de contágio esperados por dia com a ameaça atual (Go: ContagionPerDay).
static func contagion_per_day(state: GameState, data: GameData) -> float:
	if state.base.population <= 0 or state.base.shelter_civilians:
		return 0.0
	var protection: float = BaseQueries.effect_total(state.base, data, FacilityEffect.CONTAGION_PROTECTION)
	return infected_near_base(state, data) * data.balance.contagion_rate * ResearchRules.contagion_factor(state.base) \
			* (1.0 - protection) * 24.0


## Uma hora de contágio (Go: contagion).
static func tick_contagion(state: GameState, data: GameData) -> void:
	var base: BaseState = state.base
	if base.population <= 0:
		return
	var b: BalanceConfig = data.balance
	base.contagion_acc += contagion_per_day(state, data) / 24.0
	var untreated: int = 0
	while base.contagion_acc >= 1.0 and base.population > 0:
		base.contagion_acc -= 1.0
		var medicine: float = base.stock.amount(ResourceType.Kind.MEDICINE)
		if medicine >= b.medicine_per_case:
			base.stock.set_amount(ResourceType.Kind.MEDICINE, medicine - b.medicine_per_case)
			continue
		base.population -= 1
		untreated += 1
		state.world.region(base_region(data)).infected += 1.0
	if untreated > 0 and (base.last_contagion_warning < 0
			or state.hour - base.last_contagion_warning >= CONTAGION_WARNING_HOURS):
		base.last_contagion_warning = state.hour
		state.events.add(state.hour, "Sem medicamentos: sobreviventes contaminados na base estão morrendo.", true)
