extends GdUnitTestSuite
## Tema da interface (estilo militar tático): o projeto usa assets/ui/theme.tres e o
## arquivo está em dia com UiTheme.build() (senão: tools/build_theme.gd).


func test_projeto_usa_o_tema() -> void:
	assert_str(str(ProjectSettings.get_setting("gui/theme/custom"))).is_equal("res://assets/ui/theme.tres")


func test_theme_tres_em_dia_com_o_codigo() -> void:
	var saved: Theme = load("res://assets/ui/theme.tres")
	var built: Theme = UiTheme.build()
	var stale: PackedStringArray = []
	for type: StringName in built.get_type_list():
		for name: StringName in built.get_color_list(type):
			if saved.get_color(name, type) != built.get_color(name, type):
				stale.append("%s/%s" % [type, name])
		for name: StringName in built.get_font_size_list(type):
			if saved.get_font_size(name, type) != built.get_font_size(name, type):
				stale.append("%s/%s" % [type, name])
		for name: StringName in built.get_stylebox_list(type):
			if not saved.has_stylebox(name, type):
				stale.append("%s/%s" % [type, name])
				continue
			var a: StyleBox = saved.get_stylebox(name, type)
			var b: StyleBox = built.get_stylebox(name, type)
			if a is StyleBoxFlat and b is StyleBoxFlat:
				var fa: StyleBoxFlat = a
				var fb: StyleBoxFlat = b
				if fa.bg_color != fb.bg_color or fa.border_color != fb.border_color \
						or fa.border_width_top != fb.border_width_top:
					stale.append("%s/%s" % [type, name])
		if saved.get_type_variation_base(type) != built.get_type_variation_base(type):
			stale.append("%s (variação)" % type)
	assert_array(Array(stale)).override_failure_message(
			"theme.tres desatualizado; rode: godot --headless --path . -s res://tools/build_theme.gd\n%s" % [stale]).is_empty()


func test_variacoes_usadas_existem() -> void:
	var t: Theme = load("res://assets/ui/theme.tres")
	for v: StringName in [&"TitleLabel", &"SectionLabel", &"AccentLabel", &"MutedLabel", &"BadLabel", &"ModalPanel", &"PrimaryButton"]:
		assert_bool(t.is_type_variation(v, t.get_type_variation_base(v))).override_failure_message(String(v)).is_true()


func test_titulos_do_modal_viram_variacoes_em_maiusculas() -> void:
	var title: Label = auto_free(ModalFrame.label("Relatório", 22))
	assert_str(String(title.theme_type_variation)).is_equal("TitleLabel")
	assert_bool(title.uppercase).is_true()
	assert_str(title.text).is_equal("Relatório") # o texto não muda; só a exibição
	var section: Label = auto_free(ModalFrame.label("Diário", 14))
	assert_str(String(section.theme_type_variation)).is_equal("SectionLabel")
	var plain: Label = auto_free(ModalFrame.label("x", 12))
	assert_str(String(plain.theme_type_variation)).is_empty()
