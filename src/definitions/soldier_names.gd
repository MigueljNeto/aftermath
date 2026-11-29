class_name SoldierNames
extends RefCounted
## Nomes e sobrenomes brasileiros dos soldados. O nome sai do hash da semente da
## partida com o número do soldado: não consome o sorteio da simulação e um save
## antigo recebe sempre os mesmos nomes.

const FIRST: Array[String] = [
	"João", "Pedro", "Lucas", "Gabriel", "Mateus", "Rafael", "Gustavo", "Felipe", "Bruno", "Thiago",
	"Diego", "Leonardo", "Rodrigo", "Marcos", "André", "Carlos", "Eduardo", "Fernando", "Vinícius", "Caio",
	"Renato", "Alexandre", "Daniel", "Paulo", "Ricardo", "Júlio", "Samuel", "Otávio", "Wesley", "Igor",
	"Ana", "Maria", "Juliana", "Camila", "Fernanda", "Larissa", "Patrícia", "Beatriz", "Letícia", "Aline",
	"Mariana", "Carolina", "Renata", "Bruna", "Vanessa", "Tatiane", "Débora", "Priscila", "Raquel", "Simone",
]

const LAST: Array[String] = [
	"Silva", "Santos", "Oliveira", "Souza", "Rodrigues", "Ferreira", "Alves", "Pereira", "Lima", "Gomes",
	"Costa", "Ribeiro", "Martins", "Carvalho", "Almeida", "Lopes", "Soares", "Fernandes", "Vieira", "Barbosa",
	"Rocha", "Dias", "Nascimento", "Andrade", "Moreira", "Nunes", "Marques", "Machado", "Mendes", "Freitas",
	"Cardoso", "Ramos", "Gonçalves", "Santana", "Teixeira", "Correia", "Araújo", "Moura", "Cavalcanti", "Batista",
	"Monteiro", "Pinto", "Campos", "Barros", "Rezende", "Farias", "Siqueira", "Medeiros", "Brandão", "Tavares",
]


## Dá nome ao soldado, evitando repetir o nome de outro em `taken`.
static func assign(s: SoldierState, name_seed: int, taken: Array[SoldierState]) -> void:
	var used: Dictionary = {}
	for other: SoldierState in taken:
		if other != s and other.first_name != "":
			used[other.full_name()] = true
	for attempt: int in 8:
		var h: int = hash([name_seed, s.id, attempt]) & 0x7fffffff
		s.first_name = FIRST[h % FIRST.size()]
		s.last_name = LAST[(h / FIRST.size()) % LAST.size()]
		if not used.has(s.full_name()):
			return


## Nomeia os soldados ainda sem nome (na base e em expedições).
static func fill(state: GameState) -> void:
	var all: Array[SoldierState] = state.base.soldiers.duplicate()
	for e: ExpeditionState in state.expeditions:
		all.append_array(e.members)
	if state.party != null:
		all.append_array(state.party.members)
	for post: PostState in state.posts:
		all.append_array(post.garrison)
	for s: SoldierState in all:
		if s.first_name == "":
			assign(s, state.base.name_seed, all)
