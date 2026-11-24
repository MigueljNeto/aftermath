class_name GoalPanel
extends PanelContainer
## Objetivo sempre visível (zona segura): regiões seguras / exigidas e a contagem dos
## dias. A dica lista as regiões com o nível de infecção de cada uma.

var _session: GameSession
var _title: Label
var _detail: Label


func _ready() -> void:
	# Abaixo da barra de recursos (a direita é dos painéis de instalação e do mapa).
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = 8.0
	offset_top = 80.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	add_child(box)
	_title = Label.new()
	_title.name = "GoalTitle"
	box.add_child(_title)
	_detail = Label.new()
	_detail.name = "GoalDetail"
	_detail.add_theme_font_size_override("font_size", 12)
	box.add_child(_detail)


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
	_title.text = "Zona segura: %d/%d regiões" % [mini(VictoryRules.safe_count(state, data), needed), needed]
	if VictoryRules.has_won(state):
		_detail.text = "Objetivo cumprido no dia %d" % (state.victory_hour / 24 + 1)
	elif state.safe_since_hour >= 0:
		_detail.text = "Mantenha: %d de %d dias" % [VictoryRules.hours_held(state) / 24, data.world.safe_hold_days]
	elif not VictoryRules.base_safe(state, data):
		_detail.text = "Reduza a infecção até \"Baixa\", começando pela região da base"
	else:
		_detail.text = "Reduza a infecção até \"Baixa\" e mantenha por %d dias" % data.world.safe_hold_days
	var lines: PackedStringArray = ["Regiões com infecção Baixa contam como seguras (a da base é obrigatória):"]
	for def: RegionDefinition in data.world.regions:
		var r: RegionState = state.world.region(def.id)
		var known: bool = r.is_known() or def.id == InfectionRules.base_region(data)
		var level: String = ThreatLevel.display_name(r.threat()) if known else "desconhecida"
		lines.append("%s %s: %s" % ["✔" if VictoryRules.is_safe(r) and known else "·", def.display_name, level])
	tooltip_text = "\n".join(lines)


func title_text() -> String:
	return _title.text


func detail_text() -> String:
	return _detail.text
