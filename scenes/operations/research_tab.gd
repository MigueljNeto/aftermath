class_name ResearchTab
extends VBoxContainer
## Aba Pesquisa (Fase 5d): os projetos do Centro de pesquisa, o andamento e o botão para
## escolher o projeto (StartResearchCommand; trocar perde o progresso).

var _session: GameSession
var _summary: Label
var _rows: VBoxContainer
var _reason: Label


func _ready() -> void:
	name = "Pesquisa"
	add_theme_constant_override("separation", 10)
	_summary = ModalFrame.label("")
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	_reason = ModalFrame.label("", 0, Fmt.COLOR_BAD)
	var hint := ModalFrame.label("Um projeto de cada vez; trocar perde o progresso. Enquanto pesquisa, o centro gasta " +
			"0,5 medicamento por ponto (no saldo diário) e para sem medicamentos.", 12, Fmt.COLOR_MUTED)
	for node: Control in [_summary, _rows, _reason, hint]:
		add_child(node)


func setup(session: GameSession) -> void:
	_session = session


func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	var base: BaseState = _session.state().base
	var data: GameData = _session.data
	var level: int = base.facility_level(ResearchRules.RESEARCH_CENTER)
	var lines: PackedStringArray = []
	if level == 0:
		lines.append("Centro de pesquisa inoperante: restaure-o na base para pesquisar.")
	else:
		lines.append("Centro de pesquisa nível %d · %s pontos por dia" % [level,
				Fmt.decimal(BaseQueries.effect_total(base, data, FacilityEffect.RESEARCH_PER_DAY))])
		if base.research_active == &"":
			lines.append("Nenhum projeto em andamento.")
		elif base.stock.amount(ResourceType.Kind.MEDICINE) <= 0.0:
			lines.append("Pesquisa parada: sem medicamentos.")
	_summary.text = "\n".join(lines)
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for id: StringName in ResearchRules.project_ids():
		_rows.add_child(_row(id, base, data))


func _row(id: StringName, base: BaseState, data: GameData) -> Control:
	var row := HBoxContainer.new()
	row.name = String(id)
	row.add_theme_constant_override("separation", 12)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := ModalFrame.label(ResearchRules.name_of(id), 0, Color.WHITE, false)
	var status: String
	if ResearchRules.is_done(base, id):
		status = "Concluído · %s" % ResearchRules.effect_of(id)
		title.add_theme_color_override("font_color", Fmt.COLOR_GOOD)
	elif base.research_active == id:
		var days: float = ResearchRules.days_left(base, data)
		status = "Em andamento: %s de %s pontos%s · %s" % [Fmt.decimal(base.research_progress),
				Fmt.decimal(ResearchRules.cost_of(id)), (" · ≈ %s dias" % Fmt.decimal(days)) if days >= 0.0 else "",
				ResearchRules.effect_of(id)]
		title.add_theme_color_override("font_color", Palette.AMBER)
	else:
		status = "%s pontos · %s" % [Fmt.decimal(ResearchRules.cost_of(id)), ResearchRules.effect_of(id)]
	info.add_child(title)
	info.add_child(ModalFrame.label(status, 13, Fmt.COLOR_MUTED))
	row.add_child(info)
	var button := Button.new()
	button.name = "Start"
	button.text = "Pesquisar"
	button.focus_mode = Control.FOCUS_NONE
	var why: String = _session.check(StartResearchCommand.new(id))
	button.disabled = why != ""
	button.tooltip_text = Fmt.sentence(why)
	button.visible = not ResearchRules.is_done(base, id) and base.research_active != id
	button.pressed.connect(func() -> void: start(id))
	row.add_child(button)
	return row


## Escolhe o projeto (como o botão). Devolve "" ou o motivo da recusa.
func start(id: StringName) -> String:
	var why: String = _session.apply(StartResearchCommand.new(id))
	_reason.text = Fmt.sentence(why)
	refresh()
	return why


func summary_text() -> String:
	return _summary.text


func row_status(id: StringName) -> String:
	var row: Node = _rows.get_node_or_null(String(id))
	if row == null:
		return ""
	var info: VBoxContainer = row.get_child(0)
	return (info.get_child(1) as Label).text
