class_name WorkRules
extends RefCounted
## Trabalho dos moradores (ADR-057, item 4). Frentes de trabalho em ordem de prioridade:
## o posto (produção fixa do cenário) e as instalações Horta, Oficina e Pesquisa. Cada
## frente tem vagas (o posto fixas, as instalações por nível operante) e produz na
## proporção das vagas ocupadas; o turno noturno abre o mesmo número de vagas de novo,
## rendendo `night_shift_yield` por vaga.
##
## Quem trabalha onde não é salvo: a cada consulta, a população preenche as frentes na
## ordem de prioridade, até a capacidade de cada uma ou o limite que o jogador deu.
## Assim quem chega ocupa as vagas sozinho e as baixas saem das frentes de menor
## prioridade (depois dos ociosos).

const POST: StringName = &"post"
const FRONTS: Array[StringName] = [&"post", &"farm", &"workshop", &"research"]
const NAMES: Dictionary[StringName, String] = {
	&"post": "Posto", &"farm": "Horta", &"workshop": "Oficina", &"research": "Centro de pesquisa",
}


## Vagas de um turno.
static func slots(base: BaseState, data: GameData, front: StringName) -> int:
	var b: BalanceConfig = data.balance
	match front:
		POST:
			return b.work_slots_post
		&"farm":
			return b.work_slots_farm * base.facility_level(front)
		&"workshop":
			return b.work_slots_workshop * base.facility_level(front)
		&"research":
			return b.work_slots_research * base.facility_level(front)
	return 0


## Vagas com o turno noturno (o dobro se aberto).
static func capacity(base: BaseState, data: GameData, front: StringName) -> int:
	return slots(base, data, front) * (2 if front in base.night_shifts else 1)


## Quantos a frente quer agora: a capacidade ou o limite do jogador.
static func wanted(base: BaseState, data: GameData, front: StringName) -> int:
	var cap: int = capacity(base, data, front)
	return mini(cap, base.work_limits[front]) if base.work_limits.has(front) else cap


## Trabalhadores por frente, preenchendo na ordem de prioridade.
static func allocation(base: BaseState, data: GameData) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	var left: int = base.population
	for front: StringName in FRONTS:
		var n: int = mini(left, wanted(base, data, front))
		out[front] = n
		left -= n
	return out


static func workers(base: BaseState, data: GameData, front: StringName) -> int:
	return allocation(base, data)[front]


static func idle(base: BaseState, data: GameData) -> int:
	var busy: int = 0
	for n: int in allocation(base, data).values():
		busy += n
	return base.population - busy


## Trabalhadores no turno noturno (os que passam das vagas de um turno), somando as frentes.
static func night_workers(base: BaseState, data: GameData) -> int:
	var a: Dictionary[StringName, int] = allocation(base, data)
	var n: int = 0
	for front: StringName in FRONTS:
		n += maxi(0, a[front] - slots(base, data, front))
	return n


## Quanto a frente rende (0..1 de dia; até 1 + night_shift_yield com o turno noturno).
static func factor(base: BaseState, data: GameData, front: StringName) -> float:
	var s: int = slots(base, data, front)
	if s <= 0:
		return 0.0
	var w: int = workers(base, data, front)
	var day: float = minf(w, s) / float(s)
	var night: float = maxf(0.0, w - s) / float(s)
	return day + night * data.balance.night_shift_yield


## Soma de um efeito das instalações, com as frentes de trabalho rendendo pelo seu fator.
static func staffed_effect(base: BaseState, data: GameData, stat: StringName) -> float:
	var total: float = 0.0
	for f: FacilityState in base.facilities:
		var def: FacilityDefinition = data.facility(f.id)
		if def == null:
			continue
		var value: float = def.effect(stat, f.level)
		if value != 0.0 and f.id in FRONTS:
			value *= factor(base, data, f.id)
		total += value
	return total
