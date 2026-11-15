extends GdUnitTestSuite
## Garante que todo script do projeto compila com as regras de tipagem estrita
## (avisos de tipo tratados como erro), inclusive os que nenhum teste carrega.

const ROOTS: Array[String] = ["res://src", "res://scenes"]


func test_todos_os_scripts_compilam() -> void:
	var scripts: Array[String] = []
	for root: String in ROOTS:
		_collect(root, scripts)
	assert_array(scripts).is_not_empty()
	for path: String in scripts:
		var script: GDScript = ResourceLoader.load(path, "GDScript", ResourceLoader.CACHE_MODE_IGNORE)
		assert_bool(script != null and script.can_instantiate()) \
				.override_failure_message("script não compila: %s" % path).is_true()


func _collect(dir_path: String, out: Array[String]) -> void:
	for file: String in DirAccess.get_files_at(dir_path):
		if file.ends_with(".gd"):
			out.append(dir_path.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir_path):
		_collect(dir_path.path_join(sub), out)
