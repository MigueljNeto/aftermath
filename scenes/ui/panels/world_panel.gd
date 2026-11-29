class_name WorldPanel
extends PanelContainer
## Painel da região, do local ou da expedição selecionada no mapa global.
## Ações: "Enviar expedição" (local) e "Recuar" (expedição), desabilitadas com o
## motivo vindo de `Command.validate`.

signal closed
## O jogador pediu para planejar uma expedição até o local.
signal expedition_requested(location_id: StringName)

var _session: GameSession
var _kind: StringName = &""
var _id: StringName = &""
var _dirty: bool = false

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
	_action_reason.visible = false
	if _kind == &"region":
		_fill_region(lines)
	elif _kind == &"expedition":
		_fill_expedition(lines)
	elif _kind == &"horde":
		_fill_horde(lines)
	elif _kind == &"raid":
		_fill_raid(lines)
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
	elif _kind == &"expedition":
		_session.apply(RecallExpeditionCommand.new(String(_id).to_int()))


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
	if _id == home:
		lines.append("Sua base.")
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
