class_name ConstructionRules
extends RefCounted
## Obras de melhoria e restauração. Go: tickConstruction (internal/sim/tick.go).


## Avança 1 hora em cada obra; ao terminar, o nível sobe.
static func tick(state: GameState, data: GameData) -> void:
	for f: FacilityState in state.base.facilities:
		if not f.is_under_construction():
			continue
		f.build_hours_left -= 1
		if f.build_hours_left > 0:
			continue
		f.level += 1
		f.build_total = 0
		var name: String = data.facility(f.id).display_name
		if f.level == 1:
			state.events.add(state.hour, "Restauração concluída: %s em operação (nível 1)." % name, false)
		else:
			state.events.add(state.hour, "%s concluiu a melhoria para o nível %d." % [name, f.level], false)


## Inicia a obra de L → L+1 (o custo já deve ter sido pago).
static func start(f: FacilityState, def: FacilityDefinition, data: GameData) -> void:
	f.build_total = def.build_hours(f.level, data.balance)
	f.build_hours_left = f.build_total
