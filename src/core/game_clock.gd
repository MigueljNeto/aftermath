class_name GameClock
extends RefCounted
## Converte tempo real em ticks de simulação (1 tick = 1 hora de jogo).
## Porte direto de `sim.Clock` (internal/sim/clock.go).
##
## Começa pausado; ao despausar, retoma na última velocidade usada. É estado da
## sessão (não da partida): não é salvo, e um jogo carregado começa pausado.

const MAX_SPEED: int = 3

## Horas de jogo por segundo real em cada velocidade (índice 0 = pausado): um dia leva
## 120 s, 40 s e 10 s. O Go usava 2, 6 e 24 h/s (dias de 12 s na velocidade 1).
const HOURS_PER_SECOND: Array[float] = [0.0, 0.2, 0.6, 2.4]

var _speed: int = 0
var _last: int = 1
var _acc: float = 0.0


## Velocidade atual (0 = pausado).
func speed() -> int:
	return _speed


func is_paused() -> bool:
	return _speed == 0


## Velocidade com que o jogo retoma ao despausar.
func resume_speed() -> int:
	return _last


## Define a velocidade, limitada a 0..MAX_SPEED (0 pausa).
func set_speed(value: int) -> void:
	value = clampi(value, 0, MAX_SPEED)
	if value > 0:
		_last = value
	_speed = value


## Pausa, ou retoma na última velocidade usada.
func toggle_pause() -> void:
	if _speed == 0:
		_speed = _last
	else:
		_speed = 0


## Sobe um passo (até MAX_SPEED). Pausado, ajusta a velocidade de retomada.
func faster() -> void:
	if _speed == 0:
		_last = mini(MAX_SPEED, _last + 1)
	else:
		set_speed(_speed + 1)


## Desce um passo (até 1). Pausado, ajusta a velocidade de retomada.
func slower() -> void:
	if _speed > 1:
		set_speed(_speed - 1)
	elif _speed == 0 and _last > 1:
		_last -= 1


## Pausa e zera a fração da hora (outra partida começa na hora cheia).
func reset() -> void:
	_speed = 0
	_acc = 0.0


## Minuto (0–59) da hora em curso: a fração acumulada até o próximo tick. Só para mostrar.
func minute() -> int:
	return clampi(floori(_acc * 60.0), 0, 59)


## Fração (0–1) da hora em curso. Só para mostrar (o grupo do herói andando entre ticks).
func fraction() -> float:
	return clampf(_acc, 0.0, 1.0)


## Recebe segundos reais e devolve quantos ticks devem ser executados.
func advance(seconds: float) -> int:
	if _speed == 0:
		return 0
	_acc += HOURS_PER_SECOND[_speed] * seconds
	var n: int = int(_acc + 1e-9) # tolera o erro de somar frações (60 × 1/60 ≠ 1 exato)
	_acc = maxf(0.0, _acc - float(n))
	return n
