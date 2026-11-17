class_name PassiveStrategy
extends BalanceStrategy
## Parado: nenhuma ação além de responder aos acontecimentos (que não acontecem, pois
## nenhuma expedição sai). A referência da calibração da Fase 5.


func id() -> String:
	return "parado"
