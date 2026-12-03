class_name BattleHud
extends PanelContainer
## Painel da batalha tática (ADR-064): situação, ordens e, no fim, o resultado.

signal continue_requested

var _view: BattleView
var _session: GameSession
var _title: Label
var _stats: Label
var _orders: HBoxContainer
var _pause: Button
var _result: Label
var _continue: Button
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_top = 58.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(620, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	_title = ModalFrame.label("", 16, Palette.AMBER, false)
	box.add_child(_title)
	_stats = ModalFrame.label("", 13)
	_stats.name = "Stats"
	box.add_child(_stats)
	_orders = HBoxContainer.new()
	_orders.add_theme_constant_override("separation", 6)
	box.add_child(_orders)
	_pause = _button("Pausar (Espaço)", func() -> void: _view.paused = not _view.paused)
	_button("Todos (A)", func() -> void: _view.select_all())
	_button("Segurar (H)", func() -> void: _view.hold())
	_button("Recuar (R)", func() -> void: _view.retreat())
	_hint = ModalFrame.label("Clique ou arraste para selecionar · botão direito: mover ou atacar · parado ao lado de uma caixa, o soldado saqueia · recuar sai pela borda",
			12, Fmt.COLOR_MUTED)
	box.add_child(_hint)
	_result = ModalFrame.label("", 13)
	_result.name = "Result"
	box.add_child(_result)
	_continue = Button.new()
	_continue.name = "ContinueButton"
	_continue.text = "Continuar"
	_continue.theme_type_variation = &"PrimaryButton"
	_continue.focus_mode = Control.FOCUS_NONE
	_continue.pressed.connect(func() -> void: continue_requested.emit())
	box.add_child(_continue)
	visible = false


func begin(session: GameSession, view: BattleView) -> void:
	_session = session
	_view = view
	var b: BattleState = view.battle
	match b.enemy:
		BattleState.Enemy.HORDE when b.post_id != &"":
			_title.text = "DEFESA DO POSTO · " + session.data.world.location(b.post_id).display_name.to_upper()
		BattleState.Enemy.REBELS when b.post_id != &"":
			_title.text = "DEFESA DO POSTO · " + session.data.world.location(b.post_id).display_name.to_upper()
		BattleState.Enemy.HORDE:
			_title.text = "BATALHA · HORDA"
		BattleState.Enemy.PACK:
			_title.text = "BATALHA · BANDO ERRANTE"
		BattleState.Enemy.REBELS:
			_title.text = "BATALHA · REBELDES"
		_:
			_title.text = "SAQUE · " + session.data.world.location(b.location_id).display_name.to_upper()
	_hint.text = "Clique ou arraste para selecionar · botão direito: mover ou atacar · recuar sai pela borda"
	if b.enemy == BattleState.Enemy.LOCATION:
		_hint.text += " · parado ao lado de uma caixa, o soldado saqueia"
	_orders.visible = true
	_hint.visible = true
	_result.visible = false
	_continue.visible = false
	visible = true


func show_result() -> void:
	var b: BattleState = _view.battle
	_orders.visible = false
	_hint.visible = false
	var head: String = {BattleState.Outcome.VICTORY: "Vitória.", BattleState.Outcome.RETREAT: "O grupo recuou.",
			BattleState.Outcome.WIPED: "O grupo foi derrotado."}.get(b.outcome, "")
	var lines: PackedStringArray = [head, "Abates: %d · munição gasta: %s" % [b.kills, Fmt.amount(b.ammo_used)]]
	if b.enemy == BattleState.Enemy.LOCATION:
		lines.append("Saque: %s" % (Fmt.cost(b.looted) if not b.looted.is_zero() else "nada"))
	if not b.fallen.is_empty():
		lines.append("Mortos: " + ", ".join(b.fallen))
	if b.hero_fallen:
		lines.append("O herói caiu ferido e espera resgate por %d h." % _session.data.balance.hero_rescue_hours)
	_result.text = "\n".join(lines)
	_result.visible = true
	_continue.visible = true


func _process(_delta: float) -> void:
	if not visible or _view == null or _view.battle == null:
		return
	var b: BattleState = _view.battle
	var foes: int = b.enemy_units().size()
	var parts: PackedStringArray = ["Grupo: %d" % b.player_units().size(), "Selecionados: %d" % _view.selected.size()]
	if b.enemy == BattleState.Enemy.HORDE or b.enemy == BattleState.Enemy.PACK:
		parts.append("Infectados: %d (+%d)" % [foes, b.pool])
	elif b.enemy == BattleState.Enemy.LOCATION:
		var left: int = 0
		for c: BattleState.Crate in b.crates:
			left += 0 if c.taken else 1
		parts.append("Infectados: %d (+%d)" % [foes, b.pool])
		parts.append("Caixas: %d de %d" % [left, b.crates.size()])
		parts.append("Mochila livre: %d" % roundi(b.room))
	else:
		parts.append("Rebeldes: %d" % foes)
	parts.append("Abates: %d" % b.kills)
	parts.append("Munição: %s" % Fmt.amount(b.ammo))
	_stats.text = " · ".join(parts)
	_pause.text = "Continuar (Espaço)" if _view.paused else "Pausar (Espaço)"


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	_orders.add_child(b)
	return b
