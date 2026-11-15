extends SceneTree
## Gera assets/ui/theme.tres (tema do projeto, gui/theme/custom) a partir de UiTheme.
## Uso: godot --headless --path . -s res://tools/build_theme.gd
## Rode de novo depois de mudar scenes/ui/theme/ (o teste test_ui_theme avisa).

const PATH: String = "res://assets/ui/theme.tres"


func _init() -> void:
	var err: Error = ResourceSaver.save(UiTheme.build(), PATH)
	if err != OK:
		push_error("build_theme: não foi possível salvar %s: %s" % [PATH, error_string(err)])
	else:
		print("build_theme: %s salvo" % PATH)
	quit(0 if err == OK else 1)
