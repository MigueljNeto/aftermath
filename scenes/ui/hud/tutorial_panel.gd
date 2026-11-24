class_name TutorialPanel
extends PanelContainer
## Introdução guiada (J5): mensagens de rádio do Comando Central, um passo por vez.
## Cada passo avança quando o jogador faz a ação pedida (ou no botão, nos passos só de
## leitura); o alvo do passo pisca. O passo fica em GameState.tutorial_step (-1 = fim).
## Só apresentação: nada aqui muda regras.

const STEPS: Array[Dictionary] = [
	{"id": "order", "button": "Entendido",
		"text": "Coronel, aqui é o Comando Central. A instalação está sob o seu comando. A missão: transformar esta base numa zona segura, capaz de receber sobreviventes e mantê-los protegidos. Vamos repassar os procedimentos."},
	{"id": "barracks", "task": "Clique no Quartel.",
		"text": "Comece pelos militares. O Quartel recruta, treina e abriga os soldados."},
	{"id": "recruit", "task": "No painel do Quartel, clique em Recrutar.",
		"text": "Cada recrutamento custa recursos e leva algumas horas para ficar pronto."},
	{"id": "upgrade", "task": "Abra outra instalação (a Horta, por exemplo) e mande melhorar ou restaurar.",
		"text": "Para receber civis, a base precisa de instalações funcionando: comida, abrigo e oficina."},
	{"id": "time", "task": "Retome o tempo: Espaço ou o botão Retomar.",
		"text": "As ordens só andam com o tempo correndo. Pause sempre que precisar pensar."},
	{"id": "map", "task": "Abra o Mapa global (aba no topo ou Tab).",
		"text": "Fora dos muros, a cidade está tomada pela infecção. O mapa global mostra o que já conhecemos."},
	{"id": "expedition", "task": "Clique num local do mapa, depois em Enviar expedição e confirme.",
		"text": "Operações de reconhecimento revelam a cidade e trazem recursos. Cada infectado abatido reduz a infecção da região."},
	{"id": "ops", "task": "Abra a aba Operações.",
		"text": "Acompanhe tudo pela Central de Operações: expedições, soldados, defesa da base e pesquisa."},
	{"id": "goal", "button": "Concluir",
		"text": "O objetivo, coronel: estabelecer a zona segura. Deixe %d regiões com infecção baixa, incluindo a da base, e mantenha assim por %d dias. O progresso fica no painel de objetivo. Câmbio, desligo."},
]
const COLOR_HINT := Color(1.0, 0.82, 0.4)

var _session: GameSession
var _main: Node
var _step_label: Label
var _text: Label
var _task: Label
var _next: Button
var _shown: int = -2
var _hinted: Array[CanvasItem] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = 8.0
	offset_top = 136.0
	custom_minimum_size = Vector2(380, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var title := Label.new()
	title.text = "Rádio · Comando Central"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_step_label = Label.new()
	_step_label.add_theme_font_size_override("font_size", 12)
	header.add_child(_step_label)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(380, 0)
	box.add_child(_text)
	_task = Label.new()
	_task.name = "Task"
	_task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task.custom_minimum_size = Vector2(380, 0)
	_task.add_theme_color_override("font_color", COLOR_HINT)
	box.add_child(_task)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(footer)
	var skip := Button.new()
	skip.name = "SkipButton"
	skip.text = "Pular introdução"
	skip.focus_mode = Control.FOCUS_NONE
	skip.pressed.connect(finish)
	footer.add_child(skip)
	_next = Button.new()
	_next.name = "NextButton"
	_next.theme_type_variation = &"PrimaryButton"
	_next.focus_mode = Control.FOCUS_NONE
	_next.pressed.connect(advance)
	footer.add_child(_next)
	visible = false


## `main` responde current_screen() e base_selected() e guarda os alvos dos destaques.
func setup(session: GameSession, main: Node) -> void:
	_session = session
	_main = main


func step() -> int:
	if _session == null or _session.simulation == null:
		return -1
	return _session.state().tutorial_step


func step_id() -> String:
	var s: int = step()
	return STEPS[s]["id"] if s >= 0 and s < STEPS.size() else ""


func advance() -> void:
	var s: int = step()
	if s < 0:
		return
	_session.state().tutorial_step = s + 1 if s + 1 < STEPS.size() else -1


func finish() -> void:
	if _session != null and _session.simulation != null:
		_session.state().tutorial_step = -1


func _process(_delta: float) -> void:
	var s: int = step()
	if s >= 0 and s < STEPS.size():
		var id: String = STEPS[s]["id"]
		if _done(id):
			advance()
			s = step()
	if s != _shown:
		_show(s)
	visible = s >= 0 and s < STEPS.size() and _hud_visible()
	_pulse()


func _hud_visible() -> bool:
	if _main == null:
		return false
	var on: Variant = _main.call(&"hud_visible")
	return on is bool and on


func _show(s: int) -> void:
	_shown = s
	_set_hints([])
	if s < 0 or s >= STEPS.size():
		return
	var st: Dictionary = STEPS[s]
	_step_label.text = "Passo %d de %d" % [s + 1, STEPS.size()]
	var text: String = st["text"]
	if st["id"] == "goal":
		text = text % [VictoryRules.needed(_session.data), _session.data.world.safe_hold_days]
	_text.text = text
	_task.text = "▶ " + str(st["task"]) if st.has("task") else ""
	_task.visible = st.has("task")
	_next.text = str(st.get("button", ""))
	_next.visible = st.has("button")
	var targets: Variant = _main.call(&"tutorial_targets", st["id"])
	if targets is Array:
		var list: Array = targets
		_set_hints(list)


## O passo foi cumprido? (os passos de leitura avançam só no botão)
func _done(id: String) -> bool:
	var state: GameState = _session.state()
	var screen: Variant = _main.call(&"current_screen")
	match id:
		"barracks":
			var selected: Variant = _main.call(&"base_selected")
			return selected is StringName and selected == &"barracks"
		"recruit":
			return not state.base.recruit_queue.is_empty()
		"upgrade":
			for f: FacilityState in state.base.facilities:
				if f.build_hours_left > 0:
					return true
			return false
		"time":
			return not _session.clock.is_paused()
		"map":
			return screen is StringName and screen == ScreenTabs.MAP
		"expedition":
			return not state.expeditions.is_empty()
		"ops":
			return screen is StringName and screen == ScreenTabs.OPS
	return false


func _set_hints(targets: Array) -> void:
	for item: CanvasItem in _hinted:
		if is_instance_valid(item):
			if item is FacilityView:
				(item as FacilityView).hinted = false
			else:
				item.self_modulate = Color.WHITE
	_hinted.clear()
	for t: Variant in targets:
		if t is CanvasItem:
			var item: CanvasItem = t
			_hinted.append(item)
			if item is FacilityView:
				(item as FacilityView).hinted = true


func _pulse() -> void:
	var k: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
	for item: CanvasItem in _hinted:
		if is_instance_valid(item) and item is not FacilityView:
			item.self_modulate = Color.WHITE.lerp(COLOR_HINT * 1.4, k)


## Alvos destacados agora (para testes).
func hinted() -> Array[CanvasItem]:
	return _hinted


func text() -> String:
	return _text.text
