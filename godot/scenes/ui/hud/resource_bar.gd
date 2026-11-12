class_name ResourceBar
extends PanelContainer
## Barra de recursos: estoque, capacidade e saldo diário de cada recurso, com o
## detalhamento do saldo na dica (como drawResources do Go, internal/ui/ui.go).

var _session: GameSession
var _dirty: bool = false
var _amount_labels: Array[Label] = []
var _balance_labels: Array[Label] = []
var _boxes: Array[Control] = []

@onready var _row: HBoxContainer = $Row


func _ready() -> void:
	for kind: ResourceType.Kind in ResourceType.all():
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(118, 0)
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		box.add_theme_constant_override(&"separation", 0)
		var title := Label.new()
		title.text = ResourceType.display_name(kind)
		title.add_theme_font_size_override(&"font_size", 11)
		title.add_theme_color_override(&"font_color", Fmt.COLOR_MUTED)
		var amount := Label.new()
		var balance := Label.new()
		balance.add_theme_font_size_override(&"font_size", 11)
		for label: Label in [title, amount, balance]:
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(label)
		_row.add_child(box)
		_boxes.append(box)
		_amount_labels.append(amount)
		_balance_labels.append(balance)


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
	var capacity: float = BaseQueries.storage_capacity(base, _session.data)
	var balance: DailyBalance = BaseQueries.daily_balance(base, _session.data)
	var net: ResourceBag = balance.net()
	for kind: ResourceType.Kind in ResourceType.all():
		var stock: float = base.stock.amount(kind)
		_amount_labels[kind].text = "%s / %s" % [Fmt.amount(stock), Fmt.amount(capacity)]
		_balance_labels[kind].text = "%s por dia" % Fmt.signed(net.amount(kind))
		_balance_labels[kind].add_theme_color_override(&"font_color", Fmt.sign_color(net.amount(kind)))
		_boxes[kind].tooltip_text = tooltip_for(kind, stock, capacity, balance)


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
