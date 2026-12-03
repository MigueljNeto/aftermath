class_name ResourceBar
extends PanelContainer
## Recursos na barra do topo: ícone, estoque, capacidade e saldo diário de cada recurso,
## com o detalhamento do saldo na dica (como drawResources do Go, internal/ui/ui.go),
## e as pessoas da base (sobreviventes e soldados).

var _session: GameSession
var _dirty: bool = false
var _amount_labels: Array[Label] = []
var _capacity_labels: Array[Label] = []
var _balance_labels: Array[Label] = []
var _boxes: Array[Control] = []
var _people: Label
var _soldiers: Label
var _people_box: Control
var _soldiers_box: Control

@onready var _row: HBoxContainer = $Row


func _ready() -> void:
	for kind: ResourceType.Kind in ResourceType.all():
		var amount := _value_label()
		var capacity := Label.new()
		capacity.theme_type_variation = &"SmallLabel"
		var balance := Label.new()
		balance.theme_type_variation = &"SmallLabel"
		var top := HBoxContainer.new()
		top.add_theme_constant_override(&"separation", 1)
		top.add_child(amount)
		top.add_child(capacity)
		capacity.size_flags_vertical = Control.SIZE_SHRINK_END
		var text := VBoxContainer.new()
		text.add_theme_constant_override(&"separation", -4)
		text.add_child(top)
		text.add_child(balance)
		var box := _chip(Icons.resource(kind), text)
		box.custom_minimum_size = Vector2(96, 0)
		_boxes.append(box)
		_amount_labels.append(amount)
		_capacity_labels.append(capacity)
		_balance_labels.append(balance)
	_row.add_child(VSeparator.new())
	_people = _value_label()
	_people_box = _chip(Icons.texture(&"people"), _people)
	_soldiers = _value_label()
	_soldiers_box = _chip(Icons.texture(&"soldier"), _soldiers)


func _value_label() -> Label:
	var label := Label.new()
	label.theme_type_variation = &"ValueLabel"
	return label


func _chip(icon: Texture2D, content: Control) -> Control:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_theme_constant_override(&"separation", 6)
	box.add_child(Icons.rect(icon))
	content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(content)
	for node: Node in content.find_children("*", "Control", true, false):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(box)
	return box


func setup(session: GameSession) -> void:
	_session = session
	session.changed.connect(func() -> void: _dirty = true)
	refresh()


func _process(_delta: float) -> void:
	if _dirty:
		refresh()


func refresh() -> void:
	_dirty = false
	if _session == null or _session.simulation == null:
		return
	var base: BaseState = _session.state().base
	var data: GameData = _session.data
	var capacity: float = BaseQueries.storage_capacity(base, data)
	var balance: DailyBalance = BaseQueries.daily_balance(base, data)
	var net: ResourceBag = balance.net()
	for kind: ResourceType.Kind in ResourceType.all():
		var stock: float = base.stock.amount(kind)
		_amount_labels[kind].text = Fmt.amount(stock)
		_capacity_labels[kind].text = "/" + Fmt.amount(capacity)
		_balance_labels[kind].text = "%s/dia" % Fmt.signed(net.amount(kind))
		_balance_labels[kind].add_theme_color_override(&"font_color", Fmt.sign_color(net.amount(kind)))
		_boxes[kind].tooltip_text = tooltip_for(kind, stock, capacity, balance)
	_people.text = str(base.population)
	_people_box.tooltip_text = "Sobreviventes: %d de %d no abrigo · ociosos: %d" % [base.population,
			BaseQueries.housing_capacity(base, data), WorkRules.idle(base, data)]
	var away: int = ExpeditionQueries.soldiers_away(_session.state())
	_soldiers.text = str(base.soldiers.size() + away)
	_soldiers_box.tooltip_text = "Soldados: %d na base, %d em expedição · quartel para %d" % [
			base.soldiers.size(), away, BaseQueries.soldier_capacity(base, data)]


## Estoque e capacidade como aparecem na barra ("120/500"), para testes.
func amount_text(kind: ResourceType.Kind) -> String:
	return _amount_labels[kind].text + _capacity_labels[kind].text


func balance_text(kind: ResourceType.Kind) -> String:
	return _balance_labels[kind].text


## Texto da dica: estoque, capacidade e o detalhamento do saldo diário.
static func tooltip_for(kind: ResourceType.Kind, stock: float, capacity: float, balance: DailyBalance) -> String:
	var lines: PackedStringArray = [
		"%s: %s de %s" % [ResourceType.display_name(kind), Fmt.amount(stock), Fmt.amount(capacity)],
		"Saldo diário: %s" % Fmt.signed(balance.net().amount(kind)),
		"  Produção: %s" % Fmt.signed(balance.production.amount(kind)),
		"  Manutenção das instalações: %s" % Fmt.signed(-balance.upkeep.amount(kind)),
		"  Consumo (pessoas, treino, oficina): %s" % Fmt.signed(-balance.consumption.amount(kind)),
	]
	return "\n".join(lines)
