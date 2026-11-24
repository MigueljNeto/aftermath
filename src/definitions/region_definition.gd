class_name RegionDefinition
extends Resource
## Região do mapa global (DEFINIÇÃO). Na Fase 3 as regiões são os 6
## bairros da cidade do Go. Os valores
## iniciais copiam o cenário do Go; o que muda durante a partida fica em RegionState.

## Chave estável (save). Não renomeie.
@export var id: StringName
@export var display_name: String
## Área no mapa, em tiles da cidade do Go (128 × 96). Na cidade procedural é o
## retângulo que envolve a região (só para desenho); as regras usam area().
@export var bounds: Rect2i
## Pisos da região (cidade procedural, formato livre); 0 = a área de `bounds`.
@export var area_tiles: int = 0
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


## Área da região em tiles (as regras de densidade usam esta, não `bounds`).
func area() -> int:
	return area_tiles if area_tiles > 0 else bounds.get_area()
