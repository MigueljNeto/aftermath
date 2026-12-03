class_name WorldPanel
extends PanelContainer
## Painel da região, do local ou da expedição selecionada no mapa global.
## Ações: "Enviar expedição" (local) e "Recuar" (expedição), desabilitadas com o
## motivo vindo de `Command.validate`.

signal closed
## O jogador pediu para planejar uma expedição até o local.
signal expedition_requested(location_id: StringName)
## O jogador pediu para sair com o grupo do herói (ADR-063).
signal party_requested(hero: StringName)
## O jogador pediu para o grupo entrar no local onde está (ADR-065).
signal location_battle_requested(location_id: StringName)
## O jogador pediu para ocupar o local ou trocar com o posto (ADR-066).
signal post_requested(location_id: StringName)
## O jogador quer ver a cena do posto.
signal post_view_requested(location_id: StringName)

var _session: GameSession
var _kind: StringName = &""
var _id: StringName = &""
var _dirty: bool = false
## Segundo botão (Voltar à base quando o principal é Entrar no local).
var _back_button: Button
## Escolta do comboio do posto selecionado: [-] N [+].
var _escort_row: HBoxContainer
var _escort_label: Label
var _view_button: Button
## Tarefa do grupo parado: vasculhar o prédio ao lado ou limpar a rua bloqueada (ADR-068).
var _task_button: Button
var _task_kind: StringName = &""

@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _body: Label = %Body
@onready var _close_button: Button = %CloseButton
@onready var _action_button: Button = %ActionButton
@onready var _action_reason: Label = %ActionReason


func _ready() -> void:
	visible = false
	_close_button.icon = Icons.texture(&"close")
	_close_button.pressed.connect(func() -> void:
		show_selection(&"", &"")
		closed.emit())
	_action_button.pressed.connect(_on_action)
	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = "Voltar à base"
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.visible = false
	_back_button.pressed.connect(func() -> void: _session.apply(ReturnPartyCommand.new()))
	_action_button.add_sibling(_back_button)
	_escort_row = HBoxContainer.new()
	_escort_row.name = "EscortRow"
	_escort_row.add_theme_constant_override("separation", 6)
	_escort_label = Label.new()
	_escort_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_escort_row.add_child(_escort_label)
	for step: int in [-1, 1]:
		var b := Button.new()
		b.text = "−" if step < 0 else "+"
		b.custom_minimum_size = Vector2(30, 0)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: _change_escort(step))
		_escort_row.add_child(b)
	_escort_row.visible = false
	_back_button.add_sibling(_escort_row)
	_view_button = Button.new()
	_view_button.name = "ViewPostButton"
	_view_button.text = "Ver o posto"
	_view_button.focus_mode = Control.FOCUS_NONE
	_view_button.visible = false
	_view_button.pressed.connect(func() -> void: post_view_requested.emit(_id))
	_escort_row.add_sibling(_view_button)
	_task_button = Button.new()
	_task_button.name = "TaskButton"
	_task_button.focus_mode = Control.FOCUS_NONE
	_task_button.visible = false
	_task_button.pressed.connect(func() -> void: _session.apply(PartyTaskCommand.new(_task_kind)))
	_view_button.add_sibling(_task_button)


func setup(session: GameSession) -> void:
	_session = session
	session.changed.connect(func() -> void: _dirty = true)


func _process(_delta: float) -> void:
	if _dirty:
		refresh()


## kind: &"region", &"location", &"expedition" ou &"" (fecha).
func show_selection(kind: StringName, id: StringName) -> void:
	_kind = kind
	_id = id
	visible = kind != &""
	refresh()


func refresh() -> void:
	_dirty = false
	if not visible or _session == null or _session.simulation == null:
		return
	var lines: PackedStringArray = []
	_action_button.visible = false
	_back_button.visible = false
	_escort_row.visible = false
	_view_button.visible = false
	_task_button.visible = false
	_action_reason.visible = false
	if _kind == &"region":
		_fill_region(lines)
	elif _kind == &"expedition":
		_fill_expedition(lines)
	elif _kind == &"horde":
		_fill_horde(lines)
	elif _kind == &"raid":
		_fill_raid(lines)
	elif _kind == &"pack":
		_fill_pack(lines)
	elif _kind == &"party" or _kind == &"party_enter" or _kind == &"party_post":
		_kind = &"party"
		_fill_party(lines)
	else:
		_fill_location(lines)
	_body.text = "\n".join(lines)
	reset_size.call_deferred() # a altura acompanha o conteúdo


## Mostra o botão de ação com o motivo da recusa (se houver).
func _show_action(text: String, reason: String) -> void:
	_action_button.text = text
	_action_button.visible = true
	_action_button.disabled = reason != ""
	_action_reason.text = reason
	_action_reason.visible = reason != ""


func _on_action() -> void:
	if _kind == &"location":
		expedition_requested.emit(_id)
	elif _kind == &"horde":
		var h: HordeState = _horde()
		if h != null:
			expedition_requested.emit(h.path[0])
	elif _kind == &"pack":
		_session.apply(PursueCommand.new(&"pack", String(_id).to_int()))
	elif _kind == &"expedition":
		_session.apply(RecallExpeditionCommand.new(String(_id).to_int()))
	elif _kind == &"party":
		_session.apply(ReturnPartyCommand.new())
	elif _kind == &"party_enter":
		location_battle_requested.emit(PartyRules.location_here(_session.state(), _session.data))
	elif _kind == &"party_post":
		post_requested.emit(PartyRules.location_here(_session.state(), _session.data))
	elif _kind == &"home":
		party_requested.emit(StringName(_party_hero()))
	elif _kind == &"rescue":
		party_requested.emit(&"")
	elif _kind == &"post_upgrade":
		var post: PostState = PostRules.post_at(_session.state(), _id)
		if post != null:
			_session.apply(SetPostOrderCommand.new(_id, not post.upgrade_requested, post.escort))


## Motivo pelo qual não dá para mandar uma expedição ao local ("" = dá).
func expedition_reason() -> String:
	return expedition_reason_to(_id)


func expedition_reason_to(location_id: StringName) -> String:
	var data: GameData = _session.data
	if location_id == data.world.home_location:
		return "É a sua base."
	var result: Dictionary = WorldQueries.shortest_path(data.world.home_location, location_id, data.world, data.balance,
			_session.state().world, true)
	var hours: int = result["hours"]
	if hours < 0:
		return "Nenhuma rota conhecida até aqui."
	var available: int = _session.state().base.soldiers.size()
	if available < data.balance.min_expedition:
		return "Soldados na base: %d (mínimo %d)." % [available, data.balance.min_expedition]
	return ""


func _fill_expedition(lines: PackedStringArray) -> void:
	var data: GameData = _session.data
	var world: WorldState = _session.state().world
	var e: ExpeditionState = ExpeditionQueries.expedition(_session.state(), String(_id).to_int())
	if e == null:
		_title.text = "Expedição"
		_subtitle.text = ""
		return
	_title.text = ExpeditionText.title(e)
	_subtitle.text = ExpeditionText.phase(e, data, world)
	lines.append_array(ExpeditionText.status_lines(e, data, world))
	if e.is_active():
		var recall: String = _session.check(RecallExpeditionCommand.new(e.id))
		if e.phase != ExpeditionState.Phase.RETURNING:
			_show_action("Recuar", "" if recall == "" else Fmt.sentence(recall))
	if not e.report.lines.is_empty():
		lines.append("")
		lines.append("Últimos registros:")
		for line: String in e.report.lines.slice(maxi(0, e.report.lines.size() - 5)):
			lines.append(line)


func _horde() -> HordeState:
	for item: HordeState in _session.state().hordes:
		if item.id == String(_id).to_int():
			return item
	return null


func _fill_horde(lines: PackedStringArray) -> void:
	var data: GameData = _session.data
	var h: HordeState = _horde()
	_title.text = "Horda"
	if h == null:
		_subtitle.text = "Dispersou-se"
		return
	_subtitle.text = HordeState.phase_name(h.phase)
	lines.append("Infectados: ~%d" % (int(h.count / 10.0) * 10))
	lines.append("Origem: %s" % data.world.region(h.origin_region).display_name)
	lines.append("Alvo: %s" % HordeRules.target_name(h, data))
	match h.phase:
		HordeState.Phase.FORMING:
			lines.append("Reunião: %d%% · tamanho ao partir ≈ %d" % [roundi(HordeRules.gathering_progress(h, data) * 100.0),
					int(h.target / 10.0) * 10])
			lines.append("Parte em ≈ %d h" % maxi(0, data.balance.horde_forming_hours - h.hours))
			lines.append("Chega ao alvo em ≈ %d h" % ceili(HordeRules.hours_to_base(h, data)))
			lines.append("Uma expedição pode enfraquecê-la antes que parta.")
			var why: String = expedition_reason_to(h.path[0])
			_show_action("Combater a horda", why)
		HordeState.Phase.ATTACKING:
			lines.append("Atacando %s agora; desiste em ≈ %d h." % [HordeRules.target_name(h, data),
					maxi(0, data.balance.horde_attack_hours - h.hours)])
		_:
			lines.append("Chega ao alvo em ≈ %d h" % ceili(HordeRules.hours_to_base(h, data)))
	lines.append("Força da defesa da base: %s" % Fmt.decimal(DefenseRules.force(_session.state(), data)))
	if _session.state().party != null:
		lines.append("Botão direito na horda: o grupo do herói a persegue.")


func _fill_raid(lines: PackedStringArray) -> void:
	var data: GameData = _session.data
	var r: RaidState = null
	for item: RaidState in _session.state().raids:
		if item.id == String(_id).to_int():
			r = item
	_title.text = "Incursão rebelde"
	if r == null:
		_subtitle.text = "Terminou"
		return
	_subtitle.text = RaidState.phase_name(r.phase)
	lines.append("Soldados: %d de %d" % [r.soldiers, r.start_soldiers])
	lines.append("Força: %s · defesa da base: %s" % [Fmt.decimal(r.soldiers * RebelRules.efficiency(data)),
			Fmt.decimal(DefenseRules.force(_session.state(), data))])
	match r.phase:
		RaidState.Phase.MARCHING:
			lines.append("Chega à base em ≈ %d h" % ceili(RebelRules.hours_to_arrive(r, data)))
		RaidState.Phase.ATTACKING:
			lines.append("Atacando a base agora (recua com metade das baixas ou em %d h)." % maxi(0, data.balance.rebel_raid_hours - r.hours))
		RaidState.Phase.RETURNING:
			lines.append("Voltando para %s." % data.world.region(r.home_region).display_name)


func _fill_region(lines: PackedStringArray) -> void:
	var world: WorldDefinition = _session.data.world
	var def: RegionDefinition = world.region(_id)
	var state: RegionState = _session.state().world.region(_id)
	if not state.is_known():
		_title.text = "Região desconhecida"
		_subtitle.text = ""
		lines.append("Ninguém sabe o que há aqui. Explore os locais vizinhos para avistar esta região.")
		return
	_title.text = def.display_name
	_subtitle.text = "Infecção %s" % ThreatLevel.display_name(state.threat()).to_lower()
	lines.append("Controle: %s" % Faction.display_name(state.controller))
	if state.controller == Faction.Kind.REBELS:
		lines.append("Soldados rebeldes: %d" % state.faction_soldiers)
		var loot: String = _session.state().rebel_stock.describe_whole()
		if loot != "nada":
			lines.append("Saque guardado: %s" % loot)
	lines.append("Infectados (estimativa): %s" % Fmt.thousands(roundi(state.infected)))
	if state.survivors > 0:
		lines.append("Sobreviventes dispersos: %s" % Fmt.thousands(state.survivors))
	var known: int = 0
	var total: int = 0
	for l: LocationDefinition in world.locations_in(_id):
		total += 1
		if _session.state().world.location(l.id).discovered:
			known += 1
	lines.append("Locais conhecidos: %d de %d" % [known, total])


func _fill_location(lines: PackedStringArray) -> void:
	var world: WorldDefinition = _session.data.world
	var def: LocationDefinition = world.location(_id)
	var state: LocationState = _session.state().world.location(_id)
	var home: StringName = world.home_location
	if not state.discovered:
		_title.text = "Local desconhecido"
		_subtitle.text = ""
		lines.append("Uma rota conhecida leva até aqui.")
		_append_path(lines, home)
		_show_action("Enviar expedição", expedition_reason())
		return
	var type: LocationTypeDefinition = world.location_type(def.type_id)
	_title.text = def.display_name
	_subtitle.text = "%s · %s" % [type.display_name, world.region(def.region_id).display_name]
	lines.append(type.description)
	if _kind == &"post_upgrade":
		_kind = &"location"
	if _id == home:
		lines.append("Sua base.")
		if _session.data.city != null:
			_show_home_party(lines)
		return
	var post: PostState = PostRules.post_at(_session.state(), _id)
	if post != null:
		var b: BalanceConfig = _session.data.balance
		var kind: ResourceType.Kind = PostRules.resource_of(_session.data, _id)
		lines.append("Posto ocupado (nível %d)" % post.level)
		lines.append("Guarnição: %d · civis: %d / %d" % [post.garrison.size(), post.civilians, PostRules.slots(post, b)])
		lines.append("Produção: %s %s/dia · comida: %s/dia" % [_one(PostRules.daily_production(post, b)),
				ResourceType.display_name(kind).to_lower(), _one(PostRules.daily_food(post, b))])
		lines.append("Estoque do posto: %s" % Fmt.cost(post.stock))
		if post.starving_hours > 0:
			lines.append("Sem comida: a fome mata 5% a cada dia.")
		var convoy: ExpeditionState = ConvoyRules.active_for(_session.state(), _id)
		if convoy != null:
			lines.append("Comboio a caminho (expedição %d)." % convoy.id)
		else:
			lines.append("Próximo comboio em %d h." % maxi(0, post.next_convoy_hour - _session.state().hour))
		_escort_label.text = "Escolta do comboio: %d" % post.escort
		_escort_row.visible = true
		_view_button.visible = true
		var cost: float = ConvoyRules.upgrade_cost(post, b)
		if cost > 0.0:
			if post.upgrade_requested:
				_show_action("Cancelar pedido do nível %d" % (post.level + 1), "")
				lines.append("Nível %d pedido: o próximo comboio leva %d materiais (se a base tiver)." % [post.level + 1, roundi(cost)])
			else:
				_show_action("Pedir nível %d (%d materiais)" % [post.level + 1, roundi(cost)], "")
			_kind = &"post_upgrade"
		return
	if type.lootable:
		lines.append("Recursos disponíveis: %s" % Fmt.cost(state.stock))
	var o: OpportunityState = _session.state().opportunity
	if o != null and o.location_id == _id:
		lines.append("Carga do Comando Central: %d de %s. Uma expedição de Recolher precisa chegar em até %d h." % [
				roundi(o.amount), ResourceType.display_name(o.kind).to_lower(),
				OpportunityRules.hours_left(_session.state())])
	_append_path(lines, home)
	_show_action("Enviar expedição", expedition_reason())


func _append_path(lines: PackedStringArray, home: StringName) -> void:
	var data: GameData = _session.data
	var result: Dictionary = WorldQueries.shortest_path(home, _id, data.world, data.balance,
			_session.state().world, true)
	var hours: int = result["hours"]
	if hours < 0:
		lines.append("Nenhuma rota conhecida a partir da base.")
		return
	var path: Array[StringName] = result["path"]
	var worst: int = ThreatLevel.Level.LOW
	var names: PackedStringArray = []
	for i: int in path.size():
		var loc_state: LocationState = _session.state().world.location(path[i])
		names.append(data.world.location(path[i]).display_name if loc_state.discovered else "?")
		if i > 0:
			for r: RouteDefinition in data.world.routes_from(path[i - 1]):
				if r.other_end(path[i - 1]) == path[i]:
					worst = maxi(worst, WorldQueries.route_danger(r, data.world, _session.state().world))
	lines.append("Da base: %d h (só ida)" % hours)
	lines.append("Caminho: %s" % " → ".join(names))
	lines.append("Perigo no caminho: %s" % ThreatLevel.display_name(worst as ThreatLevel.Level))


## Na base: sair com o grupo do herói (o primeiro herói da base).
func _show_home_party(lines: PackedStringArray) -> void:
	var state: GameState = _session.state()
	var hero: String = _party_hero()
	var reason: String = ""
	if state.party != null:
		reason = "O grupo do herói já está fora."
	elif hero == "" and state.fallen_hero != &"":
		lines.append("")
		lines.append("%s caiu e espera resgate por mais %d h." % [_session.data.heroes[state.fallen_hero].display_name,
				maxi(0, state.fallen_until - state.hour)])
		_show_action("Enviar resgate", "" if not state.base.soldiers.is_empty() else "Nenhum soldado na base.")
		_kind = &"rescue"
		return
	elif hero == "":
		reason = "Nenhum herói na base."
	lines.append("")
	lines.append("Grupo do herói: até %d soldados e mochila de %d por pessoa." % [
			_session.data.balance.party_max_soldiers, roundi(_session.data.balance.party_carry_per_person)])
	_show_action("Sair com o herói", reason)
	_kind = &"home"


func _party_hero() -> String:
	var heroes: Array[StringName] = _session.state().base.heroes
	return String(heroes[0]) if not heroes.is_empty() else ""


func _fill_party(lines: PackedStringArray) -> void:
	var p: PartyState = _session.state().party
	if p == null:
		_title.text = "Grupo do herói"
		_subtitle.text = "De volta à base."
		return
	var data: GameData = _session.data
	_title.text = PartyRules.leader_name(p, data)
	if p.task_kind == &"search":
		_subtitle.text = "Vasculhando um prédio (%d h)" % p.task_hours
	elif p.task_kind == &"clear":
		_subtitle.text = "Liberando a rua (%d h)" % p.task_hours
	elif p.pursue_kind != &"":
		_subtitle.text = "Perseguindo %s" % ("a horda" if p.pursue_kind == &"horde" else "o bando")
	elif p.returning:
		_subtitle.text = "Voltando para a base"
	elif p.is_moving():
		_subtitle.text = "Andando (%d h até o destino)" % ceili(p.path.size() / data.balance.travel_speed)
	else:
		_subtitle.text = "Parado"
	var region: StringName = data.city.region_kinds[p.region] if p.region >= 0 else &""
	if region != &"":
		lines.append("Região: %s" % data.world.region(region).display_name)
	lines.append("Soldados: %d" % p.members.size())
	lines.append("Mochila: %s (%d / %d)" % [Fmt.cost(p.supplies), roundi(PartyRules.load_of(p.supplies)),
			roundi(PartyRules.capacity(p.members.size(), data.balance))])
	var food_day: float = data.balance.soldier_upkeep.food * p.size()
	if food_day > 0.0:
		lines.append("Comida para %.1f dias" % (p.supplies.amount(ResourceType.Kind.FOOD) / food_day))
	if p.supplies.amount(ResourceType.Kind.FUEL) <= 0.0:
		lines.append("Sem combustível: anda na metade da velocidade.")
	if p.survivors > 0:
		lines.append("Sobreviventes junto: %d" % p.survivors)
	_show_task_button(p)
	lines.append("")
	lines.append("Botão direito no mapa: mover pelas ruas.")
	var here: StringName = PartyRules.location_here(_session.state(), data)
	if here != &"":
		var state: GameState = _session.state()
		var post: PostState = PostRules.post_at(state, here)
		var stock: ResourceBag = state.world.location(here).stock
		lines.append("Aqui: %s (estoque: %s)" % [data.world.location(here).display_name, Fmt.cost(stock)])
		if post != null or (p.cleared_location == here and PostRules.can_hold(data, here)):
			if post == null and state.posts.size() >= PostRules.limit(state):
				lines.append("Limite de postos atingido (%d). Suba o Centro logístico." % PostRules.limit(state))
			else:
				_show_action("Posto: guarnição e estoque" if post != null else "Ocupar %s" % data.world.location(here).display_name, "")
				_kind = &"party_post"
				_back_button.visible = _session.check(ReturnPartyCommand.new()) == ""
				return
		var enter: String = _session.check(EnterLocationCommand.new(here))
		if enter == "":
			_show_action("Entrar em %s" % data.world.location(here).display_name, "")
			_kind = &"party_enter"
			_back_button.visible = _session.check(ReturnPartyCommand.new()) == ""
			return
		lines.append(Fmt.sentence(enter))
	var back: String = _session.check(ReturnPartyCommand.new())
	if not p.returning:
		_show_action("Voltar à base", "" if back == "" else Fmt.sentence(back))


static func _one(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


func _change_escort(step: int) -> void:
	var post: PostState = PostRules.post_at(_session.state(), _id)
	if post != null:
		_session.apply(SetPostOrderCommand.new(_id, post.upgrade_requested, post.escort + step))


func _fill_pack(lines: PackedStringArray) -> void:
	var data: GameData = _session.data
	var pack: PackState = PackRules.pack(_session.state(), String(_id).to_int())
	_title.text = "Bando errante"
	if pack == null:
		_subtitle.text = "Não existe mais"
		return
	_subtitle.text = "Perseguindo o grupo do herói" if pack.chasing else "Vagando pela região"
	lines.append("Infectados: %d" % roundi(pack.count))
	lines.append("Região: %s" % data.world.region(pack.region).display_name)
	lines.append("Persegue o grupo do herói que passar a até %d pisos." % roundi(data.balance.pack_chase_tiles))
	if _session.state().party != null:
		var reason: String = _session.check(PursueCommand.new(&"pack", pack.id))
		_show_action("Perseguir com o herói", "" if reason == "" else Fmt.sentence(reason))


## Limpar a rua bloqueada ao lado tem prioridade sobre vasculhar o prédio ao lado.
func _show_task_button(p: PartyState) -> void:
	if p.task_kind != &"" or p.is_moving():
		return
	var state: GameState = _session.state()
	var block: BlockState = BlockRules.next_to(state, p)
	if block != null:
		_task_kind = &"clear"
		var reason: String = _session.check(PartyTaskCommand.new(&"clear"))
		_task_button.text = "Liberar a rua (%s): %d h, %d materiais" % [BlockState.NAMES[block.kind].to_lower(),
				_session.data.balance.block_clear_hours, roundi(_session.data.balance.block_clear_materials)]
		_task_button.disabled = reason != ""
		_task_button.tooltip_text = Fmt.sentence(reason) if reason != "" else ""
		_task_button.visible = true
	elif PartyRules.searchable_building(state, _session.data) >= 0:
		_task_kind = &"search"
		_task_button.text = "Vasculhar o prédio ao lado (%d h)" % _session.data.balance.search_hours
		_task_button.disabled = false
		_task_button.tooltip_text = ""
		_task_button.visible = true
