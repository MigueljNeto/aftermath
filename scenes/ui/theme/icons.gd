class_name Icons
extends RefCounted
## Ícones da interface (24 px, gerados por tools/ui_art.py em assets/ui/icons).

const DIR: String = "res://assets/ui/icons/%s.png"
const SIZE: int = 24
const RESOURCES: Array[StringName] = [&"food", &"materials", &"fuel", &"medicine", &"ammo"]


static func texture(name: StringName) -> Texture2D:
	var tex: Texture2D = load(DIR % name)
	return tex


static func resource(kind: ResourceType.Kind) -> Texture2D:
	return texture(RESOURCES[kind])


## Ícone pronto para pôr num contêiner.
static func rect(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(SIZE, SIZE)
	r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
