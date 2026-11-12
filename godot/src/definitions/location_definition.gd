class_name LocationDefinition
extends Resource
## Local de interesse numa região (DEFINIÇÃO). O que resta de recursos e se o
## jogador já o conhece fica em LocationState.

@export var id: StringName
@export var display_name: String
@export var region_id: StringName
@export var type_id: StringName
## Posição em tiles da cidade do Go.
@export var position: Vector2i
## Recursos que podem ser recolhidos, no início (aprovado: 10 dias do rendimento do bairro no Go).
@export var stock: ResourceAmounts
