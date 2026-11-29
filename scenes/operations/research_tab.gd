class_name ResearchTab
extends VBoxContainer
## Aba Pesquisa: o Centro de pesquisa em cartões no topo e um cartão por projeto, com
## andamento e o botão para escolher (StartResearchCommand; trocar perde o progresso).

const CARD_WIDTH: float = 560.0

var _session: GameSession
var _center_card: StatCard
var _rate_card: StatCard
var _done_card: StatCard
var _summary: Label
var _notice: Label
var _rows: GridContainer
var _reason: Label


func _ready() -> void:
	name = "Pesquisa"
	add_theme_constant_override("separation", 10)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	add_child(cards)
	_center_card = StatCard.new("CenterCard", &"build", "Centro de pesquisa")
	_rate_card = StatCard.new("RateCard", &"clock", "Pontos por dia")
	_done_card = StatCard.new("DoneCard", &"objective", "Projetos concluídos")
	for c: StatCard in [_center_card, _rate_card, _done_card]:
		cards.add_child(c)
	_summary = OpsUi.label("")
	_summary.visible = false
	_notice = OpsUi.label("", &"AccentLabel")
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows = GridContainer.new()
	_rows.columns = 2
	_rows.add_theme_constant_override("h_separation", 10)
	_rows.add_theme_constant_override("v_separation", 10)
	_reason = OpsUi.label("", &"BadLabel")
	for node: Control in [_summary, _notice, SectionTitle.make("Projetos"), _rows, _reason]:
		add_child(node)


func setup(session: GameSession) -> void:
	_session = session


func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	var base: BaseState = _session.state().base
	var data: GameData = _session.data
	var level: int = base.facility_level(ResearchRules.RESEARCH_CENTER)
	var rate: float = WorkRules.staffed_effect(base, data, FacilityEffect.RESEARCH_PER_DAY)
	var lines: PackedStringArray = []
	var notice: String = ""
	if level == 0:
		lines.append("Centro de pesquisa inoperante: restaure-o na base para pesquisar.")
		notice = lines[0]
		_center_card.set_value("inoperante", "", Palette.MUTED)
	else:
		lines.append("Centro de pesquisa nível %d · %s pontos por dia" % [level, Fmt.decimal(rate)])
		_center_card.set_value("nível %d" % level)
		if base.research_active == &"":
			lines.append("Nenhum projeto em andamento.")
			notice = "Nenhum projeto em andamento: escolha um abaixo."
		elif base.stock.amount(ResourceType.Kind.MEDICINE) <= 0.0:
			lines.append("Pesquisa parada: sem medicamentos.")
			notice = lines[-1]
	_summary.text = "\n".join(lines)
	_notice.text = notice
	_notice.visible = notice != ""
	_rate_card.set_value(Fmt.decimal(rate), "· %s med./dia" % Fmt.decimal(rate * data.balance.research_medicine_per_point))
	_rate_card.tooltip_text = ("Pontos pelas vagas ocupadas no centro. Enquanto pesquisa, gasta %s medicamento por ponto " +
			"(já no saldo diário) e para sem medicamentos.") % Fmt.decimal(data.balance.research_medicine_per_point)
	var ids: Array[StringName] = ResearchRules.project_ids()
	var done: int = 0
	for id: StringName in ids:
		if ResearchRules.is_done(base, id):
			done += 1
	_done_card.set_value(str(done), "/ %d" % ids.size())
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for id: StringName in ids:
		_rows.add_child(_row(id, base, data))


func _row(id: StringName, base: BaseState, data: GameData) -> Control:
	var box: VBoxContainer = OpsUi.card_box(6)
	var card: Control = box.get_parent()
	card.name = String(id)
	card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var done: bool = ResearchRules.is_done(base, id)
	var active: bool = base.research_active == id
	var head := HBoxContainer.new()
	var title: Label = OpsUi.label(ResearchRules.name_of(id), &"ValueLabel")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var tag: Label = OpsUi.label("", &"SectionLabel")
	head.add_child(tag)
	box.add_child(head)
	box.add_child(OpsUi.label(ResearchRules.effect_of(id)))
	if done:
		title.add_theme_color_override("font_color", Palette.GOOD)
		tag.text = "CONCLUÍDO"
		tag.add_theme_color_override("font_color", Palette.GOOD)
	elif active:
		title.add_theme_color_override("font_color", Palette.AMBER)
		tag.text = "EM ANDAMENTO"
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		bar.max_value = ResearchRules.cost_of(id)
		bar.value = base.research_progress
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(bar)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	var detail: String = "%s pontos" % Fmt.decimal(ResearchRules.cost_of(id))
	if active:
		var left: float = ResearchRules.days_left(base, data)
		detail = "%s de %s pontos%s" % [Fmt.decimal(base.research_progress), Fmt.decimal(ResearchRules.cost_of(id)),
				(" · ≈ %s dias" % Fmt.decimal(left)) if left >= 0.0 else ""]
	var info: Label = OpsUi.label("" if done else detail, &"MutedLabel")
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(info)
	var button := Button.new()
	button.name = "Start"
	button.text = "Pesquisar"
	button.focus_mode = Control.FOCUS_NONE
	var why: String = _session.check(StartResearchCommand.new(id))
	button.disabled = why != ""
	button.tooltip_text = Fmt.sentence(why) if why != "" else \
			("Troca o projeto atual; o progresso dele se perde." if base.research_active != &"" else "Um projeto de cada vez.")
	button.visible = not done and not active
	button.pressed.connect(func() -> void: start(id))
	foot.add_child(button)
	box.add_child(foot)
	return card


## Escolhe o projeto (como o botão). Devolve "" ou o motivo da recusa.
func start(id: StringName) -> String:
	var why: String = _session.apply(StartResearchCommand.new(id))
	_reason.text = Fmt.sentence(why)
	refresh()
	return why


func summary_text() -> String:
	return _summary.text


## Situação de um projeto em uma linha (para testes).
func row_status(id: StringName) -> String:
	var base: BaseState = _session.state().base
	var cost: String = Fmt.decimal(ResearchRules.cost_of(id))
	if ResearchRules.is_done(base, id):
		return "Concluído · %s" % ResearchRules.effect_of(id)
	if base.research_active == id:
		var days: float = ResearchRules.days_left(base, _session.data)
		return "Em andamento: %s de %s pontos%s · %s" % [Fmt.decimal(base.research_progress), cost,
				(" · ≈ %s dias" % Fmt.decimal(days)) if days >= 0.0 else "", ResearchRules.effect_of(id)]
	return "%s pontos · %s" % [cost, ResearchRules.effect_of(id)]
