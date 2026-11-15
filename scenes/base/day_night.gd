class_name DayNight
extends CanvasModulate
## Ciclo de dia e noite da tela da base (etapa 4 da repaginação, aprovado em
## 2026-11-15): dia nublado das 7 h às 18 h, crepúsculo até as 20 h, noite até as 5 h e
## amanhecer até as 7 h. Escurece a cena (CanvasModulate; a interface fica em
## CanvasLayer e não escurece) e avisa quanto as luzes devem acender (`night`).
## Só visual: não muda regras.

## Uma luz da noite mudou de intensidade (0 = dia, 1 = noite plena).
signal night_changed(amount: float)

const DAY := Color(1, 1, 1)
const DUSK := Color(0.86, 0.66, 0.56)
const NIGHT := Color(0.3, 0.34, 0.48)
## Velocidade da transição suave entre horas (fração por segundo).
const SMOOTHING: float = 3.0

var _session: GameSession
var _target_hour: float = 12.0
var _shown_hour: float = 12.0
var night: float = 0.0


## Cor ambiente na hora do dia (0..24, com frações).
static func ambient(hour: float) -> Color:
	var h: float = fposmod(hour, 24.0)
	if h >= 7.0 and h < 18.0:
		return DAY
	if h >= 18.0 and h < 19.0:
		return DAY.lerp(DUSK, h - 18.0)
	if h >= 19.0 and h < 20.0:
		return DUSK.lerp(NIGHT, h - 19.0)
	if h >= 5.0 and h < 6.0:
		return NIGHT.lerp(DUSK, h - 5.0)
	if h >= 6.0 and h < 7.0:
		return DUSK.lerp(DAY, h - 6.0)
	return NIGHT


## Quanto as luzes acendem (0 de dia, 1 à noite), com as mesmas transições.
static func night_amount(hour: float) -> float:
	var h: float = fposmod(hour, 24.0)
	if h >= 7.0 and h < 18.0:
		return 0.0
	if h >= 18.0 and h < 20.0:
		return (h - 18.0) / 2.0
	if h >= 5.0 and h < 7.0:
		return 1.0 - (h - 5.0) / 2.0
	return 1.0


func setup(session: GameSession) -> void:
	_session = session
	session.hour_passed.connect(func(_h: int) -> void: _target_hour = _hour_now())
	session.session_started.connect(snap)
	snap()


## Vai direto para a hora atual (sem transição): início, partida carregada, capturas.
func snap() -> void:
	_target_hour = _hour_now()
	_shown_hour = _target_hour
	_apply()


func _hour_now() -> float:
	if _session == null or _session.simulation == null:
		return 12.0
	return float(_session.state().hour_of_day())


func _process(delta: float) -> void:
	if is_equal_approx(_shown_hour, _target_hour):
		return
	# Anda para a frente no relógio (23 → 0 passa pela meia-noite).
	var diff: float = fposmod(_target_hour - _shown_hour, 24.0)
	var step: float = minf(diff, maxf(diff, 1.0) * SMOOTHING * delta)
	_shown_hour = fposmod(_shown_hour + step, 24.0)
	if diff - step < 0.01:
		_shown_hour = _target_hour
	_apply()


func _apply() -> void:
	color = ambient(_shown_hour)
	night = night_amount(_shown_hour)
	night_changed.emit(night)
