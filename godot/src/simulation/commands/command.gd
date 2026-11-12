class_name Command
extends RefCounted
## Ordem do jogador (ADR-008/024). A interface nunca altera o estado: cria um
## comando e pede à Simulation que o aplique. `validate` também é usado pela
## interface para desabilitar botões e explicar o motivo, então regra e
## interface nunca divergem.


## Motivo pelo qual o comando não pode ser executado ("" se pode).
## Mensagens em português, prontas para o jogador.
func validate(_state: GameState, _data: GameData) -> String:
	return ""


## Executa o comando. Só é chamado depois de `validate` devolver "".
func apply(_state: GameState, _data: GameData) -> void:
	pass


## "" se o estoque cobre o custo; senão, o que falta (formato do Go: InsufficientError).
static func affordable(stock: ResourceBag, cost: ResourceBag) -> String:
	if stock.covers(cost):
		return ""
	var missing: ResourceBag = stock.missing(cost)
	var parts: PackedStringArray = []
	for kind: ResourceType.Kind in ResourceType.all():
		if missing.amount(kind) > 0.0:
			parts.append("faltam %d de %s" % [ceili(missing.amount(kind)),
					ResourceType.display_name(kind).to_lower()])
	return "recursos insuficientes: " + "; ".join(parts)
