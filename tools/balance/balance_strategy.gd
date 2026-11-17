class_name BalanceStrategy
extends RefCounted
## Jogador automático para o balanceamento (J3a, docs/proposta-balanceamento-j3.md).
## Só usa os comandos da interface (validados pela Simulation) e as consultas do
## planejador; nada em src/ conhece estas classes. As subclasses ligam ou desligam
## as partes: obras, recrutamento, expedições e pesquisa.
##
## Ritmo: decisões dos acontecimentos a cada hora (como o jogador, que é obrigado a
## responder); obras, recrutamento, expedições e pesquisa uma vez por dia, às 08:00.

## Hora do dia das decisões de rotina.
const ROUTINE_HOUR: int = 8
const FARM: StringName = &"farm"
## Soldados que ficam na base quando sai uma expedição.
const HOME_RESERVE: int = 5

## Comandos recusados (deve ficar 0: as estratégias conferem antes de aplicar).
var refused: int = 0


func id() -> String:
	return "base"


## Chamado depois de cada tick.
func act(sim: Simulation) -> void:
	resolve_decisions(sim)
	if sim.state.hour_of_day() == ROUTINE_HOUR:
		routine(sim)


## Rotina diária (obras, recrutamento, expedições, pesquisa). Nada por padrão.
func routine(_sim: Simulation) -> void:
	pass


## Aplica o comando se ele for válido agora; devolve true se aplicou.
func try_apply(sim: Simulation, command: Command) -> bool:
	if command.validate(sim.state, sim.data) != "":
		return false
	var reason: String = sim.apply(command)
	if reason != "":
		refused += 1
		return false
	return true


## Responde a cada acontecimento pendente com a opção disponível de menos baixas
## estimadas (a mesma estimativa que a janela de decisão mostra).
func resolve_decisions(sim: Simulation) -> void:
	for e: ExpeditionState in ExpeditionQueries.pending(sim.state):
		var ev: EventDefinition = sim.data.event(e.pending_event)
		var losses: Array[float] = OptionEstimate.all_losses(sim.state, sim.data, e.id)
		var best: int = -1
		for i: int in ev.options.size():
			if not EventRunner.is_available(ev.options[i], e):
				continue
			if best < 0 or losses[i] < losses[best] - 0.0001:
				best = i
		if best >= 0:
			try_apply(sim, ChooseEventOptionCommand.new(e.id, best))


## Ordena uma obra. Com o saldo de comida negativo (o que a barra de recursos mostra em
## vermelho), a Horta vem primeiro, se ainda puder subir. Fora isso, entre as
## instalações da lista que ainda podem subir, a de menor nível (empate: a ordem da
## lista). Se a escolhida não couber no estoque, espera (não gasta com outra mais
## barata). Devolve true se ordenou.
func try_upgrade(sim: Simulation, priority: Array[StringName]) -> bool:
	var farm: FacilityState = sim.state.base.facility(FARM)
	var farm_def: FacilityDefinition = sim.data.facility(FARM)
	if farm != null and farm_def != null and FARM in priority and farm.level < farm_def.max_level \
			and not farm.is_under_construction() \
			and BaseQueries.daily_balance(sim.state.base, sim.data).net().amount(ResourceType.Kind.FOOD) < 0.0:
		return try_apply(sim, UpgradeFacilityCommand.new(FARM))
	var best: StringName = &""
	var best_level: int = 1 << 30
	for id_: StringName in priority:
		var f: FacilityState = sim.state.base.facility(id_)
		var def: FacilityDefinition = sim.data.facility(id_)
		if f == null or def == null or f.level >= def.max_level or f.is_under_construction():
			continue
		if f.level < best_level:
			best = id_
			best_level = f.level
	if best == &"":
		return false
	return try_apply(sim, UpgradeFacilityCommand.new(best))


func try_recruit(sim: Simulation) -> bool:
	return try_apply(sim, RecruitCommand.new())


## Inicia o primeiro projeto da lista que ainda não foi concluído, se nenhum estiver ativo.
func try_research(sim: Simulation, priority: Array[StringName]) -> bool:
	if sim.state.base.research_active != &"":
		return false
	for project: StringName in priority:
		if not ResearchRules.is_done(sim.state.base, project):
			return try_apply(sim, StartResearchCommand.new(project))
	return false


## Envia uma expedição se houver menos de `max_active` fora e soldados suficientes
## (o mínimo do grupo + a reserva da base). Destino: o local conhecido com mais estoque
## (Recolher); sem nenhum, o desconhecido mais próximo no mapa (Explorar). Grupo: os
## mais preparados, no tamanho mínimo (o padrão da janela); suprimentos: a sugestão do
## planejador. Só envia se o estoque cobre a sugestão inteira (a janela mostra em
## vermelho o que falta; enviar sem isso faz a expedição voltar no meio).
func try_expedition(sim: Simulation, max_active: int) -> bool:
	var state: GameState = sim.state
	var data: GameData = sim.data
	if ExpeditionQueries.active(state).size() >= max_active:
		return false
	var size: int = data.balance.min_expedition
	if state.base.soldiers.size() < size + HOME_RESERVE:
		return false
	var target: Dictionary = choose_destination(state, data)
	if target.is_empty():
		return false
	var destination: StringName = target["id"]
	var objective: ExpeditionState.Objective = target["objective"]
	var members: Array[SoldierState] = ExpeditionQueries.most_prepared(state.base.soldiers, data.balance).slice(0, size)
	var est: Dictionary = ExpeditionQueries.estimate(state, data, destination, members, objective)
	var supplies: ResourceBag = est["supplies"]
	if not state.base.stock.covers(supplies):
		return false
	var ids: Array[int] = []
	for s: SoldierState in members:
		ids.append(s.id)
	return try_apply(sim, LaunchExpeditionCommand.new(destination, objective, ids, supplies))


## {"id", "objective"} do próximo destino, ou {} se não houver.
static func choose_destination(state: GameState, data: GameData) -> Dictionary:
	var home: StringName = data.world.home_location
	var busy: Dictionary[StringName, bool] = {}
	for e: ExpeditionState in ExpeditionQueries.active(state):
		busy[e.destination] = true
	var best: StringName = &""
	var best_stock: float = 0.0
	for l: LocationDefinition in data.world.locations:
		var ls: LocationState = state.world.location(l.id)
		if l.id == home or busy.has(l.id) or not ls.discovered or not data.world.location_type(l.type_id).lootable:
			continue
		var total: float = 0.0
		for kind: ResourceType.Kind in ResourceType.all():
			total += ls.stock.amount(kind)
		if total >= data.balance.carry_per_soldier and total > best_stock \
				and _hours_to(l.id, state, data) >= 0:
			best = l.id
			best_stock = total
	if best != &"":
		return {"id": best, "objective": ExpeditionState.Objective.COLLECT}
	var nearest: StringName = &""
	var nearest_hours: int = -1
	for l: LocationDefinition in data.world.locations:
		if busy.has(l.id) or state.world.location(l.id).discovered \
				or not WorldQueries.is_location_on_map(l.id, data.world, state.world):
			continue
		var h: int = _hours_to(l.id, state, data)
		if h >= 0 and (nearest_hours < 0 or h < nearest_hours):
			nearest = l.id
			nearest_hours = h
	if nearest != &"":
		return {"id": nearest, "objective": ExpeditionState.Objective.EXPLORE}
	return {}


static func _hours_to(location_id: StringName, state: GameState, data: GameData) -> int:
	var result: Dictionary = WorldQueries.shortest_path(data.world.home_location, location_id, data.world,
			data.balance, state.world, true)
	var hours: int = result["hours"]
	return hours
