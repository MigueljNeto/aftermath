class_name PartyLauncher
extends Control
## Saída do grupo do herói (ADR-063): quantos soldados vão (os mais eficazes da base) e
## o que vai na mochila, com o limite e o motivo da recusa vindos do comando.

signal launched

const WIDTH: float = 480.0
const SUPPLY_KINDS: Array[ResourceType.Kind] = [ResourceType.Kind.FOOD, ResourceType.Kind.AMMO,
		ResourceType.Kind.FUEL, ResourceType.Kind.MEDICINE, ResourceType.Kind.MATERIALS]
## Sugestão inicial da mochila: dias de sustento e munição extra para as batalhas.
const SUGGESTED_DAYS: float = 3.0
const BATTLE_AMMO: float = 10.0

var _session: GameSession
var _hero: StringName
var _title: Label
var _soldiers: SpinBox
var _soldiers_hint: Label
var _spins: Dictionary[int, SpinBox] = {}
var _load: Label
var _reason: Label
var _send: Button


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_theme_constant_override("separation", 10)
	_title = ModalFrame.label("", 18, Color.WHITE, false)
	ModalFrame.header(content, _title, close)
	content.add_child(SectionTitle.make("Soldados"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_soldiers = SpinBox.new()
	_soldiers.name = "SoldiersSpin"
	_soldiers.min_value = 0
	_soldiers.step = 1
	_soldiers.value_changed.connect(func(_v: float) -> void: _update())
	row.add_child(_soldiers)
	_soldiers_hint = ModalFrame.label("", 12, Fmt.COLOR_MUTED)
	_soldiers_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_soldiers_hint)
	content.add_child(row)
	content.add_child(SectionTitle.make("Mochila"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	for kind: ResourceType.Kind in SUPPLY_KINDS:
		grid.add_child(Icons.rect(Icons.resource(kind)))
		grid.add_child(ModalFrame.label(ResourceType.display_name(kind), 0, Color.WHITE, false))
		var spin := SpinBox.new()
		spin.min_value = 0
		spin.step = 1
		spin.value_changed.connect(func(_v: float) -> void: _update())
		grid.add_child(spin)
		_spins[kind] = spin
	content.add_child(grid)
	_load = ModalFrame.label("", 13)
	_load.name = "LoadLabel"
	content.add_child(_load)
	content.add_child(ModalFrame.label("Na cidade, clique com o botão direito para mover o grupo pelas ruas.", 12, Fmt.COLOR_MUTED))
	_reason = ModalFrame.label("", 12, Fmt.COLOR_BAD)
	content.add_child(_reason)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	var cancel := Button.new()
	cancel.text = "Cancelar"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(close)
	_send = Button.new()
	_send.name = "SendButton"
	_send.text = "Sair da base"
	_send.theme_type_variation = &"PrimaryButton"
	_send.focus_mode = Control.FOCUS_NONE
	_send.pressed.connect(func() -> void: send())
	buttons.add_child(cancel)
	buttons.add_child(_send)
	content.add_child(buttons)
	visible = false


func setup(session: GameSession) -> void:
	_session = session


func open(hero: StringName) -> void:
	var data: GameData = _session.data
	_hero = hero
	_title.text = "Sair com %s" % data.heroes[hero].display_name if hero != &"" else "Grupo de resgate"
	var available: int = _session.state().base.soldiers.size()
	_soldiers.max_value = mini(available, data.balance.party_max_soldiers)
	_soldiers.value = _soldiers.max_value
	_soldiers_hint.text = "Vão os mais eficazes da base (%d disponíveis, máximo %d)." % [available,
			data.balance.party_max_soldiers]
	var people: float = _soldiers.value + (1.0 if hero != &"" else 0.0)
	var b: BalanceConfig = data.balance
	var stock: ResourceBag = _session.state().base.stock
	var suggest: Dictionary[int, float] = {
		ResourceType.Kind.FOOD: b.soldier_upkeep.food * people * SUGGESTED_DAYS,
		ResourceType.Kind.AMMO: b.soldier_upkeep.ammo * people * SUGGESTED_DAYS + BATTLE_AMMO,
		ResourceType.Kind.FUEL: b.fuel_per_soldier_hour * people * 24.0 * SUGGESTED_DAYS}
	for kind: int in _spins:
		_spins[kind].max_value = floorf(stock.amount(kind as ResourceType.Kind))
		var wanted: float = suggest.get(kind, 0.0)
		_spins[kind].value = minf(ceilf(wanted), _spins[kind].max_value)
	visible = true
	_update()


func close() -> void:
	visible = false


## Envia; devolve "" ou o motivo da recusa.
func send() -> String:
	var reason: String = _session.apply(_command())
	if reason == "":
		close()
		launched.emit()
	return reason


func _command() -> LaunchPartyCommand:
	var b: BalanceConfig = _session.data.balance
	var soldiers: Array[SoldierState] = _session.state().base.soldiers.duplicate()
	soldiers.sort_custom(func(x: SoldierState, y: SoldierState) -> bool:
		return ExpeditionCombat.soldier_efficiency(x, true, b) > ExpeditionCombat.soldier_efficiency(y, true, b))
	var ids: Array[int] = []
	for s: SoldierState in soldiers.slice(0, int(_soldiers.value)):
		ids.append(s.id)
	var bag := ResourceBag.new()
	for kind: int in _spins:
		bag.set_amount(kind as ResourceType.Kind, _spins[kind].value)
	return LaunchPartyCommand.new(_hero, ids, bag)


func _update() -> void:
	if _session == null or not visible:
		return
	var cmd: LaunchPartyCommand = _command()
	var room: float = PartyRules.capacity(cmd.soldier_ids.size(), _session.data.balance)
	var used: float = PartyRules.load_of(cmd.supplies)
	_load.text = "Mochila: %d / %d" % [roundi(used), roundi(room)]
	_load.add_theme_color_override("font_color", Fmt.COLOR_BAD if used > room else Color.WHITE)
	var reason: String = _session.check(cmd)
	_reason.text = Fmt.sentence(reason) if reason != "" else ""
	_reason.visible = reason != ""
	_send.disabled = reason != ""
