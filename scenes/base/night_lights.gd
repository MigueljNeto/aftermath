class_name NightLights
extends RefCounted
## Peças das luzes da noite na base: material somado e sem sombra (não escurece com o
## DayNight), halo (PointLight2D) e a máscara de luz de uma imagem por convenção de
## nome (<imagem>_lights.png, gerada por tools/iso_art.py).

static var _material: CanvasItemMaterial
static var _glow_texture: GradientTexture2D
static var _lights_cache: Dictionary[String, Texture2D] = {}


## Material das luzes: soma a cor e ignora a iluminação (acende no escuro).
static func additive_material() -> CanvasItemMaterial:
	if _material == null:
		_material = CanvasItemMaterial.new()
		_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _material


## Halo de luz no chão (desligado até a noite).
static func glow(color: Color, scale_factor: float) -> PointLight2D:
	if _glow_texture == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_glow_texture = GradientTexture2D.new()
		_glow_texture.gradient = g
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5)
		_glow_texture.fill_to = Vector2(1.0, 0.5)
		_glow_texture.width = 128
		_glow_texture.height = 128
	var light := PointLight2D.new()
	light.name = "Glow"
	light.texture = _glow_texture
	light.color = color
	light.texture_scale = scale_factor
	light.scale = Vector2(1.0, 0.5) # achatado como o chão isométrico
	light.enabled = false
	return light


## Máscara de luz da imagem (`.../x.png` → `.../x_lights.png`), ou null se não houver.
static func lights_for(texture: Texture2D) -> Texture2D:
	if texture == null or texture.resource_path == "":
		return null
	var path: String = texture.resource_path.get_basename() + "_lights.png"
	if not _lights_cache.has(path):
		_lights_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _lights_cache[path]
