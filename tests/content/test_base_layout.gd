extends GdUnitTestSuite
## Os centros das instalações em BaseLayout batem com o mapa da base (maps/base/base.tmx).


func test_centros_batem_com_o_mapa() -> void:
	var xml := XMLParser.new()
	assert_int(xml.open("res://maps/base/base.tmx")).is_equal(OK)
	var found: Dictionary[StringName, Vector2] = {}
	var pending: Vector2 = Vector2.ZERO
	var pending_size: Vector2 = Vector2.ZERO
	while xml.read() == OK:
		if xml.get_node_type() != XMLParser.NODE_ELEMENT:
			continue
		if xml.get_node_name() == "object" and xml.has_attribute("type") and xml.get_named_attribute_value("type") == "instance":
			pending = Vector2(xml.get_named_attribute_value("x").to_float(), xml.get_named_attribute_value("y").to_float())
			pending_size = Vector2(xml.get_named_attribute_value("width").to_float(),
					xml.get_named_attribute_value("height").to_float())
		elif xml.get_node_name() == "property" and xml.get_named_attribute_value("name") == "facility_id":
			found[StringName(xml.get_named_attribute_value("value"))] = pending + pending_size / 2.0
	assert_int(found.size()).is_equal(BaseLayout.CENTERS.size())
	for id: StringName in found:
		assert_vector(BaseLayout.CENTERS.get(id, Vector2(-1, -1))).override_failure_message(String(id)).is_equal(found[id])
