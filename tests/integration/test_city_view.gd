extends GdUnitTestSuite
## Desenho da cidade procedural: um piso por célula e um sprite por objeto, no lugar certo.


func test_desenha_chao_e_objetos() -> void:
	var template := CityTemplate.new()
	template.size = Vector2i(40, 30)
	var kit: CityKit = CityKit.load_default()
	var city: CityLayout = CityGenerator.generate(template, kit, 3)
	var view: CityView = auto_free(CityView.new())
	add_child(view)
	view.build(city, kit)
	assert_int(view.ground.get_used_cells().size()).is_equal(40 * 30)
	assert_int(view.objects.get_child_count()).is_equal(city.names.size())
	# o canto norte do piso (0, 0) fica na origem: o centro do piso (1, 1) cai em (0, 32)
	var center: Vector2 = view.ground.position + view.ground.map_to_local(Vector2i(1, 1))
	assert_vector(center).is_equal_approx(CityLayout.to_screen(Vector2(1.5, 1.5)), Vector2(0.01, 0.01))
	var first: Sprite2D = view.objects.get_child(0)
	var p: CityKit.Piece = kit.piece(city.names[0])
	assert_vector(first.position).is_equal(CityLayout.to_screen(city.positions[0] + Vector2(p.foot)))
