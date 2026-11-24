class_name SimRng
extends RefCounted
## Aleatoriedade determinística e salvável da simulação.
##
## Envolve RandomNumberGenerator (PCG32). A mesma semente NÃO reproduz as
## sequências do Go (math/rand), por isso os testes não comparam números com o Go.
##
## O estado do gerador é um inteiro de 64 bits. Ele é salvo como texto, porque o
## JSON guarda números como double e perderia precisão acima de 2^53.

var _rng := RandomNumberGenerator.new()


static func with_seed(seed_value: int) -> SimRng:
	var r := SimRng.new()
	r._rng.seed = seed_value
	return r


## Número em [0, 1).
func randf() -> float:
	return _rng.randf()


## Número em [from, to).
func randf_range(from: float, to: float) -> float:
	return from + (to - from) * _rng.randf()


## Inteiro em [from, to], inclusive.
func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


func to_dict() -> Dictionary:
	return {"seed": str(_rng.seed), "state": str(_rng.state)}


static func from_dict(d: Dictionary) -> SimRng:
	var seed_text: String = str(d.get("seed", ""))
	var state_text: String = str(d.get("state", ""))
	if not seed_text.is_valid_int() or not state_text.is_valid_int():
		push_error("SimRng: seed/state inválidos: %s" % [d])
		return null
	var r := SimRng.new()
	r._rng.seed = seed_text.to_int()
	r._rng.state = state_text.to_int() # depois da semente: atribuir a semente reinicia o estado
	return r
