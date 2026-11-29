class_name SectorRules
extends RefCounted
## Setores da defesa (ADR-059). Cada soldado na base guarda um lado (BaseLayout.Side).
## A fronteira pesa igual nos 4 lados; cada horda ou incursão atacando a base pesa só no
## lado por onde chegou. Trocar de lado leva `sector_move_hours`, e quem está correndo
## não luta.
##
## Modo automático (padrão): distribui os soldados na proporção da demanda de cada lado,
## mas só redistribui quando o conjunto de ataques muda (um ataque começa ou termina);
## assim reage no início do ataque, e quem posiciona os soldados antes, no aviso, evita
## as horas de deslocamento. Soldado novo (ou de save antigo) ganha um lado na hora.


## Lado por onde chega a horda (pelo caminho dela até a base).
static func horde_side(h: HordeState, data: GameData) -> int:
	return BaseLayout.side_from_path(h.path, data)


static func raid_side(r: RaidState, data: GameData) -> int:
	return BaseLayout.side_from_path(r.path, data)


## Infectados contra cada lado agora: a fronteira dividida por 4 mais as hordas atacando.
static func infected(state: GameState, data: GameData) -> Array[float]:
	var out: Array[float] = []
	var front: float = DefenseRules.front_threat(state, data) / BaseLayout.SIDES
	for _i: int in BaseLayout.SIDES:
		out.append(front)
	for h: HordeState in HordeRules.attacking(state):
		out[horde_side(h, data)] += h.count
	return out


## Demanda de cada lado em força: a que abate todos os infectados do lado numa hora mais
## a que impede a captura pela incursão que ataca por ali.
static func demand(state: GameState, data: GameData) -> Array[float]:
	var out: Array[float] = []
	var kps: float = maxf(0.001, DefenseRules.kills_per_soldier(state, data))
	for v: float in infected(state, data):
		out.append(v / kps)
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING:
			out[raid_side(r, data)] += r.soldiers * RebelRules.efficiency(data) / maxf(0.001, data.balance.capture_ratio)
	return out


## Assinatura dos ataques à base agora ("" sem ataque): muda quando um começa ou termina.
static func plan(state: GameState, data: GameData) -> String:
	var parts: PackedStringArray = []
	for h: HordeState in HordeRules.attacking(state):
		parts.append("h%d:%d" % [h.id, horde_side(h, data)])
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING:
			parts.append("r%d:%d" % [r.id, raid_side(r, data)])
	return ";".join(parts)


## Soldados em cada lado (contando os que estão a caminho dele).
static func counts(base: BaseState) -> Array[int]:
	var out: Array[int] = [0, 0, 0, 0]
	for s: SoldierState in base.soldiers:
		if s.post >= 0:
			out[s.post] += 1
	return out


## Soldados a caminho de cada lado (ainda não lutam).
static func moving(state: GameState) -> Array[int]:
	var out: Array[int] = [0, 0, 0, 0]
	for s: SoldierState in state.base.soldiers:
		if s.post >= 0 and s.post_ready > state.hour:
			out[s.post] += 1
	return out


## Soldados prontos no lado (chegaram).
static func ready_on(state: GameState, side: int) -> Array[SoldierState]:
	var out: Array[SoldierState] = []
	for s: SoldierState in state.base.soldiers:
		if s.post == side and s.post_ready <= state.hour:
			out.append(s)
	return out


## Quantos soldados cada lado deve ter: `total` repartido pela demanda (maiores restos).
static func targets(weights: Array[float], total: int) -> Array[int]:
	var sum: float = 0.0
	for w: float in weights:
		sum += w
	var shares: Array[float] = []
	for w: float in weights:
		shares.append(w / sum if sum > 0.0 else 1.0 / weights.size())
	var out: Array[int] = []
	var given: int = 0
	for share: float in shares:
		var n: int = floori(share * total)
		out.append(n)
		given += n
	while given < total:
		var best: int = 0
		var best_rest: float = -1.0
		for i: int in shares.size():
			var rest: float = shares[i] * total - out[i]
			if rest > best_rest + 1e-9:
				best_rest = rest
				best = i
		out[best] += 1
		given += 1
	return out


## Uma vez por hora, antes da defesa: dá lado aos soldados sem lado e, no automático,
## redistribui quando os ataques mudam.
static func update(state: GameState, data: GameData) -> void:
	var base: BaseState = state.base
	var current: String = plan(state, data)
	if base.sector_auto and current != base.sector_plan:
		redistribute(state, data)
	base.sector_plan = current
	_assign_new(state, data)


## Leva os soldados à distribuição da demanda, movendo o mínimo possível.
static func redistribute(state: GameState, data: GameData) -> void:
	var base: BaseState = state.base
	var want: Array[int] = targets(demand(state, data), base.soldiers.size())
	var have: Array[int] = counts(base)
	for i: int in range(base.soldiers.size() - 1, -1, -1):
		var s: SoldierState = base.soldiers[i]
		if s.post < 0 or have[s.post] <= want[s.post]:
			continue
		var to: int = _most_short(have, want)
		if to < 0:
			break
		have[s.post] -= 1
		have[to] += 1
		_send(state, data, s, to)


## Move até `n` soldados de um lado para outro (comando do jogador). Devolve quantos.
static func move(state: GameState, data: GameData, from: int, to: int, n: int) -> int:
	var moved: int = 0
	for i: int in range(state.base.soldiers.size() - 1, -1, -1):
		var s: SoldierState = state.base.soldiers[i]
		if moved >= n:
			break
		if s.post == from:
			_send(state, data, s, to)
			moved += 1
	return moved


static func _send(state: GameState, data: GameData, s: SoldierState, to: int) -> void:
	if s.post == to:
		return
	s.post = to
	s.post_ready = state.hour + data.balance.sector_move_hours


static func _assign_new(state: GameState, data: GameData) -> void:
	var base: BaseState = state.base
	var have: Array[int] = counts(base)
	var weights: Array[float] = [1.0, 1.0, 1.0, 1.0]
	if base.sector_auto:
		weights = demand(state, data)
	var want: Array[int] = targets(weights, base.soldiers.size())
	for s: SoldierState in base.soldiers:
		if s.post >= 0:
			continue
		var to: int = _most_short(have, want)
		s.post = to if to >= 0 else _fewest(have)
		s.post_ready = state.hour
		have[s.post] += 1


## Lado que mais falta para a meta (-1 se nenhum falta).
static func _most_short(have: Array[int], want: Array[int]) -> int:
	var best: int = -1
	var gap: int = 0
	for i: int in have.size():
		if want[i] - have[i] > gap:
			gap = want[i] - have[i]
			best = i
	return best


static func _fewest(have: Array[int]) -> int:
	var best: int = 0
	for i: int in have.size():
		if have[i] < have[best]:
			best = i
	return best


## Hordas e incursões a caminho da base: [{side, horde (bool), count, hours}].
static func incoming(state: GameState, data: GameData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h: HordeState in state.hordes:
		if h.phase == HordeState.Phase.MARCHING and h.targets_base():
			out.append({"side": horde_side(h, data), "horde": true, "count": roundi(h.count),
					"hours": ceili(HordeRules.hours_to_base(h, data))})
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.MARCHING:
			out.append({"side": raid_side(r, data), "horde": false, "count": r.soldiers,
					"hours": ceili(RebelRules.hours_to_arrive(r, data))})
	return out


## De qual lado tirar soldados para reforçar `to`: o que mais sobra em relação à
## demanda de agora (-1 se nenhum outro lado tem soldados).
static func donor(state: GameState, data: GameData, to: int) -> int:
	var have: Array[int] = counts(state.base)
	var want: Array[int] = targets(demand(state, data), state.base.soldiers.size())
	var best: int = -1
	var best_spare: int = -1000000
	for side: int in BaseLayout.SIDES:
		if side == to or have[side] == 0:
			continue
		var spare: int = have[side] - want[side]
		if spare > best_spare:
			best_spare = spare
			best = side
	return best
