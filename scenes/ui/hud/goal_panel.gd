class_name GoalPanel
extends PanelContainer
## Objetivo sempre visível (zona segura): regiões seguras / exigidas e a contagem dos
## dias. A dica lista as regiões com o nível de infecção de cada uma.

var _session: GameSession
var _title: Label
var _detail: Label
var _pips: HBoxContainer


func _ready() -> void:
	# Abaixo da barra do topo (a direita é dos painéis de instalação e do mapa).
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = 10.0
	offset_top = 56.0
	theme_type_variation = &"Card"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	row.add_child(Icons.rect(Icons.texture(&"objective")))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -3)
	row.add_child(box)
	_title = Label.new()
	_title.name = "GoalTitle"
	_title.add_theme_font_override("font", UiTheme.bold())
	_title.add_theme_font_size_override("font_size", 14)
	box.add_child(_title)
	_detail = Label.new()
	_detail.name = "GoalDetail"
	_detail.theme_type_variation = &"MutedLabel"
	_detail.add_theme_font_size_override("font_size", 12)
	box.add_child(_detail)
	_pips = HBoxContainer.new()
	_pips.add_theme_constant_override("separation", 3)
	_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_pips)


func setup(session: GameSession) -> void:
	_session = session
	session.changed.connect(refresh)
	session.session_started.connect(refresh)
	refresh()


func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	var state: GameState = _session.state()
	var data: GameData = _session.data
	var needed: int = VictoryRules.needed(data)
	var safe: int = mini(VictoryRules.safe_count(state, data), needed)
	_title.text = "ZONA SEGURA  %d/%d" % [safe, needed]
	_refresh_pips(safe, needed)
	if VictoryRules.has_won(state):
		_detail.text = "Objetivo cumprido no dia %d" % (state.victory_hour / 24 + 1)
	elif state.safe_since_hour >= 0:
		_detail.text = "Mantenha: %d de %d dias" % [VictoryRules.hours_held(state) / 24, data.world.safe_hold_days]
	elif not VictoryRules.base_safe(state, data):
		_detail.text = "Infecção até Baixa, começando pela região da base"
	else:
		_detail.text = "Infecção até Baixa em %d regiões por %d dias" % [needed, data.world.safe_hold_days]
	var lines: PackedStringArray = ["Regiões com infecção Baixa contam como seguras (a da base é obrigatória):"]
	for def: RegionDefinition in data.world.regions:
		var r: RegionState = state.world.region(def.id)
		var known: bool = r.is_known() or def.id == InfectionRules.base_region(data)
		var level: String = ThreatLevel.display_name(r.threat()) if known else "desconhecida"
		lines.append("%s %s: %s" % ["✔" if VictoryRules.is_safe(r) and known else "·", def.display_name, level])
	tooltip_text = "\n".join(lines)


## Um quadrado por região exigida, cheio de âmbar para cada região segura.
func _refresh_pips(safe: int, needed: int) -> void:
	while _pips.get_child_count() < needed:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(14, 12)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pips.add_child(pip)
	for i: int in _pips.get_child_count():
		var pip: Panel = _pips.get_child(i)
		pip.visible = i < needed
		pip.add_theme_stylebox_override("panel", UiTheme.box(Palette.AMBER if i < safe else Palette.BG_DEEP, Palette.AMBER if i < safe else Palette.MUTED, 1))


func title_text() -> String:
	return _title.text


func detail_text() -> String:
	return _detail.text
