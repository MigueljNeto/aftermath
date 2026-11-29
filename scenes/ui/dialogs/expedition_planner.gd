class_name ExpeditionPlanner
extends Control
## Janela de planejamento de uma expedição: destino (vem do mapa),
## objetivo, soldados (individuais ou "os N mais preparados"), suprimentos (com a
## sugestão de ExpeditionQueries.estimate) e a estimativa. O botão Enviar fica
## desabilitado com o motivo de LaunchExpeditionCommand.validate.

## A expedição foi enviada.
signal launched(expedition_id: int)

const WIDTH: float = 820.0
const SUPPLY_KINDS: Array[ResourceType.Kind] = [ResourceType.Kind.FOOD, ResourceType.Kind.AMMO,
		ResourceType.Kind.FUEL, ResourceType.Kind.MEDICINE]

var destination: StringName = &""
var objective: ExpeditionState.Objective = ExpeditionState.Objective.COLLECT

var _session: GameSession
## Soldado (ID) → caixa de seleção.
var _checks: Dictionary[int, CheckBox] = {}
var _supply_spins: Dictionary[int, SpinBox] = {}
var _supply_hints: Dictionary[int, Label] = {}
var _suggested := ResourceBag.new()
var _filling: bool = false
## Suprimentos que o jogador editou à mão: mudar o grupo ou o objetivo não os sobrescreve.
var _edited: Dictionary[int, bool] = {}

var _title: Label
var _destination: Label
var _route: Label
var _soldiers_title: Label
var _top_spin: SpinBox
var _soldier_list: VBoxContainer
var _objective_buttons: Array[Button] = []
var _objective_hint: Label
var _estimate: GridContainer
var _estimate_note: Label
var _reason: Label
var _send: Button


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_theme_constant_override("separation", 10)
	_title = ModalFrame.label("Enviar expedição", 22, Color.WHITE, false)
	_destination = ModalFrame.label("", 0, Palette.AMBER, false)
	_destination.add_theme_font_override("font", UiTheme.bold())
	ModalFrame.header(content, _title, close, _destination)
	var route_card := PanelContainer.new()
	route_card.theme_type_variation = &"Card"
	var route_row := HBoxContainer.new()
	route_row.add_theme_constant_override("separation", 8)
	route_row.add_child(Icons.rect(Icons.texture(&"objective")))
	_route = ModalFrame.label("", 13)
	_route.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_route.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	route_row.add_child(_route)
	route_card.add_child(route_row)
	content.add_child(route_card)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	content.add_child(columns)
	columns.add_child(_build_soldiers())
	columns.add_child(_build_right())
	_reason = ModalFrame.label("", 13, Fmt.COLOR_BAD)
	content.add_child(_reason)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	var cancel := Button.new()
	cancel.name = "CancelButton"
	cancel.text = "Cancelar"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(close)
	footer.add_child(cancel)
	_send = Button.new()
	_send.name = "SendButton"
	_send.text = "Enviar expedição"
	_send.theme_type_variation = &"PrimaryButton"
	_send.focus_mode = Control.FOCUS_NONE
	_send.pressed.connect(func() -> void: send())
	footer.add_child(_send)
	content.add_child(footer)
	visible = false


func _build_soldiers() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(380, 0)
	box.add_theme_constant_override("separation", 6)
	_soldiers_title = ModalFrame.label("Soldados", 15, Color.WHITE, false)
	box.add_child(_soldiers_title)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.add_child(ModalFrame.label("Os", 0, Color.WHITE, false))
	_top_spin = SpinBox.new()
	_top_spin.min_value = 1
	top.add_child(_top_spin)
	top.add_child(ModalFrame.label("mais preparados", 0, Color.WHITE, false))
	var pick := Button.new()
	pick.text = "Selecionar"
	pick.focus_mode = Control.FOCUS_NONE
	pick.pressed.connect(func() -> void: select_most_prepared(int(_top_spin.value)))
	top.add_child(pick)
	box.add_child(top)
	var heads := HBoxContainer.new()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heads.add_child(spacer)
	for t: String in ["Treino", "Equip."]:
		heads.add_child(_column_label(t, &"SmallLabel"))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(12, 0)
	heads.add_child(gap)
	box.add_child(heads)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_soldier_list = VBoxContainer.new()
	_soldier_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_soldier_list)
	box.add_child(scroll)
	return box


func _build_right() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	box.add_child(SectionTitle.make("Objetivo"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for o: ExpeditionState.Objective in [ExpeditionState.Objective.EXPLORE, ExpeditionState.Objective.COLLECT,
			ExpeditionState.Objective.STRIKE]:
		var b := Button.new()
		b.text = ExpeditionState.objective_name(o)
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: set_objective(o))
		row.add_child(b)
		_objective_buttons.append(b)
	box.add_child(row)
	_objective_hint = ModalFrame.label("", 12, Fmt.COLOR_MUTED)
	box.add_child(_objective_hint)
	var supplies_header := HBoxContainer.new()
	var supplies_title := ModalFrame.label("Suprimentos", 15, Color.WHITE, false)
	supplies_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	supplies_header.add_child(supplies_title)
	var suggest := Button.new()
	suggest.text = "Usar a sugestão"
	suggest.focus_mode = Control.FOCUS_NONE
	suggest.pressed.connect(use_suggestion)
	supplies_header.add_child(suggest)
	box.add_child(supplies_header)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	for kind: ResourceType.Kind in SUPPLY_KINDS:
		grid.add_child(Icons.rect(Icons.resource(kind)))
		grid.add_child(ModalFrame.label(ResourceType.display_name(kind), 0, Color.WHITE, false))
		var spin := SpinBox.new()
		spin.min_value = 0
		spin.step = 1
		spin.value_changed.connect(func(_v: float) -> void: _on_supplies_changed(kind))
		grid.add_child(spin)
		var hint := ModalFrame.label("", 12, Fmt.COLOR_MUTED, false)
		grid.add_child(hint)
		_supply_spins[kind] = spin
		_supply_hints[kind] = hint
	box.add_child(grid)
	box.add_child(SectionTitle.make("Estimativa"))
	_estimate = GridContainer.new()
	_estimate.name = "Estimate"
	_estimate.columns = 2
	_estimate.add_theme_constant_override("h_separation", 16)
	box.add_child(_estimate)
	_estimate_note = ModalFrame.label("", 12, Fmt.COLOR_MUTED)
	box.add_child(_estimate_note)
	return box


func _column_label(text: String, variation: StringName) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.custom_minimum_size = Vector2(62, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return l


func setup(session: GameSession) -> void:
	_session = session
	session.session_started.connect(close)


## Abre a janela para o destino, com os mais preparados e a sugestão de suprimentos.
func open(location_id: StringName) -> void:
	destination = location_id
	objective = ExpeditionState.Objective.COLLECT
	var data: GameData = _session.data
	var loc_state: LocationState = _session.state().world.location(location_id)
	var name: String = data.world.location(location_id).display_name if loc_state.discovered else "local desconhecido"
	_destination.text = name
	_edited.clear()
	_rebuild_soldiers()
	var available: int = _session.state().base.soldiers.size()
	_top_spin.max_value = maxi(1, available)
	_top_spin.value = mini(data.balance.min_expedition, maxi(1, available))
	var horde: HordeState = HordeRules.gathering_at(_session.state(), location_id)
	if horde != null:
		objective = ExpeditionState.Objective.STRIKE
	_objective_buttons[ExpeditionState.Objective.STRIKE].disabled = horde == null
	_objective_buttons[ExpeditionState.Objective.STRIKE].tooltip_text = "" if horde != null \
			else "Só quando uma horda se reúne neste local."
	_objective_buttons[objective].button_pressed = true
	visible = true
	select_most_prepared(int(_top_spin.value))


func close() -> void:
	visible = false


func selected_ids() -> Array[int]:
	var ids: Array[int] = []
	for s: SoldierState in _session.state().base.soldiers:
		if _checks.has(s.id) and _checks[s.id].button_pressed:
			ids.append(s.id)
	return ids


func set_selected(ids: Array[int]) -> void:
	for id: int in _checks:
		_checks[id].set_pressed_no_signal(id in ids)
	_on_group_changed()


func select_most_prepared(n: int) -> void:
	var ranked: Array[SoldierState] = ExpeditionQueries.most_prepared(_session.state().base.soldiers,
			_session.data.balance)
	var ids: Array[int] = []
	for s: SoldierState in ranked.slice(0, n):
		ids.append(s.id)
	set_selected(ids)


func set_objective(o: ExpeditionState.Objective) -> void:
	objective = o
	_objective_buttons[o].set_pressed_no_signal(true)
	_on_group_changed()


func supplies() -> ResourceBag:
	var bag := ResourceBag.new()
	for kind: ResourceType.Kind in SUPPLY_KINDS:
		bag.set_amount(kind, _supply_spins[kind].value)
	return bag


func set_supply(kind: ResourceType.Kind, amount: float) -> void:
	_supply_spins[kind].value = amount


## Botão "Usar a sugestão": descarta as edições e preenche tudo com a sugestão.
func use_suggestion() -> void:
	_edited.clear()
	fill_suggested()


## Preenche com a sugestão (limitada ao que há no estoque) os suprimentos que o
## jogador não editou.
func fill_suggested() -> void:
	var stock: ResourceBag = _session.state().base.stock
	_filling = true
	for kind: ResourceType.Kind in SUPPLY_KINDS:
		_supply_spins[kind].max_value = maxf(0.0, floorf(stock.amount(kind)))
		if not _edited.has(kind):
			_supply_spins[kind].value = minf(_suggested.amount(kind), floorf(stock.amount(kind)))
	_filling = false
	refresh()


func command() -> LaunchExpeditionCommand:
	return LaunchExpeditionCommand.new(destination, objective, selected_ids(), supplies())


## Motivo pelo qual o envio seria recusado ("" = pode enviar).
func reason() -> String:
	return _session.check(command())


func estimate_text() -> String:
	return _estimate_text(_members())


## Envia. Devolve "" ou o motivo da recusa.
func send() -> String:
	var why: String = _session.apply(command())
	if why == "":
		var id: int = _session.state().expeditions[-1].id
		close()
		launched.emit(id)
	return why


func _rebuild_soldiers() -> void:
	for child: Node in _soldier_list.get_children():
		_soldier_list.remove_child(child)
		child.queue_free()
	_checks.clear()
	var b: BalanceConfig = _session.data.balance
	for s: SoldierState in ExpeditionQueries.most_prepared(_session.state().base.soldiers, b):
		var row := HBoxContainer.new()
		var check := CheckBox.new()
		check.text = RankRules.label(s, b)
		check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		check.clip_text = true
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(_on: bool) -> void: _on_group_changed())
		row.add_child(check)
		row.add_child(_column_label(Fmt.percent(s.training), &"MutedLabel"))
		row.add_child(_column_label(Fmt.percent(s.equipment), &"MutedLabel"))
		_soldier_list.add_child(row)
		_checks[s.id] = check


## Mudou o grupo ou o objetivo: recalcula a sugestão e preenche os suprimentos não editados.
func _on_group_changed() -> void:
	if _session == null:
		return
	var members: Array[SoldierState] = _members()
	var est: Dictionary = ExpeditionQueries.estimate(_session.state(), _session.data, destination, members, objective)
	_suggested = est["supplies"]
	fill_suggested()


func _on_supplies_changed(kind: ResourceType.Kind) -> void:
	if not _filling:
		_edited[kind] = true
		refresh()


func _members() -> Array[SoldierState]:
	var ids: Array[int] = selected_ids()
	var out: Array[SoldierState] = []
	for s: SoldierState in _session.state().base.soldiers:
		if s.id in ids:
			out.append(s)
	return out


func refresh() -> void:
	if _session == null or destination == &"":
		return
	var data: GameData = _session.data
	var state: GameState = _session.state()
	var members: Array[SoldierState] = _members()
	var available: int = state.base.soldiers.size()
	_soldiers_title.text = "Soldados: %d de %d disponíveis (mínimo %d)" % [members.size(), available,
			data.balance.min_expedition]
	_route.text = _route_text()
	var loc: LocationDefinition = data.world.location(destination)
	var lootable: bool = data.world.location_type(loc.type_id).lootable
	var horde: HordeState = HordeRules.gathering_at(state, destination)
	if objective == ExpeditionState.Objective.STRIKE:
		_objective_hint.text = "Combate a horda que se reúne aqui por até %d h: cada abate a deixa menor quando partir.%s" % [
				data.balance.horde_strike_hours, "" if horde != null else " A horda já partiu."]
	elif objective == ExpeditionState.Objective.EXPLORE:
		_objective_hint.text = "Descobre o destino e o caminho. Não traz recursos."
	elif state.world.location(destination).discovered and not lootable:
		_objective_hint.text = "Este local não tem recursos para recolher: equivale a explorar."
	else:
		_objective_hint.text = "Explora e traz recursos (até %d por soldado)." % roundi(data.balance.carry_per_soldier)
	var stock: ResourceBag = state.base.stock
	for kind: ResourceType.Kind in SUPPLY_KINDS:
		_supply_spins[kind].max_value = maxf(0.0, floorf(stock.amount(kind)))
		var hint: String = "sugerido %d · estoque %s" % [roundi(_suggested.amount(kind)), Fmt.amount(stock.amount(kind))]
		_supply_hints[kind].text = hint
		_supply_hints[kind].add_theme_color_override("font_color",
				Fmt.COLOR_BAD if _supply_spins[kind].value < _suggested.amount(kind) else Fmt.COLOR_MUTED)
	_show_estimate(_estimate_text(members))
	var why: String = reason()
	_reason.text = "" if why == "" else "Não é possível enviar: %s." % why
	_send.disabled = why != ""


func _estimate_text(members: Array[SoldierState]) -> String:
	if members.is_empty():
		return "Escolha os soldados."
	var data: GameData = _session.data
	var est: Dictionary = ExpeditionQueries.estimate(_session.state(), data, destination, members, objective)
	var hours: int = est["hours"]
	if hours < 0:
		return "Não há rota conhecida até o destino."
	var losses: float = est["losses"]
	var lines: PackedStringArray = []
	var site: String = ""
	if objective == ExpeditionState.Objective.COLLECT:
		site = ", com %d h de coleta" % roundi(data.balance.collect_hours)
	elif objective == ExpeditionState.Objective.STRIKE:
		site = ", com até %d h de combate com a horda" % data.balance.horde_strike_hours
	lines.append("Duração: ≈ %d h (ida e volta%s)" % [hours, site])
	var label: String = "Baixas (viagem e combate)" if objective == ExpeditionState.Objective.STRIKE else "Baixas na viagem"
	lines.append("%s: %s" % [label, "≈ 0" if losses < 0.05 else "≈ %s" % Fmt.decimal(losses)])
	lines.append("Carga máxima: %d" % roundi(data.balance.carry_per_soldier * members.size()))
	lines.append("Acontecimentos no caminho podem custar mais (as baixas de cada opção aparecem na hora de decidir).")
	var short: PackedStringArray = []
	var bag: ResourceBag = supplies()
	for kind: ResourceType.Kind in SUPPLY_KINDS:
		if bag.amount(kind) < _suggested.amount(kind):
			short.append(ResourceType.display_name(kind).to_lower())
	if not short.is_empty():
		lines.append("Abaixo da sugestão: %s." % ", ".join(short))
	return "\n".join(lines)


## Linhas "Chave: valor" da estimativa viram a grade; as outras, a nota embaixo.
func _show_estimate(text: String) -> void:
	for child: Node in _estimate.get_children():
		_estimate.remove_child(child)
		child.queue_free()
	var notes: PackedStringArray = []
	for line: String in text.split("\n"):
		var cut: int = line.find(": ")
		if cut < 0 or line.ends_with("."):
			notes.append(line)
			continue
		var key: Label = ModalFrame.label(line.substr(0, cut), 13, Fmt.COLOR_MUTED, false)
		var value: Label = ModalFrame.label(line.substr(cut + 2), 0, Color.WHITE, false)
		value.theme_type_variation = &"ValueLabel"
		value.add_theme_font_size_override("font_size", 15)
		_estimate.add_child(key)
		_estimate.add_child(value)
	_estimate_note.text = "\n".join(notes)


func _route_text() -> String:
	var data: GameData = _session.data
	var world: WorldState = _session.state().world
	var result: Dictionary = WorldQueries.shortest_path(data.world.home_location, destination, data.world,
			data.balance, world, true)
	var hours: int = result["hours"]
	if hours < 0:
		return "Nenhuma rota conhecida a partir da base."
	var path: Array[StringName] = result["path"]
	var names: PackedStringArray = []
	var worst: int = ThreatLevel.Level.LOW
	for i: int in path.size():
		names.append(data.world.location(path[i]).display_name if world.location(path[i]).discovered else "?")
		if i > 0:
			for r: RouteDefinition in data.world.routes_from(path[i - 1]):
				if r.other_end(path[i - 1]) == path[i]:
					worst = maxi(worst, WorldQueries.route_danger(r, data.world, world))
	return "Caminho: %s · ida %d h · perigo %s" % [" → ".join(names), hours,
			ThreatLevel.display_name(worst as ThreatLevel.Level).to_lower()]


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
