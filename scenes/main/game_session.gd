class_name GameSession
extends Node
## Mantém a partida em andamento: a Simulation (regras e estado), as definições
## (GameData) e o GameClock (velocidade do tempo). É a ponte entre a simulação e
## as telas (ADR-024): as telas recebem a sessão por `setup(session)`, leem o
## estado, ouvem os sinais e pedem ações por `apply`. Não é autoload: vive em Main.

## Uma nova partida começou ou foi carregada (o objeto Simulation mudou).
signal session_started
## Uma hora de jogo passou (reemitido da Simulation atual).
signal hour_passed(hour: int)
## O estado mudou (tick ou comando).
signal changed
## Um acontecimento foi registrado.
signal event_logged(entry: GameLog.Entry)
## A velocidade (ou a pausa) mudou.
signal speed_changed(speed: int, resume_speed: int)
## Uma expedição espera decisão; o tempo já foi pausado (Q3).
signal decision_required(expedition_id: int)
## A base caiu (Q9): o tempo parou de vez.
signal defeated

## Evita travar se um quadro demorar muito (mesmo teto do Go: internal/game/game.go).
const MAX_TICKS_PER_FRAME: int = 48

var simulation: Simulation
var data: GameData
var clock := GameClock.new()


func start_new_game(game_data: GameData, seed_value: int) -> void:
	data = game_data
	use_state(GameState.new_game(game_data, seed_value))


## Troca a partida (nova ou carregada) usando as definições atuais.
## O tempo fica pausado, como no início do jogo.
func use_state(state: GameState) -> void:
	assert(data != null, "GameSession.use_state: defina data (start_new_game) antes")
	if simulation != null:
		simulation.hour_passed.disconnect(_on_hour_passed)
		simulation.changed.disconnect(_on_changed)
		simulation.event_logged.disconnect(_on_event_logged)
		simulation.decision_required.disconnect(_on_decision_required)
		simulation.defeated.disconnect(_on_defeated)
	simulation = Simulation.new(state, data)
	simulation.hour_passed.connect(_on_hour_passed)
	simulation.changed.connect(_on_changed)
	simulation.event_logged.connect(_on_event_logged)
	simulation.decision_required.connect(_on_decision_required)
	simulation.defeated.connect(_on_defeated)
	clock.set_speed(0)
	session_started.emit()
	changed.emit()
	_emit_speed()


func state() -> GameState:
	return simulation.state


## Valida e executa um comando. Devolve "" ou o motivo da recusa.
func apply(command: Command) -> String:
	return simulation.apply(command)


## Motivo pelo qual o comando seria recusado agora ("" se pode), sem executar.
func check(command: Command) -> String:
	return command.validate(simulation.state, data)


func _process(delta: float) -> void:
	if simulation == null:
		return
	var ticks: int = mini(clock.advance(delta), MAX_TICKS_PER_FRAME)
	for _i: int in ticks:
		if clock.is_paused() or decision_pending():
			break # uma decisão pausou o tempo no meio do quadro
		simulation.tick()


## Há expedição esperando decisão? Enquanto houver, o tempo não volta a correr (Q3).
func decision_pending() -> bool:
	return simulation != null and simulation.has_pending_decision()


func is_over() -> bool:
	return simulation != null and simulation.state.defeated


func toggle_pause() -> void:
	if is_over():
		return
	if clock.is_paused() and decision_pending():
		return
	clock.toggle_pause()
	_emit_speed()


func set_speed(value: int) -> void:
	if value != 0 and (decision_pending() or is_over()):
		return
	clock.set_speed(value)
	_emit_speed()


func faster() -> void:
	if decision_pending() or is_over():
		return
	clock.faster()
	_emit_speed()


func slower() -> void:
	clock.slower()
	_emit_speed()


func _on_hour_passed(hour: int) -> void:
	hour_passed.emit(hour)


func _on_changed() -> void:
	changed.emit()


func _on_decision_required(expedition_id: int) -> void:
	if not clock.is_paused():
		clock.set_speed(0)
		_emit_speed()
	decision_required.emit(expedition_id)


func _on_defeated() -> void:
	clock.set_speed(0)
	_emit_speed()
	defeated.emit()


func _on_event_logged(entry: GameLog.Entry) -> void:
	event_logged.emit(entry)


func _emit_speed() -> void:
	speed_changed.emit(clock.speed(), clock.resume_speed())
