class_name SoldiersTab
extends VBoxContainer
## Aba Soldados: todos os soldados (na base e em expedições) com treino,
## equipamento, eficácia e onde estão, mais a fila de recrutamento do quartel.

enum Column { SOLDIER, TRAINING, EQUIPMENT, EFFICIENCY, PLACE }

const TITLES: Array[String] = ["Soldado", "Treino", "Equipamento", "Eficácia", "Onde"]

var _session: GameSession
var _summary: Label
var _tree: Tree
var _recruits: Label
var _defense: Label


func _ready() -> void:
	name = "Soldados"
	add_theme_constant_override("separation", 8)
	_summary = ModalFrame.label("")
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
		_tree.set_column_expand(c, c == Column.PLACE)
		_tree.set_column_custom_minimum_width(c, 130)
	var hint := ModalFrame.label("Eficácia = (0,4 + 0,6 × treino) × (0,85 + 0,35 × equipamento), com munição. " +
			"Na base, o quartel treina e a oficina equipa os menos equipados primeiro.", 12, Fmt.COLOR_MUTED)
	_recruits = ModalFrame.label("")
	_defense = ModalFrame.label("")
	for node: Control in [_summary, _defense, _tree, hint, HSeparator.new(), ModalFrame.label("Recrutamento", 15, Color.WHITE, false), _recruits]:
		add_child(node)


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
	var data: GameData = _session.data
	var base: BaseState = _session.state().base
	var all_rows: Array[Dictionary] = rows()
	var away: int = all_rows.size() - base.soldiers.size()
	_summary.text = "Soldados: %d (na base %d · em expedições %d) · capacidade do quartel %d" % [
			all_rows.size(), base.soldiers.size(), away, BaseQueries.soldier_capacity(base, data)]
	_tree.clear()
	var root: TreeItem = _tree.create_item()
	for row: Dictionary in all_rows:
		var s: SoldierState = row["soldier"]
		var place: String = row["place"]
		var item: TreeItem = _tree.create_item(root)
		item.set_text(Column.SOLDIER, "Soldado %d" % s.id)
		item.set_text(Column.TRAINING, Fmt.percent(s.training))
		item.set_text(Column.EQUIPMENT, Fmt.percent(s.equipment))
		item.set_text(Column.EFFICIENCY, ("%.2f" % ExpeditionCombat.efficiency(s.training, s.equipment, true,
				data.balance)).replace(".", ","))
		item.set_text(Column.PLACE, place)
		if place != "Base":
			item.set_custom_color(Column.PLACE, Palette.AMBER)
	_recruits.text = "\n".join(recruit_lines())
	_defense.text = "\n".join(defense_lines())


## Linhas da defesa da base: força, ameaça, hordas e munição.
func defense_lines() -> PackedStringArray:
	var state: GameState = _session.state()
	var data: GameData = _session.data
	var lines: PackedStringArray = []
	var attacking: Array[HordeState] = HordeRules.attacking(state)
	lines.append("Defesa da base: força %s · infectados na fronteira ≈ %d" % [
			Fmt.decimal(DefenseRules.force(state, data)), roundi(DefenseRules.front_threat(state, data))])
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


## Linhas do recrutamento: fila do quartel, treinamento e avisos.
func recruit_lines() -> PackedStringArray:
	var data: GameData = _session.data
	var base: BaseState = _session.state().base
	var lines: PackedStringArray = []
	if base.recruit_queue.is_empty():
		lines.append("Nenhum lote em formação. Recrute pelo painel do Quartel, na base.")
	for i: int in base.recruit_queue.size():
		var o: RecruitOrder = base.recruit_queue[i]
		if i == 0:
			lines.append("Lote %d: %d recruta(s) · prontos em %d h" % [i + 1, o.soldiers, o.hours_left])
		else:
			lines.append("Lote %d: %d recruta(s) · na fila" % [i + 1, o.soldiers])
	lines.append("Lotes na fila: %d de %d" % [base.recruit_queue.size(), BaseQueries.max_recruit_queue(base)])
	var training: int = BaseQueries.soldiers_in_training(base)
	if base.training_halted:
		lines.append("Treinamento suspenso: falta munição.")
	elif training > 0:
		lines.append("Em treinamento na base: %d · +%s de treino por dia" % [training,
				Fmt.percent(BaseQueries.training_rate(base, data))])
	return lines


func table() -> Tree:
	return _tree
