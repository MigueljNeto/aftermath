class_name EventEffect
extends Resource
## Efeito de uma opção de acontecimento (ADR-022). Cada subclasse aplica uma
## consequência à expedição, à base ou ao mundo por meio do EffectContext.


func apply(_ctx: EffectContext) -> void:
	pass


## Texto curto para a interface ("" = não mostrar).
func describe() -> String:
	return ""
