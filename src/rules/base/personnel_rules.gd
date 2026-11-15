class_name PersonnelRules
extends RefCounted
## Recrutamento, treinamento e oficina. Go: tickRecruitment, tickTraining
## (internal/sim/tick.go) e tickWorkshop (facilities_ext.go). No Go, treino e
## equipamento eram médias por unidade; aqui são por soldado, com as mesmas
## taxas, então as médias evoluem igual.


## O primeiro lote da fila avança; pronto, entra sem treino nem equipamento.
static func tick_recruitment(state: GameState) -> void:
	var base: BaseState = state.base
	if base.recruit_queue.is_empty():
		return
	var order: RecruitOrder = base.recruit_queue[0]
	order.hours_left -= 1
	if order.hours_left > 0:
		return
	for _i: int in order.soldiers:
		base.add_soldier(0.0, 0.0)
	base.recruit_queue.remove_at(0)
	state.events.add(state.hour, "%d recrutas prontos." % order.soldiers, false)


## Soldados abaixo do treino máximo treinam no quartel; sem munição, o treino para.
static func tick_training(state: GameState, data: GameData, ammo_out: bool) -> void:
	var base: BaseState = state.base
	var training: bool = BaseQueries.soldiers_in_training(base) > 0
	if training and not ammo_out:
		var gain: float = BaseQueries.training_rate(base, data) / 24.0
		for s: SoldierState in base.soldiers:
			if s.training < 1.0:
				s.training = minf(1.0, s.training + gain)
	if training and ammo_out and not base.training_halted:
		base.training_halted = true
		state.events.add(state.hour, "Sem munição: treinamento suspenso.", true)
	elif not ammo_out:
		base.training_halted = false


## A oficina equipa, nesta hora, os soldados menos equipados primeiro.
## Sem materiais no estoque, para. (O gasto de materiais entra no saldo diário.)
static func tick_workshop(state: GameState, data: GameData) -> void:
	var base: BaseState = state.base
	var rate: float = BaseQueries.workshop_demand(base, data)
	if rate <= 0.0 or base.stock.amount(ResourceType.Kind.MATERIALS) <= 0.0:
		return
	var points: float = rate / 24.0 # soldados-equipamento nesta hora
	while points > 1e-9:
		var worst: SoldierState = null
		for s: SoldierState in base.soldiers:
			if s.equipment < 1.0 and (worst == null or s.equipment < worst.equipment):
				worst = s
		if worst == null:
			return
		var use: float = minf(points, 1.0 - worst.equipment)
		worst.equipment = minf(1.0, worst.equipment + use)
		points -= use
