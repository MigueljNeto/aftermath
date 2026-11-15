class_name LogTab
extends VBoxContainer
## Aba Acontecimentos: o registro completo da partida (GameLog), do mais novo para o
## mais antigo, com filtro para só as notícias ruins.

var _session: GameSession
var _only_bad: CheckBox
var _count: Label
var _list: ItemList


func _ready() -> void:
	name = "Acontecimentos"
	add_theme_constant_override("separation", 8)
	var header := HBoxContainer.new()
	_count = ModalFrame.label("", 0, Fmt.COLOR_MUTED, false)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_only_bad = CheckBox.new()
	_only_bad.name = "OnlyBad"
	_only_bad.text = "Só notícias ruins"
	_only_bad.focus_mode = Control.FOCUS_NONE
	_only_bad.toggled.connect(func(_on: bool) -> void: refresh())
	header.add_child(_count)
	header.add_child(_only_bad)
	_list = ItemList.new()
	_list.name = "List"
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.focus_mode = Control.FOCUS_NONE
	_list.select_mode = ItemList.SELECT_SINGLE
	add_child(header)
	add_child(_list)


func setup(session: GameSession) -> void:
	_session = session


func set_only_bad(on: bool) -> void:
	_only_bad.button_pressed = on


func refresh() -> void:
	if _session == null or _session.simulation == null:
		return
	var entries: Array[GameLog.Entry] = _session.state().events.entries
	_list.clear()
	var shown: int = 0
	for i: int in range(entries.size() - 1, -1, -1):
		var e: GameLog.Entry = entries[i]
		if _only_bad.button_pressed and not e.bad:
			continue
		var idx: int = _list.add_item("Dia %d %02d:00 · %s" % [e.hour / 24 + 1, e.hour % 24, e.text])
		if e.bad:
			_list.set_item_custom_fg_color(idx, Fmt.COLOR_BAD)
		shown += 1
	if entries.is_empty():
		_count.text = "Nada aconteceu ainda."
	else:
		_count.text = "%d de %d registros" % [shown, entries.size()]


func list() -> ItemList:
	return _list
