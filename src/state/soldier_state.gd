class_name SoldierState
extends RefCounted
## Um soldado.
## No Go, treino e equipamento eram médias por unidade; aqui são por soldado,
## com as mesmas taxas.

var id: int
## 0..1. Go: Unit.Training.
var training: float = 0.0
## 0..1: fração do equipamento completo. Go: Unit.Equipment.
var equipment: float = 0.0
## Vazio até `SoldierNames` dar um nome (saves antigos ganham o nome ao carregar).
var first_name: String = ""
var last_name: String = ""
## Expedições concluídas com o soldado vivo; definem a patente (`RankRules`).
var missions: int = 0
## Linhas da ficha, em ordem: "Dia N · texto".
var history: Array[String] = []
## Lado da base que o soldado guarda (BaseLayout.Side); -1 = ainda sem lado (ADR-059).
var post: int = -1
## Hora em que chega ao lado; antes disso está correndo e não luta.
var post_ready: int = 0


static func make(soldier_id: int, start_training: float, start_equipment: float) -> SoldierState:
	var s := SoldierState.new()
	s.id = soldier_id
	s.training = start_training
	s.equipment = start_equipment
	return s


func full_name() -> String:
	return "%s %s" % [first_name, last_name]


func add_history(hour: int, text: String) -> void:
	history.append("Dia %d · %s" % [hour / 24 + 1, text])


func to_dict() -> Dictionary:
	return {"id": id, "training": StateIO.encode_float(training), "equipment": StateIO.encode_float(equipment),
			"first_name": first_name, "last_name": last_name, "missions": missions, "history": history.duplicate(),
			"post": post, "post_ready": post_ready}


static func from_dict(d: Dictionary) -> SoldierState:
	var id_value: Variant = d.get("id")
	var training_value: Variant = d.get("training")
	var equipment_value: Variant = d.get("equipment")
	var first_value: Variant = d.get("first_name", "")
	var last_value: Variant = d.get("last_name", "")
	var missions_value: Variant = d.get("missions", 0)
	var history_value: Variant = StateIO.string_list(d.get("history", []))
	var post_value: Variant = d.get("post", -1)
	var ready_value: Variant = d.get("post_ready", 0)
	if not StateIO.is_whole(id_value) or not StateIO.is_float(training_value) \
			or not StateIO.is_float(equipment_value) or not first_value is String or not last_value is String \
			or not StateIO.is_whole(missions_value) or history_value == null \
			or not StateIO.is_number(post_value) or not StateIO.is_number(ready_value):
		push_error("SoldierState: dados inválidos: %s" % [d])
		return null
	var s := make(StateIO.to_int(id_value), StateIO.decode_float(training_value), StateIO.decode_float(equipment_value))
	s.first_name = first_value
	s.last_name = last_value
	s.missions = StateIO.to_int(missions_value)
	s.post = StateIO.to_signed_int(post_value)
	s.post_ready = StateIO.to_signed_int(ready_value)
	var lines: Array[String] = history_value
	s.history = lines
	return s
