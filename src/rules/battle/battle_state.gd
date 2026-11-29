class_name BattleState
extends RefCounted
## Uma batalha tática em andamento (ADR-064). Fica só na memória: o mundo está parado
## e não se salva no meio dela; no fim, FinishBattleCommand aplica o resultado.

enum Enemy { HORDE, REBELS, LOCATION, PACK }

## Caixa de saque num local (ADR-065).
class Crate:
	var pos := Vector2.ZERO
	var kind: ResourceType.Kind
	var amount: float = 0.0
	var progress: float = 0.0
	var taken: bool = false
	## Passo em que alguém já mexeu nela (um soldado por caixa de cada vez).
	var busy_at: float = -1.0
enum Outcome { NONE, VICTORY, RETREAT, WIPED }

const STEP: float = 0.1

var enemy: Enemy = Enemy.HORDE
## Horda (ID) ou região rebelde (ID) enfrentada.
var horde_id: int = -1
var region_id: StringName = &""
var location_id: StringName = &""
## Posto defendido (ADR-066) e a incursão rebelde que o ataca (-1 se horda ou outro caso).
var post_id: StringName = &""
var raid_id: int = -1
var crates: Array[Crate] = []
## Espaço livre na mochila e o que já foi saqueado.
var room: float = 0.0
var looted := ResourceBag.new()
## Recorte da cidade (pisos) e pisos bloqueados por prédios (índice local).
var rect := Rect2i()
var blocked := PackedByteArray()
var grid: AStarGrid2D
var units: Array[BattleUnit] = []
var next_id: int = 1
var time: float = 0.0
## Infectados da horda que ainda podem entrar, e quando entra a próxima onda.
var pool: int = 0
var wave_timer: float = 0.0
## Pisos da borda por onde os inimigos entram.
var spawn_tiles: Array[Vector2i] = []
var kills: int = 0
var ammo: float = 0.0
var ammo_used: float = 0.0
var outcome: Outcome = Outcome.NONE
var hero_fallen: bool = false
var hero_fallen_at := Vector2.ZERO
var fallen: Array[String] = []
var rng: SimRng = SimRng.with_seed(0)


func unit(unit_id: int) -> BattleUnit:
	for u: BattleUnit in units:
		if u.id == unit_id:
			return u
	return null


func is_over() -> bool:
	return outcome != Outcome.NONE


func walkable(tile: Vector2i) -> bool:
	if not rect.has_point(tile):
		return false
	var local: Vector2i = tile - rect.position
	return blocked[local.y * rect.size.x + local.x] == 0


func player_units() -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u: BattleUnit in units:
		if u.is_player() and u.in_field():
			out.append(u)
	return out


func enemy_units() -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for u: BattleUnit in units:
		if not u.is_player() and u.in_field():
			out.append(u)
	return out
