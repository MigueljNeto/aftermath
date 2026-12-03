class_name BattleUnit
extends RefCounted
## Uma figura da batalha tática (ADR-064): soldado, herói, infectado ou rebelde.
## Posição em pisos da cidade (o centro do piso (x, y) é (x + 0,5, y + 0,5)).

enum Kind { SOLDIER, HERO, ZOMBIE, REBEL }
enum Order { IDLE, MOVE, ATTACK, HOLD, RETREAT }

var id: int
var kind: Kind
## Soldado do jogador (-1 para os outros).
var soldier_id: int = -1
## Soldado da guarnição do posto defendido (volta para o posto, não para o grupo).
var garrison: bool = false
var name: String = ""
var pos := Vector2.ZERO
var hp: float = 1.0
var max_hp: float = 1.0
var damage: float = 0.0
var speed: float = 1.0
var cooldown: float = 0.0
var order: Order = Order.IDLE
var target_id: int = -1
var path := PackedVector2Array()
var repath: float = 0.0
var dead: bool = false
## Saiu pela borda do recorte (recuo).
var extracted: bool = false
## Direção para onde olha (apresentação) e se agiu no último passo (atirou ou golpeou).
var facing := Vector2(1, 0.5)
var acting: float = 0.0
var walking: bool = false
## Último tiro (apresentação): alvo em pisos e segundos que o traço ainda aparece.
var shot := Vector2.ZERO
var shot_left: float = 0.0


func is_player() -> bool:
	return kind == Kind.SOLDIER or kind == Kind.HERO


func in_field() -> bool:
	return not dead and not extracted
