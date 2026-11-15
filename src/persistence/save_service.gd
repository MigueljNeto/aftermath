class_name SaveService
extends RefCounted
## Salva e restaura a partida como JSON versionado (ADR-025).
##
## Formato: {"save_version": int, "state": GameState.to_dict()}.
## Quando o formato mudar, SAVE_VERSION sobe e uma migração da versão anterior
## é adicionada em `_migrate`. Saves de versões futuras são recusados.

const SAVE_VERSION: int = 1
const SAVE_DIR: String = "user://saves"

## Mensagem do último erro (vazia se a última operação deu certo).
var last_error: String = ""


func serialize(state: GameState) -> String:
	# full_precision: sem isso o Godot grava floats com menos dígitos e a partida
	# carregada diverge da original (verificado pelo teste "salvar no meio").
	return JSON.stringify({"save_version": SAVE_VERSION, "state": state.to_dict()}, "\t", true, true)


## Reconstrói o estado a partir do texto JSON; devolve null e preenche last_error se falhar.
func deserialize(text: String) -> GameState:
	last_error = ""
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return _fail("o arquivo não é um save válido (JSON malformado)")
	var data: Dictionary = parsed
	var version_value: Variant = data.get("save_version")
	if not (version_value is float or version_value is int):
		return _fail("o save não informa a versão do formato")
	var version_number: float = version_value
	var version: int = int(version_number)
	if version > SAVE_VERSION:
		return _fail("o save é de uma versão mais nova do jogo (formato %d, suportado até %d)" % [version, SAVE_VERSION])
	data = _migrate(data, version)
	var state_value: Variant = data.get("state")
	if not state_value is Dictionary:
		return _fail("o save não contém o estado da partida")
	var state_dict: Dictionary = state_value
	var state: GameState = GameState.from_dict(state_dict)
	if state == null:
		return _fail("o estado da partida no save está corrompido")
	return state


## Grava a partida em `user://saves/<slot>.json`.
func save_slot(slot: String, state: GameState) -> Error:
	last_error = ""
	var err: Error = DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	if err != OK:
		last_error = "não foi possível criar a pasta de saves (%s)" % error_string(err)
		return err
	return save_to(slot_path(slot), state)


## Carrega a partida de `user://saves/<slot>.json`; null se falhar (ver last_error).
func load_slot(slot: String) -> GameState:
	return load_from(slot_path(slot))


func save_to(path: String, state: GameState) -> Error:
	last_error = ""
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		var err: Error = FileAccess.get_open_error()
		last_error = "não foi possível gravar %s (%s)" % [path, error_string(err)]
		return err
	file.store_string(serialize(state))
	file.close()
	return OK


func load_from(path: String) -> GameState:
	last_error = ""
	if not FileAccess.file_exists(path):
		return _fail("save não encontrado: %s" % path)
	return deserialize(FileAccess.get_file_as_string(path))


static func slot_path(slot: String) -> String:
	return "%s/%s.json" % [SAVE_DIR, slot.validate_filename()]


## Converte um save antigo para o formato atual. Versão 1 é a primeira: nada a fazer.
func _migrate(data: Dictionary, _from_version: int) -> Dictionary:
	return data


func _fail(message: String) -> GameState:
	last_error = message
	return null
