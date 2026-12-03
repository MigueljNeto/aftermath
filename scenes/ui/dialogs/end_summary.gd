class_name EndSummary
extends VBoxContainer
## Topo das janelas de fim de partida (derrota e vitória): ícone e título na cor do
## resultado, o dia, o motivo e os números da partida em cartões.

var _when: Label
var _reason: Label
var _cards: HBoxContainer


func _init(title: String, icon: StringName, color: Color) -> void:
	add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var tex: TextureRect = Icons.rect(Icons.texture(icon))
	tex.custom_minimum_size = Vector2(48, 48)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(tex)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title_label := ModalFrame.label(title, 22, Color.WHITE, false)
	title_label.add_theme_color_override("font_color", color)
	titles.add_child(title_label)
	_when = ModalFrame.label("", 13, Palette.MUTED, false)
	titles.add_child(_when)
	head.add_child(titles)
	add_child(head)
	_reason = ModalFrame.label("")
	add_child(_reason)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 8)
	add_child(_cards)


## `cards`: [[ícone, legenda, valor, unidade], ...].
func show_summary(state: GameState, reason: String, cards: Array) -> void:
	_when.text = "Dia %d, %02d:00" % [state.day(), state.hour_of_day()]
	_reason.text = reason
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	for c: Array in cards:
		var icon: StringName = c[0]
		var caption: String = c[1]
		var value: String = c[2]
		var unit: String = c[3]
		var card := StatCard.new("Card", icon, caption)
		card.set_value(value, unit)
		_cards.add_child(card)


## Botões de fim de partida lado a lado, a ação principal à direita.
static func buttons(row_buttons: Array[Button]) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	for b: Button in row_buttons:
		row.add_child(b)
	return row
