class_name ContactDialog
extends Control
## Contato do grupo do herói (ADR-064): lutar abre a batalha tática; recuar volta alguns
## pisos pelo caminho feito, sem batalha.

signal answered(fight: bool)

const WIDTH: float = 460.0

var _title: Label
var _text: Label
var _back: Button


func _ready() -> void:
	var content: VBoxContainer = ModalFrame.build(self, WIDTH)
	content.add_theme_constant_override("separation", 12)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(Icons.rect(Icons.texture(&"info")))
	_title = ModalFrame.label("", 18, Color.WHITE, false)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_title)
	content.add_child(head)
	_text = ModalFrame.label("")
	_text.theme_type_variation = &"MutedLabel"
	_text.add_theme_font_size_override("font_size", 15)
	content.add_child(_text)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	var back := Button.new()
	back.name = "RetreatButton"
	back.text = "Recuar"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: _answer(false))
	_back = back
	var fight := Button.new()
	fight.name = "FightButton"
	fight.text = "Lutar"
	fight.theme_type_variation = &"PrimaryButton"
	fight.focus_mode = Control.FOCUS_NONE
	fight.pressed.connect(func() -> void: _answer(true))
	buttons.add_child(back)
	buttons.add_child(fight)
	content.add_child(buttons)
	visible = false


func open(session: GameSession) -> void:
	var state: GameState = session.state()
	var p: PartyState = state.party
	if p == null or not p.has_contact():
		return
	var data: GameData = session.data
	var who: String = PartyRules.leader_name(p, data)
	_back.text = "Recuar"
	if p.contact_kind == &"post_horde" or p.contact_kind == &"post_raid":
		var post: PostState = PostRules.post_at(state, p.contact_region)
		var name: String = data.world.location(p.contact_region).display_name
		var foe: String = "uma horda" if p.contact_kind == &"post_horde" else "uma incursão rebelde"
		_title.text = "Posto sob ataque"
		_text.text = "%s ataca o posto %s (guarnição de %d). %s está perto: defender leva o grupo até lá e a guarnição luta junto." % [
				foe.capitalize(), name, post.garrison.size() if post != null else 0, who]
		_back.text = "Deixar a guarnição"
	elif p.contact_kind == &"pack":
		var pack: PackState = PackRules.pack(state, p.contact_id)
		_title.text = "Bando errante"
		_text.text = "Um bando de %d infectados alcançou %s. Na batalha eles chegam em ondas; dá para recuar pela borda." % [
				roundi(pack.count) if pack != null else 0, who]
	elif p.contact_kind == &"horde":
		var count: int = 0
		for h: HordeState in state.hordes:
			if h.id == p.contact_id:
				count = roundi(h.count)
		_title.text = "Horda à vista"
		_text.text = "%s encontrou uma horda de %d infectados. Na batalha eles chegam em ondas; dá para recuar pela borda a qualquer momento." % [who, count]
	else:
		var region: RegionState = state.world.region(p.contact_region)
		_title.text = "Território rebelde"
		_text.text = "%s entrou em %s, controlado por %d rebeldes. Até %d podem enfrentar o grupo." % [who,
				data.world.region(p.contact_region).display_name, region.faction_soldiers,
				mini(data.balance.rebel_group, region.faction_soldiers)]
	visible = true


func _answer(fight: bool) -> void:
	visible = false
	answered.emit(fight)
