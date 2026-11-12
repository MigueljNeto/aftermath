class_name EventOption
extends Resource
## Uma escolha de um acontecimento: texto, requisitos e efeitos.

@export var label: String
## Suprimentos que a expedição precisa ter para escolher esta opção (ex.: dar comida).
@export var requires_supplies: ResourceAmounts
## Esta escolha já decide a coleta no destino (coletar, coletar em parte ou não coletar).
## Se false, com o objetivo Recolher, a coleta padrão acontece depois.
@export var settles_collection: bool = false
@export var effects: Array[EventEffect] = []


## Resumo dos efeitos, para a interface ("+4 h · combate 3×").
func summary() -> String:
	var parts: PackedStringArray = []
	for e: EventEffect in effects:
		var text: String = e.describe()
		if text != "":
			parts.append(text)
	return " · ".join(parts)
