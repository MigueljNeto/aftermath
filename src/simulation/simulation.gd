class_name Simulation
extends RefCounted
## Coordena a passagem do tempo e aplica os comandos.
##
## Não é um Node: pode ser criada e avançada em testes sem cena. Dentro do tick,
## as regras são chamadas diretamente, em ordem fixa. Os sinais servem só para
## avisar a apresentação.

## Emitido depois de cada hora simulada.
signal hour_passed(hour: int)
## Emitido quando um novo dia começa (meia-noite), com o número do novo dia.
signal day_passed(day: int)
## O estado mudou (tick ou comando): a interface deve se atualizar.
signal changed
## Um acontecimento foi registrado.
signal event_logged(entry: GameLog.Entry)
## Uma expedição espera a decisão do jogador.
signal decision_required(expedition_id: int)
## O grupo do herói fez contato e espera a decisão (lutar ou recuar).
signal contact_required
## A base caiu: a partida acabou.
signal defeated
## A cidade ficou segura pelo tempo da meta (uma vez por partida; o jogo continua).
signal won

var state: GameState
var data: GameData


func _init(initial_state: GameState, game_data: GameData) -> void:
	state = initial_state
	data = game_data


## Avança 1 hora de jogo. Ordem: base (a mesma do Go, internal/sim/tick.go:
## economia → obras → recrutamento → treinamento → sobreviventes → fome → oficina)
## → infecção no mundo e contágio na base (5a) → hordas e defesa da base (5b) →
## rebeldes e incursões (5c) → vitória (zona segura) → expedições → grupo do herói → postos. Com a base perdida, não avança.
func tick() -> void:
	if state.defeated:
		return
	var logged: int = state.events.entries.size()
	var had_contact: bool = _has_contact()
	state.hour += 1
	var shortage: int = EconomyRules.apply_hour(state, data)
	var food_out: bool = (shortage & EconomyRules.FOOD_OUT) != 0
	var ammo_out: bool = (shortage & EconomyRules.AMMO_OUT) != 0
	ConstructionRules.tick(state, data)
	PersonnelRules.tick_recruitment(state)
	PersonnelRules.tick_training(state, data, ammo_out)
	PopulationRules.tick_refugees(state, data, food_out)
	PopulationRules.tick_famine(state, data, food_out)
	PersonnelRules.tick_workshop(state, data)
	ResearchRules.tick(state, data)
	InfectionRules.tick(state, data)
	HordeRules.tick(state, data)
	DefenseRules.tick(state, data)
	RebelRules.tick(state, data)
	DefenseRules.tick_orders(state, data)
	if DefenseRules.is_defeated(state):
		state.defeated = true
		state.events.add(state.hour, "A base caiu.", true)
		defeated.emit()
	elif VictoryRules.tick(state, data):
		won.emit()
	var waiting: Array[int] = _pending_ids()
	OpportunityRules.tick(state, data)
	ConvoyRules.tick(state, data)
	ExpeditionRules.tick_all(state, data)
	PackRules.tick(state, data)
	BlockRules.tick(state, data)
	PartyRules.tick(state, data)
	PostRules.tick(state, data)
	_emit_new_events(logged)
	hour_passed.emit(state.hour)
	if state.hour_of_day() == 0:
		day_passed.emit(state.day())
	changed.emit()
	for id: int in _pending_ids():
		if not id in waiting:
			decision_required.emit(id)
	if not had_contact and _has_contact():
		contact_required.emit()


## Avança várias horas (testes e a opção --hours).
func advance_hours(hours: int) -> void:
	for _i: int in hours:
		tick()


## Valida e executa o comando. Devolve "" se executou, ou o motivo da recusa.
func apply(command: Command) -> String:
	var reason: String = command.validate(state, data)
	if reason != "":
		return reason
	var logged: int = state.events.entries.size()
	var waiting: Array[int] = _pending_ids()
	command.apply(state, data)
	_emit_new_events(logged)
	changed.emit()
	for id: int in _pending_ids():
		if not id in waiting:
			decision_required.emit(id)
	return ""


## Há alguma expedição esperando decisão?
func has_pending_decision() -> bool:
	return not ExpeditionQueries.pending(state).is_empty() or _has_contact()


func _has_contact() -> bool:
	return state.party != null and state.party.has_contact()


func _pending_ids() -> Array[int]:
	var ids: Array[int] = []
	for e: ExpeditionState in ExpeditionQueries.pending(state):
		ids.append(e.id)
	return ids


func _emit_new_events(from_index: int) -> void:
	for i: int in range(from_index, state.events.entries.size()):
		event_logged.emit(state.events.entries[i])
