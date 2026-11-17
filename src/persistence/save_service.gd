class_name SaveService
extends RefCounted
## Salva e restaura a partida como JSON versionado (ADR-025).
##
## Formato: {"save_version": int, "meta": {...} (opcional), "state": GameState.to_dict()}.
## `meta` é um resumo para a lista de saves (J1, docs/proposta-salvamento-j1.md) e é
## ignorado ao carregar. Quando o formato mudar, SAVE_VERSION sobe e uma migração da
## versão anterior é adicionada em `_migrate`. Saves de versões futuras são recusados.

const SAVE_VERSION: int = 1
const SAVE_DIR: String = "user://saves"
## Variável de ambiente que troca a pasta padrão (tools/run_tests.sh a usa para os
## testes não tocarem nos saves do jogador).
const SAVE_DIR_ENV: String = "AFTERMATH_SAVE_DIR"

## Mensagem do último erro (vazia se a última operação deu certo).
var last_error: String = ""
## Pasta dos slots.
var dir: String = default_dir()


## Pasta padrão dos saves: SAVE_DIR, ou a da variável de ambiente SAVE_DIR_ENV.
static func default_dir() -> String:
	var env: String = OS.get_environment(SAVE_DIR_ENV)
	return env if env != "" else SAVE_DIR


func serialize(state: GameState, meta: Dictionary = {}) -> String:
	var envelope: Dictionary = {"save_version": SAVE_VERSION, "state": state.to_dict()}
	if not meta.is_empty():
		envelope["meta"] = meta
	# full_precision: sem isso o Godot grava floats com menos dígitos e a partida
	# carregada diverge da original (verificado pelo teste "salvar no meio").
	return JSON.stringify(envelope, "\t", true, true)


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


## Grava a partida em `<dir>/<slot>.json`.
func save_slot(slot: String, state: GameState, meta: Dictionary = {}) -> Error:
	last_error = ""
	var err: Error = DirAccess.make_dir_recursive_absolute(dir)
	if err != OK:
		last_error = "não foi possível criar a pasta de saves (%s)" % error_string(err)
		return err
	return save_to(path_for(slot), state, meta)


## Carrega a partida de `<dir>/<slot>.json`; null se falhar (ver last_error).
func load_slot(slot: String) -> GameState:
	return load_from(path_for(slot))


## Apaga o slot (não existir não é erro).
func delete_slot(slot: String) -> Error:
	last_error = ""
	var path: String = path_for(slot)
	if not FileAccess.file_exists(path):
		return OK
	var err: Error = DirAccess.remove_absolute(path)
	if err != OK:
		last_error = "não foi possível apagar %s (%s)" % [path, error_string(err)]
	return err


## Grava de forma atômica: escreve em `<path>.tmp` e só então troca pelo arquivo
## final. Se algo falhar no meio, o save anterior continua intacto.
func save_to(path: String, state: GameState, meta: Dictionary = {}) -> Error:
	last_error = ""
	var tmp: String = path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		var err: Error = FileAccess.get_open_error()
		last_error = "não foi possível gravar %s (%s)" % [path, error_string(err)]
		return err
	file.store_string(serialize(state, meta))
	var write_err: Error = file.get_error()
	file.close()
	if write_err != OK:
		DirAccess.remove_absolute(tmp)
		last_error = "não foi possível gravar %s (%s)" % [path, error_string(write_err)]
		return write_err
	var rename_err: Error = DirAccess.rename_absolute(tmp, path)
	if rename_err != OK:
		DirAccess.remove_absolute(tmp)
		last_error = "não foi possível gravar %s (%s)" % [path, error_string(rename_err)]
	return rename_err


func load_from(path: String) -> GameState:
	last_error = ""
	if not FileAccess.file_exists(path):
		return _fail("save não encontrado: %s" % path)
	return deserialize(FileAccess.get_file_as_string(path))


## Caminho do slot nesta instância (pasta `dir`).
func path_for(slot: String) -> String:
	return "%s/%s.json" % [dir, slot.validate_filename()]


## Caminho do slot na pasta padrão.
static func slot_path(slot: String) -> String:
	return "%s/%s.json" % [default_dir(), slot.validate_filename()]


## Converte um save antigo para o formato atual. Versão 1 é a primeira: nada a fazer.
func _migrate(data: Dictionary, _from_version: int) -> Dictionary:
	return data


func _fail(message: String) -> GameState:
	last_error = message
	return null
