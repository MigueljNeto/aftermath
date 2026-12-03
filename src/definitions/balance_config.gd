class_name BalanceConfig
extends Resource
## Números de balanceamento (DEFINIÇÃO: não muda durante a partida).
## Cada valor indica sua origem no projeto Go (internal/sim/balance.go, salvo
## indicação). Valores sem origem no Go só entram depois de aprovados pelo responsável.

@export_group("Tempo")
## Hora do dia em que a partida começa (dia 1). Go: StartHour.
@export_range(0, 23) var start_hour: int = 8

@export_group("Economia")
## Armazém sem centro logístico, por recurso. Go: BaseStorage.
@export var base_storage: float = 500.0
## Consumo diário por sobrevivente. Go: CivilianUpkeep.
@export var civilian_upkeep: ResourceAmounts
## Consumo diário por soldado. Go: SoldierUpkeep.
@export var soldier_upkeep: ResourceAmounts

@export_group("Obras")
## Subir do nível L para L+1 leva isto × max(L, 1) horas. Go: BuildHoursPerLevel.
@export var build_hours_per_level: int = 24

@export_group("Recrutamento e treino")
## Go: RecruitBatch, RecruitHours, RecruitCost. A fila do quartel comporta
## tantos lotes quanto o nível do quartel (Go: MaxRecruitQueue).
@export var recruit_batch: int = 5
@export var recruit_hours: int = 24
@export var recruit_cost: ResourceAmounts
## Ganho diário de treino sem bônus do quartel. Go: TrainingPerDay.
@export var training_per_day: float = 0.10
## Munição por soldado em treinamento, por dia. Go: TrainingAmmoPerDay.
@export var training_ammo_per_day: float = 0.10
## Materiais por soldado equipado pela oficina. Go: MaterialsPerEquip (facilities_ext.go) = 2,0;
## Ajustado para 1,0 (a Oficina gastava toda a produção de materiais).
@export var materials_per_equip: float = 1.0

@export_group("Mapa global")
## Velocidade de viagem, em tiles da cidade do Go por hora. Go: UnitSpeed = 2,5.
@export var travel_speed: float = 2.5

@export_group("Combate (Go: internal/sim/balance.go)")
## Abates por soldado por hora, com eficácia 1. Go: KillsPerSoldier.
@export var kills_per_soldier: float = 1.0
## Soldados perdidos por infectado excedente, por hora, fora das zonas. Go: FieldLossRate.
@export var field_loss_rate: float = 0.004
## Munição por abate. Go: AmmoPerKill.
@export var ammo_per_kill: float = 0.05
## Ordens de defesa durante um ataque (ADR-057, sem origem no Go): fogo concentrado
## multiplica a força e a munição gasta; à noite (de `night_start` até `night_end`) a
## força cai para `night_force`, a não ser com holofotes, que gastam combustível por hora;
## cada instalação que perde nível mata esta fração dos civis fora do abrigo.
@export var focus_fire_force: float = 1.5
@export var focus_fire_ammo: float = 2.0
@export var night_start: int = 19
@export var night_end: int = 6
@export var night_force: float = 0.75
@export var floodlight_fuel_per_hour: float = 3.0
@export var breach_civilian_loss: float = 0.05
## Setores (ADR-059, sem origem no Go): horas para um soldado trocar de lado da base e
## tamanho do grupo que o jogador move de uma vez.
@export var sector_move_hours: int = 2
@export var sector_move_step: int = 5
## Ações de comando com recarga (ADR-059, sem origem no Go), em horas de jogo.
## Morteiro: abate na hora num lado (rebeldes, se houver incursão ali; senão infectados).
@export var mortar_infected: float = 40.0
@export var mortar_rebels: int = 10
@export var mortar_ammo: float = 20.0
@export var mortar_cooldown: int = 6
## Barricada: o lado não sofre ruptura (nem saque) por algumas horas.
@export var barricade_hours: int = 3
@export var barricade_materials: float = 30.0
@export var barricade_cooldown: int = 8
## Contra-ataque: força e baixas do lado multiplicadas por algumas horas.
@export var counter_hours: int = 2
@export var counter_force: float = 2.0
@export var counter_losses: float = 2.0
@export var counter_cooldown: int = 6
## Socorro de campo: o atendimento salva todos os feridos que o remédio cobrir.
@export var aid_hours: int = 3
@export var aid_cooldown: int = 12
## Trabalho dos moradores (ADR-057, sem origem no Go): vagas do posto e por nível de
## cada instalação; o turno noturno rende esta fração por vaga.
@export var work_slots_post: int = 60
@export var work_slots_farm: int = 20
@export var work_slots_workshop: int = 15
@export var work_slots_research: int = 10
@export var night_shift_yield: float = 0.5
## Comida a mais de quem trabalha no turno noturno (fração do consumo de um civil).
@export var night_shift_food: float = 0.5
## Oportunidades no mapa (ADR-057, sem origem no Go): intervalo entre uma e outra (dias),
## prazo para uma expedição chegar (h), tamanho da carga e chance de cada recurso
## (ordem de ResourceType: alimentos, materiais, combustível, medicamentos, munição).
@export var opportunity_min_days: float = 3.0
@export var opportunity_max_days: float = 5.0
@export var opportunity_hours: int = 36
@export var opportunity_amount_min: float = 40.0
@export var opportunity_amount_max: float = 80.0
@export var opportunity_weights: Array[float] = [0.2, 0.1, 0.1, 0.3, 0.3]
## Expedições concluídas para cada posto acima de Recruta (ADR-054, sem origem no Go).
@export var rank_missions: Array[int] = [3, 8, 15, 25]
## Eficácia a mais por posto acima de Recruta (ADR-054).
@export var rank_bonus: float = 0.05
## Bônus do herói na sua frente por elo: Bronze, Prata, Ouro, Diamante, Lendário (ADR-060).
@export var hero_tier_bonus: Array[float] = [0.05, 0.10, 0.15, 0.25, 0.50]
## Eficácia sem munição. Go: NoAmmoEfficiency.
@export var no_ammo_efficiency: float = 0.3
## Com até tantos infectados na célula, não há combate. Go: ClaimClearBelow.
@export var clear_below: float = 3.0
## Baixas causadas por ponto de força humana, por hora. Go: HumanKillRate.
@export var human_kill_rate: float = 0.05
## Fração das baixas salva pelo atendimento, e medicamentos por soldado salvo. Go: MedicalSave, MedicinePerSoldier.
@export var medical_save: float = 0.35
@export var medicine_per_soldier: float = 2.0
## Combustível por soldado por hora em movimento. Go: FuelPerSoldierH.
@export var fuel_per_soldier_hour: float = 0.01
## Munição por soldado do jogador por hora de combate contra humanos. Go: AmmoPerFightHour.
@export var ammo_per_fight_hour: float = 0.05
## Grupo rebelde de uma emboscada (Go: RebelRaidMin) e sua preparação (Go: cenário).
@export var rebel_group: int = 10
@export var rebel_training: float = 0.2
@export var rebel_equipment: float = 0.3

@export_group("Grupo do herói")
## Soldados que acompanham o herói (ADR-063).
@export var party_max_soldiers: int = 10
## Mochila por pessoa (herói incluído): soma de suprimentos e saque (ADR-063).
@export var party_carry_per_person: float = 20.0
## Distância, em pisos, em que o grupo faz contato com uma horda e para (ADR-063).
@export var party_contact_tiles: float = 3.0

@export_group("Batalha tática")
## Recorte da cidade em volta do grupo (pisos de lado) (ADR-064).
@export var battle_size: int = 32
## Soldado (pacote A, ADR-064): vida, alcance em pisos, intervalo e dano do tiro (× eficácia),
## velocidade em pisos/s, munição por tiro e dano corpo a corpo sem munição.
@export var battle_soldier_hp: float = 100.0
@export var battle_range: float = 5.0
@export var battle_fire_interval: float = 1.0
@export var battle_damage: float = 20.0
@export var battle_soldier_speed: float = 1.5
@export var battle_ammo_per_shot: float = 0.02
@export var battle_melee_damage: float = 5.0
## Herói: vida e multiplicador do dano.
@export var battle_hero_hp: float = 300.0
@export var battle_hero_damage_mult: float = 2.0
## Infectado: vida, dano por golpe, intervalo entre golpes e velocidade.
@export var battle_zombie_hp: float = 40.0
@export var battle_zombie_damage: float = 8.0
@export var battle_zombie_interval: float = 1.0
@export var battle_zombie_speed: float = 1.2
## Ondas da horda: tamanho, intervalo em segundos e máximo de infectados vivos.
@export var battle_wave_size: int = 15
@export var battle_wave_interval: float = 20.0
@export var battle_max_alive: int = 40
## Locais (ADR-065): infectados que defendem = densidade da região × isto; caixas de saque.
@export var location_defense_per_density: float = 20.0
@export var loot_crate_size: float = 20.0
@export var loot_crate_max: int = 12
@export var loot_seconds: float = 4.0
## Postos (ADR-066): guarnição mínima, vagas de civis por nível, produção por civil por dia,
## custo em materiais para subir aos níveis 2 e 3 e comboio (intervalo e escolta padrão).
@export var post_min_garrison: int = 3
@export var post_civilian_slots: Array[int] = [10, 20, 30]
@export var post_production_per_civilian: float = 0.5
@export var post_upgrade_materials: Array[float] = [60.0, 120.0]
@export var convoy_interval_days: int = 3
@export var convoy_escort: int = 3
## Cada ruptura num posto mata esta fração dos civis; o grupo a esta distância (pisos) de
## um posto atacado pode defendê-lo numa batalha tática (ADR-066).
@export var post_breach_civilian_loss: float = 0.10
@export var post_defend_tiles: float = 6.0
## Grupo do herói a esta distância (pisos) do comboio o escolta.
@export var convoy_escort_tiles: float = 3.0
## Bandos errantes (ADR-067): por região infestada, máximo na cidade, espera para surgir
## outro, tamanho (mínimo, máximo, por densidade) e distância em que perseguem o grupo.
@export var packs_per_region: int = 1
@export var packs_max: int = 4
@export var pack_respawn_hours: int = 24
@export var pack_min_size: float = 20.0
@export var pack_max_size: float = 60.0
@export var pack_size_per_density: float = 10.0
@export var pack_chase_tiles: float = 8.0
## Exploração andando (ADR-068): raio de descoberta; vasculhar (horas, chances de nada,
## recurso, sobrevivente e infectados, faixas de recurso e de infectados); ruas bloqueadas
## (quantas, duração em dias, horas e materiais para limpar).
@export var party_reveal_tiles: float = 6.0
@export var search_hours: int = 1
@export var search_chances: Array[float] = [0.4, 0.4, 0.1, 0.1]
@export var search_resource_range: Vector2i = Vector2i(5, 15)
@export var search_infected_range: Vector2i = Vector2i(5, 15)
@export var blocks_count: int = 12
@export var block_days: Vector2i = Vector2i(3, 6)
@export var block_clear_hours: int = 3
@export var block_clear_materials: float = 10.0
## Recuo sem batalha: pisos voltados pelo caminho feito.
@export var party_retreat_tiles: int = 6
## Herói caído espera resgate por estas horas.
@export var hero_rescue_hours: int = 48

@export_group("Expedições")
## Menor grupo. Go: MinPatrol.
@export var min_expedition: int = 5
## Multiplicador das perdas por desgaste na viagem (os combates de acontecimentos são integrais).
@export var travel_attrition: float = 0.5
## Carga por soldado (soma de todos os recursos; suprimentos não ocupam carga).
@export var carry_per_soldier: float = 10.0
## Horas de coleta padrão no destino.
@export var collect_hours: int = 6
## Margem da sugestão de suprimentos.
@export var supply_margin: float = 0.5
## Chance de acontecimento ao iniciar um trecho, por perigo (Baixa, Moderada, Alta, Crítica).
@export var travel_event_chance: Array[float] = [0.1, 0.2, 0.3, 0.4]
## Área de uma célula de infestação do Go (4 × 4 tiles), para a densidade das regiões.
@export var cell_tiles: int = 16

@export_group("Mundo vivo")
## Fração por hora dos infectados de uma região que se espalha para as vizinhas (divide
## igualmente). Adaptação de InfectedSpread (2%/h por célula de 4 tiles) para regiões de
## ~44 tiles: 0,02 × 4/44 ≈ 0,0018; calibrada pela metade.
@export var region_spread: float = 0.0009
## Fração por hora de uma região sem humanos que anda para a vizinha com humanos (Base
## Militar, região rebelde). Adaptação de InfectedAttraction (0,8%/h): 0,008 × 4/44 ≈
## 0,0007; calibrada pela metade.
@export var region_attraction: float = 0.00035
## Fração por hora dos sobreviventes dispersos (regiões sem controle) infectada. Go: SurvivorInfection.
@export var survivor_infection: float = 0.0005
## Densidade de referência (infecção 100%). Go: MaxInfectedPerTile.
@export var max_infected_per_tile: float = 4.0
## Casos de contágio por infectado perto da base, por hora, sem proteção. Go: ContagionRate.
@export var contagion_rate: float = 0.00012
## Medicamentos para tratar um caso. Go: MedicinePerCase.
@export var medicine_per_case: float = 1.5
## Fração dos infectados da região da base que fica perto dela (a faixa de 8 tiles em volta
## da zona do Go, com a rarefação perto dos humanos). Derivada da geometria do Go; calibrada.
@export var base_threat_share: float = 0.6
## Fração dos infectados da região da base na faixa de fronteira que a defesa enfrenta
## (2 tiles em volta da zona do Go, com a rarefação). Derivada do Go (FrontRange); calibrada.
@export var base_front_share: float = 0.066
## Área de referência da região da base (tiles): as frações acima valem para esta área.
## Go: o distrito militar da cidade (42 × 46). Numa região maior ou menor (cidade
## procedural), conta a densidade de infectados, não o total.
@export var base_region_ref_area: float = 1932.0
## Baixas por infectado excedente (além da força), por hora. Go: SoldierLossRate.
@export var soldier_loss_rate: float = 0.002
## A defesa é superada quando o que sobra passa disto × a força. Go: BreachRatio.
@export var breach_ratio: float = 3.0
## Margem extra antes de uma ruptura sem horda. Go: AmbientBreachMargin.
@export var ambient_breach_margin: float = 400.0
## Infectados excedentes por ponto de dano, por hora. Go: BreachPerTile (1 tile da zona).
@export var breach_per_damage: float = 150.0
## Pontos de dano para uma instalação perder um nível. Derivado: a zona do Go tinha
## ~638 tiles (33% do bairro militar) e caía com o núcleo; Quartel e Abrigo (1 nível cada
## no início) perdem tudo com metade disso cada. Calibrado.
@export var damage_per_level: float = 319.0
## Hordas (Go: internal/sim/balance.go).
@export var horde_min_cluster: float = 450.0
## Pico da concentração em relação à densidade média da região (no Go, ruído de 0,35× a
## 1,65× e o foco do surto em volta do hospital). Calibrado em 1,5;
## Ajustado para 2,5 (mais pressão depois do começo calmo).
@export var horde_cluster_peak: float = 2.5
@export var horde_take: float = 0.6
@export var horde_daily_chance: float = 0.15
## Tiles por hora (os soldados andam travel_speed).
@export var horde_speed: float = 1.0
@export var horde_min_size: float = 30.0
## Horas que a horda passa se reunindo na origem, com contador visível, antes de marchar.
## Go: 6;: 4 dias.
@export var horde_forming_hours: int = 96
## Dias sem nova horda depois que uma termina (uma horda por vez).
@export var horde_rest_days: int = 6
## Horas atacando a base até a horda desistir e voltar à origem.
@export var horde_attack_hours: int = 24
## Horas de combate de uma expedição "Combater horda" contra a horda que se reúne no
## destino (as mesmas da coleta, collect_hours).
@export var horde_strike_hours: int = 6
## Go: 3; ajustado para 10 (começo mais calmo).
@export var horde_grace_days: int = 10
## Rebeldes e guerra entre facções (Go: internal/sim/balance.go). Sem expansão por enquanto.
## Go: 1; ajustado para 2.
@export var rebel_recruit_per_day: int = 2
## Recrutam só se a população da região passar disto. Go: rebels.go (> 100).
@export var rebel_recruit_min_population: int = 100
## Os rebeldes ficam inativos (sem recrutar nem atacar) até o jogador avistar a região
## deles ou até este dia, quando eles encontram a base.
@export var rebel_wake_day: int = 30
## Dias entre o despertar e a primeira incursão.
@export var rebel_first_raid_days: int = 5
## Dias de descanso depois que uma incursão termina.
@export var rebel_raid_rest_days: int = 8
## Os rebeldes atacam se a força da incursão ≥ isto × a defesa. Go: 1,5; ajustado para 0,5
## (antes, nunca atacavam uma base forte).
@export var rebel_raid_ratio: float = 0.5
## Fração dos soldados rebeldes que sai em incursão. Go: 0,4; ajustado para 0,6.
@export var rebel_raid_share: float = 0.6
@export var rebel_raid_min: int = 10
@export var rebel_raid_hours: int = 48
## Fração do dano que defensores dentro da própria base sofrem. Go: FortifiedDamage.
@export var fortified_damage: float = 0.6
## Medicamentos por ponto de pesquisa (no consumo diário). Go: MedicinePerPoint.
@export var research_medicine_per_point: float = 0.5
## O atacante rompe a defesa quando sua força passa disto × a defesa. Go: CaptureRatio.
@export var capture_ratio: float = 1.5
## Força excedente por unidade de ruptura (1 tile no Go = 1 ponto de dano e 1 saque), por hora. Go: CapturePerForce.
@export var capture_per_force: float = 10.0
## Saque por unidade de ruptura: fração do estoque, com teto por recurso. Go: LootFraction, LootMax.
@export var loot_fraction: float = 0.03
@export var loot_max: float = 15.0

@export_group("População")
## A cada intervalo sem comida morre esta fração (mínimo 1). Go: FamineIntervalHours, FamineLoss.
@export var famine_interval_hours: int = 24
@export var famine_loss: float = 0.05
## Chega 1 sobrevivente por intervalo, se houver vaga no abrigo. Go: RefugeeIntervalHours.
@export var refugee_interval_hours: int = 12
