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
