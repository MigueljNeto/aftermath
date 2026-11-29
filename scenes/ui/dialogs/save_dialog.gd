class_name SaveDialog
extends Control
## Janela de saves. Dois modos:
##   - SAVE: os 5 slots manuais; vazio grava, ocupado pede confirmação;
##   - LOAD: todos os saves (manuais, automáticos e rápido), do mais recente ao mais
##     antigo; carregar avisa que o progresso não salvo será perdido; apagar confirma.
## Cada linha mostra o dia e a hora do jogo, a data real, soldados e sobreviventes.

## A partida foi carregada pela janela (Main fecha o menu de pausa).
signal loaded(slot: String)
## A partida foi salva pela janela.
signal saved(slot: String)

enum Mode { SAVE, LOAD }

const WIDTH: float = 620.0

var mode: Mode = Mode.SAVE
## Carregar avisa que o progresso não salvo será perdido (falso vindo da tela inicial
## ou da derrota, J4).
var warn_progress: bool = true

var _session: GameSession
var _confirm: ConfirmDialog
var _title: Label
var _list: VBoxContainer
var _message: Label


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_theme_constant_override("separation", 10)
	_title = ModalFrame.label("", 22, Color.WHITE, false)
	ModalFrame.header(content, _title, close)
	_list = VBoxContainer.new()
	_list.name = "SlotList"
	_list.add_theme_constant_override("separation", 6)
	_message = ModalFrame.label("", 13, Fmt.COLOR_BAD)
	_message.name = "Message"
	for node: Control in [_list, _message]:
		content.add_child(node)
	visible = false


func setup(session: GameSession, confirm: ConfirmDialog) -> void:
	_session = session
	_confirm = confirm


func open(new_mode: Mode, warn: bool = true) -> void:
	mode = new_mode
	warn_progress = warn
	_message.text = ""
	_title.text = "Salvar partida" if mode == Mode.SAVE else "Carregar partida"
	refresh()
	visible = true


func close() -> void:
	visible = false


## Remonta a lista de slots a partir dos arquivos.
func refresh() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var shown: Array[SaveCatalog.Entry] = _session.saves.entries(SaveCatalog.manual_slots()) \
			if mode == Mode.SAVE else _session.saves.existing_by_date()
	if shown.is_empty():
		_list.add_child(ModalFrame.label("Nenhuma partida salva.", 0, Fmt.COLOR_MUTED))
	for e: SaveCatalog.Entry in shown:
		_list.add_child(_row(e))


## Texto da linha de um slot (para a lista e para os testes).
static func describe(e: SaveCatalog.Entry, index_label: String) -> String:
	if not e.exists:
		return "%s · vazio" % index_label
	if e.corrupt:
		return "%s · arquivo corrompido" % index_label
	var parts: PackedStringArray = ["%s · Dia %d, %02d:00" % [index_label, e.day(), e.hour_of_day()]]
	if e.soldiers >= 0 and e.survivors >= 0:
		parts.append("%d soldados · %d sobreviventes" % [e.soldiers, e.survivors])
	if e.defeated:
		parts.append("base caída")
	return "  ·  ".join(parts)


## Data real da gravação no fuso local ("16/11/2026 21:05").
static func real_date(e: SaveCatalog.Entry) -> String:
	if e.saved_at_ms <= 0:
		return ""
	var bias_value: Variant = Time.get_time_zone_from_system().get("bias", 0)
	var bias: int = bias_value if bias_value is int else 0
	var local: int = e.saved_at_ms / 1000 + bias * 60
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(local)
	return "%02d/%02d/%04d %02d:%02d" % [d["day"], d["month"], d["year"], d["hour"], d["minute"]]


func _slot_label(e: SaveCatalog.Entry) -> String:
	match e.kind:
		SaveCatalog.Kind.MANUAL:
			return "Slot %s" % e.slot.trim_prefix("manual_")
		SaveCatalog.Kind.AUTO:
			return "Automático"
	return "Rápido"


func _row(e: SaveCatalog.Entry) -> Control:
	var card := PanelContainer.new()
	card.name = e.slot
	card.theme_type_variation = &"Card"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var icon: StringName = &"menu" if not e.exists else (&"skull" if e.defeated or e.corrupt else &"clock")
	var tex: TextureRect = Icons.rect(Icons.texture(icon))
	tex.modulate = Color(1, 1, 1, 0.4) if not e.exists else Color.WHITE
	row.add_child(tex)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 0)
	var text := ModalFrame.label(describe(e, _slot_label(e)), 0, Fmt.COLOR_MUTED if not e.exists else Color.WHITE, false)
	text.name = "Info"
	if e.exists and not e.corrupt:
		text.add_theme_font_override("font", UiTheme.bold())
	info.add_child(text)
	var date: String = real_date(e)
	if e.exists and date != "":
		info.add_child(ModalFrame.label("Salvo em " + date, 12, Fmt.COLOR_MUTED, false))
	row.add_child(info)
	if mode == Mode.SAVE:
		var save_button := _button("SaveButton", "Sobrescrever" if e.exists else "Salvar", false)
		save_button.pressed.connect(_ask_save.bind(e))
		row.add_child(save_button)
	else:
		var load_button := _button("LoadButton", "Carregar", true)
		load_button.disabled = not e.is_loadable()
		load_button.pressed.connect(_ask_load.bind(e))
		var delete_button := _button("DeleteButton", "Apagar", false)
		delete_button.pressed.connect(_ask_delete.bind(e))
		row.add_child(load_button)
		row.add_child(delete_button)
	return card


func _button(node_name: String, text: String, primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if primary:
		b.theme_type_variation = &"PrimaryButton"
	return b


func _ask_save(e: SaveCatalog.Entry) -> void:
	if not e.exists:
		_save(e.slot)
		return
	_confirm.ask("Sobrescrever?", "%s será substituído pela partida atual." % _slot_label(e),
			"Sobrescrever", _save.bind(e.slot))


func _ask_load(e: SaveCatalog.Entry) -> void:
	if not warn_progress:
		_load(e.slot)
		return
	_confirm.ask("Carregar partida?", "O progresso não salvo da partida atual será perdido.",
			"Carregar", _load.bind(e.slot))


func _ask_delete(e: SaveCatalog.Entry) -> void:
	_confirm.ask("Apagar save?", "%s (%s) será apagado. Não dá para desfazer." % [_slot_label(e),
			describe(e, "").trim_prefix(" · ")], "Apagar", _delete.bind(e.slot))


func _save(slot: String) -> void:
	var reason: String = _session.save_game(slot)
	if reason != "":
		_message.text = reason
		return
	close()
	saved.emit(slot)


func _load(slot: String) -> void:
	var reason: String = _session.load_game(slot)
	if reason != "":
		_message.text = "Não foi possível carregar: " + reason
		refresh()
		return
	close()
	loaded.emit(slot)


func _delete(slot: String) -> void:
	var reason: String = _session.saves.delete(slot)
	_message.text = reason
	refresh()
