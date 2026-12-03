class_name MoveSectorCommand
extends Command
## Move um grupo de soldados de um lado da base para outro (ADR-059). Passa a defesa
## para o modo manual; os soldados levam `sector_move_hours` para chegar.

var from: int
var to: int
var count: int


func _init(from_side: int, to_side: int, soldiers: int) -> void:
	from = from_side
	to = to_side
	count = soldiers


func validate(state: GameState, _data: GameData) -> String:
	if from < 0 or from >= BaseLayout.SIDES or to < 0 or to >= BaseLayout.SIDES:
		return "lado desconhecido"
	if from == to:
		return "escolha outro lado"
	if count <= 0:
		return "nenhum soldado"
	if SectorRules.counts(state.base)[from] == 0:
		return "não há soldados no %s" % BaseLayout.NAMES[from].to_lower()
	return ""


func apply(state: GameState, data: GameData) -> void:
	state.base.sector_auto = false
	var moved: int = SectorRules.move(state, data, from, to, count)
	state.events.add(state.hour, "%d soldado(s) seguem do %s para o %s." % [moved,
			BaseLayout.NAMES[from].to_lower(), BaseLayout.NAMES[to].to_lower()], false)
