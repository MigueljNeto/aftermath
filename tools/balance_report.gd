extends SceneTree
## Relatório de balanceamento: roda cada
## estratégia automática em várias sementes e mostra, por métrica, a mediana e a faixa
## (mínimo–máximo). Uso:
##   godot --headless --path. -s res://tools/balance_report.gd -- [--seeds 20] [--days 60]
##       [--strategy parado|construtor|explorador|equilibrado] (repetível; padrão: todas)
##       [--set chave=valor...]   (troca um número, para comparar; ver apply_override:
##                                  campo do BalanceConfig, campo.recurso (ex.:
##                                  recruit_cost.ammo), producao.recurso (posto) ou
##                                  instalacao:efeito (ex.: farm:production_food, por nível))
##       [--runs]                  (também imprime uma linha por partida)
##       [--city]                  (cada semente gera a sua cidade, ADR-051)
##
## Métricas de dia ("acontece no dia"): "mediana [mín–máx] (k/n)", em que k/n é em
## quantas partidas aconteceu; quando não acontece, conta como depois do último dia.

## Métricas em dias (podem não acontecer: -1).
const DAY_METRICS: Array[Array] = [
	["defeat_day", "Base cai (dia)"],
	["food_out", "Comida acaba (dia)"],
	["ammo_out", "Munição acaba (dia)"],
	["medicine_out", "Remédio < 1 caso (dia)"],
	["first_horde_attack", "1ª horda ataca (dia)"],
	["first_raid_attack", "1ª incursão ataca (dia)"],
	["victory_day", "Vitória Zona segura (dia)"],
]
## Métricas de quantidade.
const COUNT_METRICS: Array[Array] = [
	["soldiers_10", "Soldados no dia 10"],
	["soldiers_20", "Soldados no dia 20"],
	["soldiers_30", "Soldados no dia 30"],
	["soldiers_40", "Soldados no dia 40"],
	["population_10", "Sobreviventes no dia 10"],
	["population_20", "Sobreviventes no dia 20"],
	["population_30", "Sobreviventes no dia 30"],
	["population_40", "Sobreviventes no dia 40"],
	["defense_deaths", "Mortos na defesa"],
	["breaches", "Rupturas"],
	["hordes", "Hordas formadas"],
	["raids", "Incursões"],
	["expeditions_sent", "Expedições enviadas"],
	["expeditions_lost", "Expedições perdidas"],
	["expedition_deaths", "Mortos em expedições"],
	["supplies_total", "Suprimentos levados"],
	["delivered_total", "Recursos trazidos"],
	["survivors_rescued", "Sobreviventes resgatados"],
	["facility_levels", "Soma dos níveis (fim)"],
	["research_done", "Pesquisas concluídas"],
	["refused", "Comandos recusados"],
	["promotions", "Promoções"],
	["top_missions", "Mais missões (um soldado)"],
	["ranked_end", "Graduados vivos no fim"],
]


func _init() -> void:
	var seeds: int = 20
	var days: int = 60
	var chosen: PackedStringArray = []
	var overrides: Dictionary[String, float] = {}
	var per_run: bool = false
	## Cada semente gera também a sua cidade (ADR-051) em vez do mundo fixo.
	var city: bool = false
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i: int in args.size():
		var next: String = args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = next.to_int()
			"--days":
				days = next.to_int()
			"--strategy":
				chosen.append(next)
			"--set":
				var pair: PackedStringArray = next.split("=")
				overrides[pair[0]] = pair[1].to_float()
			"--runs":
				per_run = true
			"--city":
				city = true
	var data: GameData = GameData.load_default()
	for key: String in overrides:
		var error: String = apply_override(data, key, overrides[key])
		if error != "":
			push_error(error)
			quit(1)
			return
		print("%s = %s" % [key, overrides[key]])
	var strategies: Array[BalanceStrategy] = []
	for s: BalanceStrategy in all_strategies():
		if chosen.is_empty() or s.id() in chosen:
			strategies.append(s)
	var started: int = Time.get_ticks_msec()
	var results: Dictionary[String, Array] = {}
	for template: BalanceStrategy in strategies:
		var runs: Array[BalanceRun] = []
		for seed_value: int in range(1, seeds + 1):
			var script: GDScript = template.get_script()
			var strategy: BalanceStrategy = script.new()
			var run_data: GameData = data
			if city:
				run_data = _city_data(seed_value, overrides)
			runs.append(BalanceRun.run(strategy, run_data, seed_value, days))
		results[template.id()] = runs
	print("Balanceamento%s: %d semente(s) (1–%d), até %d dias, %.1f s" % [" (cidades)" if city else "", seeds, seeds, days,
			(Time.get_ticks_msec() - started) / 1000.0])
	print(table(results, strategies, days))
	if per_run:
		for id_: String in results:
			for r: BalanceRun in results[id_]:
				print("%s semente %d: derrota %s, comida %d, soldados %s, expedições %d (%d perdidas)" % [
						id_, r.seed_value, str(r.defeat_day) if r.defeat_day > 0 else "não", r.food_out,
						r.soldiers_at, r.expeditions_sent, r.expeditions_lost])
	quit(0)


static func _city_data(seed_value: int, overrides: Dictionary[String, float]) -> GameData:
	var pair: Array = CityWorld.data_for(seed_value)
	var d: GameData = pair[0]
	for key: String in overrides:
		apply_override(d, key, overrides[key])
	return d


## Troca um número das definições (só nesta execução). Devolve "" ou o erro.
##   campo            → BalanceConfig.campo
##   campo.recurso    → BalanceConfig.campo (ResourceAmounts).recurso, ex.: recruit_cost.ammo
##   producao.recurso → produção diária do posto (cenário)
##   inst:efeito      → per_level do efeito da instalação, ex.: farm:production_food
static func apply_override(data: GameData, key: String, value: float) -> String:
	if key.contains(":"):
		var def: FacilityDefinition = data.facility(StringName(key.get_slice(":", 0)))
		if def == null:
			return "instalação desconhecida: " + key
		for effect: FacilityEffect in def.effects:
			if effect.stat == StringName(key.get_slice(":", 1)):
				effect.per_level = value
				return ""
		return "efeito desconhecido: " + key
	if key.contains("."):
		var field: String = key.get_slice(".", 0)
		var resource: String = key.get_slice(".", 1)
		var amounts: Variant = data.scenario.base_production if field == "producao" else data.balance.get(field)
		if not amounts is ResourceAmounts or not resource in ["food", "materials", "fuel", "medicine", "ammo"]:
			return "campo de recursos desconhecido: " + key
		var bag: ResourceAmounts = amounts
		bag.set(resource, value)
		return ""
	if not key in data.balance:
		return "campo desconhecido: " + key
	data.balance.set(key, value)
	return ""


static func all_strategies() -> Array[BalanceStrategy]:
	return [PassiveStrategy.new(), BuilderStrategy.new(), ExplorerStrategy.new(), BalancedStrategy.new()]


static func table(results: Dictionary[String, Array], strategies: Array[BalanceStrategy], days: int) -> String:
	var lines: PackedStringArray = []
	var header: PackedStringArray = ["Métrica"]
	for s: BalanceStrategy in strategies:
		header.append(s.id())
	lines.append("| " + " | ".join(header) + " |")
	lines.append("|" + "---|".repeat(header.size()))
	for m: Array in DAY_METRICS:
		var key: String = m[0]
		var row: PackedStringArray = [m[1]]
		for s: BalanceStrategy in strategies:
			row.append(day_cell(results[s.id()], key, days))
		lines.append("| " + " | ".join(row) + " |")
	for m: Array in COUNT_METRICS:
		var key: String = m[0]
		var row: PackedStringArray = [m[1]]
		for s: BalanceStrategy in strategies:
			row.append(count_cell(results[s.id()], key))
		lines.append("| " + " | ".join(row) + " |")
	return "\n".join(lines)


## "mediana [mín–máx] (k/n)"; o que não aconteceu conta como depois do último dia.
static func day_cell(runs: Array, metric: String, days: int) -> String:
	var values: Array[float] = []
	var happened: int = 0
	for r: BalanceRun in runs:
		var v: float = r.metric(metric)
		if v >= 0.0:
			happened += 1
			values.append(v)
		else:
			values.append(days + 1.0)
	if happened == 0:
		return "— (0/%d)" % runs.size()
	var lo: float = values.min()
	var hi: float = values.max()
	return "%s [%s–%s] (%d/%d)" % [_day(median(values), days), _day(lo, days), _day(hi, days),
			happened, runs.size()]


static func _day(v: float, days: int) -> String:
	return ">%d" % days if v > days else str(roundi(v))


## "mediana [mín–máx]"; checkpoints de uma base que já caiu contam como 0.
static func count_cell(runs: Array, metric: String) -> String:
	var values: Array[float] = []
	for r: BalanceRun in runs:
		values.append(maxf(0.0, r.metric(metric)))
	var med: float = median(values)
	var lo: float = values.min()
	var hi: float = values.max()
	if lo == hi:
		return _num(med)
	return "%s [%s–%s]" % [_num(med), _num(lo), _num(hi)]


static func _num(v: float) -> String:
	return str(roundi(v)) if absf(v - roundf(v)) < 0.05 or absf(v) >= 10.0 else "%.1f" % v


static func median(values: Array[float]) -> float:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	if n == 0:
		return 0.0
	return sorted[n / 2] if n % 2 == 1 else (sorted[n / 2 - 1] + sorted[n / 2]) / 2.0
