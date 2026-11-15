class_name StartResearchCommand
extends Command
## Escolhe o projeto de pesquisa (Go: StartResearch). Troca o atual; o progresso do
## anterior se perde.

var project: StringName


func _init(project_id: StringName) -> void:
	project = project_id


func validate(state: GameState, data: GameData) -> String:
	if not ResearchRules.PROJECTS.has(project):
		return "projeto desconhecido"
	if state.base.facility_level(ResearchRules.RESEARCH_CENTER) == 0:
		return "é preciso um centro de pesquisa pronto"
	if ResearchRules.is_done(state.base, project):
		return "projeto já concluído"
	if state.base.research_active == project:
		return "este projeto já está em andamento"
	return ""


func apply(state: GameState, _data: GameData) -> void:
	state.base.research_active = project
	state.base.research_progress = 0.0
	state.events.add(state.hour, "Pesquisa iniciada: %s." % ResearchRules.name_of(project), false)
