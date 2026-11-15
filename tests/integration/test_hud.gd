extends GdUnitTestSuite
## Barra de recursos e feed de acontecimentos.

var _session: GameSession


func before_test() -> void:
	_session = auto_free(GameSession.new())
	_session.start_new_game(Fixtures.data(), 1)


func _instance(path: String) -> Node:
	var scene: PackedScene = load(path)
	var node: Node = auto_free(scene.instantiate())
	add_child(node)
	return node


func test_barra_mostra_estoque_capacidade_e_saldo() -> void:
	var bar: ResourceBar = _instance("res://scenes/ui/hud/resource_bar.tscn")
	bar.setup(_session)
	var texts: PackedStringArray = []
	for label: Node in bar.find_children("*", "Label", true, false):
		texts.append((label as Label).text)
	assert_array(Array(texts)).contains(["Alimentos", "120 / 500", "Munição", "80 / 500"])
	var food_net: float = BaseQueries.daily_balance(_session.state().base, _session.data).net().amount(ResourceType.Kind.FOOD)
	assert_array(Array(texts)).contains(["%s por dia" % Fmt.signed(food_net)])


func test_dica_detalha_o_saldo() -> void:
	var balance: DailyBalance = BaseQueries.daily_balance(_session.state().base, _session.data)
	var tip: String = ResourceBar.tooltip_for(ResourceType.Kind.FOOD, 120, 500, balance)
	assert_str(tip).contains("Alimentos: 120 de 500")
	assert_str(tip).contains("Manutenção das instalações: −2")
	assert_str(tip).contains("Produção: +4")


func test_feed_mostra_os_ultimos_acontecimentos() -> void:
	var feed: EventFeed = _instance("res://scenes/ui/hud/event_feed.tscn")
	feed.setup(_session)
	assert_array(Array(feed.lines())).is_empty()
	for i: int in 7:
		_session.state().events.add(8 + i, "evento %d" % i, false)
	feed.refresh()
	var lines: PackedStringArray = feed.lines()
	assert_int(lines.size()).is_equal(EventFeed.MAX_LINES)
	assert_str(lines[-1]).is_equal("Dia 1 14:00 · evento 6")


func test_formatacao() -> void:
	assert_str(Fmt.signed(-9.6)).is_equal("−9,6")
	assert_str(Fmt.signed(2.25)).is_equal("+2,2")
	assert_str(Fmt.signed(0.01)).is_equal("0")
	assert_str(Fmt.amount(120.9)).is_equal("120")
	assert_str(Fmt.cost(ResourceBag.of(0.5, 50, 0, 0, 10))).is_equal("0,5 alimentos, 50 materiais, 10 munição")
