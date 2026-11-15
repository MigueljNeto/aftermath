class_name UpgradeFacilityCommand
extends Command
## Melhora uma instalação em um nível; no nível 0 (inoperante), restaura (Q4).
## Paga na hora e inicia a obra; o nível sobe quando ela termina.
## Go: UpgradeFacility (internal/sim/command.go) + BuildFacility (facilities_ext.go).

const ERR_NO_FACILITY: String = "não há essa instalação na base"
const ERR_MAX_LEVEL: String = "a instalação já está no nível máximo"
const ERR_BUILDING: String = "já há uma obra em andamento"

var facility_id: StringName


func _init(id: StringName) -> void:
	facility_id = id


func validate(state: GameState, data: GameData) -> String:
	var f: FacilityState = state.base.facility(facility_id)
	var def: FacilityDefinition = data.facility(facility_id)
	if f == null or def == null:
		return ERR_NO_FACILITY
	if f.level >= def.max_level:
		return ERR_MAX_LEVEL
	if f.is_under_construction():
		return ERR_BUILDING
	return Command.affordable(state.base.stock, def.upgrade_cost(f.level))


func apply(state: GameState, data: GameData) -> void:
	var f: FacilityState = state.base.facility(facility_id)
	var def: FacilityDefinition = data.facility(facility_id)
	state.base.stock = state.base.stock.sub(def.upgrade_cost(f.level))
	ConstructionRules.start(f, def, data)
