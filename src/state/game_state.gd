class_name GameState
extends RefCounted
## Raiz FINA do estado da partida: só agrega os estados de cada domínio,
## cada um com seu próprio to_dict/from_dict. Não guarde regras aqui.

## Horas de jogo desde a meia-noite do dia 1 (como `State.Hour` do Go).
var hour: int = 0
## Aleatoriedade da simulação (cada expedição terá a sua).
var rng: SimRng = SimRng.with_seed(0)
var base: BaseState = BaseState.new()
var world: WorldState = WorldState.new()
var expeditions: Array[ExpeditionState] = []
var next_expedition_id: int = 1
## Pistas sobre a infecção já encontradas (IDs de ClueDefinition), em ordem.
var clues: Array[StringName] = []
var events: GameLog = GameLog.new()
## Hordas em andamento.
var hordes: Array[HordeState] = []
var next_horde_id: int = 1
## Nenhuma horda nova antes desta hora (descanso depois que uma termina).
var horde_rest_until: int = 0
## A base caiu. A simulação para.
var defeated: bool = false
## Incursões rebeldes em andamento e estoque rebelde (saque).
var raids: Array[RaidState] = []
var next_raid_id: int = 1
var rebel_stock := ResourceBag.new()
## Hora em que os rebeldes despertaram (-1: inativos) e nenhuma incursão antes de
## `raid_rest_until`.
var rebels_awake_hour: int = -1
var raid_rest_until: int = 0
## Zona segura: hora em que a cidade ficou segura sem interrupção (-1: não está) e hora
## da vitória (-1: ainda não). Depois da vitória a partida continua.
var safe_since_hour: int = -1
var victory_hour: int = -1
## Passo da introdução guiada (J5; -1 = concluída, pulada ou partida sem introdução).
var tutorial_step: int = -1
## Semente da cidade procedural (ADR-051); -1 = mundo fixo (data/world/world.tres).
## O mundo não é salvo: ao carregar, a sessão regenera a cidade desta semente.
var city_seed: int = -1
## Oportunidade no mapa ativa (null: nenhuma) e hora da próxima (-1: ainda não marcada).
var opportunity: OpportunityState = null
var next_opportunity_hour: int = -1
## Grupo do herói fora da base (null: nenhum).
var party: PartyState = null
## Herói caído na cidade esperando resgate (ADR-064): ID (&"" = nenhum), piso e prazo.
var fallen_hero: StringName = &""
var fallen_tile := Vector2.ZERO
var fallen_until: int = -1
## Locais ocupados (ADR-066).
var posts: Array[PostState] = []
## Bandos errantes (ADR-067) e quando cada região pode ter um bando novo.
var packs: Array[PackState] = []
var next_pack_id: int = 1
var pack_ready: Dictionary[StringName, int] = {}
## Ruas bloqueadas e prédios já vasculhados (índices dos objetos da cidade) (ADR-068).
var blocks: Array[BlockState] = []
var searched := PackedInt32Array()


static func new_game(data: GameData, seed_value: int) -> GameState:
	var s := GameState.new()
	s.hour = data.balance.start_hour
	s.rng = SimRng.with_seed(seed_value)
	s.base = BaseState.from_scenario(data.scenario)
	s.base.name_seed = seed_value
	for soldier: SoldierState in s.base.soldiers:
		soldier.first_name = ""
	SoldierNames.fill(s)
	s.world = WorldState.from_definition(data.world, s.hour)
	return s


func _pack_ready_dict() -> Dictionary:
	var out: Dictionary = {}
	for key: StringName in pack_ready:
		out[String(key)] = pack_ready[key]
	return out


## Dia atual, começando em 1.
func day() -> int:
	return hour / 24 + 1


## Hora do dia (0..23).
func hour_of_day() -> int:
	return hour % 24


func to_dict() -> Dictionary:
	var expedition_list: Array[Dictionary] = []
	for e: ExpeditionState in expeditions:
		expedition_list.append(e.to_dict())
	var clue_list: Array[String] = []
	for c: StringName in clues:
		clue_list.append(String(c))
	var horde_list: Array[Dictionary] = []
	for h: HordeState in hordes:
		horde_list.append(h.to_dict())
	var raid_list: Array[Dictionary] = []
	for r: RaidState in raids:
		raid_list.append(r.to_dict())
	return {"hour": hour, "rng": rng.to_dict(), "base": base.to_dict(), "world": world.to_dict(),
			"events": events.to_dict(), "expeditions": expedition_list,
			"next_expedition_id": next_expedition_id, "clues": clue_list,
			"hordes": horde_list, "next_horde_id": next_horde_id, "defeated": defeated,
			"raids": raid_list, "next_raid_id": next_raid_id, "rebel_stock": rebel_stock.to_dict(),
			"horde_rest_until": horde_rest_until, "rebels_awake_hour": rebels_awake_hour,
			"raid_rest_until": raid_rest_until, "safe_since_hour": safe_since_hour,
			"victory_hour": victory_hour, "tutorial_step": tutorial_step,
			"city_seed": city_seed, "next_opportunity_hour": next_opportunity_hour,
			"opportunity": opportunity.to_dict() if opportunity != null else null,
			"party": party.to_dict() if party != null else null, "fallen_hero": String(fallen_hero),
			"fallen_x": StateIO.encode_float(fallen_tile.x), "fallen_y": StateIO.encode_float(fallen_tile.y),
			"fallen_until": fallen_until, "posts": posts.map(func(p: PostState) -> Dictionary: return p.to_dict()),
			"packs": packs.map(func(p: PackState) -> Dictionary: return p.to_dict()), "next_pack_id": next_pack_id,
			"pack_ready": _pack_ready_dict(),
			"blocks": blocks.map(func(b: BlockState) -> Dictionary: return b.to_dict()), "searched": Array(searched)}


## Reconstrói a partir de `to_dict`; devolve null (e registra o erro) se inválido.
static func from_dict(d: Dictionary) -> GameState:
	var hour_value: Variant = d.get("hour")
	var rng_value: Variant = d.get("rng")
	var base_value: Variant = d.get("base")
	var events_value: Variant = d.get("events")
	var world_value: Variant = d.get("world")
	if not StateIO.is_whole(hour_value) or not rng_value is Dictionary \
			or not base_value is Dictionary or not events_value is Dictionary \
			or not world_value is Dictionary:
		push_error("GameState: dados inválidos")
		return null
	var rng_dict: Dictionary = rng_value
	var base_dict: Dictionary = base_value
	var events_dict: Dictionary = events_value
	var world_dict: Dictionary = world_value
	var s := GameState.new()
	s.hour = StateIO.to_int(hour_value)
	var rng_state: SimRng = SimRng.from_dict(rng_dict)
	var base_state: BaseState = BaseState.from_dict(base_dict)
	var events_state: GameLog = GameLog.from_dict(events_dict)
	var world_state: WorldState = WorldState.from_dict(world_dict)
	if rng_state == null or base_state == null or events_state == null or world_state == null:
		return null
	s.rng = rng_state
	s.base = base_state
	s.events = events_state
	s.world = world_state
	var expedition_items: Variant = StateIO.dict_list(d.get("expeditions"))
	var clue_items: Variant = StateIO.string_list(d.get("clues"))
	if expedition_items == null or clue_items == null or not StateIO.is_whole(d.get("next_expedition_id")):
		push_error("GameState: expedições ou pistas inválidas")
		return null
	var expedition_dicts: Array[Dictionary] = expedition_items
	for item: Dictionary in expedition_dicts:
		var e: ExpeditionState = ExpeditionState.from_dict(item)
		if e == null:
			return null
		s.expeditions.append(e)
	s.next_expedition_id = StateIO.to_int(d.get("next_expedition_id"))
	var clue_strings: Array[String] = clue_items
	for c: String in clue_strings:
		s.clues.append(StringName(c))
	# Fase 5b (opcionais: saves anteriores não têm).
	var horde_items: Variant = StateIO.dict_list(d.get("hordes", []))
	var next_horde: Variant = d.get("next_horde_id", 1)
	var defeated_value: Variant = d.get("defeated", false)
	if horde_items == null or not StateIO.is_whole(next_horde) or not defeated_value is bool:
		push_error("GameState: hordas inválidas")
		return null
	var horde_dicts: Array[Dictionary] = horde_items
	for item: Dictionary in horde_dicts:
		var h: HordeState = HordeState.from_dict(item)
		if h == null:
			return null
		s.hordes.append(h)
	s.next_horde_id = StateIO.to_int(next_horde)
	s.defeated = defeated_value
	# Fase 5c (opcionais).
	var raid_items: Variant = StateIO.dict_list(d.get("raids", []))
	var next_raid: Variant = d.get("next_raid_id", 1)
	var stock_value: Variant = d.get("rebel_stock", {})
	if raid_items == null or not StateIO.is_whole(next_raid) or not stock_value is Dictionary:
		push_error("GameState: incursões inválidas")
		return null
	var raid_dicts: Array[Dictionary] = raid_items
	for item: Dictionary in raid_dicts:
		var r: RaidState = RaidState.from_dict(item)
		if r == null:
			return null
		s.raids.append(r)
	s.next_raid_id = StateIO.to_int(next_raid)
	var stock_dict: Dictionary = stock_value
	if not stock_dict.is_empty():
		var bag: ResourceBag = ResourceBag.from_dict(stock_dict)
		if bag == null:
			return null
		s.rebel_stock = bag
	# Ameaças visíveis (opcionais). Saves anteriores com incursões já tinham rebeldes ativos.
	var horde_rest: Variant = d.get("horde_rest_until", 0)
	var raid_rest: Variant = d.get("raid_rest_until", 0)
	var awake: Variant = d.get("rebels_awake_hour", s.hour if s.next_raid_id > 1 else -1)
	var asleep: bool = StateIO.is_number(awake) and is_equal_approx(StateIO.decode_float(awake), -1.0)
	if not StateIO.is_whole(horde_rest) or not StateIO.is_whole(raid_rest) or not (asleep or StateIO.is_whole(awake)):
		push_error("GameState: tempos de ameaça inválidos")
		return null
	s.horde_rest_until = StateIO.to_int(horde_rest)
	s.raid_rest_until = StateIO.to_int(raid_rest)
	s.rebels_awake_hour = -1 if asleep else StateIO.to_int(awake)
	# Zona segura (opcional; saves anteriores começam sem contagem).
	for key: String in ["safe_since_hour", "victory_hour", "tutorial_step", "city_seed", "next_opportunity_hour"]:
		var value: Variant = d.get(key, -1)
		if not StateIO.is_number(value):
			push_error("GameState: %s inválido" % key)
			return null
		s.set(key, roundi(StateIO.decode_float(value)))
	var opportunity_value: Variant = d.get("opportunity")
	if opportunity_value is Dictionary:
		var opportunity_dict: Dictionary = opportunity_value
		s.opportunity = OpportunityState.from_dict(opportunity_dict)
		if s.opportunity == null:
			return null
	elif opportunity_value != null:
		push_error("GameState: oportunidade inválida")
		return null
	var party_value: Variant = d.get("party")
	if party_value is Dictionary:
		var party_dict: Dictionary = party_value
		s.party = PartyState.from_dict(party_dict)
		if s.party == null:
			return null
	elif party_value != null:
		push_error("GameState: grupo do herói inválido")
		return null
	var fallen_value: Variant = d.get("fallen_hero", "")
	var fx: Variant = d.get("fallen_x", 0.0)
	var fy: Variant = d.get("fallen_y", 0.0)
	var until_value: Variant = d.get("fallen_until", -1)
	if not fallen_value is String or not StateIO.is_float(fx) or not StateIO.is_float(fy) or not StateIO.is_number(until_value):
		push_error("GameState: herói caído inválido")
		return null
	var fallen_text: String = fallen_value
	s.fallen_hero = StringName(fallen_text)
	s.fallen_tile = Vector2(StateIO.decode_float(fx), StateIO.decode_float(fy))
	s.fallen_until = roundi(StateIO.decode_float(until_value))
	var pack_items: Variant = StateIO.dict_list(d.get("packs", []))
	var ready_value: Variant = d.get("pack_ready", {})
	var next_pack: Variant = d.get("next_pack_id", 1)
	if pack_items == null or not ready_value is Dictionary or not StateIO.is_whole(next_pack):
		push_error("GameState: bandos inválidos")
		return null
	var pack_dicts: Array[Dictionary] = pack_items
	for item: Dictionary in pack_dicts:
		var pack: PackState = PackState.from_dict(item)
		if pack == null:
			return null
		s.packs.append(pack)
	s.next_pack_id = StateIO.to_int(next_pack)
	var ready_dict: Dictionary = ready_value
	for key: Variant in ready_dict:
		if StateIO.is_whole(ready_dict[key]):
			s.pack_ready[StringName(str(key))] = StateIO.to_int(ready_dict[key])
	var block_items: Variant = StateIO.dict_list(d.get("blocks", []))
	var searched_value: Variant = d.get("searched", [])
	if block_items == null or not searched_value is Array:
		push_error("GameState: bloqueios inválidos")
		return null
	var block_dicts: Array[Dictionary] = block_items
	for item: Dictionary in block_dicts:
		var blk: BlockState = BlockState.from_dict(item)
		if blk == null:
			return null
		s.blocks.append(blk)
	var searched_list: Array = searched_value
	for v: Variant in searched_list:
		if StateIO.is_whole(v):
			s.searched.append(StateIO.to_int(v))
	var post_items: Variant = StateIO.dict_list(d.get("posts", []))
	if post_items == null:
		push_error("GameState: postos inválidos")
		return null
	var post_dicts: Array[Dictionary] = post_items
	for item: Dictionary in post_dicts:
		var post: PostState = PostState.from_dict(item)
		if post == null:
			return null
		s.posts.append(post)
	SoldierNames.fill(s)
	return s
