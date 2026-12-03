extends Node2D
## Prévia da cidade procedural (etapa 2 do ADR-049), sem partida:
##   godot --path . res://scenes/world_map/city_preview.tscn -- --seed N [--zoom Z]
##         [--focus X,Y] [--screenshot ARQ]
## Sem --zoom, mostra a cidade inteira; --focus centra a vista num piso.

const SCREENSHOT_FRAMES: int = 4

@onready var _view: CityView = $CityView
@onready var _camera: PanZoomCamera = $Camera


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.07, 0.08, 0.07))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var seed_value: int = int(_arg(args, "--seed", "1"))
	var t0: int = Time.get_ticks_msec()
	var kit: CityKit = CityKit.load_default()
	var city: CityLayout = CityGenerator.generate(CityTemplate.new(), kit, seed_value)
	var t1: int = Time.get_ticks_msec()
	_view.build(city, kit)
	print("cidade %d: gerada em %d ms, desenhada em %d ms, %d objetos" % [
			seed_value, t1 - t0, Time.get_ticks_msec() - t1, city.names.size()])
	var area: Rect2 = _view.bounds(city)
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var fit: float = minf(screen.x / area.size.x, screen.y / area.size.y)
	_camera.bounds = area
	_camera.top_margin = 0.0
	_camera.zoom_min = fit
	_camera.zoom_max = 3.0
	var z: float = float(_arg(args, "--zoom", str(fit)))
	_camera.zoom = Vector2(z, z)
	var focus: String = _arg(args, "--focus", "")
	if focus.contains(","):
		var tile := Vector2(float(focus.get_slice(",", 0)), float(focus.get_slice(",", 1)))
		_camera.position = CityLayout.to_screen(tile)
	else:
		_camera.position = area.get_center()
	var shot: String = _arg(args, "--screenshot", "")
	if shot != "":
		for _i: int in SCREENSHOT_FRAMES:
			await get_tree().process_frame
		var err: Error = get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit(0 if err == OK else 1)


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i: int = args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback
