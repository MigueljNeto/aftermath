extends GdUnitTestSuite
## Fase 0: confirma que o runner headless do gdUnit4 funciona e que a tipagem
## estática é exigida pelo projeto.


func test_runner_executa() -> void:
	var soma: int = 2 + 3
	assert_int(soma).is_equal(5)


func test_versao_do_godot() -> void:
	var info: Dictionary = Engine.get_version_info()
	var major: int = info["major"]
	var minor: int = info["minor"]
	assert_int(major).is_equal(4)
	assert_int(minor).is_greater_equal(7)
