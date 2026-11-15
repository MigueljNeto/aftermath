extends SceneTree
## Relatório de calibração (Fase 5): simula N dias e imprime, por dia escolhido, a
## infecção das regiões e a situação da base. Uso:
##   godot --headless --path . -s res://tools/sim_report.gd -- [--days 30] [--seed 2026] [--farm 2] [--shelter N]
## Sem ações do jogador além das opções (níveis de instalação no início).

func _init() -> void:
	var days: int = 30
	var seed_value: int = 2026
	var levels: Dictionary[StringName, int] = {}
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i: int in range(0, args.size() - 1):
		match args[i]:
			"--days":
				days = args[i + 1].to_int()
			"--seed":
				seed_value = args[i + 1].to_int()
			"--farm", "--shelter", "--barracks", "--workshop", "--logistics":
				levels[StringName(args[i].trim_prefix("--"))] = args[i + 1].to_int()
	var data: GameData = GameData.load_default()
	var sim := Simulation.new(GameState.new_game(data, seed_value), data)
	for id: StringName in levels:
		sim.state.base.facility(id).level = levels[id]
	var regions: Array[StringName] = []
	var header: PackedStringArray = ["dia"]
	for def: RegionDefinition in data.world.regions:
		regions.append(def.id)
		header.append(def.id.left(6))
	header.append_array(["perto_base", "contágio/d", "remédio", "pop", "soldados"])
	print("\t".join(header))
	var medicine_out: int = -1
	var first_death: int = -1
	var population_start: int = sim.state.base.population
	for day: int in range(1, days + 1):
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
			row.append(str(roundi(InfectionRules.infected_near_base(sim.state, data))))
			row.append("%.2f" % InfectionRules.contagion_per_day(sim.state, data))
			row.append("%.1f" % sim.state.base.stock.amount(ResourceType.Kind.MEDICINE))
			row.append(str(sim.state.base.population))
			row.append(str(sim.state.base.soldiers.size()))
			print("\t".join(row))
	print("remédio abaixo de 1 caso no dia: %d · primeira morte por contágio no dia: %d · população %d → %d" % [
			medicine_out, first_death, population_start, sim.state.base.population])
	quit(0)
