class_name BaseState
extends RefCounted
## Estado da base do jogador (domínio Base). Equivale ao DistrictState da base
## no Go + estoque do jogador + unidades do jogador.

var stock: ResourceBag = ResourceBag.new()
## Sobreviventes civis (agregados).
var population: int = 0
## Instalações fixas da base, na ordem do cenário.
var facilities: Array[FacilityState] = []
var soldiers: Array[SoldierState] = []
var recruit_queue: Array[RecruitOrder] = []
var next_soldier_id: int = 1
## Ordens de defesa (ADR-057): valem só durante um ataque e se desligam quando ele acaba.
var focus_fire: bool = false
var shelter_civilians: bool = false
var floodlights: bool = false
## Setores (ADR-059): o modo automático distribui os soldados pelos lados; o plano é a
## assinatura dos ataques com que ele distribuiu pela última vez.
var sector_auto: bool = true
var sector_plan: String = ""
## Ações de comando (ADR-059): hora em que cada ação volta a ficar disponível, e efeitos
## ativos até a hora indicada ("barricade:2", "counter:1", "aid").
var action_ready: Dictionary[String, int] = {}
var action_until: Dictionary[String, int] = {}
## Trabalho (ADR-057): limite de trabalhadores por frente dado pelo jogador (sem chave:
## sem limite) e frentes com turno noturno.
var work_limits: Dictionary[StringName, int] = {}
var night_shifts: Array[StringName] = []
## Semente dos nomes dos soldados (`SoldierNames`); a da partida.
var name_seed: int = 0
## Horas seguidas sem comida. Go: famineHours.
var famine_hours: int = 0
## Horas desde a última chegada de sobrevivente. Go: refugeeHours.
var refugee_hours: int = 0
## Treinamento suspenso por falta de munição. Go: trainingStop.
var training_halted: bool = false
## Fração acumulada de casos de contágio. Go: lossAcc da zona.
var contagion_acc: float = 0.0
## Hora do último aviso de contágio sem remédio (-1 = nunca). Go: lastContagion.
var last_contagion_warning: int = -1
## Defesa da base: fração acumulada de baixas, dano da ruptura e último aviso.
var defense_loss_acc: float = 0.0
var damage_acc: float = 0.0
var last_breach_warning: int = -1
## Último aviso de saque rebelde (-1 = nunca). Go: lastLoot.
var last_loot_warning: int = -1
## Pesquisa: projeto em andamento (&"" = nenhum), pontos acumulados e concluídos.
var research_active: StringName = &""
var research_progress: float = 0.0
var research_done: Array[StringName] = []
## Heróis na base, pelo ID da definição (ADR-060).
var heroes: Array[StringName] = []


static func from_scenario(scenario: ScenarioDefinition) -> BaseState:
	var b := BaseState.new()
	b.stock = scenario.start_stock.to_bag()
	b.population = scenario.population
	for id: StringName in scenario.facility_levels:
		b.facilities.append(FacilityState.make(id, scenario.facility_levels[id]))
	for _i: int in scenario.soldiers:
		b.add_soldier(scenario.soldier_training, scenario.soldier_equipment)
	return b


## Instalação pelo ID; null se a base não a tiver.
func facility(id: StringName) -> FacilityState:
	for f: FacilityState in facilities:
		if f.id == id:
			return f
	return null


## Nível pronto da instalação (0 se não existe ou está inoperante).
func facility_level(id: StringName) -> int:
	var f: FacilityState = facility(id)
	return f.level if f != null else 0


func add_soldier(training: float, equipment: float) -> SoldierState:
	var s: SoldierState = new_soldier(training, equipment)
	soldiers.append(s)
	return s


## Soldado novo, com número e nome, ainda fora de qualquer lista.
func new_soldier(training: float, equipment: float) -> SoldierState:
	var s := SoldierState.make(next_soldier_id, training, equipment)
	next_soldier_id += 1
	SoldierNames.assign(s, name_seed, soldiers)
	return s


func _limits_dict() -> Dictionary:
	var out: Dictionary = {}
	for front: StringName in work_limits:
		out[String(front)] = work_limits[front]
	return out


func _shift_list() -> Array[String]:
	var out: Array[String] = []
	for front: StringName in night_shifts:
		out.append(String(front))
	return out


func queued_soldiers() -> int:
	var n: int = 0
	for o: RecruitOrder in recruit_queue:
		n += o.soldiers
	return n


func to_dict() -> Dictionary:
	var facility_list: Array[Dictionary] = []
	for f: FacilityState in facilities:
		facility_list.append(f.to_dict())
	var soldier_list: Array[Dictionary] = []
	for s: SoldierState in soldiers:
		soldier_list.append(s.to_dict())
	var queue_list: Array[Dictionary] = []
	for o: RecruitOrder in recruit_queue:
		queue_list.append(o.to_dict())
	return {
		"stock": stock.to_dict(),
		"population": population,
		"facilities": facility_list,
		"soldiers": soldier_list,
		"recruit_queue": queue_list,
		"next_soldier_id": next_soldier_id,
		"name_seed": name_seed,
		"work_limits": _limits_dict(), "night_shifts": _shift_list(),
		"focus_fire": focus_fire, "shelter_civilians": shelter_civilians, "floodlights": floodlights,
		"sector_auto": sector_auto, "sector_plan": sector_plan,
		"action_ready": action_ready.duplicate(), "action_until": action_until.duplicate(),
		"famine_hours": famine_hours,
		"refugee_hours": refugee_hours,
		"training_halted": training_halted,
		"contagion_acc": StateIO.encode_float(contagion_acc),
		"last_contagion_warning": last_contagion_warning,
		"defense_loss_acc": StateIO.encode_float(defense_loss_acc),
		"damage_acc": StateIO.encode_float(damage_acc),
		"last_breach_warning": last_breach_warning,
		"last_loot_warning": last_loot_warning,
		"research_active": String(research_active),
		"research_progress": StateIO.encode_float(research_progress),
		"research_done": research_done.map(func(id: StringName) -> String: return String(id)),
		"heroes": heroes.map(func(id: StringName) -> String: return String(id)),
	}


static func from_dict(d: Dictionary) -> BaseState:
	var stock_value: Variant = d.get("stock")
	var facility_items: Variant = StateIO.dict_list(d.get("facilities"))
	var soldier_items: Variant = StateIO.dict_list(d.get("soldiers"))
	var queue_items: Variant = StateIO.dict_list(d.get("recruit_queue"))
	var halted_value: Variant = d.get("training_halted")
	if not stock_value is Dictionary or facility_items == null or soldier_items == null \
			or queue_items == null or not halted_value is bool:
		push_error("BaseState: dados inválidos")
		return null
	for key: String in ["population", "next_soldier_id", "famine_hours", "refugee_hours"]:
		if not StateIO.is_whole(d.get(key)):
			push_error("BaseState: %s inválido" % key)
			return null
	var stock_dict: Dictionary = stock_value
	var b := BaseState.new()
	var bag: ResourceBag = ResourceBag.from_dict(stock_dict)
	if bag == null:
		return null
	b.stock = bag
	b.population = StateIO.to_int(d.get("population"))
	b.next_soldier_id = StateIO.to_int(d.get("next_soldier_id"))
	var name_seed_value: Variant = d.get("name_seed", 0)
	if not StateIO.is_number(name_seed_value):
		push_error("BaseState: name_seed inválido")
		return null
	b.name_seed = StateIO.to_signed_int(name_seed_value)
	var limits_value: Variant = d.get("work_limits", {})
	var shifts_value: Variant = StateIO.string_list(d.get("night_shifts", []))
	if not limits_value is Dictionary or shifts_value == null:
		push_error("BaseState: trabalho inválido")
		return null
	var limits_dict: Dictionary = limits_value
	for key: Variant in limits_dict:
		var amount: Variant = limits_dict[key]
		if not key is String or not StateIO.is_whole(amount):
			push_error("BaseState: limite de trabalho inválido")
			return null
		var front: String = key
		b.work_limits[StringName(front)] = StateIO.to_int(amount)
	var shift_strings: Array[String] = shifts_value
	for front: String in shift_strings:
		b.night_shifts.append(StringName(front))
	for key: String in ["focus_fire", "shelter_civilians", "floodlights"]:
		var order_value: Variant = d.get(key, false)
		if not order_value is bool:
			push_error("BaseState: %s inválido" % key)
			return null
		b.set(key, order_value)
	var auto_value: Variant = d.get("sector_auto", true)
	var plan_value: Variant = d.get("sector_plan", "")
	if not auto_value is bool or not plan_value is String:
		push_error("BaseState: setores inválidos")
		return null
	b.sector_auto = auto_value
	b.sector_plan = plan_value
	for key: String in ["action_ready", "action_until"]:
		var table: Variant = d.get(key, {})
		if not table is Dictionary:
			push_error("BaseState: %s inválido" % key)
			return null
		var raw: Dictionary = table
		var into: Dictionary[String, int] = b.action_ready if key == "action_ready" else b.action_until
		for k: Variant in raw:
			var v: Variant = raw[k]
			if not k is String or not StateIO.is_number(v):
				push_error("BaseState: %s inválido" % key)
				return null
			into[k] = StateIO.to_signed_int(v)
	b.famine_hours = StateIO.to_int(d.get("famine_hours"))
	b.refugee_hours = StateIO.to_int(d.get("refugee_hours"))
	b.training_halted = halted_value
	var acc_value: Variant = d.get("contagion_acc", 0.0)
	var warn_value: Variant = d.get("last_contagion_warning", -1)
	if not StateIO.is_float(acc_value) or not StateIO.is_number(warn_value):
		push_error("BaseState: contágio inválido")
		return null
	b.contagion_acc = StateIO.decode_float(acc_value)
	b.last_contagion_warning = StateIO.to_signed_int(warn_value)
	var loss_value: Variant = d.get("defense_loss_acc", 0.0)
	var damage_value: Variant = d.get("damage_acc", 0.0)
	var breach_value: Variant = d.get("last_breach_warning", -1)
	if not StateIO.is_float(loss_value) or not StateIO.is_float(damage_value) or not StateIO.is_number(breach_value):
		push_error("BaseState: defesa inválida")
		return null
	b.defense_loss_acc = StateIO.decode_float(loss_value)
	b.damage_acc = StateIO.decode_float(damage_value)
	b.last_breach_warning = StateIO.to_signed_int(breach_value)
	var loot_value: Variant = d.get("last_loot_warning", -1)
	if not StateIO.is_number(loot_value):
		push_error("BaseState: aviso de saque inválido")
		return null
	b.last_loot_warning = StateIO.to_signed_int(loot_value)
	var active_value: Variant = d.get("research_active", "")
	var progress_value: Variant = d.get("research_progress", 0.0)
	var done_value: Variant = StateIO.string_list(d.get("research_done", []))
	if not active_value is String or not StateIO.is_float(progress_value) or done_value == null:
		push_error("BaseState: pesquisa inválida")
		return null
	var active_text: String = active_value
	b.research_active = StringName(active_text)
	b.research_progress = StateIO.decode_float(progress_value)
	var done_strings: Array[String] = done_value
	for id: String in done_strings:
		b.research_done.append(StringName(id))
	var heroes_value: Variant = StateIO.string_list(d.get("heroes", []))
	if heroes_value == null:
		push_error("BaseState: heróis inválidos")
		return null
	var hero_strings: Array[String] = heroes_value
	for id: String in hero_strings:
		b.heroes.append(StringName(id))
	var facility_dicts: Array[Dictionary] = facility_items
	for item: Dictionary in facility_dicts:
		var f: FacilityState = FacilityState.from_dict(item)
		if f == null:
			return null
		b.facilities.append(f)
	var soldier_dicts: Array[Dictionary] = soldier_items
	for item: Dictionary in soldier_dicts:
		var s: SoldierState = SoldierState.from_dict(item)
		if s == null:
			return null
		b.soldiers.append(s)
	var queue_dicts: Array[Dictionary] = queue_items
	for item: Dictionary in queue_dicts:
		var o: RecruitOrder = RecruitOrder.from_dict(item)
		if o == null:
			return null
		b.recruit_queue.append(o)
	return b
