class_name TimePanel
extends PanelContainer
## Data, hora e controle de velocidade, como `drawTime` do Go (internal/ui/ui.go):
## "Dia N · HH:00", "PAUSADO"/"Velocidade N", botão de pausa e um degrau por
## velocidade (clicar no degrau N define a velocidade N). O botão Menu abre o menu
## de pausa.

signal menu_requested

var _session: GameSession

@onready var _date_label: Label = %DateLabel
@onready var _status_label: Label = %StatusLabel
@onready var _pause_button: Button = %PauseButton
@onready var _speed_buttons: Array[Button] = [%Speed1, %Speed2, %Speed3]
@onready var _menu_button: Button = %MenuButton


func _ready() -> void:
	_pause_button.pressed.connect(func() -> void: _session.toggle_pause())
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	for i: int in _speed_buttons.size():
		var speed: int = i + 1
		_speed_buttons[i].pressed.connect(func() -> void: _session.set_speed(speed))
		_speed_buttons[i].tooltip_text = "Velocidade %d (1 dia de jogo em %d s)" % [
				speed, roundi(24.0 / GameClock.HOURS_PER_SECOND[speed])]


func setup(session: GameSession) -> void:
	_session = session
	session.session_started.connect(_refresh)
	session.hour_passed.connect(func(_hour: int) -> void: _refresh())
	session.speed_changed.connect(func(_speed: int, _resume: int) -> void: _refresh())
	_refresh()


func _refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	var state: GameState = _session.state()
	_date_label.text = "Dia %d · %02d:00" % [state.day(), state.hour_of_day()]
	var speed: int = _session.clock.speed()
	var paused: bool = speed == 0
	_status_label.text = "PAUSADO" if paused else "Velocidade %d" % speed
	_pause_button.text = "Retomar" if paused else "Pausar"
	# Pausado, os degraus mostram (apagados) a velocidade de retomada.
	var shown: int = _session.clock.resume_speed() if paused else speed
	for i: int in _speed_buttons.size():
		_speed_buttons[i].set_pressed_no_signal(i + 1 <= shown)
		_speed_buttons[i].modulate.a = 0.5 if paused else 1.0
