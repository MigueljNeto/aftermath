class_name WorldState
extends RefCounted
## Estado do mundo exterior (domínio World): regiões e locais. As rotas não têm
## estado próprio: uma rota é visível quando uma das pontas foi descoberta.

var regions: Dictionary[StringName, RegionState] = {}
var locations: Dictionary[StringName, LocationState] = {}
## Muda a cada alteração; a apresentação usa para saber quando redesenhar.
var version: int = 0


## Mundo inicial. Conhecimento aprovado: só a região da base (com seus locais).
static func from_definition(def: WorldDefinition, hour: int) -> WorldState:
	var w := WorldState.new()
	for r: RegionDefinition in def.regions:
		w.regions[r.id] = RegionState.from_definition(r, hour)
	for l: LocationDefinition in def.locations:
		w.locations[l.id] = LocationState.from_definition(l)
	var home: LocationDefinition = def.location(def.home_location)
	if home != null:
		w.regions[home.region_id].knowledge = RegionState.Knowledge.EXPLORED
		for l: LocationDefinition in def.locations_in(home.region_id):
			w.locations[l.id].discovered = true
	return w


func region(id: StringName) -> RegionState:
	return regions.get(id)


func location(id: StringName) -> LocationState:
	return locations.get(id)


func to_dict() -> Dictionary:
	var region_list: Array[Dictionary] = []
	for id: StringName in regions:
		region_list.append(regions[id].to_dict())
	var location_list: Array[Dictionary] = []
	for id: StringName in locations:
		location_list.append(locations[id].to_dict())
	return {"regions": region_list, "locations": location_list, "version": version}


static func from_dict(d: Dictionary) -> WorldState:
	var region_items: Variant = StateIO.dict_list(d.get("regions"))
	var location_items: Variant = StateIO.dict_list(d.get("locations"))
	if region_items == null or location_items == null or not StateIO.is_whole(d.get("version")):
		push_error("WorldState: dados inválidos")
		return null
	var w := WorldState.new()
	w.version = StateIO.to_int(d.get("version"))
	var region_dicts: Array[Dictionary] = region_items
	for item: Dictionary in region_dicts:
		var r: RegionState = RegionState.from_dict(item)
		if r == null:
			return null
		w.regions[r.id] = r
	var location_dicts: Array[Dictionary] = location_items
	for item: Dictionary in location_dicts:
		var l: LocationState = LocationState.from_dict(item)
		if l == null:
			return null
		w.locations[l.id] = l
	return w
