class_name ResourceBag
extends RefCounted
## Quantidade de cada recurso, como `sim.Resources` do Go (internal/sim/resources.go).
##
## As operações não alteram o objeto: devolvem um novo ResourceBag, como os
## métodos por valor do Go. Use `set_amount` só ao montar um valor.

var _values: PackedFloat64Array


func _init() -> void:
	_values.resize(ResourceType.COUNT)


## Monta um ResourceBag na ordem do enum (alimentos, materiais, combustível,
## medicamentos, munição).
static func of(food: float, materials: float, fuel: float, medicine: float, ammo: float) -> ResourceBag:
	var bag := ResourceBag.new()
	bag._values = PackedFloat64Array([food, materials, fuel, medicine, ammo])
	return bag


func amount(kind: ResourceType.Kind) -> float:
	return _values[kind]


func set_amount(kind: ResourceType.Kind, value: float) -> void:
	_values[kind] = value


## Devolve self + other.
func add(other: ResourceBag) -> ResourceBag:
	var out := duplicate_bag()
	for i: int in ResourceType.COUNT:
		out._values[i] += other._values[i]
	return out


## Devolve self - other.
func sub(other: ResourceBag) -> ResourceBag:
	var out := duplicate_bag()
	for i: int in ResourceType.COUNT:
		out._values[i] -= other._values[i]
	return out


## Devolve self multiplicado por k.
func scale(k: float) -> ResourceBag:
	var out := duplicate_bag()
	for i: int in ResourceType.COUNT:
		out._values[i] *= k
	return out


## Informa se há pelo menos `cost` de cada recurso.
func covers(cost: ResourceBag) -> bool:
	for i: int in ResourceType.COUNT:
		if _values[i] < cost._values[i]:
			return false
	return true


## Quanto falta de cada recurso para pagar `cost` (0 onde sobra).
func missing(cost: ResourceBag) -> ResourceBag:
	var out := ResourceBag.new()
	for i: int in ResourceType.COUNT:
		if cost._values[i] > _values[i]:
			out._values[i] = cost._values[i] - _values[i]
	return out


func is_zero() -> bool:
	for v: float in _values:
		if v != 0.0:
			return false
	return true


func equals(other: ResourceBag) -> bool:
	return _values == other._values


func duplicate_bag() -> ResourceBag:
	var out := ResourceBag.new()
	out._values = _values.duplicate()
	return out


## Serializa com os IDs estáveis de ResourceType como chave e os valores
## em formato exato (StateIO.encode_float).
func to_dict() -> Dictionary:
	var d: Dictionary = {}
	for kind: ResourceType.Kind in ResourceType.all():
		d[String(ResourceType.id_of(kind))] = StateIO.encode_float(_values[kind])
	return d


## Reconstrói a partir de `to_dict`. Exige exatamente as chaves conhecidas;
## devolve null (e registra o erro) se o dicionário for inválido.
static func from_dict(d: Dictionary) -> ResourceBag:
	if d.size() != ResourceType.COUNT:
		push_error("ResourceBag: esperava %d recursos, recebeu %d" % [ResourceType.COUNT, d.size()])
		return null
	var bag := ResourceBag.new()
	for key: Variant in d:
		var kind: int = ResourceType.from_id(StringName(str(key)))
		var value: Variant = d[key]
		if kind < 0 or not StateIO.is_float(value):
			push_error("ResourceBag: entrada inválida %s = %s" % [key, value])
			return null
		bag._values[kind] = StateIO.decode_float(value)
	return bag


## "50 materiais, 15 combustível" (só os recursos com valor; "nada" se vazio).
func describe() -> String:
	var parts: PackedStringArray = []
	for kind: ResourceType.Kind in ResourceType.all():
		var v: float = _values[kind]
		if v > 0.0:
			var number: String = str(roundi(v)) if is_equal_approx(v, roundf(v)) else ("%.1f" % v).replace(".", ",")
			parts.append("%s %s" % [number, ResourceType.display_name(kind).to_lower()])
	return ", ".join(parts) if not parts.is_empty() else "nada"


## Como `describe`, mas em quantidades inteiras (como o estoque aparece): "12 alimentos,
## <1 munição". Para recursos trazidos, recolhidos e carga, que acumulam frações.
func describe_whole() -> String:
	var parts: PackedStringArray = []
	for kind: ResourceType.Kind in ResourceType.all():
		var v: float = _values[kind]
		if v > 0.0:
			var number: String = "<1" if v < 1.0 - 1e-9 else str(floori(v + 1e-9))
			parts.append("%s %s" % [number, ResourceType.display_name(kind).to_lower()])
	return ", ".join(parts) if not parts.is_empty() else "nada"


func _to_string() -> String:
	return "ResourceBag%s" % [_values]
