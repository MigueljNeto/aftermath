class_name DefenseRules
extends RefCounted
## Defesa da base:
##   - ameaça = infectados da faixa de fronteira (uma fração dos da região da base) +
##     hordas atacando;
##   - os soldados na base (não os de expedição) abatem min(ameaça, força × abates por
##     soldado), gastando munição; os abates saem de cada fonte na proporção da ameaça;
##   - o excedente que a defesa não segura causa baixas (atendimento médico salva parte);
##   - se o que sobra passar de força × (razão de ruptura + fortificação) — sem horda, com
##     uma margem extra —, a ruptura acumula dano; a cada `damage_per_level` de dano, uma
##     instalação perde um nível;
##   - derrota: Quartel e Abrigo em ruína juntos, ou sem soldados nem sobreviventes.
## Ordens de defesa (ADR-057), só durante um ataque (horda ou incursão na base): fogo
## concentrado (mais força, mais munição), holofotes (anulam a penalidade da noite,
## gastando combustível) e civis recolhidos (não morrem nas rupturas nem se contaminam,
## mas a produção para). Acabou o ataque, as ordens se desligam.

const WARNING_HOURS: int = 12
const FORTIFICATION: StringName = &"fortification"


## Força de combate da guarnição da base (soldados × eficácia × ordens e noite).
static func force(state: GameState, data: GameData) -> float:
	var has_ammo: bool = state.base.stock.amount(ResourceType.Kind.AMMO) > 0.0
	return ExpeditionCombat.force(state.base.soldiers, has_ammo, data.balance, HeroRules.troop_bonus(state, data)) \
			* order_multiplier(state, data)


## Força dos soldados que já estão no lado (ADR-059), com as ordens e a noite.
static func side_force(state: GameState, data: GameData, side: int) -> float:
	var has_ammo: bool = state.base.stock.amount(ResourceType.Kind.AMMO) > 0.0
	var counter: float = data.balance.counter_force if DefenseActions.active(state, DefenseActions.COUNTER, side) else 1.0
	return ExpeditionCombat.force(SectorRules.ready_on(state, side), has_ammo, data.balance,
			HeroRules.troop_bonus(state, data)) \
			* order_multiplier(state, data) * counter


## Baixas do lado multiplicadas pelo contra-ataque (1 sem ele).
static func loss_multiplier(state: GameState, data: GameData, side: int) -> float:
	return data.balance.counter_losses if DefenseActions.active(state, DefenseActions.COUNTER, side) else 1.0


## Há um ataque à base agora (horda atacando ou incursão rebelde atacando)?
static func under_attack(state: GameState) -> bool:
	if not HordeRules.attacking(state).is_empty():
		return true
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING:
			return true
	return false


static func is_night(state: GameState, b: BalanceConfig) -> bool:
	var h: int = state.hour_of_day()
	return h >= b.night_start or h < b.night_end


## Holofotes acesos (ligados e com combustível).
static func lights_on(state: GameState) -> bool:
	return state.base.floodlights and state.base.stock.amount(ResourceType.Kind.FUEL) > 0.0


## Multiplicador da força pelas ordens e pela noite (1 fora de um ataque).
static func order_multiplier(state: GameState, data: GameData) -> float:
	if not under_attack(state):
		return 1.0
	var b: BalanceConfig = data.balance
	var m: float = 1.0
	if state.base.focus_fire:
		m *= b.focus_fire_force
	if is_night(state, b) and not lights_on(state):
		m *= b.night_force
	return m


## Multiplicador da munição gasta pela defesa (fogo concentrado durante o ataque).
static func ammo_multiplier(state: GameState, data: GameData) -> float:
	return data.balance.focus_fire_ammo if state.base.focus_fire and under_attack(state) else 1.0


## Depois do combate da hora: holofotes gastam combustível; sem ataque, as ordens se desligam.
static func tick_orders(state: GameState, data: GameData) -> void:
	var base: BaseState = state.base
	if not under_attack(state):
		DefenseActions.clear_effects(state)
		if base.focus_fire or base.shelter_civilians or base.floodlights:
			base.focus_fire = false
			base.shelter_civilians = false
			base.floodlights = false
			state.events.add(state.hour, "Ataque encerrado: ordens de defesa canceladas.", false)
		return
	if is_night(state, data.balance) and lights_on(state):
		var fuel: float = base.stock.amount(ResourceType.Kind.FUEL)
		base.stock.set_amount(ResourceType.Kind.FUEL, maxf(0.0, fuel - data.balance.floodlight_fuel_per_hour))


## Infectados na faixa de fronteira da base.
static func front_threat(state: GameState, data: GameData) -> float:
	return state.world.region(InfectionRules.base_region(data)).infected * data.balance.base_front_share \
			* InfectionRules.base_area_scale(data)


## Ameaça total contra a base agora (fronteira + hordas atacando).
static func threat(state: GameState, data: GameData) -> float:
	var t: float = front_threat(state, data)
	for h: HordeState in HordeRules.attacking(state):
		t += h.count
	return t


## Abates por soldado com eficácia 1 (a pesquisa de munição o aumenta na Fase 5d).
static func kills_per_soldier(state: GameState, data: GameData) -> float:
	return ResearchRules.kills_per_soldier(state.base, data.balance)


## Uma hora de defesa, lado a lado (ADR-059): cada lado luta com os seus soldados
## contra a sua parte da fronteira e as hordas que chegaram por ele.
static func tick(state: GameState, data: GameData) -> void:
	SectorRules.update(state, data)
	var b: BalanceConfig = data.balance
	var base: BaseState = state.base
	var hordes: Array[HordeState] = HordeRules.attacking(state)
	var per_side: Array[float] = SectorRules.infected(state, data)
	var front_share: float = front_threat(state, data) / BaseLayout.SIDES
	var kps: float = kills_per_soldier(state, data)
	var loss_cut: float = BaseQueries.effect_total(base, data, FacilityEffect.DEFENSE_LOSS_CUT)
	var resistance: float = BaseQueries.effect_total(base, data, FacilityEffect.BREACH_RESISTANCE)
	var training: float = ExpeditionQueries.average_training(base.soldiers)
	var total_kills: float = 0.0
	var front_kills: float = 0.0
	var expected: float = 0.0
	var damage: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for side: int in BaseLayout.SIDES:
		var t: float = per_side[side]
		if t <= 0.0:
			continue
		var f: float = side_force(state, data, side)
		var kills: float = minf(t, f * kps)
		var k: float = kills / t
		total_kills += kills
		front_kills += front_share * k
		for h: HordeState in hordes:
			if SectorRules.horde_side(h, data) == side:
				h.count -= h.count * k
		var left: float = t - kills
		expected += maxf(0.0, left - f) * b.soldier_loss_rate * (1.0 - 0.5 * training) * (1.0 - loss_cut) \
				* loss_multiplier(state, data, side)
		var breach: float = left - f * (b.breach_ratio + resistance)
		if hordes.is_empty():
			breach -= b.ambient_breach_margin / BaseLayout.SIDES
		if not DefenseActions.active(state, DefenseActions.BARRICADE, side):
			damage[side] = maxf(0.0, breach / b.breach_per_damage)
	if total_kills <= 0.0 and expected <= 0.0 and damage.max() <= 0.0:
		return
	var ammo: float = base.stock.amount(ResourceType.Kind.AMMO)
	if ammo > 0.0:
		base.stock.set_amount(ResourceType.Kind.AMMO, maxf(0.0, ammo - total_kills * b.ammo_per_kill * ammo_multiplier(state, data)))
	var region: RegionState = state.world.region(InfectionRules.base_region(data))
	region.infected = maxf(0.0, region.infected - front_kills)
	state.world.version += 1
	apply_losses(state, data, expected, "Defesa da base")
	for side: int in BaseLayout.SIDES:
		if damage[side] > 0.0:
			add_damage(state, data, damage[side], side)


## Baixas esperadas entre os soldados da base (atendimento com remédio salva parte).
static func apply_losses(state: GameState, data: GameData, expected: float, source: String) -> void:
	if expected <= 0.0:
		return
	var b: BalanceConfig = data.balance
	var base: BaseState = state.base
	var medicine: float = base.stock.amount(ResourceType.Kind.MEDICINE)
	var share: float = 1.0 if DefenseActions.active(state, DefenseActions.AID) else ResearchRules.medical_save(base, b)
	var saved: float = minf(expected * share, medicine / b.medicine_per_soldier)
	base.stock.set_amount(ResourceType.Kind.MEDICINE, medicine - saved * b.medicine_per_soldier)
	base.defense_loss_acc += expected - saved
	var dead: Array[String] = []
	while base.defense_loss_acc >= 1.0 and not base.soldiers.is_empty():
		base.defense_loss_acc -= 1.0
		var s: SoldierState = base.soldiers[state.rng.randi_range(0, base.soldiers.size() - 1)]
		base.soldiers.erase(s)
		dead.append(RankRules.label(s, b))
	if not dead.is_empty():
		state.events.add(state.hour, "%s: %d soldado(s) morto(s): %s." % [source, dead.size(), ", ".join(dead)], true)


## Dano de ruptura (infectados, hordas ou incursões): a cada `damage_per_level`, uma
## instalação perde um nível, a mais perto do lado rompido (sem lado, sorteada).
static func add_damage(state: GameState, data: GameData, damage: float, side: int = -1) -> void:
	var base: BaseState = state.base
	base.damage_acc += damage
	while base.damage_acc >= data.balance.damage_per_level:
		base.damage_acc -= data.balance.damage_per_level
		var target: FacilityState = _damage_target(state, side)
		if target == null:
			base.damage_acc = 0.0
			break
		target.level -= 1
		var def: FacilityDefinition = data.facility(target.id)
		var name: String = def.display_name if def != null else String(target.id)
		state.events.add(state.hour, "Ruptura na defesa: %s foi danificado (nível %d)." % [name, target.level], true)
		_civilian_losses(state, data)
	if base.last_breach_warning < 0 or state.hour - base.last_breach_warning >= WARNING_HOURS:
		base.last_breach_warning = state.hour
		state.events.add(state.hour, "A defesa da base foi rompida!", true)


## Ruptura com os civis fora do abrigo: morre uma fração da população (ao menos 1).
static func _civilian_losses(state: GameState, data: GameData) -> void:
	var base: BaseState = state.base
	if base.shelter_civilians or base.population <= 0:
		return
	var dead: int = mini(base.population, maxi(1, roundi(base.population * data.balance.breach_civilian_loss)))
	base.population -= dead
	state.events.add(state.hour, "%d civil(is) morto(s) na ruptura: estavam fora do abrigo." % dead, true)


## Instalação que sofre o dano, entre as que têm nível (a obra em andamento continua): a
## mais perto do lado (empates sorteados) ou, sem lado, uma sorteada.
static func _damage_target(state: GameState, side: int = -1) -> FacilityState:
	var candidates: Array[FacilityState] = []
	var nearest: float = INF
	for f: FacilityState in state.base.facilities:
		if f.level <= 0:
			continue
		var d: float = BaseLayout.edge_distance(f.id, side) if side >= 0 else 0.0
		if d < nearest - 0.5:
			nearest = d
			candidates.clear()
		if d <= nearest + 0.5:
			candidates.append(f)
	if candidates.is_empty():
		return null
	return candidates[state.rng.randi_range(0, candidates.size() - 1)]


## Derrota: Quartel e Abrigo em ruína juntos, ou ninguém na base nem em expedição.
static func is_defeated(state: GameState) -> bool:
	var base: BaseState = state.base
	if base.facility_level(&"barracks") == 0 and base.facility_level(&"shelter") == 0:
		return true
	return base.population <= 0 and base.soldiers.is_empty() and ExpeditionQueries.soldiers_away(state) == 0
