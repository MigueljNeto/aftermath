class_name ExpeditionState
extends RefCounted
## Uma expedição. Os soldados saem
## da base (BaseState.soldiers) e ficam aqui até voltar.

enum Objective { EXPLORE, COLLECT, STRIKE, CONVOY }
enum Phase { OUTBOUND, AT_DESTINATION, RETURNING, RETURNED, LOST }

const _OBJECTIVE_IDS: Array[String] = ["explore", "collect", "strike", "convoy"]
const _PHASE_IDS: Array[String] = ["outbound", "at_destination", "returning", "returned", "lost"]
const _OBJECTIVE_NAMES: Array[String] = ["Explorar", "Recolher recursos", "Combater horda", "Comboio"]

var id: int
var objective: Objective = Objective.EXPLORE
var destination: StringName
## Caminho de ida: da base ao destino (IDs de local).
var path: Array[StringName] = []
var phase: Phase = Phase.OUTBOUND
## Índice em `path` do último local alcançado.
var position_index: int = 0
## Horas percorridas no trecho atual (frações: sem combustível anda na metade).
var leg_progress: float = 0.0
## O sorteio de acontecimento de viagem do trecho atual já foi feito.
var leg_event_rolled: bool = false
## Horas paradas (desvios, trabalhos extras).
var wait_hours: int = 0
var arrival_done: bool = false
var collection_settled: bool = false
var site_hours_left: int = 0
## Infectados abatidos da horda (objetivo "Combater horda").
var strike_kills: float = 0.0
var members: Array[SoldierState] = []
var start_size: int = 0
## Sobreviventes que acompanham a expedição até a base.
var survivors: int = 0
## Comboio (ADR-066): civis levados ao posto.
var convoy_civilians: int = 0
var supplies := ResourceBag.new()
var cargo := ResourceBag.new()
## Fração acumulada de baixas (vira morte ao passar de 1).
var loss_acc: float = 0.0
var starving_hours: int = 0
## Situações que já dispararam acontecimento (cada uma só uma vez).
var fired: Array[StringName] = []
## Acontecimento esperando a decisão do jogador (&"" = nenhum).
var pending_event: StringName = &""
var rng: SimRng = SimRng.with_seed(0)
var report := ExpeditionReport.new()
## O jogador já viu o relatório de volta (estado de apresentação, J1: a simulação não
## lê; o ReportDialog marca ao fechar). Saves antigos sem o campo contam como visto.
var report_seen: bool = false


static func objective_name(o: Objective) -> String:
	return _OBJECTIVE_NAMES[o]


func is_active() -> bool:
	return phase != Phase.RETURNED and phase != Phase.LOST


func is_moving() -> bool:
	return (phase == Phase.OUTBOUND or phase == Phase.RETURNING) and wait_hours == 0 and pending_event == &""


## Último local alcançado.
func current_location() -> StringName:
	return path[position_index]


## Próximo local do trajeto (&"" se parado no destino ou na base).
func next_location() -> StringName:
	if phase == Phase.OUTBOUND and position_index < path.size() - 1:
		return path[position_index + 1]
	if phase == Phase.RETURNING and position_index > 0:
		return path[position_index - 1]
	return &""


func to_dict() -> Dictionary:
	var path_list: Array[String] = []
	for p: StringName in path:
		path_list.append(String(p))
	var member_list: Array[Dictionary] = []
	for s: SoldierState in members:
		member_list.append(s.to_dict())
	var fired_list: Array[String] = []
	for f: StringName in fired:
		fired_list.append(String(f))
	return {
		"id": id, "objective": _OBJECTIVE_IDS[objective], "destination": String(destination),
		"path": path_list, "phase": _PHASE_IDS[phase], "position_index": position_index,
		"leg_progress": StateIO.encode_float(leg_progress), "leg_event_rolled": leg_event_rolled,
		"wait_hours": wait_hours, "arrival_done": arrival_done, "collection_settled": collection_settled,
		"site_hours_left": site_hours_left, "strike_kills": StateIO.encode_float(strike_kills), "members": member_list, "start_size": start_size,
		"survivors": survivors, "convoy_civilians": convoy_civilians, "supplies": supplies.to_dict(), "cargo": cargo.to_dict(),
		"loss_acc": StateIO.encode_float(loss_acc), "starving_hours": starving_hours,
		"fired": fired_list, "pending_event": String(pending_event), "rng": rng.to_dict(),
		"report": report.to_dict(), "report_seen": report_seen,
	}


static func from_dict(d: Dictionary) -> ExpeditionState:
	for key: String in ["id", "position_index", "wait_hours", "site_hours_left", "start_size", "survivors", "starving_hours"]:
		if not StateIO.is_whole(d.get(key)):
			push_error("ExpeditionState: %s inválido" % key)
			return null
	for key: String in ["leg_event_rolled", "arrival_done", "collection_settled"]:
		if not d.get(key) is bool:
			push_error("ExpeditionState: %s inválido" % key)
			return null
	if not d.get("report_seen", true) is bool:
		push_error("ExpeditionState: report_seen inválido")
		return null
	var objective_value: Variant = d.get("objective")
	var phase_value: Variant = d.get("phase")
	var destination_value: Variant = d.get("destination")
	var pending_value: Variant = d.get("pending_event")
	var supplies_value: Variant = d.get("supplies")
	var cargo_value: Variant = d.get("cargo")
	var rng_value: Variant = d.get("rng")
	var report_value: Variant = d.get("report")
	if not objective_value is String or not phase_value is String or not destination_value is String \
			or not pending_value is String or not supplies_value is Dictionary or not cargo_value is Dictionary \
			or not rng_value is Dictionary or not report_value is Dictionary \
			or not StateIO.is_float(d.get("leg_progress")) or not StateIO.is_float(d.get("loss_acc")):
		push_error("ExpeditionState: dados inválidos")
		return null
	var objective_text: String = objective_value
	var phase_text: String = phase_value
	var objective_index: int = _OBJECTIVE_IDS.find(objective_text)
	var phase_index: int = _PHASE_IDS.find(phase_text)
	var path_list: Variant = StateIO.string_list(d.get("path"))
	var fired_list: Variant = StateIO.string_list(d.get("fired"))
	var member_items: Variant = StateIO.dict_list(d.get("members"))
	if objective_index < 0 or phase_index < 0 or path_list == null or fired_list == null or member_items == null:
		push_error("ExpeditionState: objetivo, fase ou listas inválidos")
		return null
	var supplies_dict: Dictionary = supplies_value
	var cargo_dict: Dictionary = cargo_value
	var rng_dict: Dictionary = rng_value
	var report_dict: Dictionary = report_value
	var e := ExpeditionState.new()
	e.id = StateIO.to_int(d.get("id"))
	e.objective = objective_index as Objective
	e.phase = phase_index as Phase
	var destination_text: String = destination_value
	var pending_text: String = pending_value
	e.destination = StringName(destination_text)
	e.pending_event = StringName(pending_text)
	var path_strings: Array[String] = path_list
	for p: String in path_strings:
		e.path.append(StringName(p))
	var fired_strings: Array[String] = fired_list
	for f: String in fired_strings:
		e.fired.append(StringName(f))
	var member_dicts: Array[Dictionary] = member_items
	for item: Dictionary in member_dicts:
		var s: SoldierState = SoldierState.from_dict(item)
		if s == null:
			return null
		e.members.append(s)
	e.position_index = StateIO.to_int(d.get("position_index"))
	e.leg_progress = StateIO.decode_float(d.get("leg_progress"))
	var rolled: bool = d.get("leg_event_rolled")
	var arrived: bool = d.get("arrival_done")
	var settled: bool = d.get("collection_settled")
	e.leg_event_rolled = rolled
	e.arrival_done = arrived
	e.collection_settled = settled
	e.wait_hours = StateIO.to_int(d.get("wait_hours"))
	e.site_hours_left = StateIO.to_int(d.get("site_hours_left"))
	var strike_value: Variant = d.get("strike_kills", 0.0)
	if not StateIO.is_float(strike_value):
		push_error("ExpeditionState: abates da horda inválidos")
		return null
	e.strike_kills = StateIO.decode_float(strike_value)
	e.start_size = StateIO.to_int(d.get("start_size"))
	e.survivors = StateIO.to_int(d.get("survivors"))
	var convoy_value: Variant = d.get("convoy_civilians", 0)
	if not StateIO.is_whole(convoy_value):
		push_error("ExpeditionState: civis do comboio inválidos")
		return null
	e.convoy_civilians = StateIO.to_int(convoy_value)
	e.loss_acc = StateIO.decode_float(d.get("loss_acc"))
	e.starving_hours = StateIO.to_int(d.get("starving_hours"))
	var supplies_bag: ResourceBag = ResourceBag.from_dict(supplies_dict)
	var cargo_bag: ResourceBag = ResourceBag.from_dict(cargo_dict)
	var rng_state: SimRng = SimRng.from_dict(rng_dict)
	var report_state: ExpeditionReport = ExpeditionReport.from_dict(report_dict)
	if supplies_bag == null or cargo_bag == null or rng_state == null or report_state == null:
		return null
	e.supplies = supplies_bag
	e.cargo = cargo_bag
	e.rng = rng_state
	e.report = report_state
	var seen: bool = d.get("report_seen", true)
	e.report_seen = seen
	return e
