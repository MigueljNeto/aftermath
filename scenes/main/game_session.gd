class_name GameSession
extends Node
## Mantém a partida em andamento: a Simulation (regras e estado), as definições
## (GameData) e o GameClock (velocidade do tempo). É a ponte entre a simulação e
## as telas: as telas recebem a sessão por `setup(session)`, leem o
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
## Uma expedição espera decisão; o tempo já foi pausado.
signal decision_required(expedition_id: int)
## A base caiu: o tempo parou de vez.
signal defeated
## O grupo do herói fez contato: lutar ou recuar (ADR-064).
signal contact_required
## Zona segura estabelecida (o tempo pausa; a partida pode continuar).
signal won
## A partida foi salva no slot. Falhas do salvamento automático chegam em `save_failed`.
signal saved(slot: String)
signal save_failed(slot: String, reason: String)

## Evita travar se um quadro demorar muito (mesmo teto do Go: internal/game/game.go).
const MAX_TICKS_PER_FRAME: int = 48

var simulation: Simulation
var data: GameData
## Cidade procedural da partida (null = mundo fixo); o mapa global a desenha.
var city: CityLayout
## Batalha tática em andamento (só na memória; o tempo fica parado e não se salva).
var battle: BattleState = null
var clock := GameClock.new()
## Havia um ataque à base na última hora (para notar quando um começa).
var _was_attacked: bool = false
## Slots de salvamento.
var saves := SaveCatalog.new()
## Salvamento automático diário (00:00). Desligado por padrão para testes e
## ferramentas; Main liga no jogo.
var autosave_enabled: bool = false


func start_new_game(game_data: GameData, seed_value: int) -> void:
	data = game_data
	city = null
	use_state(GameState.new_game(game_data, seed_value))


## Nova partida numa cidade procedural (ADR-051): o mundo sai da semente da cidade.
func start_city_game(city_seed: int, seed_value: int) -> void:
	_use_city(city_seed)
	var state: GameState = GameState.new_game(data, seed_value)
	state.city_seed = city_seed
	use_state(state)


func _use_city(city_seed: int) -> void:
	var pair: Array = CityWorld.data_for(city_seed)
	data = pair[0]
	city = pair[1]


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
		simulation.won.disconnect(_on_won)
		simulation.day_passed.disconnect(_on_day_passed)
		simulation.contact_required.disconnect(_on_contact_required)
	battle = null
	simulation = Simulation.new(state, data)
	simulation.contact_required.connect(_on_contact_required)
	simulation.hour_passed.connect(_on_hour_passed)
	simulation.changed.connect(_on_changed)
	simulation.event_logged.connect(_on_event_logged)
	simulation.decision_required.connect(_on_decision_required)
	simulation.defeated.connect(_on_defeated)
	simulation.won.connect(_on_won)
	simulation.day_passed.connect(_on_day_passed)
	clock.reset()
	_was_attacked = DefenseRules.under_attack(state)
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


## Salva a partida no slot. Devolve "" ou o motivo da recusa ou da falha.
func save_game(slot: String) -> String:
	if simulation == null:
		return "Não há partida em andamento."
	if is_over():
		return "A partida terminou: não é possível salvar."
	if battle != null:
		return "Não é possível salvar durante uma batalha."
	var reason: String = saves.save(slot, simulation.state)
	if reason == "":
		saved.emit(slot)
	return reason


## Carrega a partida do slot (pausada). Devolve "" ou o motivo da falha.
func load_game(slot: String) -> String:
	if data == null:
		return "As definições do jogo não foram carregadas."
	var loaded: GameState = saves.load_state(slot)
	if loaded == null:
		return saves.last_error
	# o mundo não vai no save: cidade procedural regenerada pela semente, ou o mundo fixo
	if loaded.city_seed >= 0:
		if city == null or city.seed_value != loaded.city_seed:
			_use_city(loaded.city_seed)
	elif city != null:
		data = GameData.load_default()
		city = null
	use_state(loaded)
	return ""


## Salvamento automático no próximo slot do rodízio. Não faz nada se estiver
## desligado ou se a partida terminou. Devolve "" ou o motivo da falha.
func autosave() -> String:
	if not autosave_enabled or simulation == null or is_over():
		return ""
	var slot: String = saves.next_auto_slot()
	var reason: String = save_game(slot)
	if reason != "":
		save_failed.emit(slot, reason)
	return reason


## Há expedição esperando decisão? Enquanto houver, o tempo não volta a correr.
func decision_pending() -> bool:
	return simulation != null and (simulation.has_pending_decision() or battle != null)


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
	_slow_on_attack()
	hour_passed.emit(hour)


## Um ataque à base começou com o tempo rápido: cai para a velocidade 1 (ADR-059).
func _slow_on_attack() -> void:
	var attacked: bool = DefenseRules.under_attack(simulation.state)
	if attacked and not _was_attacked and clock.speed() > 1:
		set_speed(1)
	_was_attacked = attacked


func _on_day_passed(_day: int) -> void:
	autosave()


func _on_changed() -> void:
	changed.emit()


func _on_decision_required(expedition_id: int) -> void:
	if not clock.is_paused():
		clock.set_speed(0)
		_emit_speed()
	decision_required.emit(expedition_id)


func _on_contact_required() -> void:
	if not clock.is_paused():
		clock.set_speed(0)
		_emit_speed()
	contact_required.emit()


## Começa a batalha do contato pendente (depois de ResolveContactCommand(true)).
func start_battle(enemy: BattleState.Enemy, horde_id: int, region_id: StringName,
		location_id: StringName = &"", post_id: StringName = &"") -> BattleState:
	clock.set_speed(0)
	_emit_speed()
	battle = BattleRules.start(simulation.state, data, enemy, horde_id, region_id, location_id, post_id)
	return battle


## Aplica o resultado da batalha e passa 1 hora (ADR-064). Devolve "" ou o motivo.
func finish_battle() -> String:
	var reason: String = simulation.apply(FinishBattleCommand.new(battle))
	if reason != "":
		return reason
	battle = null
	simulation.tick()
	return ""


func _on_won() -> void:
	clock.set_speed(0)
	_emit_speed()
	won.emit()


func _on_defeated() -> void:
	clock.set_speed(0)
	_emit_speed()
	defeated.emit()


func _on_event_logged(entry: GameLog.Entry) -> void:
	event_logged.emit(entry)


func _emit_speed() -> void:
	speed_changed.emit(clock.speed(), clock.resume_speed())
