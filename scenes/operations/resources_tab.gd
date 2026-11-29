class_name ResourcesTab
extends VBoxContainer
## Aba Recursos: estoque, capacidade do armazém e saldo diário de cada recurso,
## separado em produção, manutenção e consumo (BaseQueries.daily_balance), mais a
## população.

enum Column { RESOURCE, STOCK, PRODUCTION, UPKEEP, CONSUMPTION, NET, EMPTY }

const TITLES: Array[String] = ["Recurso", "Estoque", "Produção/dia", "Manutenção/dia", "Consumo/dia",
		"Saldo/dia", "Acaba em"]

## Dicas das colunas da tabela (o que entra em cada parcela do saldo).
const TIPS: Array[String] = ["", "Estoque atual / capacidade do armazém",
		"Posto e instalações produtoras, pelas vagas ocupadas", "Manutenção das instalações",
		"Sobreviventes, soldados na base, treinamento e oficina",
		"Produção − manutenção − consumo. Expedições levam os próprios suprimentos e não entram no saldo.",
		"Com o saldo de hoje"]

var _session: GameSession
var _storage_card: StatCard
var _people_card: StatCard
var _contagion_card: StatCard
var _idle_card: StatCard
var _tree: Tree
var _post: WorkControl
var _fronts: Label
var _fronts_card: PanelContainer


func _ready() -> void:
	name = "Recursos"
	add_theme_constant_override("separation", 10)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	add_child(cards)
	_storage_card = StatCard.new("StorageCard", &"build", "Armazém, por recurso")
	_people_card = StatCard.new("PeopleCard", &"people", "Sobreviventes no abrigo")
	_contagion_card = StatCard.new("ContagionCard", &"medicine", "Contágio")
	_idle_card = StatCard.new("IdleCard", &"info", "Civis ociosos")
	for c: StatCard in [_storage_card, _people_card, _contagion_card, _idle_card]:
		cards.add_child(c)
	add_child(SectionTitle.make("Estoque e saldo diário"))
	_tree = Tree.new()
	_tree.name = "Table"
	_tree.columns = TITLES.size()
	_tree.column_titles_visible = true
	_tree.hide_root = true
	_tree.focus_mode = Control.FOCUS_NONE
	_tree.select_mode = Tree.SELECT_ROW
	_tree.custom_minimum_size = Vector2(0, 214)
	for c: int in TITLES.size():
		_tree.set_column_title(c, TITLES[c])
		_tree.set_column_expand(c, true)
	_tree.set_column_custom_minimum_width(Column.RESOURCE, 170)
	add_child(_tree)
	add_child(SectionTitle.make("Trabalho"))
	var work := HBoxContainer.new()
	work.add_theme_constant_override("separation", 10)
	add_child(work)
	var post_card := PanelContainer.new()
	post_card.theme_type_variation = &"Card"
	post_card.custom_minimum_size = Vector2(380, 0)
	var post_box := VBoxContainer.new()
	post_box.add_theme_constant_override("separation", 4)
	post_card.add_child(post_box)
	var post_title := Label.new()
	post_title.theme_type_variation = &"AccentLabel"
	post_title.add_theme_font_override("font", UiTheme.bold())
	post_title.text = WorkRules.NAMES[WorkRules.POST]
	post_box.add_child(post_title)
	_post = WorkControl.new()
	_post.name = "Work_post"
	post_box.add_child(_post)
	work.add_child(post_card)
	_fronts_card = PanelContainer.new()
	_fronts_card.theme_type_variation = &"Card"
	_fronts_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fronts = Label.new()
	_fronts.name = "Fronts"
	_fronts.theme_type_variation = &"MutedLabel"
	_fronts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fronts.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_fronts_card.add_child(_fronts)
	work.add_child(_fronts_card)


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
	var housing: int = BaseQueries.housing_capacity(base, data)
	_storage_card.set_value(Fmt.amount(capacity))
	_storage_card.tooltip_text = "Cada recurso guarda até %s; o que passa disso se perde." % Fmt.amount(capacity)
	_people_card.set_value(str(base.population), "/ %d" % housing)
	_people_card.tooltip_text = "Sobreviventes na base / vagas do abrigo."
	_contagion_card.set_value("≈ " + Fmt.decimal(cases), "casos/dia", Palette.WARN if cases > 0.05 else Palette.TEXT_BRIGHT)
	_contagion_card.tooltip_text = "Tratar os casos gasta ≈ %s medicamentos por dia, fora do saldo da tabela." % \
			Fmt.decimal(cases * data.balance.medicine_per_case)
	var idle: int = WorkRules.idle(base, data)
	_idle_card.set_value(str(idle), "de %d" % base.population)
	_idle_card.tooltip_text = "As vagas se preenchem na ordem Posto, Horta, Oficina, Pesquisa.\n" + \
			"As baixas saem primeiro dos ociosos."
	_post.setup(_session, WorkRules.POST)
	_fronts.text = "\n".join(front_lines())
	_tree.clear()
	var root: TreeItem = _tree.create_item()
	for kind: ResourceType.Kind in ResourceType.all():
		var stock: float = base.stock.amount(kind)
		var item: TreeItem = _tree.create_item(root)
		item.set_text(Column.RESOURCE, ResourceType.display_name(kind))
		item.set_icon(Column.RESOURCE, Icons.resource(kind))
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
		for c: int in TITLES.size():
			if TIPS[c] != "":
				item.set_tooltip_text(c, TIPS[c])


## Resumo das frentes das instalações (o ajuste fica no painel de cada uma).
func front_lines() -> PackedStringArray:
	var data: GameData = _session.data
	var base: BaseState = _session.state().base
	var lines: PackedStringArray = []
	for front: StringName in WorkRules.FRONTS:
		if front == WorkRules.POST or WorkRules.slots(base, data, front) <= 0:
			continue
		lines.append("%s: %d / %d%s" % [WorkRules.NAMES[front], WorkRules.workers(base, data, front),
				WorkRules.capacity(base, data, front), " · turno noturno" if front in base.night_shifts else ""])
	if lines.is_empty():
		return ["Horta, Oficina e Centro de pesquisa abrem vagas quando estiverem operantes."]
	lines.append("Ajuste no painel de cada instalação, na base.")
	return lines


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
	return "Sobreviventes: %s de %s · Contágio: %s" % [_people_card.value_text().get_slice(" ", 0),
			str(BaseQueries.housing_capacity(_session.state().base, _session.data)), _contagion_card.value_text()]
