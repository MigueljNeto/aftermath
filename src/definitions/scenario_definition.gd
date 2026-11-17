class_name ScenarioDefinition
extends Resource
## Situação inicial da partida. Os valores padrão vêm do posto do jogador no Go
## (internal/sim/scenario.go, distrito Militar, e StartStock/StartEquipment).

@export var start_stock: ResourceAmounts
## Produção própria do posto, por dia, independente de instalações (Q1, opção d).
## Valor do Go: rendimento do distrito Militar × fração inicial da zona (~33%),
## arredondado: 4 alimentos, 6 materiais, 8 combustível, 2 medicamentos, 10 munição.
## J3b (docs/proposta-balanceamento-j3.md, configuração B): materiais e combustível
## trocados (8 e 6); o combustível sobrava e faltava material.
@export var base_production: ResourceAmounts
@export var population: int = 180
@export var soldiers: int = 24
@export_range(0.0, 1.0) var soldier_training: float = 0.3
@export_range(0.0, 1.0) var soldier_equipment: float = 0.3
## Instalações da base e seus níveis iniciais (0 = inoperante, Q4).
## (O .tres grava as chaves em ordem alfabética; a ordem não tem significado.)
@export var facility_levels: Dictionary[StringName, int] = {}
