class_name FacilityState
extends RefCounted
## Estado de uma instalação da base (ADR-020). Uma melhoria muda este estado;
## nunca cria outra instalação. A definição vem de GameData.facility(id).

var id: StringName
## 0 = inoperante (precisa ser restaurada, Q4).
var level: int = 0
## Obra em andamento: horas restantes (0 = nenhuma) e duração total.
var build_hours_left: int = 0
var build_total: int = 0


static func make(facility_id: StringName, start_level: int) -> FacilityState:
	var f := FacilityState.new()
	f.id = facility_id
	f.level = start_level
	return f


func is_under_construction() -> bool:
	return build_hours_left > 0


## Fração concluída da obra atual (0..1).
func build_progress() -> float:
	if build_total <= 0:
		return 0.0
	return 1.0 - float(build_hours_left) / float(build_total)


func to_dict() -> Dictionary:
	return {"id": String(id), "level": level, "build_hours_left": build_hours_left, "build_total": build_total}


static func from_dict(d: Dictionary) -> FacilityState:
	var id_value: Variant = d.get("id")
	var level_value: Variant = d.get("level")
	var left_value: Variant = d.get("build_hours_left")
	var total_value: Variant = d.get("build_total")
	if not id_value is String or not StateIO.is_whole(level_value) \
			or not StateIO.is_whole(left_value) or not StateIO.is_whole(total_value):
		push_error("FacilityState: dados inválidos: %s" % [d])
		return null
	var f := FacilityState.new()
	var id_text: String = id_value
	f.id = StringName(id_text)
	f.level = StateIO.to_int(level_value)
	f.build_hours_left = StateIO.to_int(left_value)
	f.build_total = StateIO.to_int(total_value)
	return f
