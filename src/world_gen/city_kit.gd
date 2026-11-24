class_name CityKit
extends RefCounted
## Índice das peças da cidade (assets/city/kit.json, gerado por tools/city_art.py):
## coordenadas dos pisos no atlas e, para cada sprite, área em pisos, âncora (pixel do
## canto sul da área), estilo, ruína, marco e tipo de objeto.

const PATH: String = "res://assets/city/kit.json"
const SPRITE_DIR: String = "res://assets/city/sprites/"
const GROUND_ATLAS: String = "res://assets/city/ground.png"

class Piece:
	var name: String
	var foot := Vector2i.ONE
	var anchor := Vector2.ZERO
	var style: StringName = &""
	var ruined: bool = false
	var landmark: StringName = &""
	var prop: StringName = &""
	var along: StringName = &""

var tile_size := Vector2i(64, 32)
## nome do piso → coordenada no atlas
var ground: Dictionary[String, Vector2i] = {}
## tipo de piso → quantas variações
var variants: Dictionary[String, int] = {}
var pieces: Dictionary[String, Piece] = {}
## estilo → prédios inteiros / em ruína; tipo de local → marco; objeto → nomes
var by_style: Dictionary[StringName, PackedStringArray] = {}
var ruins_by_style: Dictionary[StringName, PackedStringArray] = {}
var landmark_for: Dictionary[StringName, String] = {}
var props: Dictionary[StringName, PackedStringArray] = {}

static var _cached: CityKit


static func load_default() -> CityKit:
	if _cached == null:
		_cached = from_json(FileAccess.get_file_as_string(PATH))
	return _cached


static func from_json(text: String) -> CityKit:
	var kit := CityKit.new()
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("CityKit: kit.json inválido")
		return kit
	var root: Dictionary = parsed
	kit.tile_size = _vec2i(root.get("tile_size"), kit.tile_size)
	var ground_value: Variant = root.get("ground")
	if ground_value is Dictionary:
		var g: Dictionary = ground_value
		var tiles: Variant = g.get("tiles")
		if tiles is Dictionary:
			var td: Dictionary = tiles
			for key: Variant in td:
				kit.ground[str(key)] = _vec2i(td[key], Vector2i.ZERO)
		var vars: Variant = g.get("variants")
		if vars is Dictionary:
			var vd: Dictionary = vars
			for key: Variant in vd:
				kit.variants[str(key)] = _int(vd[key], 1)
	var sprites_value: Variant = root.get("sprites")
	if sprites_value is Dictionary:
		var sd: Dictionary = sprites_value
		var names: Array = sd.keys()
		names.sort()
		for key: Variant in names:
			var info: Variant = sd[key]
			if info is Dictionary:
				var d: Dictionary = info
				kit._add_piece(str(key), d)
	return kit


func _add_piece(piece_name: String, info: Dictionary) -> void:
	var p := Piece.new()
	p.name = piece_name
	p.foot = _vec2i(info.get("foot"), Vector2i.ONE)
	var a: Vector2i = _vec2i(info.get("anchor"), Vector2i.ZERO)
	p.anchor = Vector2(a)
	p.style = StringName(_text(info.get("style")))
	p.ruined = info.get("ruined", false) == true
	p.landmark = StringName(_text(info.get("landmark")))
	p.prop = StringName(_text(info.get("prop")))
	p.along = StringName(_text(info.get("along")))
	pieces[piece_name] = p
	if p.style != &"":
		var table: Dictionary[StringName, PackedStringArray] = ruins_by_style if p.ruined else by_style
		if not table.has(p.style):
			table[p.style] = PackedStringArray()
		table[p.style].append(piece_name)
	if p.landmark != &"":
		landmark_for[p.landmark] = piece_name
	if p.prop != &"":
		if not props.has(p.prop):
			props[p.prop] = PackedStringArray()
		props[p.prop].append(piece_name)


func piece(piece_name: String) -> Piece:
	return pieces[piece_name] if pieces.has(piece_name) else null


func sprite_path(piece_name: String) -> String:
	return SPRITE_DIR + piece_name + ".png"


static func _vec2i(value: Variant, fallback: Vector2i) -> Vector2i:
	if value is Array:
		var arr: Array = value
		if arr.size() >= 2:
			return Vector2i(_int(arr[0], fallback.x), _int(arr[1], fallback.y))
	return fallback


static func _int(value: Variant, fallback: int) -> int:
	if value is float:
		var f: float = value
		return int(f)
	if value is int:
		var i: int = value
		return i
	return fallback


static func _text(value: Variant) -> String:
	return value if value is String else ""
