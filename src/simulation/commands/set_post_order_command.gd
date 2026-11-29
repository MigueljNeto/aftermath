class_name SetPostOrderCommand
extends Command
## Ordens do posto que valem a distância (ADR-066): pedir o próximo nível (o comboio leva
## os materiais) e o tamanho da escolta do comboio.

var location_id: StringName
var upgrade: bool
var escort: int


func _init(id: StringName, wants_upgrade: bool, escort_size: int) -> void:
	location_id = id
	upgrade = wants_upgrade
	escort = escort_size


func validate(state: GameState, data: GameData) -> String:
	var post: PostState = PostRules.post_at(state, location_id)
	if post == null:
		return "o local não é um posto"
	if upgrade and post.level >= PostRules.MAX_LEVEL:
		return "o posto já está no nível máximo"
	if escort < 1 or escort > data.balance.party_max_soldiers:
		return "escolta de 1 a %d soldados" % data.balance.party_max_soldiers
	return ""


func apply(state: GameState, _data: GameData) -> void:
	var post: PostState = PostRules.post_at(state, location_id)
	post.upgrade_requested = upgrade
	post.escort = escort
