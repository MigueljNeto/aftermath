class_name PostDialog
extends Control
## Ocupar o local limpo ou trocar soldados e recursos entre o grupo do herói e o posto
## (ADR-066). Cada campo é o que deve ficar no posto: o que passar do atual sai do grupo,
## o que faltar volta para o grupo. Ficam no posto os soldados menos eficazes do grupo e
## voltam os mais eficazes da guarnição.

signal done

const WIDTH: float = 480.0
const KINDS: Array[ResourceType.Kind] = [ResourceType.Kind.FOOD, ResourceType.Kind.AMMO, ResourceType.Kind.FUEL,
		ResourceType.Kind.MEDICINE, ResourceType.Kind.MATERIALS]

var _session: GameSession
var _location: StringName
var _title: Label
var _soldiers: SpinBox
var _soldiers_hint: Label
var _spins: Dictionary[int, SpinBox] = {}
var _summary: Label
var _reason: Label
var _send: Button


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_theme_constant_override("separation", 10)
	_title = ModalFrame.label("", 18, Color.WHITE, false)
	ModalFrame.header(content, _title, close)
	content.add_child(SectionTitle.make("Guarnição"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_soldiers = SpinBox.new()
	_soldiers.name = "GarrisonSpin"
	_soldiers.step = 1
	_soldiers.value_changed.connect(func(_v: float) -> void: _update())
	row.add_child(_soldiers)
	_soldiers_hint = ModalFrame.label("", 12, Fmt.COLOR_MUTED)
	_soldiers_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_soldiers_hint)
	content.add_child(row)
	content.add_child(SectionTitle.make("Estoque do posto"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	for kind: ResourceType.Kind in KINDS:
		grid.add_child(Icons.rect(Icons.resource(kind)))
		grid.add_child(ModalFrame.label(ResourceType.display_name(kind), 0, Color.WHITE, false))
		var spin := SpinBox.new()
		spin.step = 1
		spin.value_changed.connect(func(_v: float) -> void: _update())
		grid.add_child(spin)
		_spins[kind] = spin
	content.add_child(grid)
	_summary = ModalFrame.label("", 12, Fmt.COLOR_MUTED)
	content.add_child(_summary)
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
	_send.theme_type_variation = &"PrimaryButton"
	_send.focus_mode = Control.FOCUS_NONE
	_send.pressed.connect(func() -> void: send())
	buttons.add_child(cancel)
	buttons.add_child(_send)
	content.add_child(buttons)
	visible = false


func setup(session: GameSession) -> void:
	_session = session


func open(location_id: StringName) -> void:
	var state: GameState = _session.state()
	var data: GameData = _session.data
	var party: PartyState = state.party
	if party == null:
		return
	_location = location_id
	var post: PostState = PostRules.post_at(state, location_id)
	var name: String = data.world.location(location_id).display_name
	var garrison: int = post.garrison.size() if post != null else 0
	_title.text = ("Posto: %s" % name) if post != null else ("Ocupar %s" % name)
	_send.text = "Confirmar" if post != null else "Ocupar"
	_soldiers.min_value = 0 if post != null else data.balance.post_min_garrison
	_soldiers.max_value = garrison + party.members.size()
	_soldiers.value = maxf(garrison, _soldiers.min_value)
	_soldiers_hint.text = "Mínimo %d (0 abandona o posto). Ficam os menos eficazes do grupo." % data.balance.post_min_garrison \
			if post != null else "Mínimo %d. Ficam os menos eficazes do grupo." % data.balance.post_min_garrison
	for kind: int in _spins:
		var here: float = post.stock.amount(kind as ResourceType.Kind) if post != null else 0.0
		_spins[kind].min_value = 0
		_spins[kind].max_value = floorf(here + party.supplies.amount(kind as ResourceType.Kind))
		_spins[kind].value = floorf(here)
	visible = true
	_update()


func close() -> void:
	visible = false


func send() -> String:
	var reason: String = _session.apply(_command())
	if reason == "":
		close()
		done.emit()
	return reason


func _command() -> Command:
	var state: GameState = _session.state()
	var b: BalanceConfig = _session.data.balance
	var party: PartyState = state.party
	var post: PostState = PostRules.post_at(state, _location)
	var garrison: Array[SoldierState] = post.garrison.duplicate() if post != null else []
	var members: Array[SoldierState] = party.members.duplicate()
	var by_eff := func(x: SoldierState, y: SoldierState) -> bool:
		return ExpeditionCombat.soldier_efficiency(x, true, b) < ExpeditionCombat.soldier_efficiency(y, true, b)
	members.sort_custom(by_eff)
	garrison.sort_custom(by_eff)
	garrison.reverse()
	var target: int = int(_soldiers.value)
	var to_post: Array[int] = []
	var to_party: Array[int] = []
	for s: SoldierState in members.slice(0, maxi(0, target - garrison.size())):
		to_post.append(s.id)
	for s: SoldierState in garrison.slice(0, maxi(0, garrison.size() - target)):
		to_party.append(s.id)
	var bag_in := ResourceBag.new()
	var bag_out := ResourceBag.new()
	for kind: int in _spins:
		var k: ResourceType.Kind = kind as ResourceType.Kind
		var here: float = post.stock.amount(k) if post != null else 0.0
		var want: float = _spins[kind].value
		if want > here:
			bag_in.set_amount(k, minf(want - here, party.supplies.amount(k)))
		elif want < floorf(here):
			bag_out.set_amount(k, here - want)
	if post == null:
		return OccupyLocationCommand.new(_location, to_post, bag_in)
	return TransferPostCommand.new(_location, to_post, to_party, bag_in, bag_out)


func _update() -> void:
	if _session == null or not visible:
		return
	var cmd: Command = _command()
	var party: PartyState = _session.state().party
	var moved: int = 0
	var load: float = PartyRules.load_of(party.supplies)
	if cmd is OccupyLocationCommand:
		var occ: OccupyLocationCommand = cmd
		moved = -occ.soldier_ids.size()
		load -= PartyRules.load_of(occ.supplies)
	else:
		var tr: TransferPostCommand = cmd
		moved = tr.to_party.size() - tr.to_post.size()
		load += PartyRules.load_of(tr.bag_to_party) - PartyRules.load_of(tr.bag_to_post)
	var soldiers: int = party.members.size() + moved
	_summary.text = "O grupo fica com %d soldados e mochila %d / %d." % [soldiers, roundi(load),
			roundi(PartyRules.capacity(soldiers, _session.data.balance))]
	var reason: String = _session.check(cmd)
	_reason.text = Fmt.sentence(reason) if reason != "" else ""
	_reason.visible = reason != ""
	_send.disabled = reason != ""
