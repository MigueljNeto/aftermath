class_name DailyBalance
extends RefCounted
## Saldo diário da base, por recurso. Go: sim.Balance (internal/sim/economy.go).
## Ainda sem a janela de gastos de combate (Fase 4/5).

## Produção da base: posto + instalações produtoras (Q1, opção d).
var production := ResourceBag.new()
## Manutenção das instalações.
var upkeep := ResourceBag.new()
## Sobreviventes, soldados, treinamento e oficina.
var consumption := ResourceBag.new()


## Saldo por dia: produção − manutenção − consumo.
func net() -> ResourceBag:
	return production.sub(upkeep).sub(consumption)
