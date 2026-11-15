class_name EventFeed
extends VBoxContainer
## Últimos acontecimentos da partida (Go: toasts a partir de State.Events).

const MAX_LINES: int = 5

var _session: GameSession


func setup(session: GameSession) -> void:
	_session = session
	session.event_logged.connect(func(_entry: GameLog.Entry) -> void: refresh())
	session.session_started.connect(refresh)
	refresh()


func refresh() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	if _session == null or _session.simulation == null:
		return
	var entries: Array[GameLog.Entry] = _session.state().events.entries
	for i: int in range(maxi(0, entries.size() - MAX_LINES), entries.size()):
		var e: GameLog.Entry = entries[i]
		var label := Label.new()
		label.text = "Dia %d %02d:00 · %s" % [e.hour / 24 + 1, e.hour % 24, e.text]
		label.add_theme_font_size_override(&"font_size", 12)
		label.add_theme_color_override(&"font_color", Fmt.COLOR_BAD if e.bad else Palette.TEXT)
		label.add_theme_color_override(&"font_outline_color", Color.BLACK)
		label.add_theme_constant_override(&"outline_size", 4)
		add_child(label)


## Textos visíveis, do mais antigo ao mais novo (para testes).
func lines() -> PackedStringArray:
	var out: PackedStringArray = []
	for child: Node in get_children():
		if child is Label and not child.is_queued_for_deletion():
			var label: Label = child
			out.append(label.text)
	return out
