class_name EventDefinition
extends Resource
## Acontecimento de expedição (DEFINIÇÃO, ADR-022, Q8: .tres tipados).
## Conteúdo aprovado: docs/proposta-expedicoes-fase4.md, seção 6.

enum Trigger { TRAVEL, ARRIVAL, SITUATION }

## Situações que disparam acontecimentos SITUATION.
const FOOD_OUT: StringName = &"food_out"
const AMMO_OUT: StringName = &"ammo_out"
const HALF_LOST: StringName = &"half_lost"

@export var id: StringName
@export var title: String
@export_multiline var text: String
@export var trigger: Trigger = Trigger.TRAVEL
## ARRIVAL: tipo de local do destino.
@export var location_type: StringName
## SITUATION: FOOD_OUT, AMMO_OUT ou HALF_LOST.
@export var situation: StringName
## TRAVEL: só em trechos que tocam a região dos rebeldes ou uma vizinha dela.
@export var near_rebels_only: bool = false
@export var options: Array[EventOption] = []
