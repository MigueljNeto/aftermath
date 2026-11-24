class_name CityTemplate
extends Resource
## Regras do gerador da cidade procedural (ADR-049). Outra cidade = outro .tres com
## outros números; a meta da vitória continua na definição do mundo.

## Tamanho em pisos (1 piso = 1 tile da cidade do Go, a escala das regras).
@export var size: Vector2i = Vector2i(128, 96)
## Lado do quarteirão (pisos, sem as ruas).
@export var block_min: int = 5
@export var block_max: int = 8
## Avenida (2 pisos, com canteiro) a cada tantos quarteirões.
@export var avenue_every_min: int = 3
@export var avenue_every_max: int = 4
## Visual: chance de um prédio sair em ruína e de um lote ficar vazio (quintal, pátio).
@export_range(0.0, 1.0) var ruin_chance: float = 0.15
@export_range(0.0, 1.0) var yard_chance: float = 0.18
## Regiões: o tipo é o estilo dos prédios e a chave da região no mundo.
@export var regions: Array[StringName] = [&"military", &"commercial", &"industrial", &"residential",
		&"hospital", &"outskirts"]
## Marcos de cada região (tipos de local). Na etapa 3 viram os locais do mundo.
@export var landmarks: Dictionary[StringName, PackedStringArray] = {
	&"military": PackedStringArray(["military_base", "fuel_station"]),
	&"industrial": PackedStringArray(["industrial_district"]),
	&"commercial": PackedStringArray(["supermarket"]),
	&"hospital": PackedStringArray(["abandoned_hospital", "research_facility"]),
	&"residential": PackedStringArray(["supermarket", "survivor_camp"]),
	&"outskirts": PackedStringArray(["rebel_stronghold"]),
}
