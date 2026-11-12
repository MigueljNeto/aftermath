class_name Faction
extends RefCounted
## Facções humanas que podem controlar uma região (Go: sim.Faction).
## Os infectados não são facção com território (ADR-010): são a infestação.
## Decisões narrativas: governo azul (jogador) e rebeldes vermelhos, em conflito.

enum Kind { NONE, GOVERNMENT, REBELS }

const _IDS: Array[StringName] = [&"none", &"government", &"rebels"]
const _NAMES: Array[String] = ["Sem controle", "Governo", "Rebeldes"]


## Chave estável usada na persistência e nas definições.
static func id_of(kind: Kind) -> StringName:
	return _IDS[kind]


static func display_name(kind: Kind) -> String:
	return _NAMES[kind]


## Facção a partir do ID; -1 se não existir.
static func from_id(id: StringName) -> int:
	return _IDS.find(id)
