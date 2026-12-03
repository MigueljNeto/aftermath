class_name WorldDefinition
extends Resource
## O mapa global como dados: regiões, tipos de local, locais e rotas.
## Nenhuma região é uma cena; o mapa é desenhado a partir destes dados.

## Tamanho do mapa em tiles (a cidade do Go).
@export var size: Vector2i = Vector2i(128, 96)
## Local onde fica a base do jogador.
@export var home_location: StringName
@export var regions: Array[RegionDefinition] = []
@export var location_types: Array[LocationTypeDefinition] = []
@export var locations: Array[LocationDefinition] = []
@export var routes: Array[RouteDefinition] = []
## Vitória "Zona segura": quantas regiões com infecção Baixa (sempre incluindo a da
## base) e por quantos dias seguidos. Cada cidade traz a sua meta.
@export var safe_regions_needed: int = 4
@export var safe_hold_days: int = 7


func region(id: StringName) -> RegionDefinition:
	for r: RegionDefinition in regions:
		if r.id == id:
			return r
	return null


func location(id: StringName) -> LocationDefinition:
	for l: LocationDefinition in locations:
		if l.id == id:
			return l
	return null


func location_type(id: StringName) -> LocationTypeDefinition:
	for t: LocationTypeDefinition in location_types:
		if t.id == id:
			return t
	return null


func locations_in(region_id: StringName) -> Array[LocationDefinition]:
	var out: Array[LocationDefinition] = []
	for l: LocationDefinition in locations:
		if l.region_id == region_id:
			out.append(l)
	return out


func routes_from(location_id: StringName) -> Array[RouteDefinition]:
	var out: Array[RouteDefinition] = []
	for r: RouteDefinition in routes:
		if r.connects(location_id):
			out.append(r)
	return out
