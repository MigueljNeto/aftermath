class_name FacilityPanel
extends PanelContainer
## Painel da instalação selecionada: nível, efeitos (atual → próximo), situação,
## melhoria/restauração e ações próprias (recrutar no quartel). Os botões ficam
## desabilitados com o motivo vindo de `Command.validate` (ADR-008/024).
## Equivale à janela de instalação do Go (internal/ui/facility.go).

## O jogador fechou o painel.
signal closed

var facility_id: StringName = &""
var _session: GameSession
var _dirty: bool = false

@onready var _title: Label = %Title
@onready var _close_button: Button = %CloseButton
@onready var _level: Label = %LevelLabel
@onready var _description: Label = %Description
@onready var _build_box: Control = %BuildBox
@onready var _build_label: Label = %BuildLabel
@onready var _build_bar: ProgressBar = %BuildBar
@onready var _effects: Label = %EffectsLabel
@onready var _details: Label = %DetailsLabel
@onready var _warning: Label = %WarningLabel
@onready var _recruit_box: Control = %RecruitBox
@onready var _recruit_button: Button = %RecruitButton
@onready var _recruit_reason: Label = %RecruitReason
@onready var _cost: Label = %CostLabel
@onready var _upgrade_button: Button = %UpgradeButton
@onready var _upgrade_reason: Label = %UpgradeReason


func _ready() -> void:
	visible = false
	_close_button.pressed.connect(func() -> void:
		show_facility(&"")
		closed.emit())
	_upgrade_button.pressed.connect(func() -> void: _run(UpgradeFacilityCommand.new(facility_id)))
	_recruit_button.pressed.connect(func() -> void: _run(RecruitCommand.new()))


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
	_refresh_construction(f)
	_effects.text = effects_text(def, f.level)
	_refresh_details(base, data, f)
	_refresh_upgrade(base, data, f, def)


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
			lines.append("Sobreviventes: %d de %d" % [base.population, capacity])
			if base.population >= capacity:
				lines.append("Abrigo lotado: ninguém novo chega.")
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
			lines.append("Saldo de alimentos da base: %s por dia" % Fmt.signed(food_net))
	_details.text = "\n".join(lines)
	_details.visible = not lines.is_empty()
	_warning.text = warning
	_warning.visible = warning != ""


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
	_cost.visible = not at_max
	if not at_max:
		var upkeep_after: ResourceBag = def.upkeep(f.level + 1)
		_cost.text = "Custo: %s · %d h de obra\nManutenção depois: %s por dia" % [
				Fmt.cost(def.upgrade_cost(f.level)), def.build_hours(f.level, data.balance), Fmt.cost(upkeep_after)]
	_upgrade_button.text = "Restaurar" if f.level == 0 else ("Nível máximo" if at_max \
			else "Melhorar para o nível %d" % (f.level + 1))
	var reason: String = _session.check(UpgradeFacilityCommand.new(facility_id))
	_upgrade_button.disabled = reason != ""
	_upgrade_reason.text = _sentence(reason)
	_upgrade_reason.visible = reason != "" and not at_max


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
