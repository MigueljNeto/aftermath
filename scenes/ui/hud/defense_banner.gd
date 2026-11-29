class_name DefenseBanner
extends PanelContainer
## Cartão de alerta da defesa (ADR-057, ADR-059). Aparece quando uma horda ou incursão
## vem para a base e durante o ataque: o que vem ou ataca, os 4 lados com soldados (e
## os que estão a caminho), a ameaça de cada lado e o botão de reforçar (+5 do lado que
## mais sobra), o interruptor do modo automático e, só no ataque, as três ordens.

var _session: GameSession
var _status: Label
var _buttons: Dictionary[StringName, Button] = {}
var _orders: HBoxContainer
var _actions: HBoxContainer
var _action_buttons: Dictionary[StringName, Button] = {}
## Ação esperando o jogador escolher o lado (&"" = nenhuma).
var _picking: StringName = &""
var _auto: CheckButton
var _sides: Array[Dictionary] = []
var _hud_on: bool = true

const TOP: float = 58.0
const LEFT_CLEAR: float = 430.0
const BELOW_GOAL: float = 50.0
const SIDE_WIDTH: float = 150.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	resized.connect(_place)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style: StyleBoxFlat = UiTheme.box(Color(0.22, 0.07, 0.05, 0.94), Palette.BAD, 2, 8)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(Icons.rect(Icons.texture(&"skull")))
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_override("font", UiTheme.bold())
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_status)
	_auto = CheckButton.new()
	_auto.name = "Auto"
	_auto.text = "Automático"
	_auto.focus_mode = Control.FOCUS_NONE
	_auto.tooltip_text = "Distribui os soldados pela ameaça de cada lado quando um ataque começa.\n" + \
			"Reforçar um lado à mão desliga o automático."
	_auto.toggled.connect(func(on: bool) -> void:
		_session.apply(SetSectorAutoCommand.new(on))
		refresh())
	head.add_child(_auto)
	box.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for side: int in BaseLayout.SIDES:
		row.add_child(_side_card(side))
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 6)
	_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_actions)
	for action: StringName in DefenseActions.ALL:
		var a := Button.new()
		a.name = String(action)
		a.toggle_mode = DefenseActions.needs_side(action)
		a.focus_mode = Control.FOCUS_NONE
		a.add_theme_font_size_override("font_size", 13)
		a.pressed.connect(func() -> void: press_action(action))
		_actions.add_child(a)
		_action_buttons[action] = a
	_orders = HBoxContainer.new()
	_orders.add_theme_constant_override("separation", 6)
	_orders.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_orders)
	for order: StringName in SetDefenseOrderCommand.ORDERS:
		var b := Button.new()
		b.name = String(order)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		b.toggled.connect(func(on: bool) -> void: _set_order(order, on))
		_orders.add_child(b)
		_buttons[order] = b
	visible = false


func _side_card(side: int) -> Control:
	var card := PanelContainer.new()
	card.name = "Side%d" % side
	card.theme_type_variation = &"Card"
	card.custom_minimum_size = Vector2(SIDE_WIDTH, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	card.add_child(col)
	var title := Label.new()
	title.theme_type_variation = &"SectionLabel"
	title.text = BaseLayout.NAMES[side].to_upper()
	col.add_child(title)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	line.add_child(Icons.rect(Icons.texture(&"soldier")))
	var count := Label.new()
	count.theme_type_variation = &"ValueLabel"
	line.add_child(count)
	var moving := Label.new()
	moving.theme_type_variation = &"AccentLabel"
	moving.add_theme_font_size_override("font_size", 13)
	moving.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(moving)
	col.add_child(line)
	var threat := Label.new()
	threat.theme_type_variation = &"MutedLabel"
	threat.add_theme_font_size_override("font_size", 12)
	col.add_child(threat)
	var effects := Label.new()
	effects.theme_type_variation = &"AccentLabel"
	effects.add_theme_font_size_override("font_size", 12)
	col.add_child(effects)
	var reinforce := Button.new()
	reinforce.name = "Reinforce"
	reinforce.focus_mode = Control.FOCUS_NONE
	reinforce.add_theme_font_size_override("font_size", 13)
	reinforce.pressed.connect(func() -> void: press_side(side))
	col.add_child(reinforce)
	_sides.append({"card": card, "title": title, "count": count, "moving": moving, "threat": threat,
			"effects": effects, "button": reinforce})
	return card


func setup(session: GameSession) -> void:
	_session = session
	session.changed.connect(refresh)
	session.session_started.connect(refresh)
	session.hour_passed.connect(func(_h: int) -> void: refresh())
	refresh()


func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	var state: GameState = _session.state()
	var data: GameData = _session.data
	var attack: bool = DefenseRules.under_attack(state)
	var coming: Array[Dictionary] = SectorRules.incoming(state, data)
	visible = (attack or not coming.is_empty()) and _hud_on
	if not visible:
		return
	_status.text = _status_text(state, data, attack, coming)
	_auto.set_pressed_no_signal(state.base.sector_auto)
	_refresh_sides(state, data, coming)
	_orders.visible = attack
	_actions.visible = attack
	if not attack:
		_picking = &""
	_refresh_actions(state, data)
	if attack:
		var b: BalanceConfig = data.balance
		_label(&"focus_fire", "Fogo concentrado", "+%d%% força · munição ×%s" % [roundi((b.focus_fire_force - 1.0) * 100.0), Fmt.decimal(b.focus_fire_ammo)])
		_label(&"shelter_civilians", "Recolher civis", "produção parada")
		_label(&"floodlights", "Holofotes", "%s combustível/h à noite" % Fmt.decimal(b.floodlight_fuel_per_hour))
	reset_size()
	_place()


func _status_text(state: GameState, data: GameData, attack: bool, coming: Array[Dictionary]) -> String:
	if not attack:
		var first: Dictionary = coming[0]
		for c: Dictionary in coming:
			if _int(c, "hours") < _int(first, "hours"):
				first = c
		return "%s A CAMINHO · chega pelo %s em ≈ %d h" % ["HORDA" if first["horde"] == true else "INCURSÃO",
				BaseLayout.NAMES[_int(first, "side")].to_lower(), _int(first, "hours")]
	var b: BalanceConfig = data.balance
	var who: PackedStringArray = []
	if not HordeRules.attacking(state).is_empty():
		who.append("horda")
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING:
			who.append("rebeldes")
			break
	var night: String = ""
	if DefenseRules.is_night(state, b):
		night = " · noite: holofotes acesos" if DefenseRules.lights_on(state) else " · noite: −%d%% de força" % roundi((1.0 - b.night_force) * 100.0)
	return "ATAQUE À BASE (%s) · força %s%s" % [" e ".join(who), Fmt.decimal(DefenseRules.force(state, data)), night]


func _refresh_sides(state: GameState, data: GameData, coming: Array[Dictionary]) -> void:
	var have: Array[int] = SectorRules.counts(state.base)
	var running: Array[int] = SectorRules.moving(state)
	var infected: Array[float] = SectorRules.infected(state, data)
	var raiders: Array[int] = [0, 0, 0, 0]
	for r: RaidState in state.raids:
		if r.phase == RaidState.Phase.ATTACKING:
			raiders[SectorRules.raid_side(r, data)] += r.soldiers
	var step: int = data.balance.sector_move_step
	for side: int in BaseLayout.SIDES:
		var ui: Dictionary = _sides[side]
		var count: Label = ui["count"]
		var moving: Label = ui["moving"]
		var threat: Label = ui["threat"]
		var title: Label = ui["title"]
		var button: Button = ui["button"]
		count.text = str(have[side] - running[side])
		moving.text = "+%d a caminho" % running[side] if running[side] > 0 else ""
		var parts: PackedStringArray = []
		if infected[side] >= 1.0:
			parts.append("≈ %d infectados" % roundi(infected[side]))
		if raiders[side] > 0:
			parts.append("%d rebeldes" % raiders[side])
		var hot: bool = raiders[side] > 0 or infected[side] > DefenseRules.front_threat(state, data) / BaseLayout.SIDES + 1.0
		for c: Dictionary in coming:
			if _int(c, "side") == side:
				parts.append("%s em %d h" % ["horda" if c["horde"] == true else "incursão", _int(c, "hours")])
				hot = true
		threat.text = " · ".join(parts) if not parts.is_empty() else "calmo"
		title.add_theme_color_override("font_color", Palette.BAD if hot else Palette.AMBER)
		var effects: Label = ui["effects"]
		var on: PackedStringArray = []
		for action: StringName in [DefenseActions.BARRICADE, DefenseActions.COUNTER]:
			var left: int = DefenseActions.remaining(state, action, side)
			if left > 0:
				on.append("%s %d h" % [DefenseActions.NAMES[action].to_lower(), left])
		effects.text = " · ".join(on)
		effects.visible = not on.is_empty()
		if _picking != &"":
			var why: String = DefenseActions.check(state, data, _picking, side)
			button.text = "%s aqui" % DefenseActions.NAMES[_picking]
			button.disabled = why != ""
			button.tooltip_text = Fmt.sentence(why)
			continue
		var from: int = SectorRules.donor(state, data, side)
		button.text = "+%d aqui" % step
		button.disabled = from < 0
		button.tooltip_text = "Traz %d soldados do %s (chegam em %d h)." % [step, BaseLayout.NAMES[from].to_lower(),
				data.balance.sector_move_hours] if from >= 0 else "Nenhum outro lado tem soldados."


func _refresh_actions(state: GameState, data: GameData) -> void:
	var b: BalanceConfig = data.balance
	for action: StringName in DefenseActions.ALL:
		var btn: Button = _action_buttons[action]
		var wait: int = DefenseActions.hours_left(state, action)
		var price: ResourceBag = DefenseActions.cost(action, b)
		btn.text = DefenseActions.NAMES[action] + (" · %d h" % wait if wait > 0 else "")
		btn.set_pressed_no_signal(_picking == action)
		btn.modulate = Palette.AMBER if _picking == action else Color.WHITE
		var why: String = DefenseActions.check(state, data, action, 0 if DefenseActions.needs_side(action) else -1)
		var side_only: bool = why == "nada a atingir nesse lado"
		btn.disabled = why != "" and not side_only
		btn.tooltip_text = "%s%s · recarga %d h%s" % [action_effect(action, b),
				"" if price.is_zero() else " · custa " + Fmt.cost(price), DefenseActions.cooldown(action, b),
				"" if why == "" or side_only else "\n" + Fmt.sentence(why)]


static func action_effect(action: StringName, b: BalanceConfig) -> String:
	match action:
		DefenseActions.MORTAR:
			return "Abate %d infectados (ou %d rebeldes) num lado" % [roundi(b.mortar_infected), b.mortar_rebels]
		DefenseActions.BARRICADE:
			return "Um lado sem ruptura por %d h" % b.barricade_hours
		DefenseActions.COUNTER:
			return "Força ×%s e baixas ×%s num lado por %d h" % [Fmt.decimal(b.counter_force), Fmt.decimal(b.counter_losses), b.counter_hours]
	return "Por %d h, o atendimento salva todos os feridos que o remédio cobrir" % b.aid_hours


## Botão de ação: as de lado esperam a escolha do lado (clicar de novo cancela); o
## socorro de campo vale na hora.
func press_action(action: StringName) -> String:
	if DefenseActions.needs_side(action):
		_picking = &"" if _picking == action else action
		refresh()
		return ""
	var reason: String = _session.apply(UseDefenseActionCommand.new(action))
	refresh()
	return reason


## Botão do lado: usa a ação escolhida ali ou, sem ação, reforça o lado.
func press_side(side: int) -> String:
	if _picking == &"":
		return reinforce_side(side)
	var action: StringName = _picking
	_picking = &""
	var reason: String = _session.apply(UseDefenseActionCommand.new(action, side))
	refresh()
	return reason


func action_button(action: StringName) -> Button:
	return _action_buttons[action]


## Texto da ameaça de um lado (para testes).
func side_threat_text(side: int) -> String:
	var label: Label = _sides[side]["threat"]
	return label.text


static func _int(d: Dictionary, key: String) -> int:
	var v: Variant = d.get(key, 0)
	return v if v is int else 0


## Reforça o lado com um grupo tirado do lado que mais sobra. Devolve "" ou o motivo.
func reinforce_side(side: int) -> String:
	var from: int = SectorRules.donor(_session.state(), _session.data, side)
	var reason: String = _session.apply(MoveSectorCommand.new(from, side, _session.data.balance.sector_move_step))
	refresh()
	return reason


## Centralizada abaixo das abas, sem cobrir a barra de recursos nem o painel da meta (à esquerda, até ~390 px).
func _place() -> void:
	var w: float = get_viewport_rect().size.x
	if LEFT_CLEAR + size.x <= w - 10.0:
		position = Vector2(maxf(LEFT_CLEAR, (w - size.x) / 2.0), TOP)
	else: # sem espaço ao lado do objetivo: centralizada logo abaixo dele
		position = Vector2(maxf(10.0, (w - size.x) / 2.0), TOP + BELOW_GOAL)


## A faixa só aparece com o HUD (fora da tela inicial).
func set_hud_visible(on: bool) -> void:
	_hud_on = on
	refresh()


func pressed(order: StringName) -> bool:
	return _buttons[order].button_pressed


func button(order: StringName) -> Button:
	return _buttons[order]


func status_text() -> String:
	return _status.text


func _label(order: StringName, title: String, cost: String) -> void:
	var on: bool = _session.state().base.get(order) == true
	var btn: Button = _buttons[order]
	btn.set_pressed_no_signal(on)
	btn.text = "%s %s" % ["■" if on else "□", title]
	btn.tooltip_text = cost
	btn.modulate = Palette.AMBER if on else Color.WHITE


func _set_order(order: StringName, on: bool) -> void:
	var reason: String = _session.apply(SetDefenseOrderCommand.new(order, on))
	if reason != "":
		push_warning("Ordem de defesa: " + reason)
	refresh()
