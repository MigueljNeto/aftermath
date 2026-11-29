class_name EventFeed
extends VBoxContainer
## Últimos acontecimentos da partida em cartões (Go: toasts a partir de State.Events).
## Cada cartão fica SECONDS segundos e some aos poucos; o registro completo está na aba
## Acontecimentos da Central. O que já existia ao abrir a partida não aparece.

const MAX_LINES: int = 3
const SECONDS: float = 10.0
const FADE: float = 1.0

var _session: GameSession
## Índice do primeiro acontecimento que ainda pode aparecer.
var _first: int = 0
## Quando cada acontecimento apareceu (segundos de relógio real), pelo índice no registro.
var _born: Dictionary[int, float] = {}


func setup(session: GameSession) -> void:
	_session = session
	session.event_logged.connect(func(_entry: GameLog.Entry) -> void: refresh())
	session.session_started.connect(_skip_old)
	_skip_old()


func _skip_old() -> void:
	_born.clear()
	_first = _session.state().events.entries.size() if _session != null and _session.simulation != null else 0
	refresh()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(_delta: float) -> void:
	var now: float = _now()
	for child: Node in get_children():
		if not child is Control or child.is_queued_for_deletion():
			continue
		var card: Control = child
		var born: float = card.get_meta(&"born", now)
		var index: int = card.get_meta(&"index", 0)
		var age: float = now - born
		if age >= SECONDS + FADE:
			_first = maxi(_first, index + 1)
			refresh()
			return
		card.modulate.a = clampf((SECONDS + FADE - age) / FADE, 0.0, 1.0)


func refresh() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	if _session == null or _session.simulation == null:
		return
	var entries: Array[GameLog.Entry] = _session.state().events.entries
	var now: float = _now()
	for i: int in range(maxi(_first, entries.size() - MAX_LINES), entries.size()):
		if not _born.has(i):
			_born[i] = now
		add_child(_card(entries[i], i))


func _card(e: GameLog.Entry, index: int) -> Control:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_meta(&"index", index)
	card.set_meta(&"born", _born[index])
	var line: String = "Dia %d %02d:00 · %s" % [e.hour / 24 + 1, e.hour % 24, e.text]
	card.set_meta(&"line", line)
	var style: StyleBoxFlat = UiTheme.box(Color(Palette.PANEL, 0.94), Palette.EDGE_DARK, 1)
	style.content_margin_left = 0
	style.content_margin_right = 10
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	card.add_theme_stylebox_override("panel", style)
	var stripe := ColorRect.new()
	stripe.color = Fmt.COLOR_BAD if e.bad else Palette.AMBER
	stripe.custom_minimum_size = Vector2(3, 0)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(stripe)
	row.add_child(Icons.rect(Icons.texture(&"skull" if e.bad else &"info")))
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", -3)
	var text := Label.new()
	text.text = e.text
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", 13)
	var time := Label.new()
	time.text = "Dia %d · %02d:00" % [e.hour / 24 + 1, e.hour % 24]
	time.theme_type_variation = &"SmallLabel"
	box.add_child(text)
	box.add_child(time)
	row.add_child(box)
	card.add_child(row)
	return card


## Textos visíveis, do mais antigo ao mais novo (para testes).
func lines() -> PackedStringArray:
	var out: PackedStringArray = []
	for child: Node in get_children():
		if child is Control and not child.is_queued_for_deletion():
			out.append(str((child as Control).get_meta(&"line")))
	return out
