class_name DefenseRules
extends RefCounted
## Defesa da base (Fase 5b; Go: tickZoneDefense em internal/sim/combat.go):
##   - ameaça = infectados da faixa de fronteira (uma fração dos da região da base) +
##     hordas atacando;
##   - os soldados na base (não os de expedição) abatem min(ameaça, força × abates por
##     soldado), gastando munição; os abates saem de cada fonte na proporção da ameaça;
##   - o excedente que a defesa não segura causa baixas (atendimento médico salva parte);
##   - se o que sobra passar de força × (razão de ruptura + fortificação) — sem horda, com
##     uma margem extra —, a ruptura acumula dano; a cada `damage_per_level` de dano, uma
##     instalação perde um nível (Q6);
##   - derrota (Q9): Quartel e Abrigo em ruína juntos, ou sem soldados nem sobreviventes.

const WARNING_HOURS: int = 12
const FORTIFICATION: StringName = &"fortification"


## Força de combate da guarnição da base (soldados × eficácia).
static func force(state: GameState, data: GameData) -> float:
	var has_ammo: bool = state.base.stock.amount(ResourceType.Kind.AMMO) > 0.0
	return ExpeditionCombat.force(state.base.soldiers, has_ammo, data.balance)


## Infectados na faixa de fronteira da base.
static func front_threat(state: GameState, data: GameData) -> float:
	return state.world.region(InfectionRules.base_region(data)).infected * data.balance.base_front_share


## Ameaça total contra a base agora (fronteira + hordas atacando).
static func threat(state: GameState, data: GameData) -> float:
	var t: float = front_threat(state, data)
	for h: HordeState in HordeRules.attacking(state):
		t += h.count
	return t


## Abates por soldado com eficácia 1 (a pesquisa de munição o aumenta na Fase 5d).
static func kills_per_soldier(state: GameState, data: GameData) -> float:
	return ResearchRules.kills_per_soldier(state.base, data.balance)


## Uma hora de defesa.
static func tick(state: GameState, data: GameData) -> void:
	var b: BalanceConfig = data.balance
	var base: BaseState = state.base
	var hordes: Array[HordeState] = HordeRules.attacking(state)
	var front: float = front_threat(state, data)
	var total: float = threat(state, data)
	if total <= 0.0:
		return
	var f: float = force(state, data)
	var kills: float = minf(total, f * kills_per_soldier(state, data))
	var ammo: float = base.stock.amount(ResourceType.Kind.AMMO)
	if ammo > 0.0:
		base.stock.set_amount(ResourceType.Kind.AMMO, maxf(0.0, ammo - kills * b.ammo_per_kill))
	var k: float = kills / total
	var region: RegionState = state.world.region(InfectionRules.base_region(data))
	region.infected = maxf(0.0, region.infected - front * k)
	for h: HordeState in hordes:
		h.count -= h.count * k
	state.world.version += 1
	var left: float = total - kills
	var loss_cut: float = BaseQueries.effect_total(base, data, FacilityEffect.DEFENSE_LOSS_CUT)
	var resistance: float = BaseQueries.effect_total(base, data, FacilityEffect.BREACH_RESISTANCE)
	var training: float = ExpeditionQueries.average_training(base.soldiers)
	var expected: float = maxf(0.0, left - f) * b.soldier_loss_rate * (1.0 - 0.5 * training) * (1.0 - loss_cut)
	apply_losses(state, data, expected, "Defesa da base")
	var breach: float = left - f * (b.breach_ratio + resistance)
	if hordes.is_empty():
		breach -= b.ambient_breach_margin
	if breach > 0.0:
		add_damage(state, data, breach / b.breach_per_damage)


## Baixas esperadas entre os soldados da base (atendimento com remédio salva parte).
static func apply_losses(state: GameState, data: GameData, expected: float, source: String) -> void:
	if expected <= 0.0:
		return
	var b: BalanceConfig = data.balance
	var base: BaseState = state.base
	var medicine: float = base.stock.amount(ResourceType.Kind.MEDICINE)
	var saved: float = minf(expected * ResearchRules.medical_save(base, b), medicine / b.medicine_per_soldier)
	base.stock.set_amount(ResourceType.Kind.MEDICINE, medicine - saved * b.medicine_per_soldier)
	base.defense_loss_acc += expected - saved
	var dead: int = 0
	while base.defense_loss_acc >= 1.0 and not base.soldiers.is_empty():
		base.defense_loss_acc -= 1.0
		base.soldiers.remove_at(state.rng.randi_range(0, base.soldiers.size() - 1))
		dead += 1
	if dead > 0:
		state.events.add(state.hour, "%s: %d soldado(s) morto(s)." % [source, dead], true)


## Dano de ruptura (infectados, hordas ou incursões): a cada `damage_per_level`, uma
## instalação perde um nível (Q6).
static func add_damage(state: GameState, data: GameData, damage: float) -> void:
	var base: BaseState = state.base
	base.damage_acc += damage
	while base.damage_acc >= data.balance.damage_per_level:
		base.damage_acc -= data.balance.damage_per_level
		var target: FacilityState = _damage_target(state)
		if target == null:
			base.damage_acc = 0.0
			break
		target.level -= 1
		var def: FacilityDefinition = data.facility(target.id)
		var name: String = def.display_name if def != null else String(target.id)
		state.events.add(state.hour, "Ruptura na defesa: %s foi danificado (nível %d)." % [name, target.level], true)
	if base.last_breach_warning < 0 or state.hour - base.last_breach_warning >= WARNING_HOURS:
		base.last_breach_warning = state.hour
		state.events.add(state.hour, "A defesa da base foi rompida!", true)


## Instalação que sofre o dano: sorteada entre as que têm nível (a obra em andamento continua).
static func _damage_target(state: GameState) -> FacilityState:
	var candidates: Array[FacilityState] = []
	for f: FacilityState in state.base.facilities:
		if f.level > 0:
			candidates.append(f)
	if candidates.is_empty():
		return null
	return candidates[state.rng.randi_range(0, candidates.size() - 1)]


## Derrota (Q9): Quartel e Abrigo em ruína juntos, ou ninguém na base nem em expedição.
static func is_defeated(state: GameState) -> bool:
	var base: BaseState = state.base
	if base.facility_level(&"barracks") == 0 and base.facility_level(&"shelter") == 0:
		return true
	return base.population <= 0 and base.soldiers.is_empty() and ExpeditionQueries.soldiers_away(state) == 0
