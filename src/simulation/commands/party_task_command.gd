class_name PartyTaskCommand
extends Command
## Tarefa do grupo do herói parado (ADR-068): vasculhar o prédio ao lado ou limpar a rua
## bloqueada ao lado.

var kind: StringName


func _init(task: StringName) -> void:
	kind = task


func validate(state: GameState, data: GameData) -> String:
	var p: PartyState = state.party
	if p == null or data.city == null:
		return "o grupo do herói não está fora"
	if p.has_contact():
		return "responda primeiro ao contato"
	if p.is_moving():
		return "o grupo precisa estar parado"
	if p.task_kind != &"":
		return "o grupo já está ocupado"
	if kind == &"search":
		if PartyRules.searchable_building(state, data) < 0:
			return "não há prédio para vasculhar ao lado"
		return ""
	if BlockRules.next_to(state, p) == null:
		return "não há rua bloqueada ao lado"
	if p.supplies.amount(ResourceType.Kind.MATERIALS) < data.balance.block_clear_materials:
		return "limpar custa %d materiais da mochila" % roundi(data.balance.block_clear_materials)
	return ""


func apply(state: GameState, data: GameData) -> void:
	if kind == &"search":
		PartyRules.start_task(state, data, kind, PartyRules.searchable_building(state, data), Vector2i(-1, -1))
	else:
		PartyRules.start_task(state, data, kind, -1, BlockRules.next_to(state, state.party).tile)
