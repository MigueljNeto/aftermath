class_name ExpeditionText
extends RefCounted
## Textos de expedição para a interface (diálogo de decisão, painel do mapa e
## relatório). Só leem o estado.

const _SUPPLY_KINDS: Array[ResourceType.Kind] = [ResourceType.Kind.FOOD, ResourceType.Kind.AMMO,
		ResourceType.Kind.FUEL, ResourceType.Kind.MEDICINE]


## Nome do destino ("um local desconhecido" enquanto não foi descoberto).
static func destination_name(e: ExpeditionState, data: GameData, world: WorldState) -> String:
	if not world.location(e.destination).discovered:
		return "um local desconhecido"
	return data.world.location(e.destination).display_name


static func title(e: ExpeditionState) -> String:
	return "Expedição %d" % e.id


## "A caminho de X", "Em X", "Voltando à base", "De volta à base", "Perdida".
static func phase(e: ExpeditionState, data: GameData, world: WorldState) -> String:
	var dest: String = destination_name(e, data, world)
	match e.phase:
		ExpeditionState.Phase.OUTBOUND:
			return "A caminho de %s" % dest
		ExpeditionState.Phase.AT_DESTINATION:
			return "Em %s" % dest
		ExpeditionState.Phase.RETURNING:
			return "Voltando à base"
		ExpeditionState.Phase.RETURNED:
			return "De volta à base"
	return "Perdida"


## Onde está agora: "entre A e B" ou "em A".
static func position(e: ExpeditionState, data: GameData, world: WorldState) -> String:
	var here: String = _place(e.current_location(), data, world)
	var next: StringName = e.next_location()
	if next == &"" or e.leg_progress <= 0.0:
		return "em %s" % here
	return "entre %s e %s" % [here, _place(next, data, world)]


static func soldiers(e: ExpeditionState) -> String:
	return "%d de %d soldados" % [e.members.size(), e.start_size]


## "Alimentos 4 · Munição 2 · Combustível 1 · Medicamentos 0" (o que a expedição leva agora).
static func supplies(e: ExpeditionState) -> String:
	var parts: PackedStringArray = []
	for kind: ResourceType.Kind in _SUPPLY_KINDS:
		var v: float = e.supplies.amount(kind)
		parts.append("%s %s" % [ResourceType.display_name(kind), "<1" if v > 0.0 and v < 1.0 else Fmt.amount(v)])
	return " · ".join(parts)


## Situação da expedição: objetivo e, se ainda está fora, posição, soldados, volta,
## suprimentos, carga e sobreviventes (painel do mapa e Central de Operações).
static func status_lines(e: ExpeditionState, data: GameData, world: WorldState) -> PackedStringArray:
	var lines: PackedStringArray = []
	lines.append("Objetivo: %s" % ExpeditionState.objective_name(e.objective))
	if not e.is_active():
		return lines
	lines.append("Posição: %s" % position(e, data, world))
	lines.append("Soldados: %s" % soldiers(e))
	if e.pending_event != &"":
		lines.append("Esperando sua decisão.")
	else:
		lines.append("Volta em ≈ %d h" % ExpeditionQueries.remaining_hours(e, data))
	lines.append("Leva: %s" % supplies(e))
	lines.append("Carga: %s (até %d)" % [e.cargo.describe_whole(), roundi(ExpeditionQueries.capacity(e, data))])
	if e.survivors > 0:
		lines.append("Sobreviventes junto: %d" % e.survivors)
	return lines


## Texto das baixas estimadas de uma opção.
static func losses(value: float, group: int) -> String:
	if value < 0.05:
		return "Baixas estimadas: nenhuma"
	var text: String = "Baixas estimadas: ≈ %s de %d soldados" % [Fmt.decimal(value), group]
	if value >= group - 0.5:
		text += " (o grupo pode ser dizimado)"
	return text


static func losses_color(value: float) -> Color:
	if value < 0.05:
		return Fmt.COLOR_GOOD
	return Palette.WARN if value < 1.0 else Fmt.COLOR_BAD


## Resumo do relatório de uma expedição encerrada (linhas para o jogador).
static func report_summary(e: ExpeditionState, data: GameData, world: WorldState) -> PackedStringArray:
	var r: ExpeditionReport = e.report
	var lines: PackedStringArray = []
	lines.append("Destino: %s (%s)" % [destination_name(e, data, world),
			ExpeditionState.objective_name(e.objective).to_lower()])
	var end_hour: int = r.finished_hour if r.finished_hour >= 0 else r.launched_hour
	lines.append("Duração: %d h" % (end_hour - r.launched_hour))
	var total: int = r.member_ids.size()
	if e.phase == ExpeditionState.Phase.LOST:
		lines.append("Soldados: nenhum voltou (%d morreram)" % r.deaths)
	else:
		lines.append("Soldados: %d de %d voltaram · %d morreram" % [total - r.deaths, total, r.deaths])
	if not r.fallen.is_empty():
		lines.append("Mortos: %s" % ", ".join(r.fallen))
	if r.saved >= 0.05:
		lines.append("Salvos pelo atendimento: %s" % Fmt.decimal(r.saved))
	if r.kills >= 0.5:
		lines.append("Infectados abatidos: %d" % roundi(r.kills))
	lines.append("Suprimentos levados: %s" % r.supplies_taken.describe_whole())
	if e.phase != ExpeditionState.Phase.LOST:
		lines.append("Entrou no estoque: %s" % r.delivered.describe_whole())
	if r.survivors_delivered > 0:
		lines.append("Sobreviventes trazidos: %d" % r.survivors_delivered)
	if not r.discovered.is_empty():
		var names: PackedStringArray = []
		for id: StringName in r.discovered:
			names.append(data.world.location(id).display_name)
		lines.append("Descobertas: %s" % ", ".join(names))
	for id: StringName in r.clues:
		var clue: ClueDefinition = data.clue(id)
		if clue != null:
			lines.append("Pista: %s" % clue.text)
	for d: String in r.decisions:
		lines.append("Decisão — %s" % d)
	return lines


static func _place(id: StringName, data: GameData, world: WorldState) -> String:
	return data.world.location(id).display_name if world.location(id).discovered else "?"
