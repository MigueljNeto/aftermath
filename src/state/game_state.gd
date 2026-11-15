class_name GameState
extends RefCounted
## Raiz FINA do estado da partida (ADR-019): só agrega os estados de cada domínio,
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
## Hordas em andamento (Fase 5b).
var hordes: Array[HordeState] = []
var next_horde_id: int = 1
## A base caiu (Q9). A simulação para.
var defeated: bool = false
## Incursões rebeldes em andamento e estoque rebelde (saque, Q7) — Fase 5c.
var raids: Array[RaidState] = []
var next_raid_id: int = 1
var rebel_stock := ResourceBag.new()


static func new_game(data: GameData, seed_value: int) -> GameState:
	var s := GameState.new()
	s.hour = data.balance.start_hour
	s.rng = SimRng.with_seed(seed_value)
	s.base = BaseState.from_scenario(data.scenario)
	s.world = WorldState.from_definition(data.world, s.hour)
	return s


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
			"raids": raid_list, "next_raid_id": next_raid_id, "rebel_stock": rebel_stock.to_dict()}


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
	return s
