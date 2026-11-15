class_name RecruitCommand
extends Command
## Coloca um lote de recrutas na fila do quartel. Os recrutas saem da população
## civil assim que a ordem é dada. Go: Recruit (internal/sim/command.go).

const ERR_NO_BARRACKS: String = "o quartel não está em operação"
const ERR_QUEUE_FULL: String = "a fila de recrutamento está cheia"
const ERR_NO_CAPACITY: String = "o quartel não comporta mais soldados"
const ERR_NO_VOLUNTEERS: String = "não há sobreviventes suficientes para recrutar"


func validate(state: GameState, data: GameData) -> String:
	var base: BaseState = state.base
	var batch: int = data.balance.recruit_batch
	if base.facility_level(BaseQueries.BARRACKS) < 1:
		return ERR_NO_BARRACKS
	if base.recruit_queue.size() >= BaseQueries.max_recruit_queue(base):
		return ERR_QUEUE_FULL
	var total: int = base.soldiers.size() + ExpeditionQueries.soldiers_away(state) + base.queued_soldiers()
	if total + batch > BaseQueries.soldier_capacity(base, data):
		return ERR_NO_CAPACITY
	if base.population < batch:
		return ERR_NO_VOLUNTEERS
	return Command.affordable(base.stock, data.balance.recruit_cost.to_bag())


func apply(state: GameState, data: GameData) -> void:
	var base: BaseState = state.base
	base.stock = base.stock.sub(data.balance.recruit_cost.to_bag())
	base.population -= data.balance.recruit_batch
	base.recruit_queue.append(RecruitOrder.make(data.balance.recruit_batch, data.balance.recruit_hours))
