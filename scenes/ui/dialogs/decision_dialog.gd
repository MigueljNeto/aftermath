class_name DecisionDialog
extends Control
## Diálogo de decisão de um acontecimento de expedição. Abre sozinho
## quando uma expedição pede decisão (o tempo já está pausado) e mostra, para
## cada opção, os efeitos e as baixas estimadas (OptionEstimate). Com várias
## decisões pendentes, mostra uma de cada vez.

## O jogador escolheu (a opção já foi aplicada).
signal decided(expedition_id: int, option_index: int)

const WIDTH: float = 620.0

var _session: GameSession
var _expedition_id: int = -1
var _content: VBoxContainer
var _header: Label
var _status: Label
var _supplies: VBoxContainer
var _event_title: Label
var _text: Label
var _options: VBoxContainer


func _ready() -> void:
	_content = ModalFrame.build(self, WIDTH)
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 4)
	card.add_child(info)
	_header = ModalFrame.label("", 0, Palette.AMBER)
	_header.add_theme_font_override("font", UiTheme.bold())
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 6)
	status_row.add_child(Icons.rect(Icons.texture(&"soldier")))
	_status = ModalFrame.label("", 13, Fmt.COLOR_MUTED)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_status)
	_supplies = VBoxContainer.new()
	for node: Control in [_header, status_row, _supplies]:
		info.add_child(node)
	_event_title = ModalFrame.label("", 22)
	_text = ModalFrame.label("")
	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 8)
	for node: Control in [card, _event_title, _text, SectionTitle.make("O que fazer?"), _options]:
		_content.add_child(node)
	visible = false


func setup(session: GameSession) -> void:
	_session = session
	session.decision_required.connect(func(_id: int) -> void: show_next())
	session.session_started.connect(func() -> void:
		_expedition_id = -1 # outra partida: o conteúdo aberto não vale mais
		show_next())
	# Decisão tomada por outro caminho (ou partida carregada): fecha ou troca.
	session.changed.connect(show_next)
	show_next()


## Expedição cuja decisão está aberta (-1 = nenhuma).
func expedition_id() -> int:
	return _expedition_id


## Mostra a próxima decisão pendente (ou fecha, se não houver).
func show_next() -> void:
	if _session == null or _session.simulation == null:
		return
	var pending: Array[ExpeditionState] = ExpeditionQueries.pending(_session.state())
	if pending.is_empty():
		_expedition_id = -1
		visible = false
		return
	for e: ExpeditionState in pending:
		if e.id == _expedition_id:
			return # a decisão aberta continua pendente
	_show(pending[0])


## Escolhe a opção (como o clique no botão). Devolve "" ou o motivo da recusa.
func choose(option_index: int) -> String:
	var id: int = _expedition_id
	var reason: String = _session.apply(ChooseEventOptionCommand.new(id, option_index))
	if reason == "":
		_expedition_id = -1
		decided.emit(id, option_index)
		show_next()
	return reason


## Textos das baixas estimadas de cada opção, na ordem (para testes e a tela).
func losses_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	for row: Node in _options.get_children():
		out.append((row.find_child("Losses", true, false) as Label).text)
	return out


func _show(e: ExpeditionState) -> void:
	_expedition_id = e.id
	var data: GameData = _session.data
	var world: WorldState = _session.state().world
	var ev: EventDefinition = data.event(e.pending_event)
	_header.text = "%s · %s" % [ExpeditionText.title(e), ExpeditionText.phase(e, data, world)]
	_status.text = "%s · %s" % [ExpeditionText.soldiers(e), ExpeditionText.position(e, data, world)]
	for child: Node in _supplies.get_children():
		_supplies.remove_child(child)
		child.queue_free()
	var chips: HFlowContainer = ModalFrame.resource_chips(e.supplies, true)
	chips.tooltip_text = "Leva: " + ExpeditionText.supplies(e)
	_supplies.add_child(chips)
	_event_title.text = ev.title
	_text.text = ev.text
	for child: Node in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	var estimates: Array[float] = OptionEstimate.all_losses(_session.state(), data, e.id)
	for i: int in ev.options.size():
		_options.add_child(_option_row(ev.options[i], i, estimates[i], e))
	visible = true


func _option_row(option: EventOption, index: int, losses: float, e: ExpeditionState) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var button := Button.new()
	button.name = "Choose"
	button.text = "%d. %s" % [index + 1, option.label]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = "Tecla %d" % (index + 1)
	button.pressed.connect(func() -> void: choose(index))
	row.add_child(button)
	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 12)
	var summary: String = option.summary()
	var effects := ModalFrame.label(summary, 13, Fmt.COLOR_MUTED)
	effects.name = "Effects"
	effects.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(effects)
	var loss_label := ModalFrame.label(ExpeditionText.losses(losses, e.members.size()), 13,
			ExpeditionText.losses_color(losses), false)
	loss_label.name = "Losses"
	info.add_child(loss_label)
	row.add_child(info)
	if not EventRunner.is_available(option, e):
		button.disabled = true
		row.add_child(ModalFrame.label("Requer nos suprimentos: %s" % option.requires_supplies.to_bag().describe(),
				13, Fmt.COLOR_BAD))
	return row


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var key: InputEventKey = event
	if not key.pressed or key.echo:
		return
	var index: int = key.keycode - KEY_1
	if index >= 0 and index < _options.get_child_count():
		var button: Button = _options.get_child(index).get_node("Choose")
		if not button.disabled:
			choose(index)
		get_viewport().set_input_as_handled()
