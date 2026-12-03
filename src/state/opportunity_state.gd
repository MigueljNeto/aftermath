class_name OpportunityState
extends RefCounted
## Oportunidade no mapa (ADR-057, item 3): carga de suprimentos num local descoberto,
## que some em `expires_hour` se nenhuma expedição de Recolher chegar antes.

var location_id: StringName
var kind: ResourceType.Kind = ResourceType.Kind.AMMO
var amount: float = 0.0
var expires_hour: int = 0


func to_dict() -> Dictionary:
	return {"location_id": String(location_id), "kind": String(ResourceType.id_of(kind)),
			"amount": StateIO.encode_float(amount), "expires_hour": expires_hour}


static func from_dict(d: Dictionary) -> OpportunityState:
	var location_value: Variant = d.get("location_id")
	var kind_value: Variant = d.get("kind")
	var amount_value: Variant = d.get("amount")
	var expires_value: Variant = d.get("expires_hour")
	if not location_value is String or not kind_value is String or not StateIO.is_float(amount_value) \
			or not StateIO.is_whole(expires_value):
		push_error("OpportunityState: dados inválidos: %s" % [d])
		return null
	var kind_text: String = kind_value
	var kind_index: int = ResourceType.from_id(StringName(kind_text))
	if kind_index < 0:
		push_error("OpportunityState: recurso inválido: %s" % kind_text)
		return null
	var location_text: String = location_value
	var o := OpportunityState.new()
	o.location_id = StringName(location_text)
	o.kind = kind_index as ResourceType.Kind
	o.amount = StateIO.decode_float(amount_value)
	o.expires_hour = StateIO.to_int(expires_value)
	return o
