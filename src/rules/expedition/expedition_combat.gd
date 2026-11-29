class_name ExpeditionCombat
extends RefCounted
## Combate das expedições com as regras do Go (internal/sim/combat.go e warfare.go).


## Eficácia de um soldado. Go: efficiency.
static func efficiency(training: float, equipment: float, has_ammo: bool, b: BalanceConfig) -> float:
	var e: float = (0.4 + 0.6 * training) * (0.85 + 0.35 * equipment)
	return e if has_ammo else e * b.no_ammo_efficiency


## Eficácia de um soldado do jogador: a do Go vezes o bônus da patente (ADR-054).
## `hero_bonus` soma ao bônus da patente (ADR-060).
static func soldier_efficiency(s: SoldierState, has_ammo: bool, b: BalanceConfig, hero_bonus: float = 0.0) -> float:
	return efficiency(s.training, s.equipment, has_ammo, b) * (RankRules.multiplier(s, b) + hero_bonus)


static func force(members: Array[SoldierState], has_ammo: bool, b: BalanceConfig, hero_bonus: float = 0.0) -> float:
	var f: float = 0.0
	for s: SoldierState in members:
		f += soldier_efficiency(s, has_ammo, b, hero_bonus)
	return f


## Uma hora de combate de campo contra `here` infectados da região. Devolve os abates.
## `loss_multiplier`: desgaste da viagem ou 1 nos combates de acontecimentos.
static func field_hour(ctx: EffectContext, region_id: StringName, here: float, loss_multiplier: float) -> float:
	var b: BalanceConfig = ctx.data.balance
	var e: ExpeditionState = ctx.expedition
	if here <= b.clear_below or e.members.is_empty():
		return 0.0
	var has_ammo: bool = e.supplies.amount(ResourceType.Kind.AMMO) > 0.0
	var f: float = force(e.members, has_ammo, b)
	var kills: float = minf(here, f * ResearchRules.kills_per_soldier(ctx.state.base, b))
	if has_ammo:
		_spend(e, ResourceType.Kind.AMMO, kills * b.ammo_per_kill)
	_count_kills(ctx, region_id, kills)
	var excess: float = maxf(0.0, here - kills - f)
	var training: float = ExpeditionQueries.average_training(e.members)
	apply_losses(ctx, excess * b.field_loss_rate * (1.0 - 0.5 * training) * loss_multiplier)
	return kills


## Uma hora de combate contra uma horda que se reúne (expedição "Combater horda"): como o
## combate de campo, com desgaste integral; os abates saem da horda. Devolve os abates.
static func horde_hour(ctx: EffectContext, h: HordeState) -> float:
	var b: BalanceConfig = ctx.data.balance
	var e: ExpeditionState = ctx.expedition
	if h.count <= 0.0 or e.members.is_empty():
		return 0.0
	var has_ammo: bool = e.supplies.amount(ResourceType.Kind.AMMO) > 0.0
	var f: float = force(e.members, has_ammo, b)
	var kills: float = minf(h.count, f * ResearchRules.kills_per_soldier(ctx.state.base, b))
	if has_ammo:
		_spend(e, ResourceType.Kind.AMMO, kills * b.ammo_per_kill)
	e.report.kills += kills
	HordeRules.hit(ctx.state, h, kills)
	var excess: float = maxf(0.0, h.count - f)
	var training: float = ExpeditionQueries.average_training(e.members)
	apply_losses(ctx, excess * b.field_loss_rate * (1.0 - 0.5 * training))
	return kills


## Combate contra um grupo de infectados, hora a hora, até restarem `clear_below` ou menos.
static func fight_infected(ctx: EffectContext, region_id: StringName, count: float) -> void:
	var e: ExpeditionState = ctx.expedition
	var deaths_before: int = e.report.deaths
	var killed: float = 0.0
	var hours: int = 0
	while count > ctx.data.balance.clear_below and not e.members.is_empty() and hours < 72:
		var k: float = field_hour(ctx, region_id, count, 1.0)
		count -= k
		killed += k
		hours += 1
	ctx.note("Combate: %d infectados abatidos em %d h, %d baixa(s)." % [roundi(killed), hours, e.report.deaths - deaths_before])


## Emboscada rebelde: dano simultâneo (força inimiga × 0,05 por hora) até os rebeldes
## perderem metade (Go: recuam) ou a expedição acabar.
static func fight_rebels(ctx: EffectContext) -> void:
	var b: BalanceConfig = ctx.data.balance
	var e: ExpeditionState = ctx.expedition
	var rebels: float = b.rebel_group
	var start: float = rebels
	var deaths_before: int = e.report.deaths
	var hours: int = 0
	while rebels * 2.0 > start and not e.members.is_empty() and hours < 72:
		var has_ammo: bool = e.supplies.amount(ResourceType.Kind.AMMO) > 0.0
		var ours: float = force(e.members, has_ammo, b)
		var theirs: float = rebels * efficiency(b.rebel_training, b.rebel_equipment, true, b)
		if has_ammo:
			_spend(e, ResourceType.Kind.AMMO, e.members.size() * b.ammo_per_fight_hour)
		rebels -= ours * b.human_kill_rate
		apply_losses(ctx, theirs * b.human_kill_rate)
		hours += 1
	var rebel_losses: int = roundi(start - maxf(rebels, 0.0))
	for r: RegionState in ctx.state.world.regions.values():
		if r.controller == Faction.Kind.REBELS:
			r.faction_soldiers = maxi(0, r.faction_soldiers - rebel_losses)
	ctx.note("Combate com rebeldes: %d rebelde(s) abatido(s) em %d h, %d baixa(s)." % [rebel_losses, hours,
			e.report.deaths - deaths_before])


## Baixas esperadas → atendimento (Go: 35% salvos, 2 medicamentos cada, com o que
## a expedição leva) → mortes inteiras sorteadas entre os membros.
static func apply_losses(ctx: EffectContext, expected: float) -> void:
	if expected <= 0.0:
		return
	var b: BalanceConfig = ctx.data.balance
	var e: ExpeditionState = ctx.expedition
	var medicine: float = e.supplies.amount(ResourceType.Kind.MEDICINE)
	var saved: float = minf(expected * ResearchRules.medical_save(ctx.state.base, b), medicine / b.medicine_per_soldier)
	_spend(e, ResourceType.Kind.MEDICINE, saved * b.medicine_per_soldier)
	e.report.saved += saved
	e.loss_acc += expected - saved
	while e.loss_acc >= 1.0 and not e.members.is_empty():
		e.loss_acc -= 1.0
		kill_one(e)


static func kill_one(e: ExpeditionState) -> void:
	var s: SoldierState = e.members[e.rng.randi_range(0, e.members.size() - 1)]
	e.members.erase(s)
	e.report.deaths += 1
	e.report.fallen.append(s.full_name())


static func _spend(e: ExpeditionState, kind: ResourceType.Kind, amount: float) -> void:
	e.supplies.set_amount(kind, maxf(0.0, e.supplies.amount(kind) - amount))


## Abates reduzem os infectados da região (inteiros; a fração fica no relatório).
static func _count_kills(ctx: EffectContext, region_id: StringName, kills: float) -> void:
	var before: int = floori(ctx.expedition.report.kills)
	ctx.expedition.report.kills += kills
	var region: RegionState = ctx.state.world.region(region_id)
	region.infected = maxf(0.0, region.infected - (floori(ctx.expedition.report.kills) - before))
	ctx.state.world.version += 1
