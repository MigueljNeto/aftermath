extends GdUnitTestSuite
## Trabalho dos moradores na interface: aba Recursos e painel da instalação.


func test_aba_recursos_mostra_o_posto_e_muda_o_limite() -> void:
	var main: Node = auto_free(Fixtures.main_scene())
	add_child(main)
	var session: GameSession = main.get_node("GameSession")
	var tab: ResourcesTab = main.find_child("Recursos", true, false)
	tab.refresh()
	var post: WorkControl = tab.find_child("Work_post", true, false)
	assert_str(post.text()).contains("60")
	session.apply(SetWorkCommand.new(&"post", 30, false))
	post.refresh()
	assert_int(WorkRules.workers(session.state().base, session.data, &"post")).is_equal(30)
	assert_str(post.text()).contains("limite 30")
