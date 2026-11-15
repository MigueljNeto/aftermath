class_name StateIO
extends RefCounted
## Ajudantes para gravar e ler o estado em JSON (ADR-025/027).
##
## Inteiros: o JSON devolve todo número como float; is_whole/to_int conferem e
## convertem sem acessos inseguros a Variant.
##
## Floats: o Godot 4.7 NÃO lê de volta exatamente um double impresso em texto
## (medido: ~34% dos valores mudam no último bit com JSON, mesmo com
## full_precision). Para que "salvar no meio" dê o mesmo resultado, os floats do
## estado são gravados como os bits IEEE-754 em texto ("bits:<int64>"), que voltam
## exatos. Números comuns também são aceitos na leitura (saves editados à mão).

const FLOAT_PREFIX: String = "bits:"


## Número inteiro não negativo (int, ou float sem parte fracionária).
static func is_whole(value: Variant) -> bool:
	if value is int:
		var i: int = value
		return i >= 0
	if value is float:
		var f: float = value
		return f >= 0.0 and f == floorf(f)
	return false


static func is_number(value: Variant) -> bool:
	return value is int or value is float


## Use só depois de conferir com is_number (aceita negativos).
static func to_signed_int(value: Variant) -> int:
	var f: float = value
	return int(f)


## Use só depois de conferir com is_whole/is_number.
static func to_int(value: Variant) -> int:
	var f: float = value
	return int(f)


## Float exato para gravar (ver o comentário da classe).
static func encode_float(value: float) -> String:
	var bytes: PackedByteArray = PackedFloat64Array([value]).to_byte_array()
	return FLOAT_PREFIX + str(bytes.decode_s64(0))


## Float gravado por encode_float (ou um número comum).
static func is_float(value: Variant) -> bool:
	if is_number(value):
		return true
	if value is String:
		var text: String = value
		return text.begins_with(FLOAT_PREFIX) and text.trim_prefix(FLOAT_PREFIX).is_valid_int()
	return false


## Use só depois de conferir com is_float.
static func decode_float(value: Variant) -> float:
	if value is String:
		var text: String = value
		var bytes := PackedByteArray()
		bytes.resize(8)
		bytes.encode_s64(0, text.trim_prefix(FLOAT_PREFIX).to_int())
		return bytes.decode_double(0)
	var f: float = value
	return f


## Lista de textos; null se `value` não for uma lista só de textos.
static func string_list(value: Variant) -> Variant:
	if not value is Array:
		return null
	var items: Array = value
	var out: Array[String] = []
	for item: Variant in items:
		if not item is String:
			return null
		var text: String = item
		out.append(text)
	return out


## Lista de dicionários; null se `value` não for uma lista só de dicionários.
static func dict_list(value: Variant) -> Variant:
	if not value is Array:
		return null
	var items: Array = value
	var out: Array[Dictionary] = []
	for item: Variant in items:
		if not item is Dictionary:
			return null
		var d: Dictionary = item
		out.append(d)
	return out
