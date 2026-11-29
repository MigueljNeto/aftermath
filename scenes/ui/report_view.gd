class_name ReportView
extends VBoxContainer
## Relatório de uma expedição encerrada: números em cartões (voltaram, duração,
## abatidos, sobreviventes trazidos), o que entrou no estoque e o que foi levado em
## fichas de recurso, mortos, descobertas, pistas e decisões, e o diário. Usado pela
## janela de volta (ReportDialog) e pela aba Relatórios.

var _destination: Label
var _back_card: StatCard
var _hours_card: StatCard
var _kills_card: StatCard
var _people_card: StatCard
var _delivered: VBoxContainer
var _taken: VBoxContainer
var _fallen: Label
var _notes_title: SectionTitle
var _notes: Label
var _diary: Label
var _summary: String = ""


## `diary_height` > 0 põe o diário numa rolagem dessa altura (na janela).
func _init(diary_height: float = 0.0) -> void:
	add_theme_constant_override("separation", 8)
	_destination = _label(&"AccentLabel")
	add_child(_destination)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	add_child(cards)
	_back_card = StatCard.new("BackCard", &"soldier", "Voltaram")
	_hours_card = StatCard.new("HoursCard", &"clock", "Duração")
	_kills_card = StatCard.new("KillsCard", &"skull", "Abatidos")
	_people_card = StatCard.new("PeopleCard", &"people", "Sobreviventes")
	for c: StatCard in [_back_card, _hours_card, _kills_card, _people_card]:
		cards.add_child(c)
	_fallen = _label(&"BadLabel")
	add_child(_fallen)
	var goods := HBoxContainer.new()
	goods.add_theme_constant_override("separation", 16)
	add_child(goods)
	_delivered = _column(goods)
	_taken = _column(goods)
	_delivered.add_child(SectionTitle.make("Entrou no estoque"))
	_taken.add_child(SectionTitle.make("Suprimentos levados"))
	_notes_title = SectionTitle.make("Decisões e descobertas")
	_notes = _label(&"")
	add_child(_notes_title)
	add_child(_notes)
	add_child(SectionTitle.make("Diário"))
	_diary = _label(&"MutedLabel")
	_diary.add_theme_font_size_override("font_size", 12)
	if diary_height > 0.0:
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(0, diary_height)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_diary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(_diary)
		add_child(scroll)
	else:
		add_child(_diary)


func show_report(e: ExpeditionState, data: GameData, world: WorldState) -> void:
	var r: ExpeditionReport = e.report
	var lost: bool = e.phase == ExpeditionState.Phase.LOST
	_summary = "\n".join(ExpeditionText.report_summary(e, data, world))
	_destination.text = "%s · %s" % [ExpeditionText.destination_name(e, data, world),
			ExpeditionState.objective_name(e.objective).to_lower()]
	var total: int = r.member_ids.size()
	_back_card.set_value(str(total - r.deaths if not lost else 0), "/ %d" % total,
			Palette.BAD if r.deaths > 0 else Palette.TEXT_BRIGHT)
	var end_hour: int = r.finished_hour if r.finished_hour >= 0 else r.launched_hour
	_hours_card.set_value(str(end_hour - r.launched_hour), "h")
	_kills_card.set_value(str(roundi(r.kills)))
	_people_card.set_value(str(r.survivors_delivered))
	_fallen.text = "Mortos: %s" % ", ".join(r.fallen) if not r.fallen.is_empty() else ""
	if r.saved >= 0.05:
		_fallen.text += "%sSalvos pelo atendimento: %s" % ["\n" if _fallen.text != "" else "", Fmt.decimal(r.saved)]
	_fallen.visible = _fallen.text != ""
	_set_chips(_delivered, r.delivered if not lost else ResourceBag.new(), false)
	_delivered.visible = not lost
	_set_chips(_taken, r.supplies_taken, true)
	var notes: PackedStringArray = []
	for id: StringName in r.discovered:
		notes.append("Descoberta: %s" % data.world.location(id).display_name)
	for id: StringName in r.clues:
		var clue: ClueDefinition = data.clue(id)
		if clue != null:
			notes.append("Pista: %s" % clue.text)
	for d: String in r.decisions:
		notes.append("Decisão — %s" % d)
	_notes.text = "\n".join(notes)
	_notes.visible = not notes.is_empty()
	_notes_title.visible = _notes.visible
	_diary.text = "\n".join(r.lines)


## O resumo em linhas de texto (ExpeditionText.report_summary), para testes.
func summary_text() -> String:
	return _summary


func diary_text() -> String:
	return _diary.text


func _set_chips(column: VBoxContainer, bag: ResourceBag, muted: bool) -> void:
	while column.get_child_count() > 1:
		var old: Node = column.get_child(1)
		column.remove_child(old)
		old.queue_free()
	column.add_child(ModalFrame.resource_chips(bag, muted))


func _column(parent: Control) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	parent.add_child(col)
	return col


func _label(variation: StringName) -> Label:
	var l := Label.new()
	if variation != &"":
		l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
