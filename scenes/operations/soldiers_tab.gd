class_name SoldiersTab
extends VBoxContainer
## Aba Soldados: todos os soldados (na base e em expedições) com patente, missões,
## treino, equipamento, eficácia e onde estão; a ficha do selecionado; e a fila de
## recrutamento do quartel.

enum Column { SOLDIER, MISSIONS, TRAINING, EQUIPMENT, EFFICIENCY, PLACE }

## Últimas linhas do histórico mostradas na ficha.
const HISTORY_SHOWN: int = 8
const TITLES: Array[String] = ["Soldado", "Missões", "Treino", "Equipamento", "Eficácia", "Onde"]

const SIDE_WIDTH: float = 330.0

var _session: GameSession
var _count_card: StatCard
var _force_card: StatCard
var _queue_card: StatCard
var _training_card: StatCard
var _tree: Tree
var _recruits: Label
var _defense: Label
var _heroes: VBoxContainer
var _sheet_name: Label
var _sheet: Label
var _selected_id: int = -1


func _ready() -> void:
	name = "Soldados"
	add_theme_constant_override("separation", 10)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	add_child(cards)
	_count_card = StatCard.new("CountCard", &"soldier", "Soldados")
	_force_card = StatCard.new("ForceCard", &"objective", "Força da defesa")
	_queue_card = StatCard.new("QueueCard", &"people", "Lotes de recrutas")
	_training_card = StatCard.new("TrainingCard", &"clock", "Treino por dia")
	for c: StatCard in [_count_card, _force_card, _queue_card, _training_card]:
		cards.add_child(c)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	left.add_child(SectionTitle.make("Tropa"))
	_tree = Tree.new()
	_tree.name = "Table"
	_tree.columns = TITLES.size()
	_tree.column_titles_visible = true
	_tree.hide_root = true
	_tree.focus_mode = Control.FOCUS_NONE
	_tree.select_mode = Tree.SELECT_ROW
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for c: int in TITLES.size():
		_tree.set_column_title(c, TITLES[c])
		_tree.set_column_expand(c, c == Column.PLACE or c == Column.SOLDIER)
		_tree.set_column_custom_minimum_width(c, 220 if c == Column.SOLDIER else 92)
	_tree.item_selected.connect(_on_item_selected)
	left.add_child(_tree)
	var side_scroll := ScrollContainer.new()
	side_scroll.custom_minimum_size = Vector2(SIDE_WIDTH, 0)
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(side_scroll)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 6)
	side_scroll.add_child(side)
	side.add_child(SectionTitle.make("Ficha"))
	var sheet_card := PanelContainer.new()
	sheet_card.theme_type_variation = &"Card"
	var sheet_box := VBoxContainer.new()
	sheet_box.add_theme_constant_override("separation", 4)
	sheet_card.add_child(sheet_box)
	_sheet_name = _label(&"AccentLabel")
	_sheet_name.add_theme_font_override("font", UiTheme.bold())
	_sheet = _label(&"MutedLabel")
	sheet_box.add_child(_sheet_name)
	sheet_box.add_child(_sheet)
	side.add_child(sheet_card)
	_heroes = VBoxContainer.new()
	_heroes.name = "Heroes"
	_heroes.add_theme_constant_override("separation", 6)
	_defense = _label(&"")
	_recruits = _label(&"")
	for node: Control in [_gap(), SectionTitle.make("Heróis"), _heroes, _gap(), SectionTitle.make("Ameaças"), _defense, _gap(), SectionTitle.make("Recrutamento"), _recruits]:
		side.add_child(node)


func setup(session: GameSession) -> void:
	_session = session


## Todos os soldados com o lugar onde estão: [{soldier, place}], em ordem de número.
func rows() -> Array[Dictionary]:
	var state: GameState = _session.state()
	var out: Array[Dictionary] = []
	for s: SoldierState in state.base.soldiers:
		out.append({"soldier": s, "place": "Base"})
	for e: ExpeditionState in ExpeditionQueries.active(state):
		for s: SoldierState in e.members:
			out.append({"soldier": s, "place": ExpeditionText.title(e)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: SoldierState = a["soldier"]
		var sb: SoldierState = b["soldier"]
		return sa.id < sb.id)
	return out


func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	var state: GameState = _session.state()
	var data: GameData = _session.data
	var base: BaseState = state.base
	var all_rows: Array[Dictionary] = rows()
	if _selected_id < 0 and not all_rows.is_empty():
		var first: SoldierState = all_rows[0]["soldier"]
		_selected_id = first.id
	var away: int = all_rows.size() - base.soldiers.size()
	_count_card.set_value(str(all_rows.size()), "/ %d" % BaseQueries.soldier_capacity(base, data))
	_count_card.tooltip_text = "Na base: %d · em expedições: %d\nCapacidade do quartel: %d" % [
			base.soldiers.size(), away, BaseQueries.soldier_capacity(base, data)]
	var force: float = DefenseRules.force(state, data)
	var threat: int = roundi(DefenseRules.front_threat(state, data))
	_force_card.set_value(Fmt.decimal(force), "vs ≈ %d" % threat)
	var hero_bonus: float = HeroRules.troop_bonus(state, data)
	_force_card.tooltip_text = ("Força: soma da eficácia dos soldados na base, com as ordens de defesa e a noite.\n" +
			"Infectados na faixa de fronteira da base agora: ≈ %d.") % threat + \
			("\nHeróis: +%d%% de eficácia para cada soldado na base." % roundi(hero_bonus * 100.0) if hero_bonus > 0.0 else "")
	_queue_card.set_value(str(base.recruit_queue.size()), "/ %d" % BaseQueries.max_recruit_queue(base))
	_queue_card.tooltip_text = "Lotes de recrutas em formação no quartel. Recrute pelo painel do Quartel, na base."
	var training: int = BaseQueries.soldiers_in_training(base)
	if base.training_halted:
		_training_card.set_value("parado", "", Palette.BAD)
	else:
		_training_card.set_value("+" + Fmt.percent(BaseQueries.training_rate(base, data)),
				"· %d soldados" % training)
	_training_card.tooltip_text = "Na base, o quartel treina os soldados e a oficina equipa os menos equipados primeiro." + \
			("\nTreinamento suspenso: falta munição." if base.training_halted else "")
	_tree.clear()
	var root: TreeItem = _tree.create_item()
	var b: BalanceConfig = data.balance
	for row: Dictionary in all_rows:
		var s: SoldierState = row["soldier"]
		var place: String = row["place"]
		var bonus: float = hero_bonus if place == "Base" else 0.0
		var item: TreeItem = _tree.create_item(root)
		item.set_text(Column.SOLDIER, RankRules.label(s, b))
		item.set_metadata(Column.SOLDIER, s.id)
		item.set_text(Column.MISSIONS, str(s.missions))
		item.set_text(Column.TRAINING, Fmt.percent(s.training))
		item.set_text(Column.EQUIPMENT, Fmt.percent(s.equipment))
		item.set_text(Column.EFFICIENCY, _two(ExpeditionCombat.soldier_efficiency(s, true, b, bonus)))
		item.set_tooltip_text(Column.EFFICIENCY, efficiency_tip(s, b, bonus))
		if bonus > 0.0:
			item.set_custom_color(Column.EFFICIENCY, Palette.GOOD)
		item.set_text(Column.PLACE, place)
		if place != "Base":
			item.set_custom_color(Column.PLACE, Palette.AMBER)
		if s.id == _selected_id:
			item.select(Column.SOLDIER)
	_show_sheet()
	_fill_heroes(state, data)
	_recruits.text = "\n".join(recruit_lines())
	_defense.text = "\n".join(defense_lines())


## Dica da eficácia de um soldado com a conta feita (`hero_bonus` só para quem está na base).
static func efficiency_tip(s: SoldierState, b: BalanceConfig, hero_bonus: float = 0.0) -> String:
	var mult: String = "patente" if hero_bonus <= 0.0 else "(patente + heróis)"
	var value: String = _two(RankRules.multiplier(s, b)) if hero_bonus <= 0.0 else \
			"(%s + %s)" % [_two(RankRules.multiplier(s, b)), _two(hero_bonus)]
	return "Eficácia = (0,4 + 0,6 × treino) × (0,85 + 0,35 × equipamento) × %s\n" % mult + \
			"= (0,4 + 0,6 × %s) × (0,85 + 0,35 × %s) × %s = %s\nCom munição; sem ela, cai para %s%%." % [
			_two(s.training), _two(s.equipment), value,
			_two(ExpeditionCombat.soldier_efficiency(s, true, b, hero_bonus)), roundi(b.no_ammo_efficiency * 100.0)]


## Um cartão por herói na base: nome, elo na cor do elo, categoria e bônus.
func _fill_heroes(state: GameState, data: GameData) -> void:
	for child: Node in _heroes.get_children():
		_heroes.remove_child(child)
		child.queue_free()
	var list: Array[HeroDefinition] = HeroRules.at_base(state, data)
	if list.is_empty():
		_heroes.add_child(_label(&"MutedLabel"))
		var empty: Label = _heroes.get_child(0)
		empty.text = "Nenhum herói na base."
		return
	for def: HeroDefinition in list:
		_heroes.add_child(hero_card(def, data.balance))


static func hero_card(def: HeroDefinition, b: BalanceConfig) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Hero_%s" % def.id
	card.theme_type_variation = &"Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	var title := Label.new()
	title.text = def.display_name
	title.theme_type_variation = &"AccentLabel"
	title.add_theme_font_override("font", UiTheme.bold())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var tier := Label.new()
	tier.name = "Tier"
	tier.text = def.tier_name().to_upper()
	tier.add_theme_color_override("font_color", Palette.HERO_TIERS[def.tier])
	tier.add_theme_font_override("font", UiTheme.bold())
	head.add_child(tier)
	var kind := Label.new()
	kind.theme_type_variation = &"MutedLabel"
	kind.text = "Categoria soldado" if def.soldier else "Civil"
	box.add_child(kind)
	var effect := Label.new()
	effect.name = "Effect"
	effect.text = HeroRules.effect_text(def, b)
	effect.add_theme_color_override("font_color", Palette.GOOD)
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(effect)
	return card


static func _two(v: float) -> String:
	return ("%.2f" % v).replace(".", ",")


func _label(variation: StringName) -> Label:
	var l := Label.new()
	if variation != &"":
		l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _gap() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 4)
	return c


## Linhas da defesa da base: força, ameaça, hordas e munição.
func defense_lines() -> PackedStringArray:
	var state: GameState = _session.state()
	var data: GameData = _session.data
	var lines: PackedStringArray = []
	var attacking: Array[HordeState] = HordeRules.attacking(state)
	for h: HordeState in state.hordes:
		if h.phase == HordeState.Phase.ATTACKING:
			lines.append("Horda de ~%d atacando %s%s Desiste em ≈ %d h." % [int(h.count / 10.0) * 10,
					HordeRules.target_name(h, data), "!" if h.targets_base() else ".",
					maxi(0, data.balance.horde_attack_hours - h.hours)])
		elif h.phase == HordeState.Phase.FORMING:
			lines.append("Horda se reunindo em %s: %d%% (≈ %d ao partir); contra %s, chega em ≈ %d h" % [
					data.world.region(h.origin_region).display_name,
					roundi(HordeRules.gathering_progress(h, data) * 100.0), int(h.target / 10.0) * 10,
					HordeRules.target_name(h, data), ceili(HordeRules.hours_to_base(h, data))])
		else:
			lines.append("Horda de ~%d de %s contra %s: chega em ≈ %d h" % [int(h.count / 10.0) * 10,
					data.world.region(h.origin_region).display_name, HordeRules.target_name(h, data),
					ceili(HordeRules.hours_to_base(h, data))])
	if attacking.is_empty() and state.hordes.is_empty():
		lines.append("Nenhuma horda a caminho.")
	if not RebelRules.is_awake(state):
		lines.append("Rebeldes: ainda não fizeram contato.")
	elif state.raids.is_empty() and state.hour < state.raid_rest_until:
		lines.append("Rebeldes: sem incursão por ≈ %d dia(s)." % ceili((state.raid_rest_until - state.hour) / 24.0))
	for r: RaidState in state.raids:
		match r.phase:
			RaidState.Phase.MARCHING:
				lines.append("Incursão rebelde com %d soldados: chega em ≈ %d h" % [r.soldiers,
						ceili(RebelRules.hours_to_arrive(r, data))])
			RaidState.Phase.ATTACKING:
				lines.append("Incursão rebelde com %d soldados atacando a base!" % r.soldiers)
			RaidState.Phase.RETURNING:
				lines.append("Incursão rebelde recuando com %d soldados." % r.soldiers)
	if state.base.stock.amount(ResourceType.Kind.AMMO) <= 0.0:
		lines.append("Sem munição: a defesa luta com 30% da eficácia.")
	return lines


## Linhas do recrutamento: lotes na fila do quartel.
func recruit_lines() -> PackedStringArray:
	var base: BaseState = _session.state().base
	var lines: PackedStringArray = []
	if base.recruit_queue.is_empty():
		lines.append("Nenhum lote em formação. Recrute pelo painel do Quartel, na base.")
		return lines
	for i: int in base.recruit_queue.size():
		var o: RecruitOrder = base.recruit_queue[i]
		if i == 0:
			lines.append("Lote %d: %d recruta(s) · prontos em %d h" % [i + 1, o.soldiers, o.hours_left])
		else:
			lines.append("Lote %d: %d recruta(s) · na fila" % [i + 1, o.soldiers])
	return lines


func _on_item_selected() -> void:
	var item: TreeItem = _tree.get_selected()
	var id_value: Variant = item.get_metadata(Column.SOLDIER) if item != null else -1
	_selected_id = id_value if id_value is int else -1
	_show_sheet()


func _show_sheet() -> void:
	var lines: PackedStringArray = sheet_lines(_selected_id)
	var has: bool = lines.size() > 1
	_sheet_name.text = lines[0] if has else ""
	_sheet_name.visible = has
	_sheet.text = "\n".join(lines.slice(1)) if has else lines[0]


## Ficha de um soldado: patente, missões até o próximo posto e histórico.
func sheet_lines(soldier_id: int) -> PackedStringArray:
	var b: BalanceConfig = _session.data.balance
	for row: Dictionary in rows():
		var s: SoldierState = row["soldier"]
		if s.id != soldier_id:
			continue
		var lines: PackedStringArray = [RankRules.label(s, b)]
		var next: int = RankRules.missions_to_next(s, b)
		var bonus: String = "bônus de patente +%d%%" % roundi((RankRules.multiplier(s, b) - 1.0) * 100.0)
		var hero_bonus: float = HeroRules.troop_bonus(_session.state(), _session.data)
		if hero_bonus > 0.0 and row["place"] == "Base":
			bonus += " · heróis +%d%%" % roundi(hero_bonus * 100.0)
		if next > 0:
			lines.append("Missões: %d · faltam %d para %s · %s" % [s.missions, next,
					RankRules.TITLES[RankRules.rank(s, b) + 1], bonus])
		else:
			lines.append("Missões: %d · posto mais alto · %s" % [s.missions, bonus])
		if s.history.is_empty():
			lines.append("Sem expedições concluídas.")
		else:
			var start: int = maxi(0, s.history.size() - HISTORY_SHOWN)
			lines.append_array(s.history.slice(start))
		return lines
	return ["Selecione um soldado para ver a ficha."]


func table() -> Tree:
	return _tree
