class_name BaseQueries
extends RefCounted
## Consultas puras sobre a base (não alteram o estado). Usadas pelas regras e
## pela interface, para que as duas mostrem sempre os mesmos números.

const BARRACKS: StringName = &"barracks"
const SHELTER: StringName = &"shelter"
const WORKSHOP: StringName = &"workshop"
const LOGISTICS: StringName = &"logistics"
const FARM: StringName = &"farm"


## Soma de um efeito sobre todas as instalações da base.
static func effect_total(base: BaseState, data: GameData, stat: StringName) -> float:
	var total: float = 0.0
	for f: FacilityState in base.facilities:
		var def: FacilityDefinition = data.facility(f.id)
		if def != null:
			total += def.effect(stat, f.level)
	return total


## Go: SoldierCapacity (quartel: 20 + 20 × nível).
static func soldier_capacity(base: BaseState, data: GameData) -> int:
	return roundi(effect_total(base, data, FacilityEffect.SOLDIER_CAPACITY))


## Go: HousingCapacity (abrigo: 100 + 100 × nível).
static func housing_capacity(base: BaseState, data: GameData) -> int:
	return roundi(effect_total(base, data, FacilityEffect.HOUSING_CAPACITY))


## Go: StorageCapacity (500 + 400 × nível do centro logístico).
static func storage_capacity(base: BaseState, data: GameData) -> float:
	return data.balance.base_storage + effect_total(base, data, FacilityEffect.STORAGE_BONUS)


## Fração do consumo da população poupada pelo racionamento. Go: RationingPerLevel × nível.
static func rationing(base: BaseState, data: GameData) -> float:
	return effect_total(base, data, FacilityEffect.RATIONING)


## Ganho diário de treino. Go: TrainingRate = TrainingPerDay × (1 + bônus do quartel).
static func training_rate(base: BaseState, data: GameData) -> float:
	return data.balance.training_per_day * (1.0 + effect_total(base, data, FacilityEffect.TRAINING_BONUS))


## Lotes que cabem na fila do quartel. Go: MaxRecruitQueue = nível do quartel.
static func max_recruit_queue(base: BaseState) -> int:
	return base.facility_level(BARRACKS)


## Soldados em treinamento: há quartel operante e o soldado ainda não chegou ao máximo.
## Go: unitTraining (lá por unidade; aqui por soldado, com a mesma taxa).
static func soldiers_in_training(base: BaseState) -> int:
	if base.facility_level(BARRACKS) < 1:
		return 0
	var n: int = 0
	for s: SoldierState in base.soldiers:
		if s.training < 1.0:
			n += 1
	return n


## Soldados por dia que a oficina pode equipar agora (0 se não há quem equipar).
## Go: workshopDemand.
static func workshop_demand(base: BaseState, data: GameData) -> float:
	var rate: float = WorkRules.staffed_effect(base, data, FacilityEffect.EQUIP_PER_DAY)
	if rate <= 0.0:
		return 0.0
	for s: SoldierState in base.soldiers:
		if s.equipment < 1.0:
			return rate
	return 0.0


## Produção diária: a do posto (cenário) + a das instalações produtoras, cada uma
## rendendo pelos trabalhadores que tem (WorkRules).
## As expedições trarão recursos à parte.
## Com os civis recolhidos no abrigo (ordem de defesa), a produção para.
static func production(base: BaseState, data: GameData) -> ResourceBag:
	if base.shelter_civilians:
		return ResourceBag.new()
	var bag: ResourceBag = data.scenario.base_production.to_bag().scale(WorkRules.factor(base, data, WorkRules.POST))
	for kind: ResourceType.Kind in ResourceType.all():
		var extra: float = WorkRules.staffed_effect(base, data, FacilityEffect.production_stat(kind))
		bag.set_amount(kind, bag.amount(kind) + extra)
	return bag


## Saldo diário com o estado atual. Go: DailyBalance (economy.go).
static func daily_balance(base: BaseState, data: GameData) -> DailyBalance:
	var b := DailyBalance.new()
	b.production = production(base, data)
	for f: FacilityState in base.facilities:
		var def: FacilityDefinition = data.facility(f.id)
		if def != null:
			b.upkeep = b.upkeep.add(def.upkeep(f.level))
	var ration: float = 1.0 - rationing(base, data)
	var consumption: ResourceBag = data.balance.civilian_upkeep.to_bag().scale(base.population * ration)
	consumption = consumption.add(data.balance.soldier_upkeep.to_bag().scale(base.soldiers.size()))
	# Turno noturno: quem trabalha à noite come mais (ADR-057).
	var night_food: float = data.balance.civilian_upkeep.food * WorkRules.night_workers(base, data) \
			* data.balance.night_shift_food * ration
	consumption.set_amount(ResourceType.Kind.FOOD, consumption.amount(ResourceType.Kind.FOOD) + night_food)
	consumption.set_amount(ResourceType.Kind.MATERIALS, consumption.amount(ResourceType.Kind.MATERIALS)
			+ workshop_demand(base, data) * data.balance.materials_per_equip)
	consumption.set_amount(ResourceType.Kind.AMMO, consumption.amount(ResourceType.Kind.AMMO)
			+ data.balance.training_ammo_per_day * soldiers_in_training(base))
	consumption.set_amount(ResourceType.Kind.MEDICINE, consumption.amount(ResourceType.Kind.MEDICINE)
			+ ResearchRules.medicine_per_day(base, data))
	b.consumption = consumption
	return b


static func average_training(base: BaseState) -> float:
	if base.soldiers.is_empty():
		return 0.0
	var total: float = 0.0
	for s: SoldierState in base.soldiers:
		total += s.training
	return total / base.soldiers.size()


static func average_equipment(base: BaseState) -> float:
	if base.soldiers.is_empty():
		return 0.0
	var total: float = 0.0
	for s: SoldierState in base.soldiers:
		total += s.equipment
	return total / base.soldiers.size()


## Horas até o próximo sobrevivente chegar. Go: NextRefugeeIn.
static func next_refugee_in(base: BaseState, data: GameData) -> int:
	return data.balance.refugee_interval_hours - base.refugee_hours
