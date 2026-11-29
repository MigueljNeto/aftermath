class_name FacilityPanel
extends PanelContainer
## Painel da instalação selecionada, em seções: nível, efeitos (atual → próximo),
## situação, trabalho, ações próprias (recrutar no quartel) e melhoria/restauração.
## A altura acompanha o conteúdo. Os botões ficam
## desabilitados com o motivo vindo de `Command.validate`.
## Equivale à janela de instalação do Go (internal/ui/facility.go).

## O jogador fechou o painel.
signal closed

var facility_id: StringName = &""
var _session: GameSession
var _dirty: bool = false
var _work: WorkControl

@onready var _title: Label = %Title
@onready var _close_button: Button = %CloseButton
@onready var _level: Label = %LevelLabel
@onready var _description: Label = %Description
@onready var _build_box: Control = %BuildBox
@onready var _build_label: Label = %BuildLabel
@onready var _build_bar: ProgressBar = %BuildBar
@onready var _pips: HBoxContainer = %Pips
@onready var _effects: GridContainer = %Effects
@onready var _details: GridContainer = %Details
@onready var _details_section: Control = %DetailsSection
@onready var _work_section: Control = %WorkSection
@onready var _warning: Label = %WarningLabel
@onready var _recruit_box: Control = %RecruitBox
@onready var _recruit_button: Button = %RecruitButton
@onready var _recruit_reason: Label = %RecruitReason
@onready var _upgrade_section: Control = %UpgradeSection
@onready var _upgrade_title: SectionTitle = %UpgradeTitle
@onready var _cost_row: HBoxContainer = %CostRow
@onready var _upkeep: Label = %UpkeepLabel
@onready var _upgrade_button: Button = %UpgradeButton
@onready var _upgrade_reason: Label = %UpgradeReason


func _ready() -> void:
	visible = false
	_close_button.icon = Icons.texture(&"close")
	_close_button.pressed.connect(func() -> void:
		show_facility(&"")
		closed.emit())
	_upgrade_button.pressed.connect(func() -> void: _run(UpgradeFacilityCommand.new(facility_id)))
	_recruit_button.pressed.connect(func() -> void: _run(RecruitCommand.new()))
	_work = WorkControl.new()
	_work.name = "Work"
	_work_section.add_child(_work)


func setup(session: GameSession) -> void:
	_session = session
	session.changed.connect(func() -> void: _dirty = true)


## Mostra a instalação (&"" fecha o painel).
func show_facility(id: StringName) -> void:
	facility_id = id
	visible = id != &""
	refresh()


func _process(_delta: float) -> void:
	if _dirty:
		refresh()


func refresh() -> void:
	_dirty = false
	if not visible or _session == null or _session.simulation == null:
		return
	var data: GameData = _session.data
	var base: BaseState = _session.state().base
	var f: FacilityState = base.facility(facility_id)
	var def: FacilityDefinition = data.facility(facility_id)
	if f == null or def == null:
		visible = false
		return
	_title.text = def.display_name
	_level.text = "Inoperante: precisa ser restaurada" if f.level == 0 \
			else "Nível %d de %d" % [f.level, def.max_level]
	_description.text = def.description
	_refresh_pips(f, def)
	_refresh_construction(f)
	_fill_effects(def, f.level)
	_refresh_details(base, data, f)
	_refresh_work(f)
	_refresh_upgrade(base, data, f, def)
	reset_size.call_deferred() # depois que os rótulos com quebra de linha medem a altura


func _refresh_construction(f: FacilityState) -> void:
	_build_box.visible = f.is_under_construction()
	if f.is_under_construction():
		var target: String = "restauração" if f.level == 0 else "nível %d → %d" % [f.level, f.level + 1]
		_build_label.text = "Em obras (%s): faltam %d h" % [target, f.build_hours_left]
		_build_bar.value = f.build_progress() * 100.0


func _refresh_details(base: BaseState, data: GameData, f: FacilityState) -> void:
	var lines: PackedStringArray = []
	var warning: String = ""
	_recruit_box.visible = false
	match facility_id:
		BaseQueries.BARRACKS:
			var away: int = ExpeditionQueries.soldiers_away(_session.state())
			lines.append("Soldados: %d de %d" % [base.soldiers.size() + away, BaseQueries.soldier_capacity(base, data)])
			if away > 0:
				lines.append("Em expedição: %d" % away)
			lines.append("Treino médio: %s" % Fmt.percent(BaseQueries.average_training(base)))
			if not base.recruit_queue.is_empty():
				lines.append("Em formação: %d recrutas (próximo lote em %d h)" % [
						base.queued_soldiers(), base.recruit_queue[0].hours_left])
			if base.training_halted:
				warning = "Sem munição: treinamento suspenso."
			_refresh_recruit(data)
		BaseQueries.SHELTER:
			var capacity: int = BaseQueries.housing_capacity(base, data)
			lines.append("Sobreviventes: %d de %d · ociosos: %d" % [base.population, capacity, WorkRules.idle(base, data)])
			if base.population >= capacity:
				warning = "Abrigo lotado: ninguém novo chega."
			else:
				lines.append("Próximo sobrevivente em %d h" % BaseQueries.next_refugee_in(base, data))
		BaseQueries.WORKSHOP:
			lines.append("Equipamento médio: %s" % Fmt.percent(BaseQueries.average_equipment(base)))
			if f.level > 0 and BaseQueries.workshop_demand(base, data) > 0.0 \
					and base.stock.amount(ResourceType.Kind.MATERIALS) <= 0.0:
				warning = "Sem materiais: a oficina parou."
		BaseQueries.LOGISTICS:
			lines.append("Armazém: %s por recurso" % Fmt.amount(BaseQueries.storage_capacity(base, data)))
		BaseQueries.FARM:
			var food_net: float = BaseQueries.daily_balance(base, data).net().amount(ResourceType.Kind.FOOD)
			lines.append("Saldo de alimentos da base: %s/dia" % Fmt.signed(food_net))
	_fill_rows(lines)
	_details_section.visible = not lines.is_empty()
	_warning.text = warning
	_warning.visible = warning != ""


## Frente de trabalho (Horta, Oficina, Pesquisa) com a instalação operante.
func _refresh_work(f: FacilityState) -> void:
	_work_section.visible = facility_id in WorkRules.FRONTS and f.level > 0
	if _work_section.visible:
		_work.setup(_session, facility_id)


func work() -> WorkControl:
	return _work


func _refresh_recruit(data: GameData) -> void:
	_recruit_box.visible = true
	_recruit_button.text = "Recrutar %d (%s)" % [data.balance.recruit_batch,
			Fmt.cost(data.balance.recruit_cost.to_bag())]
	var reason: String = _session.check(RecruitCommand.new())
	_recruit_button.disabled = reason != ""
	_recruit_reason.text = _sentence(reason)
	_recruit_reason.visible = reason != ""


func _refresh_upgrade(base: BaseState, data: GameData, f: FacilityState, def: FacilityDefinition) -> void:
	var at_max: bool = f.level >= def.max_level
	_upgrade_section.visible = not at_max
	_upgrade_button.text = "Restaurar" if f.level == 0 else ("Nível máximo" if at_max \
			else "Melhorar para o nível %d" % (f.level + 1))
	if at_max:
		return
	_upgrade_title.title = "Restauração" if f.level == 0 else "Nível %d" % (f.level + 1)
	var cost: ResourceBag = def.upgrade_cost(f.level)
	var hours: int = def.build_hours(f.level, data.balance)
	for child: Node in _cost_row.get_children():
		_cost_row.remove_child(child)
		child.queue_free()
	for kind: ResourceType.Kind in ResourceType.all():
		if cost.amount(kind) > 0.0:
			_cost_row.add_child(_chip(Icons.resource(kind), Fmt.amount(cost.amount(kind)),
					base.stock.amount(kind) >= cost.amount(kind)))
	_cost_row.add_child(_chip(Icons.texture(&"build"), "%d h" % hours, true))
	_cost_row.tooltip_text = cost_text(cost, hours)
	_upkeep.text = "Manutenção depois: %s/dia" % Fmt.cost(def.upkeep(f.level + 1))
	var reason: String = _session.check(UpgradeFacilityCommand.new(facility_id))
	_upgrade_button.disabled = reason != ""
	_upgrade_reason.text = _sentence(reason)
	_upgrade_reason.visible = reason != ""


## Custo como texto ("60 materiais, 20 combustível · 24 h de obra"), na dica e nos testes.
static func cost_text(cost: ResourceBag, hours: int) -> String:
	return "Custo: %s · %d h de obra" % [Fmt.cost(cost), hours]


func _chip(icon: Texture2D, value: String, enough: bool) -> Control:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	box.add_child(Icons.rect(icon))
	var label := Label.new()
	label.text = value
	label.theme_type_variation = &"ValueLabel"
	label.add_theme_font_size_override("font_size", 15)
	if not enough:
		label.add_theme_color_override("font_color", Palette.BAD)
	box.add_child(label)
	return box


## Um quadrado por nível: cheio até o atual; o da obra em andamento, âmbar escuro.
func _refresh_pips(f: FacilityState, def: FacilityDefinition) -> void:
	for child: Node in _pips.get_children():
		_pips.remove_child(child)
		child.queue_free()
	for i: int in def.max_level:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(14, 8)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill: Color = Palette.BG_DEEP
		if i < f.level:
			fill = Palette.AMBER
		elif i == f.level and f.is_under_construction():
			fill = Palette.AMBER_DIM
		pip.add_theme_stylebox_override("panel", UiTheme.box(fill, Palette.AMBER if i < f.level else Palette.MUTED, 1))
		_pips.add_child(pip)


## Efeitos em três colunas: nome, valor atual e "→ próximo".
func _fill_effects(def: FacilityDefinition, level: int) -> void:
	_clear(_effects)
	for e: FacilityEffect in def.effects:
		_effects.add_child(_cell(e.label, &"MutedLabel", true))
		_effects.add_child(_cell(_format_effect(e, e.value_at(level)), &"ValueLabel", false))
		var next: String = "→ " + _format_effect(e, e.value_at(level + 1)) if level < def.max_level else ""
		_effects.add_child(_cell(next, &"AccentLabel", false))


## Linhas "Nome: valor" em duas colunas.
func _fill_rows(lines: PackedStringArray) -> void:
	_clear(_details)
	for line: String in lines:
		var at: int = line.find(": ")
		_details.add_child(_cell(line.substr(0, at) if at >= 0 else line, &"MutedLabel", true))
		_details.add_child(_cell(line.substr(at + 2) if at >= 0 else "", &"ValueLabel", false))


func _clear(grid: GridContainer) -> void:
	for child: Node in grid.get_children():
		grid.remove_child(child)
		child.queue_free()


func _cell(text: String, variation: StringName, expand: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.add_theme_font_size_override("font_size", 15 if variation == &"ValueLabel" else 13)
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


## Efeitos e situação como linhas de texto ("Capacidade de soldados: 40 → 60"), para testes.
func effects_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	var cells: Array[Node] = _effects.get_children()
	for i: int in range(0, cells.size(), 3):
		var next: String = (cells[i + 2] as Label).text
		out.append("%s: %s%s" % [(cells[i] as Label).text, (cells[i + 1] as Label).text, " " + next if next != "" else ""])
	return out


func details_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	var cells: Array[Node] = _details.get_children()
	for i: int in range(0, cells.size(), 2):
		out.append("%s: %s" % [(cells[i] as Label).text, (cells[i + 1] as Label).text])
	return out


func _run(command: Command) -> void:
	var reason: String = _session.apply(command)
	if reason != "":
		push_warning("comando recusado: %s" % reason) # o botão já deveria estar desabilitado
	refresh()


## Efeitos no nível atual e no próximo: "Capacidade de soldados: 40 → 60".
static func effects_text(def: FacilityDefinition, level: int) -> String:
	var lines: PackedStringArray = []
	for e: FacilityEffect in def.effects:
		var now: String = _format_effect(e, e.value_at(level))
		if level < def.max_level:
			lines.append("%s: %s → %s" % [e.label, now, _format_effect(e, e.value_at(level + 1))])
		else:
			lines.append("%s: %s" % [e.label, now])
	return "\n".join(lines)


static func _format_effect(e: FacilityEffect, value: float) -> String:
	if e.format == FacilityEffect.Format.PERCENT:
		return Fmt.percent(value)
	return Fmt.amount(value)


## "recursos insuficientes: …" → "Recursos insuficientes: …".
static func _sentence(text: String) -> String:
	if text == "":
		return ""
	return text.substr(0, 1).to_upper() + text.substr(1) + "."
