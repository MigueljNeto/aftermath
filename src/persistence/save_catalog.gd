class_name SaveCatalog
extends RefCounted
## Os slots de salvamento do jogo (J1, docs/proposta-salvamento-j1.md, aprovada):
## 5 manuais, 3 automáticos em rodízio e 1 rápido. Lista os slots com o resumo
## (`meta`) gravado no save, escolhe o próximo automático e apaga. O formato do
## arquivo continua com o SaveService.

enum Kind { MANUAL, AUTO, QUICK }

## Aprovados na proposta J1 (S1, S2).
const MANUAL_SLOTS: int = 5
const AUTO_SLOTS: int = 3
const QUICK_SLOT: String = "quick"

const _KIND_IDS: Array[String] = ["manual", "auto", "quick"]
const _KIND_NAMES: Array[String] = ["Manual", "Automático", "Rápido"]


## Um slot, com ou sem save.
class Entry:
	var slot: String
	var kind: Kind
	var exists: bool = false
	## Existe, mas não pôde ser lido.
	var corrupt: bool = false
	## Data real da gravação (Unix, milissegundos: o rodízio automático pode gravar
	## mais de uma vez no mesmo segundo na velocidade máxima).
	var saved_at_ms: int = 0
	var hour: int = 0
	var soldiers: int = -1
	var survivors: int = -1
	var defeated: bool = false

	func day() -> int:
		return hour / 24 + 1

	func hour_of_day() -> int:
		return hour % 24

	func is_loadable() -> bool:
		return exists and not corrupt


var service := SaveService.new()
## Mensagem do último erro (vazia se a última operação deu certo).
var last_error: String = ""


static func manual_slot(index: int) -> String:
	return "manual_%d" % index


static func auto_slot(index: int) -> String:
	return "auto_%d" % index


static func kind_of(slot: String) -> Kind:
	if slot == QUICK_SLOT:
		return Kind.QUICK
	if slot.begins_with("auto_"):
		return Kind.AUTO
	return Kind.MANUAL


static func kind_name(kind: Kind) -> String:
	return _KIND_NAMES[kind]


static func manual_slots() -> Array[String]:
	var out: Array[String] = []
	for i: int in range(1, MANUAL_SLOTS + 1):
		out.append(manual_slot(i))
	return out


static func auto_slots() -> Array[String]:
	var out: Array[String] = []
	for i: int in range(1, AUTO_SLOTS + 1):
		out.append(auto_slot(i))
	return out


## Todos os slots: manuais, automáticos e o rápido.
static func all_slots() -> Array[String]:
	var out: Array[String] = manual_slots()
	out.append_array(auto_slots())
	out.append(QUICK_SLOT)
	return out


## Resumo gravado junto com o save.
static func meta_for(state: GameState, kind: Kind) -> Dictionary:
	return {
		"kind": _KIND_IDS[kind],
		"saved_at_ms": int(Time.get_unix_time_from_system() * 1000.0),
		"hour": state.hour,
		"soldiers": state.base.soldiers.size() + ExpeditionQueries.soldiers_away(state),
		"survivors": state.base.population,
		"defeated": state.defeated,
	}


## Situação de um slot (lê o arquivo).
func entry(slot: String) -> Entry:
	var e := Entry.new()
	e.slot = slot
	e.kind = kind_of(slot)
	var path: String = service.path_for(slot)
	e.exists = FileAccess.file_exists(path)
	if not e.exists:
		return e
	e.saved_at_ms = FileAccess.get_modified_time(path) * 1000
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		e.corrupt = true
		return e
	var data: Dictionary = parsed
	var state_value: Variant = data.get("state")
	var meta_value: Variant = data.get("meta")
	if not state_value is Dictionary:
		e.corrupt = true
		return e
	var state_dict: Dictionary = state_value
	if not StateIO.is_whole(state_dict.get("hour")):
		e.corrupt = true
		return e
	e.hour = StateIO.to_int(state_dict.get("hour"))
	var defeated_value: Variant = state_dict.get("defeated", false)
	e.defeated = defeated_value is bool and defeated_value
	if meta_value is Dictionary:
		var meta: Dictionary = meta_value
		if StateIO.is_whole(meta.get("saved_at_ms")):
			e.saved_at_ms = StateIO.to_int(meta.get("saved_at_ms"))
		if StateIO.is_whole(meta.get("soldiers")):
			e.soldiers = StateIO.to_int(meta.get("soldiers"))
		if StateIO.is_whole(meta.get("survivors")):
			e.survivors = StateIO.to_int(meta.get("survivors"))
	return e


## Situação de vários slots, na ordem pedida.
func entries(slots: Array[String]) -> Array[Entry]:
	var out: Array[Entry] = []
	for slot: String in slots:
		out.append(entry(slot))
	return out


## Saves existentes, do mais recente para o mais antigo.
func existing_by_date() -> Array[Entry]:
	var out: Array[Entry] = []
	for e: Entry in entries(all_slots()):
		if e.exists:
			out.append(e)
	out.sort_custom(func(a: Entry, b: Entry) -> bool:
		return a.saved_at_ms > b.saved_at_ms if a.saved_at_ms != b.saved_at_ms else a.slot < b.slot)
	return out


## Save carregável mais recente (null se nenhum).
func latest() -> Entry:
	for e: Entry in existing_by_date():
		if e.is_loadable():
			return e
	return null


## Próximo slot automático do rodízio: o primeiro vazio, ou o gravado há mais tempo.
func next_auto_slot() -> String:
	var oldest: Entry = null
	for e: Entry in entries(auto_slots()):
		if not e.exists:
			return e.slot
		if oldest == null or e.saved_at_ms < oldest.saved_at_ms:
			oldest = e
	return oldest.slot


## Grava; devolve "" ou o motivo da falha.
func save(slot: String, state: GameState) -> String:
	last_error = ""
	if service.save_slot(slot, state, meta_for(state, kind_of(slot))) != OK:
		last_error = service.last_error
	return last_error


## Carrega; null se falhar (ver last_error).
func load_state(slot: String) -> GameState:
	var state: GameState = service.load_slot(slot)
	last_error = service.last_error
	return state


## Apaga; devolve "" ou o motivo da falha.
func delete(slot: String) -> String:
	service.delete_slot(slot)
	last_error = service.last_error
	return last_error
