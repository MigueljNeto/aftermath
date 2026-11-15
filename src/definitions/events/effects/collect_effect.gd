class_name CollectEffect
extends EventEffect
## Coleta no destino: `fraction` da coleta completa, opcionalmente só de um recurso.
## Só traz recursos com o objetivo Recolher.

@export_range(0.0, 1.0) var fraction: float = 1.0
## &"" = todos; senão o ID do recurso (ex.: &"medicine").
@export var only_resource: StringName = &""


func apply(ctx: EffectContext) -> void:
	ExpeditionRules.collect(ctx, fraction, only_resource)


func describe() -> String:
	var what: String = "coleta"
	if only_resource != &"":
		what = "coleta de %s" % ResourceType.display_name(ResourceType.from_id(only_resource) as ResourceType.Kind).to_lower()
	if is_equal_approx(fraction, 1.0):
		return what + " completa"
	return "%s (%d%%)" % [what, roundi(fraction * 100.0)]
