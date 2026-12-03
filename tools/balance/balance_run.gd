class_name BalanceRun
extends RefCounted
## Uma partida simulada com um jogador automático: roda até `days` dias (ou a
## derrota) e mede o que o relatório compara entre estratégias e ajustes.

## Dias em que soldados e sobreviventes são anotados.
const CHECKPOINTS: Array[int] = [10, 20, 30, 40]

## Métricas (nomes estáveis: o relatório e os testes usam).
var seed_value: int
var strategy: String
var days_run: int = 0
## Dia da derrota (-1 = sobreviveu até `days`).
var defeat_day: int = -1
## Primeiro dia em que o estoque ficou abaixo de 1 (alimentos, munição) ou de um caso
## de contágio (medicamentos); -1 = nunca.
var food_out: int = -1
var ammo_out: int = -1
var medicine_out: int = -1
var first_horde_attack: int = -1
var first_raid_attack: int = -1
## Soldados (na base, fora e na fila) e sobreviventes nos CHECKPOINTS (-1 = já tinha caído).
var soldiers_at: Dictionary[int, int] = {}
var population_at: Dictionary[int, int] = {}
var expeditions_sent: int = 0
var expeditions_lost: int = 0
var expedition_deaths: int = 0
## Soma de todos os recursos trazidos e levados em suprimentos (expedições encerradas).
var delivered_total: float = 0.0
var supplies_total: float = 0.0
var survivors_rescued: int = 0
var hordes: int = 0
var raids: int = 0
var breaches: int = 0
var defense_deaths: int = 0
var facility_levels: int = 0
var research_done: int = 0
var refused: int = 0
var victory_day: int = -1
## Patentes (ADR-054): promoções na partida, mais missões de um soldado vivo e
## soldados vivos acima de Recruta no fim.
var promotions: int = 0
var top_missions: int = 0
var ranked_end: int = 0


static func run(strategy_obj: BalanceStrategy, data: GameData, seed_value_: int, days: int) -> BalanceRun:
	var r := BalanceRun.new()
	r.seed_value = seed_value_
	r.strategy = strategy_obj.id()
	var sim := Simulation.new(GameState.new_game(data, seed_value_), data)
	var horde_ids: Dictionary[int, bool] = {}
	var raid_ids: Dictionary[int, bool] = {}
	var logged: int = 0
	var last_hour: int = days * 24 + sim.state.hour
	while sim.state.hour < last_hour and not sim.state.defeated:
		sim.tick()
		strategy_obj.act(sim)
		var state: GameState = sim.state
		var day: int = state.day()
		var stock: ResourceBag = state.base.stock
		if r.food_out < 0 and stock.amount(ResourceType.Kind.FOOD) < 1.0:
			r.food_out = day
		if r.ammo_out < 0 and stock.amount(ResourceType.Kind.AMMO) < 1.0:
			r.ammo_out = day
		if r.medicine_out < 0 and stock.amount(ResourceType.Kind.MEDICINE) < data.balance.medicine_per_case:
			r.medicine_out = day
		for h: HordeState in state.hordes:
			horde_ids[h.id] = true
		for raid: RaidState in state.raids:
			raid_ids[raid.id] = true
		for i: int in range(logged, state.events.entries.size()):
			r._read_event(state.events.entries[i], day)
		logged = state.events.entries.size()
		if state.hour_of_day() == 0 and day - 1 in CHECKPOINTS:
			r.soldiers_at[day - 1] = _soldiers(state)
			r.population_at[day - 1] = state.base.population
	var final: GameState = sim.state
	r.days_run = final.day()
	r.defeat_day = final.day() if final.defeated else -1
	for c: int in CHECKPOINTS:
		if not r.soldiers_at.has(c):
			r.soldiers_at[c] = -1
			r.population_at[c] = -1
	r.hordes = horde_ids.size()
	r.raids = raid_ids.size()
	r.expeditions_sent = final.expeditions.size()
	for e: ExpeditionState in final.expeditions:
		r.expedition_deaths += e.report.deaths
		if e.phase == ExpeditionState.Phase.LOST:
			r.expeditions_lost += 1
		if not e.is_active():
			r.supplies_total += _sum(e.report.supplies_taken)
			r.delivered_total += _sum(e.report.delivered)
			r.survivors_rescued += e.report.survivors_delivered
	for f: FacilityState in final.base.facilities:
		r.facility_levels += f.level
	r.research_done = final.base.research_done.size()
	r.refused = strategy_obj.refused
	r.victory_day = final.victory_hour / 24 + 1 if final.victory_hour >= 0 else -1
	var alive: Array[SoldierState] = final.base.soldiers.duplicate()
	for e: ExpeditionState in final.expeditions:
		alive.append_array(e.members)
	for s: SoldierState in alive:
		r.top_missions = maxi(r.top_missions, s.missions)
		if RankRules.rank(s, data.balance) > 0:
			r.ranked_end += 1
	return r


func _read_event(e: GameLog.Entry, day: int) -> void:
	if e.text.begins_with("A horda chegou") and first_horde_attack < 0:
		first_horde_attack = day
	elif e.text.begins_with("Os rebeldes atacam") and first_raid_attack < 0:
		first_raid_attack = day
	elif e.text.begins_with("Ruptura na defesa") or e.text.begins_with("A defesa da base foi rompida"):
		breaches += 1
	if e.text.contains(" promovido a "):
		promotions += 1
	if e.text.contains("soldado(s) morto(s)"):
		var parts: PackedStringArray = e.text.split(": ")
		if parts.size() >= 2:
			defense_deaths += parts[1].to_int()


static func _soldiers(state: GameState) -> int:
	return state.base.soldiers.size() + ExpeditionQueries.soldiers_away(state) + state.base.queued_soldiers()


static func _sum(bag: ResourceBag) -> float:
	var total: float = 0.0
	for kind: ResourceType.Kind in ResourceType.all():
		total += bag.amount(kind)
	return total


## Valor de uma métrica pelo nome (para o relatório). Checkpoints: "soldiers_20" etc.
func metric(name: String) -> float:
	if name.begins_with("soldiers_"):
		return soldiers_at[name.trim_prefix("soldiers_").to_int()]
	if name.begins_with("population_"):
		return population_at[name.trim_prefix("population_").to_int()]
	var value: Variant = get(name)
	if value is int:
		var i: int = value
		return i
	if value is float:
		var f: float = value
		return f
	push_error("BalanceRun: métrica desconhecida %s" % name)
	return 0.0
