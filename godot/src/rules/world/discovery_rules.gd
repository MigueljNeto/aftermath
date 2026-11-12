class_name DiscoveryRules
extends RefCounted
## Revelação do mapa (docs/proposta-mundo-fase3.md, seção 6, aprovada):
## - explorar um local o revela, e as rotas que saem dele passam a ser visíveis;
## - chegar a uma região a torna avistada, e as vizinhas também;
## - uma região com todos os locais descobertos fica explorada.
## Na Fase 4, quem dispara isto são as expedições.


## Revela o local e atualiza o conhecimento das regiões. Devolve true se algo mudou.
static func explore_location(location_id: StringName, world: WorldDefinition, state: WorldState) -> bool:
	var loc_def: LocationDefinition = world.location(location_id)
	var loc: LocationState = state.location(location_id)
	if loc_def == null or loc == null:
		return false
	var changed: bool = not loc.discovered
	loc.discovered = true
	var region_def: RegionDefinition = world.region(loc_def.region_id)
	changed = _raise(state.region(region_def.id), RegionState.Knowledge.SIGHTED) or changed
	for neighbor: StringName in region_def.neighbors:
		changed = _raise(state.region(neighbor), RegionState.Knowledge.SIGHTED) or changed
	var all_known: bool = true
	for l: LocationDefinition in world.locations_in(region_def.id):
		all_known = all_known and state.location(l.id).discovered
	if all_known:
		changed = _raise(state.region(region_def.id), RegionState.Knowledge.EXPLORED) or changed
	if changed:
		state.version += 1
	return changed


## Revela tudo (opção de validação --reveal-all).
static func reveal_all(world: WorldDefinition, state: WorldState) -> void:
	for l: LocationDefinition in world.locations:
		explore_location(l.id, world, state)


static func _raise(region: RegionState, to: RegionState.Knowledge) -> bool:
	if region.knowledge >= to:
		return false
	region.knowledge = to
	return true
