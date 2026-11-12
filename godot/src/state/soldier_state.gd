class_name SoldierState
extends RefCounted
## Um soldado (Q2: soldados individuais; civis continuam agregados).
## No Go, treino e equipamento eram médias por unidade; aqui são por soldado,
## com as mesmas taxas.

var id: int
## 0..1. Go: Unit.Training.
var training: float = 0.0
## 0..1: fração do equipamento completo. Go: Unit.Equipment.
var equipment: float = 0.0


static func make(soldier_id: int, start_training: float, start_equipment: float) -> SoldierState:
	var s := SoldierState.new()
	s.id = soldier_id
	s.training = start_training
	s.equipment = start_equipment
	return s


func to_dict() -> Dictionary:
	return {"id": id, "training": StateIO.encode_float(training), "equipment": StateIO.encode_float(equipment)}


static func from_dict(d: Dictionary) -> SoldierState:
	var id_value: Variant = d.get("id")
	var training_value: Variant = d.get("training")
	var equipment_value: Variant = d.get("equipment")
	if not StateIO.is_whole(id_value) or not StateIO.is_float(training_value) \
			or not StateIO.is_float(equipment_value):
		push_error("SoldierState: dados inválidos: %s" % [d])
		return null
	return make(StateIO.to_int(id_value), StateIO.decode_float(training_value), StateIO.decode_float(equipment_value))
