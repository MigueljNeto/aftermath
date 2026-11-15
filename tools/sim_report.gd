extends SceneTree
## Relatório de calibração (Fase 5): simula N dias e imprime, por dia escolhido, a
## infecção das regiões e a situação da base. Uso:
##   godot --headless --path . -s res://tools/sim_report.gd -- [--days 30] [--seed 2026] [--farm 2] [--shelter N]
##       [--set campo=valor ...]   (troca um número do BalanceConfig, para comparar)
##       [--base-soldiers N]       (deixa só N soldados na base no início, como se o resto
##                                  estivesse fora; para ver as incursões)
## Sem ações do jogador além das opções (níveis de instalação no início).

func _init() -> void:
	var days: int = 30
	var seed_value: int = 2026
	var levels: Dictionary[StringName, int] = {}
	var overrides: Dictionary[String, float] = {}
	var base_soldiers: int = -1
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i: int in range(0, args.size() - 1):
		match args[i]:
			"--days":
				days = args[i + 1].to_int()
			"--seed":
				seed_value = args[i + 1].to_int()
			"--farm", "--shelter", "--barracks", "--workshop", "--logistics":
				levels[StringName(args[i].trim_prefix("--"))] = args[i + 1].to_int()
			"--base-soldiers":
				base_soldiers = args[i + 1].to_int()
			"--set":
				var pair: PackedStringArray = args[i + 1].split("=")
				overrides[pair[0]] = pair[1].to_float()
	var data: GameData = GameData.load_default()
	for key: String in overrides:
		data.balance.set(key, overrides[key])
		print("%s = %s" % [key, overrides[key]])
	var sim := Simulation.new(GameState.new_game(data, seed_value), data)
	for id: StringName in levels:
		sim.state.base.facility(id).level = levels[id]
	if base_soldiers >= 0:
		sim.state.base.soldiers.resize(base_soldiers)
	var regions: Array[StringName] = []
	var header: PackedStringArray = ["dia"]
	for def: RegionDefinition in data.world.regions:
		regions.append(def.id)
		header.append(def.id.left(6))
	header.append_array(["fronteira", "contágio/d", "remédio", "munição", "pop", "soldados", "níveis", "hordas", "rebeldes", "incursão", "saque"])
	print("\t".join(header))
	var medicine_out: int = -1
	var first_death: int = -1
	var population_start: int = sim.state.base.population
	for day: int in range(1, days + 1):
		if sim.state.defeated:
			break
		for _h: int in 24:
			sim.tick()
			if medicine_out < 0 and sim.state.base.stock.amount(ResourceType.Kind.MEDICINE) < data.balance.medicine_per_case:
				medicine_out = sim.state.day()
		if first_death < 0:
			for e: GameLog.Entry in sim.state.events.entries:
				if e.text.begins_with("Sem medicamentos"):
					first_death = e.hour / 24 + 1
					break
		if day in [1, 3, 5, 7, 10, 15, 20, 25, 30] or day == days:
			var row: PackedStringArray = [str(day)]
			for id: StringName in regions:
				var r: RegionState = sim.state.world.region(id)
				row.append("%d(%.2f)" % [roundi(r.infected), r.infection])
			row.append(str(roundi(DefenseRules.front_threat(sim.state, data))))
			row.append("%.2f" % InfectionRules.contagion_per_day(sim.state, data))
			row.append("%.1f" % sim.state.base.stock.amount(ResourceType.Kind.MEDICINE))
			row.append("%.0f" % sim.state.base.stock.amount(ResourceType.Kind.AMMO))
			row.append(str(sim.state.base.population))
			row.append(str(sim.state.base.soldiers.size()))
			var level_sum: int = 0
			for f: FacilityState in sim.state.base.facilities:
				level_sum += f.level
			row.append(str(level_sum))
			var hordes: PackedStringArray = []
			for h: HordeState in sim.state.hordes:
				hordes.append("%d:%s" % [roundi(h.count), HordeState.phase_name(h.phase).left(4)])
			row.append(",".join(hordes) if not hordes.is_empty() else "-")
			row.append(str(RebelRules.total_soldiers(sim.state, data)))
			var raids: PackedStringArray = []
			for r: RaidState in sim.state.raids:
				raids.append("%d:%s" % [r.soldiers, RaidState.phase_name(r.phase).left(4)])
			row.append(",".join(raids) if not raids.is_empty() else "-")
			row.append(sim.state.rebel_stock.describe_whole())
			print("\t".join(row))
	print("remédio abaixo de 1 caso no dia: %d · primeira morte por contágio no dia: %d · população %d → %d" % [
			medicine_out, first_death, population_start, sim.state.base.population])
	var notes: PackedStringArray = []
	for e: GameLog.Entry in sim.state.events.entries:
		if e.text.begins_with("Uma horda") or e.text.begins_with("A horda") or e.text.begins_with("Ruptura") \
				or e.text.begins_with("A base caiu") or e.text.begins_with("Defesa da base") \
				or e.text.contains("ebelde") or e.text.begins_with("Os rebeldes") or e.text.begins_with("Combate"):
			notes.append("  dia %d %02dh · %s" % [e.hour / 24 + 1, e.hour % 24, e.text])
	print("eventos de defesa (%d):" % notes.size())
	print("\n".join(notes.slice(0, 40)))
	print("derrota: %s" % ("sim, dia %d" % sim.state.day() if sim.state.defeated else "não"))
	quit(0)
