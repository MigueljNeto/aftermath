class_name RegionDefinition
extends Resource
## Região do mapa global (DEFINIÇÃO, ADR-021). Na Fase 3 as regiões são os 6
## bairros da cidade do Go (docs/proposta-mundo-fase3.md, aprovada). Os valores
## iniciais copiam o cenário do Go; o que muda durante a partida fica em RegionState.

## Chave estável (save). Não renomeie.
@export var id: StringName
@export var display_name: String
## Área no mapa, em tiles da cidade do Go (128 × 96).
@export var bounds: Rect2i
## Regiões vizinhas (Go: District.Neighbors).
@export var neighbors: Array[StringName] = []
@export_group("Situação inicial (Go)")
## 0..1, derivada da contagem de infectados no início da partida do Go.
@export_range(0.0, 1.0) var infection: float = 0.0
@export var infected: int = 0
## Sobreviventes dispersos (Go: DistrictState.Population).
@export var survivors: int = 0
@export var controller: Faction.Kind = Faction.Kind.NONE
## Soldados da facção que controla a região (Go: unidades iniciais).
@export var faction_soldiers: int = 0
