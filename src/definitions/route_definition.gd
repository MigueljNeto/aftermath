class_name RouteDefinition
extends Resource
## Trecho entre dois locais (grafo de rotas). A duração não é guardada:
## é derivada da distância entre os locais e da velocidade de viagem
## (WorldQueries.route_hours), para não haver dois números que possam divergir.

@export var from_id: StringName
@export var to_id: StringName
## Cidade procedural: caminho pelas ruas (pisos, de from_id até to_id), para desenhar as
## expedições andando. Não muda a duração do trecho.
@export var street_path := PackedVector2Array()


func connects(location_id: StringName) -> bool:
	return from_id == location_id or to_id == location_id


## A outra ponta do trecho (&"" se o local não é uma das pontas).
func other_end(location_id: StringName) -> StringName:
	if from_id == location_id:
		return to_id
	if to_id == location_id:
		return from_id
	return &""
