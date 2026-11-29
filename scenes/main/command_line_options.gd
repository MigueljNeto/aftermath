class_name CommandLineOptions
extends RefCounted
## Opções passadas depois de `--` na linha de comando, para validação
## automatizada, como as flags do projeto Go:
##   --seed N           semente da partida (padrão 2026, como no Go)
##   --upgrade ID       ordena a melhoria/restauração da instalação ID antes de simular
##   --recruit          ordena um recrutamento antes de simular
##   --hero ID          põe o herói ID na base no início (repetível)
##   --level ID=N       põe a instalação ID no nível N no início (validação visual; repetível)
##   --hours N          simula N horas antes de mostrar
##   --speed S          velocidade inicial (0 = pausado)
##   --select ID        abre o painel da instalação ID
##   --zoom Z           zoom inicial da base (1 a 2,5)
##   --tutorial N       mostra a introdução guiada no passo N (1 = primeiro)
##   --city N           partida numa cidade procedural de semente N
##   --screen NOME      tela inicial: base, map ou ops (Central de Operações)
##   --ops-tab N        aba da Central (0 expedições, 1 soldados, 2 relatórios,
##                      3 acontecimentos, 4 pesquisa, 5 recursos)
##   --explore ID       revela o local ID no mapa global (repetível)
##   --reveal-all       revela todo o mapa global
##   --attack QUEM      põe atacando a base agora: horde, raid ou both (validação visual)
##   --select-map ID    seleciona a região ou o local ID no mapa global
##   --launch ID        envia uma expedição (Recolher, os mais preparados, suprimentos
##                      sugeridos) ao local ID antes de simular (repetível)
##   --choose N         durante --hours, responde aos acontecimentos com a opção N
##                      (começando em 0; a próxima disponível se N não puder)
##   --dismiss-reports  fecha os relatórios de volta que abririam (capturas da Central)
##   --party ID         com --city e --hero: o herói sai com o grupo (padrões da janela) e
##                      anda até o local ID antes de simular; o mapa foca o grupo
##   --battle S         com --party: põe uma horda de 120 junto do grupo, abre a batalha e
##                      roda S segundos dela (validação visual)
##   --enter S          com --party: depois das horas, o grupo entra no local e a batalha
##                      roda S segundos (validação visual)
##   --occupy           com --party: depois das horas, ocupa o local (como se a batalha tivesse
##                      sido vencida) com 3 soldados e mostra o posto no mapa
##   --post-view        com --occupy: abre a cena do posto
##   --plan ID          abre a janela de planejamento de expedição para o local ID
##   --screenshot ARQ   salva a tela em ARQ (PNG) após alguns quadros e encerra
##                      (nesse modo o salvamento automático fica desligado)
##   --load SLOT        carrega o slot (manual_1…manual_5, auto_1…auto_3, quick) antes
##                      das outras opções
##   --save SLOT        salva no slot depois das outras opções e das horas simuladas
##   --menu             abre o menu de pausa (validação visual)
##   --saves MODO       abre a janela de saves: save ou load (validação visual)
##   --title            mostra a tela inicial mesmo com outras opções (capturas dela)
##
## Qualquer opção reconhecida (menos --title) pula a tela inicial e, sem --seed, usa a
## semente padrão; sem opções, o jogo abre na tela inicial com semente aleatória.

const DEFAULT_SEED: int = 2026

var seed_value: int = DEFAULT_SEED
var hours: int = 0
var speed: int = 0
var screenshot: String = ""
var select: StringName = &""
var upgrades: Array[StringName] = []
var recruit: bool = false
var heroes: Array[StringName] = []
var party: StringName = &""
var battle_seconds: float = -1.0
var enter_seconds: float = -1.0
var occupy: bool = false
var post_view: bool = false
var levels: Dictionary[StringName, int] = {}
var screen: StringName = &"base"
var ops_tab: int = -1
var zoom: float = 1.0
var tutorial: int = 0
## Semente da cidade procedural (-1 = mundo fixo).
var city: int = -1
var explore: Array[StringName] = []
var reveal_all: bool = false
var attack: String = ""
var select_map: StringName = &""
var launch: Array[StringName] = []
var plan: StringName = &""
var choose: int = -1
var dismiss_reports: bool = false
var load_slot: String = ""
var save_slot: String = ""
var menu: bool = false
var saves_mode: String = ""
## Janela para validação visual: "victory", "defeat" ou "confirm".
var dialog: String = ""
var title: bool = false
## Alguma opção de validação foi dada (todas menos --title).
var validation: bool = false


## Lê as opções. Desconhecidas ou sem valor válido geram um aviso e são ignoradas.
static func parse(args: PackedStringArray) -> CommandLineOptions:
	var opts := CommandLineOptions.new()
	var i: int = 0
	while i < args.size():
		var key: String = args[i].trim_prefix("--")
		var value: String = args[i + 1] if i + 1 < args.size() else ""
		var consumed: int = 2
		var recognized: bool = true
		match key:
			"title":
				opts.title = true
				consumed = 1
			"seed" when value.is_valid_int():
				opts.seed_value = value.to_int()
			"hours" when value.is_valid_int() and value.to_int() >= 0:
				opts.hours = value.to_int()
			"speed" when value.is_valid_int():
				opts.speed = value.to_int()
			"screenshot" when value != "":
				opts.screenshot = value
			"load" when value != "":
				opts.load_slot = value
			"save" when value != "":
				opts.save_slot = value
			"menu":
				opts.menu = true
				consumed = 1
			"dialog" when value in ["victory", "defeat", "confirm"]:
				opts.dialog = value
			"saves" when value in ["save", "load"]:
				opts.saves_mode = value
			"select" when value != "":
				opts.select = StringName(value)
			"upgrade" when value != "":
				opts.upgrades.append(StringName(value))
			"recruit":
				opts.recruit = true
				consumed = 1
			"hero" when value != "":
				opts.heroes.append(StringName(value))
			"party" when value != "":
				opts.party = StringName(value)
			"occupy":
				opts.occupy = true
				consumed = 1
			"post-view":
				opts.post_view = true
				consumed = 1
			"enter" when value.is_valid_float():
				opts.enter_seconds = value.to_float()
			"battle" when value.is_valid_float():
				opts.battle_seconds = value.to_float()
			"level" when value.contains("=") and value.get_slice("=", 1).is_valid_int():
				opts.levels[StringName(value.get_slice("=", 0))] = value.get_slice("=", 1).to_int()
			"screen" when value in ["base", "map", "ops"]:
				opts.screen = StringName(value)
			"city" when value.is_valid_int() and value.to_int() >= 0:
				opts.city = value.to_int()
			"tutorial" when value.is_valid_int() and value.to_int() >= 1:
				opts.tutorial = value.to_int()
			"zoom" when value.is_valid_float():
				opts.zoom = value.to_float()
			"ops-tab" when value.is_valid_int() and int(value) >= 0 and int(value) <= 5:
				opts.ops_tab = int(value)
			"explore" when value != "":
				opts.explore.append(StringName(value))
			"attack" when value in ["horde", "raid", "both"]:
				opts.attack = value
			"reveal-all":
				opts.reveal_all = true
				consumed = 1
			"dismiss-reports":
				opts.dismiss_reports = true
				consumed = 1
			"select-map" when value != "":
				opts.select_map = StringName(value)
			"launch" when value != "":
				opts.launch.append(StringName(value))
			"choose" when value.is_valid_int() and value.to_int() >= 0:
				opts.choose = value.to_int()
			"plan" when value != "":
				opts.plan = StringName(value)
			_:
				push_warning("opção ignorada: %s" % args[i])
				consumed = 1
				recognized = false
		if recognized and key != "title":
			opts.validation = true
		i += consumed
	return opts
