class_name ResourcesTab
extends VBoxContainer
## Aba Recursos: estoque, capacidade do armazém e saldo diário de cada recurso,
## separado em produção, manutenção e consumo (BaseQueries.daily_balance), mais a
## população.

enum Column { RESOURCE, STOCK, PRODUCTION, UPKEEP, CONSUMPTION, NET, EMPTY }

const TITLES: Array[String] = ["Recurso", "Estoque", "Produção/dia", "Manutenção/dia", "Consumo/dia",
		"Saldo/dia", "Acaba em"]

var _session: GameSession
var _summary: Label
var _tree: Tree


func _ready() -> void:
	name = "Recursos"
	add_theme_constant_override("separation", 8)
	_summary = ModalFrame.label("")
	_tree = Tree.new()
	_tree.name = "Table"
	_tree.columns = TITLES.size()
	_tree.column_titles_visible = true
	_tree.hide_root = true
	_tree.focus_mode = Control.FOCUS_NONE
	_tree.select_mode = Tree.SELECT_ROW
	_tree.custom_minimum_size = Vector2(0, 200)
	for c: int in TITLES.size():
		_tree.set_column_title(c, TITLES[c])
		_tree.set_column_expand(c, true)
	var hint := ModalFrame.label("Produção: posto e instalações produtoras. Manutenção: instalações. " +
			"Consumo: sobreviventes, soldados na base, treinamento e oficina. " +
			"Expedições levam os próprios suprimentos e não entram no saldo.", 12, Fmt.COLOR_MUTED)
	for node: Control in [_summary, _tree, hint]:
		add_child(node)


func setup(session: GameSession) -> void:
	_session = session


func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	var data: GameData = _session.data
	var base: BaseState = _session.state().base
	var capacity: float = BaseQueries.storage_capacity(base, data)
	var balance: DailyBalance = BaseQueries.daily_balance(base, data)
	var net: ResourceBag = balance.net()
	var cases: float = InfectionRules.contagion_per_day(_session.state(), data)
	_summary.text = "Armazém: até %s de cada recurso · Sobreviventes: %d de %d no abrigo\nContágio: ≈ %s caso(s) por dia (%s medicamentos, fora do saldo)" % [
			Fmt.amount(capacity), base.population, BaseQueries.housing_capacity(base, data),
			Fmt.decimal(cases), Fmt.decimal(cases * data.balance.medicine_per_case)]
	_tree.clear()
	var root: TreeItem = _tree.create_item()
	for kind: ResourceType.Kind in ResourceType.all():
		var stock: float = base.stock.amount(kind)
		var item: TreeItem = _tree.create_item(root)
		item.set_text(Column.RESOURCE, ResourceType.display_name(kind))
		item.set_text(Column.STOCK, "%s / %s" % [Fmt.amount(stock), Fmt.amount(capacity)])
		item.set_text(Column.PRODUCTION, Fmt.signed(balance.production.amount(kind)))
		item.set_text(Column.UPKEEP, Fmt.signed(-balance.upkeep.amount(kind)))
		item.set_text(Column.CONSUMPTION, Fmt.signed(-balance.consumption.amount(kind)))
		var v: float = net.amount(kind)
		item.set_text(Column.NET, Fmt.signed(v))
		item.set_custom_color(Column.NET, Fmt.sign_color(v))
		item.set_text(Column.EMPTY, days_left(stock, v))
		if v < -0.05:
			item.set_custom_color(Column.EMPTY, Fmt.COLOR_BAD)


## Em quanto tempo o estoque acaba com o saldo atual ("—" se não diminui).
static func days_left(stock: float, net_per_day: float) -> String:
	if net_per_day > -0.05:
		return "—"
	var days: float = stock / -net_per_day
	return "menos de 1 dia" if days < 1.0 else "≈ %d dias" % floori(days)


## Textos de uma linha da tabela (para testes).
func row_texts(kind: ResourceType.Kind) -> PackedStringArray:
	var item: TreeItem = _tree.get_root().get_child(kind)
	var out: PackedStringArray = []
	for c: int in TITLES.size():
		out.append(item.get_text(c))
	return out


func summary_text() -> String:
	return _summary.text
