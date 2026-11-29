class_name DefenseActions
extends RefCounted
## Ações de comando durante um ataque à base (ADR-059), cada uma com custo e recarga em
## horas de jogo. Morteiro, barricada e contra-ataque valem num lado; o socorro de campo
## vale para a base inteira. Os efeitos com duração valem nos ticks seguintes ao uso
## (usada na hora H com duração D: horas H+1..H+D) e se apagam quando o ataque acaba.

const MORTAR: StringName = &"mortar"
const BARRICADE: StringName = &"barricade"
const COUNTER: StringName = &"counter"
const AID: StringName = &"aid"
const ALL: Array[StringName] = [MORTAR, BARRICADE, COUNTER, AID]
const NAMES: Dictionary[StringName, String] = {
	MORTAR: "Morteiro", BARRICADE: "Barricada", COUNTER: "Contra-ataque", AID: "Socorro de campo",
}


static func needs_side(action: StringName) -> bool:
	return action != AID


static func cooldown(action: StringName, b: BalanceConfig) -> int:
	match action:
		MORTAR:
			return b.mortar_cooldown
		BARRICADE:
			return b.barricade_cooldown
		COUNTER:
			return b.counter_cooldown
	return b.aid_cooldown


static func cost(action: StringName, b: BalanceConfig) -> ResourceBag:
	var bag := ResourceBag.new()
	if action == MORTAR:
		bag.set_amount(ResourceType.Kind.AMMO, b.mortar_ammo)
	elif action == BARRICADE:
		bag.set_amount(ResourceType.Kind.MATERIALS, b.barricade_materials)
	return bag


## Horas até a ação voltar (0 = pronta).
static func hours_left(state: GameState, action: StringName) -> int:
	var ready: int = state.base.action_ready.get(String(action), 0)
	return maxi(0, ready - state.hour)


## Efeito ativo agora (num lado, ou na base com side = -1).
static func active(state: GameState, action: StringName, side: int = -1) -> bool:
	return remaining(state, action, side) > 0


## Horas de efeito que ainda restam.
static func remaining(state: GameState, action: StringName, side: int = -1) -> int:
	var until: int = state.base.action_until.get(_key(action, side), -1)
	return maxi(0, until - state.hour + 1) if until >= state.hour else 0


## Motivo pelo qual a ação não pode ser usada ("" = pode).
static func check(state: GameState, data: GameData, action: StringName, side: int) -> String:
	if not action in ALL:
		return "ação desconhecida"
	if not DefenseRules.under_attack(state):
		return "só durante um ataque à base"
	if needs_side(action) and (side < 0 or side >= BaseLayout.SIDES):
		return "escolha um lado"
	var wait: int = hours_left(state, action)
	if wait > 0:
		return "disponível em %d h" % wait
	if not state.base.stock.covers(cost(action, data.balance)):
		return "faltam recursos: %s" % Fmt.cost(cost(action, data.balance))
	if action == MORTAR and _raiders_on(state, data, side) == 0 and SectorRules.infected(state, data)[side] < 1.0:
		return "nada a atingir nesse lado"
	return ""


## Usa a ação (já validada): paga, marca a recarga e aplica o efeito.
static func use(state: GameState, data: GameData, action: StringName, side: int) -> void:
	var b: BalanceConfig = data.balance
	var price: ResourceBag = cost(action, b)
	for kind: ResourceType.Kind in ResourceType.all():
		state.base.stock.set_amount(kind, state.base.stock.amount(kind) - price.amount(kind))
	state.base.action_ready[String(action)] = state.hour + cooldown(action, b)
	var where: String = " no %s" % BaseLayout.NAMES[side].to_lower() if needs_side(action) else ""
	match action:
		MORTAR:
			state.events.add(state.hour, "Morteiro%s: %s." % [where, _fire_mortar(state, data, side)], false)
		BARRICADE:
			state.base.action_until[_key(action, side)] = state.hour + b.barricade_hours
			state.events.add(state.hour, "Barricada erguida%s por %d h." % [where, b.barricade_hours], false)
		COUNTER:
			state.base.action_until[_key(action, side)] = state.hour + b.counter_hours
			state.events.add(state.hour, "Contra-ataque%s por %d h." % [where, b.counter_hours], false)
		AID:
			state.base.action_until[_key(action, -1)] = state.hour + b.aid_hours
			state.events.add(state.hour, "Socorro de campo por %d h." % b.aid_hours, false)


## Sem ataque, os efeitos se apagam (as recargas continuam).
static func clear_effects(state: GameState) -> void:
	state.base.action_until.clear()


## Morteiro: rebeldes da incursão no lado, se houver; senão infectados das hordas do lado
## e depois da fronteira (a parte do lado).
static func _fire_mortar(state: GameState, data: GameData, side: int) -> String:
	var b: BalanceConfig = data.balance
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING and SectorRules.raid_side(r, data) == side and r.soldiers > 0:
			var hit: int = mini(b.mortar_rebels, r.soldiers)
			r.soldiers -= hit
			return "%d rebelde(s) abatido(s)" % hit
	var left: float = b.mortar_infected
	for h: HordeState in HordeRules.attacking(state):
		if left > 0.0 and SectorRules.horde_side(h, data) == side:
			var k: float = minf(left, h.count)
			h.count -= k
			left -= k
	var region: RegionState = state.world.region(InfectionRules.base_region(data))
	var front: float = minf(left, DefenseRules.front_threat(state, data) / BaseLayout.SIDES)
	if front > 0.0: # como DefenseRules.tick: os abates da fronteira saem da região da base
		region.infected = maxf(0.0, region.infected - front)
		left -= front
	state.world.version += 1
	return "≈ %d infectados abatidos" % roundi(b.mortar_infected - left)


static func _raiders_on(state: GameState, data: GameData, side: int) -> int:
	var n: int = 0
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING and SectorRules.raid_side(r, data) == side:
			n += r.soldiers
	return n


static func _key(action: StringName, side: int) -> String:
	return String(action) if side < 0 else "%s:%d" % [action, side]
