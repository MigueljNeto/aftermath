class_name RegionState
extends RefCounted
## Estado de uma região: o que o jogador sabe dela e a situação atual.
## Na Fase 3 a situação é fixa; a dinâmica (infecção, facções) entra na Fase 5.

## UNKNOWN: nada visível. SIGHTED: nome e ameaça visíveis. EXPLORED: todos os locais conhecidos.
enum Knowledge { UNKNOWN, SIGHTED, EXPLORED }

const _KNOWLEDGE_IDS: Array[String] = ["unknown", "sighted", "explored"]

var id: StringName
var knowledge: Knowledge = Knowledge.UNKNOWN
var infection: float = 0.0
## Infectados (fracionário: a dinâmica da Fase 5 move frações a cada hora).
var infected: float = 0.0
## Fração acumulada de sobreviventes que viram infectados (Fase 5).
var survivor_acc: float = 0.0
var survivors: int = 0
var controller: Faction.Kind = Faction.Kind.NONE
var faction_soldiers: int = 0
## Hora da última atualização (regiões dormentes, ADR-021). Sem uso até a Fase 5.
var last_updated_hour: int = 0


static func from_definition(def: RegionDefinition, hour: int) -> RegionState:
	var r := RegionState.new()
	r.id = def.id
	r.infection = def.infection
	r.infected = def.infected
	r.survivors = def.survivors
	r.controller = def.controller
	r.faction_soldiers = def.faction_soldiers
	r.last_updated_hour = hour
	return r


func threat() -> ThreatLevel.Level:
	return ThreatLevel.from_infection(infection)


func is_known() -> bool:
	return knowledge != Knowledge.UNKNOWN


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"knowledge": _KNOWLEDGE_IDS[knowledge],
		"infection": StateIO.encode_float(infection),
		"infected": StateIO.encode_float(infected),
		"survivor_acc": StateIO.encode_float(survivor_acc),
		"survivors": survivors,
		"controller": String(Faction.id_of(controller)),
		"faction_soldiers": faction_soldiers,
		"last_updated_hour": last_updated_hour,
	}


static func from_dict(d: Dictionary) -> RegionState:
	var id_value: Variant = d.get("id")
	var knowledge_value: Variant = d.get("knowledge")
	var controller_value: Variant = d.get("controller")
	var infection_value: Variant = d.get("infection")
	if not id_value is String or not knowledge_value is String or not controller_value is String \
			or not StateIO.is_float(infection_value):
		push_error("RegionState: dados inválidos: %s" % [d])
		return null
	if not StateIO.is_float(d.get("infected")) or not StateIO.is_float(d.get("survivor_acc", 0.0)):
		push_error("RegionState: infectados inválidos: %s" % [d])
		return null
	for key: String in ["survivors", "faction_soldiers", "last_updated_hour"]:
		if not StateIO.is_whole(d.get(key)):
			push_error("RegionState: %s inválido" % key)
			return null
	var knowledge_text: String = knowledge_value
	var controller_text: String = controller_value
	var knowledge_index: int = _KNOWLEDGE_IDS.find(knowledge_text)
	var controller_index: int = Faction.from_id(StringName(controller_text))
	if knowledge_index < 0 or controller_index < 0:
		push_error("RegionState: conhecimento ou facção desconhecidos: %s" % [d])
		return null
	var id_text: String = id_value
	var r := RegionState.new()
	r.id = StringName(id_text)
	r.knowledge = knowledge_index as Knowledge
	r.controller = controller_index as Faction.Kind
	r.infection = StateIO.decode_float(infection_value)
	r.infected = StateIO.decode_float(d.get("infected"))
	r.survivor_acc = StateIO.decode_float(d.get("survivor_acc", 0.0))
	r.survivors = StateIO.to_int(d.get("survivors"))
	r.faction_soldiers = StateIO.to_int(d.get("faction_soldiers"))
	r.last_updated_hour = StateIO.to_int(d.get("last_updated_hour"))
	return r
