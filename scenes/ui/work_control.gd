class_name WorkControl
extends VBoxContainer
## Trabalho numa frente (ADR-057): trabalhadores / vagas com − e + (passo de 5 no limite),
## MÁX tira o limite, quanto rende e o interruptor do turno noturno com o ganho e o
## consumo a mais em valores absolutos.

const STEP: int = 5

var front: StringName
var _session: GameSession
var _count: Label
var _yield: Label
var _bar: ProgressBar
var _less: Button
var _more: Button
var _max: Button
var _night: CheckButton
var _night_detail: Label


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	row.add_child(Icons.rect(Icons.texture(&"people")))
	_less = _button("−", func() -> void: _set_limit(_current() - STEP))
	_less.tooltip_text = "−%d trabalhadores" % STEP
	row.add_child(_less)
	_count = Label.new()
	_count.name = "WorkLabel"
	_count.theme_type_variation = &"ValueLabel"
	_count.custom_minimum_size = Vector2(70, 0)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_count)
	_more = _button("+", func() -> void: _set_limit(_current() + STEP))
	_more.tooltip_text = "+%d trabalhadores" % STEP
	row.add_child(_more)
	_max = _button("MÁX", func() -> void: _apply(-1, _night_on()))
	_max.tooltip_text = "Ocupar todas as vagas"
	row.add_child(_max)
	_yield = Label.new()
	_yield.theme_type_variation = &"MutedLabel"
	_yield.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_yield.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_yield)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 5)
	_bar.max_value = 1.0
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_night = CheckButton.new()
	_night.name = "NightShift"
	_night.text = "Turno noturno"
	_night.focus_mode = Control.FOCUS_NONE
	_night.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_night.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_night.toggled.connect(func(on: bool) -> void: _apply(_limit(), on))
	add_child(_night)
	_night_detail = Label.new()
	_night_detail.theme_type_variation = &"MutedLabel"
	_night_detail.add_theme_font_size_override("font_size", 12)
	_night_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_night_detail)


func setup(session: GameSession, front_id: StringName) -> void:
	_session = session
	front = front_id
	refresh()


func refresh() -> void:
	if _session == null or _session.simulation == null or _count == null:
		return
	var base: BaseState = _session.state().base
	var data: GameData = _session.data
	var slots: int = WorkRules.slots(base, data, front)
	var cap: int = WorkRules.capacity(base, data, front)
	var workers: int = WorkRules.workers(base, data, front)
	var limited: bool = base.work_limits.has(front)
	_count.text = "%d / %d" % [workers, cap]
	_yield.text = "rende %d%%" % roundi(WorkRules.factor(base, data, front) * 100.0)
	_bar.value = workers / float(cap) if cap > 0 else 0.0
	tooltip_text = text()
	_less.disabled = workers <= 0
	_more.disabled = not limited
	_max.disabled = not limited
	_night.set_pressed_no_signal(_night_on())
	_night.disabled = slots <= 0
	_night_detail.text = night_text(base, data, front)


## Descrição completa ("Trabalhadores: 40 de 40 vagas · rende 100% · limite 30"), na dica e nos testes.
func text() -> String:
	var base: BaseState = _session.state().base
	var data: GameData = _session.data
	var limit: String = " · limite %d" % base.work_limits[front] if base.work_limits.has(front) else ""
	return "Trabalhadores: %d de %d vagas · rende %d%%%s" % [WorkRules.workers(base, data, front),
			WorkRules.capacity(base, data, front), roundi(WorkRules.factor(base, data, front) * 100.0), limit]


## O que o turno noturno acrescenta com as vagas da noite todas ocupadas:
## "+40 vagas · +5 alimentos/dia · comem +0,5 alimentos/dia".
static func night_text(base: BaseState, data: GameData, front_id: StringName) -> String:
	var slots: int = WorkRules.slots(base, data, front_id)
	var y: float = data.balance.night_shift_yield
	var gains: PackedStringArray = []
	if front_id == WorkRules.POST:
		gains.append("+%s/dia" % Fmt.cost(data.scenario.base_production.to_bag().scale(y)))
	else:
		var def: FacilityDefinition = data.facility(front_id)
		var level: int = base.facility_level(front_id)
		for e: FacilityEffect in def.effects:
			gains.append("+%s %s" % [Fmt.decimal(e.value_at(level) * y), _unit(e)])
	var food: float = data.balance.civilian_upkeep.food * slots * data.balance.night_shift_food
	return "+%d vagas · %s · comem +%s alimentos/dia" % [slots, " · ".join(gains), Fmt.decimal(food)]


static func _unit(e: FacilityEffect) -> String:
	match e.stat:
		&"equip_per_day":
			return "equipados/dia"
		&"research_per_day":
			return "pontos de pesquisa/dia"
	for kind: ResourceType.Kind in ResourceType.all():
		if e.stat == FacilityEffect.production_stat(kind):
			return "%s/dia" % ResourceType.display_name(kind).to_lower()
	return e.label.to_lower()


func _button(label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.theme_type_variation = &"IconButton"
	b.custom_minimum_size = Vector2(28, 28)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


func _night_on() -> bool:
	return front in _session.state().base.night_shifts


func _limit() -> int:
	var base: BaseState = _session.state().base
	return base.work_limits[front] if base.work_limits.has(front) else -1


func _current() -> int:
	return WorkRules.workers(_session.state().base, _session.data, front)


func _set_limit(n: int) -> void:
	var cap: int = WorkRules.capacity(_session.state().base, _session.data, front)
	_apply(-1 if n >= cap else maxi(0, n), _night_on())


func _apply(limit: int, night: bool) -> void:
	var reason: String = _session.apply(SetWorkCommand.new(front, limit, night))
	if reason != "":
		push_warning("Trabalho: " + reason)
	refresh()
