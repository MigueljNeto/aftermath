class_name ResourceType
extends RefCounted
## Tipos de recurso do jogo. São os mesmos 5 do projeto Go (internal/sim/state.go).
##
## O índice do enum é a posição no vetor de ResourceBag. O ID é a chave estável
## usada no save: renomear um ID quebra saves antigos.

enum Kind { FOOD, MATERIALS, FUEL, MEDICINE, AMMO }

const COUNT: int = 5

const _IDS: Array[StringName] = [&"food", &"materials", &"fuel", &"medicine", &"ammo"]
const _NAMES: Array[String] = ["Alimentos", "Materiais", "Combustível", "Medicamentos", "Munição"]


## Chave estável usada na persistência.
static func id_of(kind: Kind) -> StringName:
	return _IDS[kind]


## Nome exibido ao jogador.
static func display_name(kind: Kind) -> String:
	return _NAMES[kind]


## Tipo a partir do ID; -1 se o ID não existir.
static func from_id(id: StringName) -> int:
	return _IDS.find(id)


static func all() -> Array[Kind]:
	return [Kind.FOOD, Kind.MATERIALS, Kind.FUEL, Kind.MEDICINE, Kind.AMMO]
