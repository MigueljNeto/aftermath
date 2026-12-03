class_name VictoryRules
extends RefCounted
## Vitória "Zona segura": a cidade é segura quando ao menos `safe_regions_needed`
## regiões estão com infecção Baixa (ThreatLevel), sempre incluindo a região da base.
## Segura por `safe_hold_days` dias seguidos, o jogador vence; se cair antes, o
## contador zera. Os números ficam na definição do mundo (cada cidade traz a sua meta).
## Depois da vitória a partida continua.


static func is_safe(region: RegionState) -> bool:
	return region.threat() == ThreatLevel.Level.LOW


static func safe_count(state: GameState, data: GameData) -> int:
	var n: int = 0
	for def: RegionDefinition in data.world.regions:
		if is_safe(state.world.region(def.id)):
			n += 1
	return n


## Regiões seguras exigidas (no máximo o número de regiões do mapa).
static func needed(data: GameData) -> int:
	return clampi(data.world.safe_regions_needed, 1, data.world.regions.size())


static func base_safe(state: GameState, data: GameData) -> bool:
	return is_safe(state.world.region(InfectionRules.base_region(data)))


static func city_safe(state: GameState, data: GameData) -> bool:
	return base_safe(state, data) and safe_count(state, data) >= needed(data)


static func hold_hours(data: GameData) -> int:
	return maxi(0, data.world.safe_hold_days) * 24


## Horas seguidas com a cidade segura (0 se não está).
static func hours_held(state: GameState) -> int:
	return 0 if state.safe_since_hour < 0 else state.hour - state.safe_since_hour


static func has_won(state: GameState) -> bool:
	return state.victory_hour >= 0


## Uma hora: começa, zera ou completa a contagem. Devolve true na hora da vitória.
static func tick(state: GameState, data: GameData) -> bool:
	if has_won(state):
		return false
	if not city_safe(state, data):
		if state.safe_since_hour >= 0:
			state.safe_since_hour = -1
			state.events.add(state.hour, "A zona segura se perdeu: a infecção voltou a subir. A contagem recomeça.", true)
		return false
	if state.safe_since_hour < 0:
		state.safe_since_hour = state.hour
		state.events.add(state.hour, "A cidade está segura: %d regiões com infecção baixa. Mantenha assim por %d dias." % [
				safe_count(state, data), data.world.safe_hold_days], true)
	if hours_held(state) >= hold_hours(data):
		state.victory_hour = state.hour
		state.events.add(state.hour, "Zona segura estabelecida! A cidade está sob controle.", true)
		return true
	return false
