class_name OpsUi
extends RefCounted
## Peças comuns das abas da Central de Operações (montadas em código).

const LIST_WIDTH: float = 320.0


## Lista à esquerda (ItemList) para o padrão lista + detalhes.
static func item_list() -> ItemList:
	var list := ItemList.new()
	list.name = "List"
	list.custom_minimum_size = Vector2(LIST_WIDTH, 0)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.focus_mode = Control.FOCUS_NONE
	list.allow_reselect = true
	return list


## Coluna de detalhes à direita, com rolagem. Devolve a caixa onde vai o conteúdo.
static func detail_column(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	return box


## Cartão centralizado para quando a aba ainda não tem nada a mostrar.
static func empty_state(icon: StringName, title: String, text: String) -> CenterContainer:
	var center := CenterContainer.new()
	center.name = "Empty"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.custom_minimum_size = Vector2(440, 0)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(Icons.rect(Icons.texture(icon)))
	head.add_child(label(title.to_upper(), &"TitleLabel"))
	box.add_child(head)
	var body: Label = label(text, &"MutedLabel")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body)
	return center


static func label(text: String, variation: StringName = &"") -> Label:
	var l := Label.new()
	l.text = text
	if variation != &"":
		l.theme_type_variation = variation
	return l


## Cartão com uma caixa vertical dentro (devolve a caixa; o cartão é o pai dela).
static func card_box(separation: int = 4) -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	card.add_child(box)
	return box


static func button(node_name: String, text: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	return b


## Índice do item cujo metadado é `value` (-1 se não houver).
static func index_of(list: ItemList, value: Variant) -> int:
	for i: int in list.item_count:
		if list.get_item_metadata(i) == value:
			return i
	return -1


## Metadado do item selecionado (null se nada selecionado).
static func selected_meta(list: ItemList) -> Variant:
	var picked: PackedInt32Array = list.get_selected_items()
	return list.get_item_metadata(picked[0]) if not picked.is_empty() else null


## Seleciona o item com o metadado `value`, ou o primeiro (devolve o metadado escolhido).
static func reselect(list: ItemList, value: Variant) -> Variant:
	if list.item_count == 0:
		return null
	var i: int = index_of(list, value)
	if i < 0:
		i = 0
	list.select(i)
	return list.get_item_metadata(i)


## Textos das linhas da lista (para testes).
static func texts(list: ItemList) -> PackedStringArray:
	var out: PackedStringArray = []
	for i: int in list.item_count:
		out.append(list.get_item_text(i))
	return out
