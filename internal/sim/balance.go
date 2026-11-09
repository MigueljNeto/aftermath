package sim

// Todos os números de balanceamento do jogo ficam aqui, para facilitar ajustes.

// Estoque inicial e capacidade de armazenamento do jogador.
var (
	StartStock  = Resources{Food: 120, Materials: 150, Fuel: 60, Medicine: 30, Ammo: 80}
	BaseStorage = 500.0 // por recurso; o centro logístico aumentará isso
)

// Consumo diário por pessoa.
var (
	CivilianUpkeep = Resources{Food: 1.0 / 40, Medicine: 1.0 / 200}
	SoldierUpkeep  = Resources{Food: 0.15, Ammo: 0.05}
)

// facilitySpecs define, por tipo de instalação, custos, manutenção e efeitos.
var facilitySpecs = map[FacilityKind]FacilitySpec{
	Barracks: {
		Description: "Recruta, treina e abriga soldados. Níveis maiores comportam mais tropas e treinam melhor.",
		MaxLevel:    5,
		// custo para ir do nível L para L+1 = BaseCost × L
		BaseCost:  Resources{Materials: 50, Fuel: 15, Ammo: 10},
		Upkeep:    Resources{Food: 1, Ammo: 1}, // por nível, por dia
		statsFunc: barracksStats,
	},
	Shelter: {
		Description: "Abriga os sobreviventes do bairro. Níveis maiores comportam mais gente e reduzem o contágio vindo da fronteira.",
		MaxLevel:    5,
		BaseCost:    Resources{Materials: 40, Food: 20, Medicine: 5},
		Upkeep:      Resources{Food: 1, Medicine: 0.5},
		statsFunc:   shelterStats,
	},
}

// BarracksCapacity é o máximo de soldados que um quartel comporta.
func BarracksCapacity(level int) int { return 20 + 20*level }

// BarracksTraining é o bônus de velocidade de treinamento (0..1).
func BarracksTraining(level int) float64 { return 0.1 * float64(level) }

// ShelterCapacity é o máximo de sobreviventes que um abrigo comporta.
func ShelterCapacity(level int) int { return 100 + 100*level }

// ShelterProtection é a redução do contágio dentro da zona (0..1).
func ShelterProtection(level int) float64 { return 0.08 * float64(level) }

func barracksStats(level int) []Stat {
	return []Stat{
		{"Capacidade de soldados", float64(BarracksCapacity(level)), StatInt},
		{"Bônus de treinamento", BarracksTraining(level), StatPercent},
	}
}

func shelterStats(level int) []Stat {
	return []Stat{
		{"Capacidade de sobreviventes", float64(ShelterCapacity(level)), StatInt},
		{"Proteção contra contágio", ShelterProtection(level), StatPercent},
	}
}

// Tempo.
const (
	StartHour = 8 // o jogo começa no dia 1, às 08:00
)

// Obras: subir do nível L para L+1 leva BuildHoursPerLevel × L horas.
const BuildHoursPerLevel = 24

// Recrutamento.
const (
	RecruitBatch = 5  // soldados por lote
	RecruitHours = 24 // duração de cada lote
)

// RecruitCost é o custo de um lote (os recrutas também saem da população civil).
var RecruitCost = Resources{Food: 10, Materials: 5, Ammo: 5}

// MaxRecruitQueue é quantos lotes podem esperar na fila do quartel.
func MaxRecruitQueue(barracksLevel int) int { return barracksLevel }

// Treinamento (0..1 por soldado, média da guarnição).
const (
	TrainingPerDay       = 0.10 // ganho diário sem bônus do quartel
	TrainingAmmoPerDay   = 0.10 // munição gasta por soldado em treinamento, por dia
	FamineIntervalHours  = 24   // a cada intervalo sem comida...
	FamineLoss           = 0.05 // ...morre esta fração da população e da guarnição
	RefugeeIntervalHours = 12   // chega 1 sobrevivente por intervalo, se houver vaga
)

// TrainingRate é o ganho diário de treinamento com um quartel do nível dado.
func TrainingRate(barracksLevel int) float64 {
	return TrainingPerDay * (1 + BarracksTraining(barracksLevel))
}

// --- Fase 5: dinâmica dos infectados, combate, hordas e ordens ---

// Infectados (por hora).
const (
	InfectedSpread     = 0.02   // fração de cada célula que se espalha às vizinhas
	AttractionRange    = 14     // só sentem os humanos a até esta distância (tiles)
	InfectedAttraction = 0.008  // fração que anda em direção aos humanos mais próximos
	SurvivorInfection  = 0.0005 // fração dos sobreviventes dispersos (bairros sem controle) infectada por hora
)

// Combate (por hora).
const (
	FrontRange          = 2     // faixa além da fronteira (tiles) em que os defensores alcançam
	KillsPerSoldier     = 1.0   // infectados abatidos por soldado por hora, com eficácia 1
	AmmoPerKill         = 0.05  // munição gasta por abate (só o jogador tem estoque)
	NoAmmoEfficiency    = 0.3   // eficácia sem munição (combate corpo a corpo)
	SoldierLossRate     = 0.002 // soldados perdidos por infectado excedente (além da força), por hora
	FieldLossRate       = 0.004 // idem para unidades fora das zonas (sem fortificação)
	BreachRatio         = 3.0   // a defesa é superada quando os infectados passam disto × a força
	BreachPerTile       = 150.0 // infectados excedentes por tile perdido, por hora
	AmbientBreachMargin = 400.0 // margem extra antes de uma ruptura sem horda
)

// Hordas.
const (
	HordeMinCluster   = 450  // infectados numa área 3×3 de células para poder formar horda
	HordeTake         = 0.6  // fração da área que vira horda
	HordeDailyChance  = 0.15 // chance diária de uma área elegível formar horda
	HordeSpeed        = 1.0  // tiles por hora
	HordeMinSize      = 30   // abaixo disto a horda se dispersa
	HordeFormingHours = 6    // horas reunindo antes de partir
	HordeGraceDays    = 3    // nenhuma horda antes deste dia (tempo para se organizar)
)

// Ordens e campo.
const (
	UnitSpeed       = 2.5  // tiles por hora
	FuelPerSoldierH = 0.01 // combustível por soldado por hora em movimento (jogador)
	MinPatrol       = 5    // menor patrulha que pode ser formada
	ClaimClearBelow = 3.0  // infectados na célula da unidade abaixo dos quais a área está limpa
	ClaimReach      = 5    // distância máxima (tiles) do próprio território para reivindicar
	ClaimArea       = 30   // tiles reivindicados por vez
	ClaimCooldownH  = 12   // horas entre reivindicações da mesma unidade
)

// Rebeldes (comportamento automático, por dia).
const (
	RebelRecruitPerDay = 1  // soldados recrutados por dia, se houver população
	RebelExpandEvery   = 48 // horas entre expansões do reduto
	RebelExpandArea    = 20 // tiles por expansão
)

// --- Guerra entre facções ---

const (
	HumanKillRate        = 0.05 // baixas causadas por ponto de força, por hora
	FortifiedDamage      = 0.6  // fração do dano que defensores dentro da própria zona sofrem
	EngageRange          = 1.0  // folga (tiles) além dos raios para duas unidades se enfrentarem
	CaptureRatio         = 1.5  // o atacante toma território quando sua força passa disto × a defesa
	CapturePerForce      = 10.0 // força excedente por tile tomado, por hora
	AmmoPerFightHour     = 0.05 // munição por soldado do jogador por hora de combate contra humanos
	LootFraction         = 0.03 // fração do estoque saqueada por hora de ruptura rebelde
	LootMax              = 15.0 // teto do saque por recurso, por hora
	RebelTilesPerSoldier = 22   // a expansão rebelde exige 1 soldado para cada tantos tiles
	RebelRaidFromDay     = 10   // nenhuma incursão antes deste dia
	RebelRaidRatio       = 1.5  // incursão quando os rebeldes superam a defesa do alvo nesta razão
	RebelRaidShare       = 0.4  // fração dos soldados rebeldes enviada na incursão
	RebelRaidMin         = 10   // menor grupo de incursão
	RebelRaidHours       = 48   // duração de uma incursão antes de voltar com o saque
)

// --- Contágio e atendimento médico (jogador) ---

const (
	ContagionRate      = 0.00012 // casos por infectado na área de ameaça da zona, por hora, sem proteção
	MedicinePerCase    = 1.5     // medicamentos para tratar um caso de contágio
	MedicalSave        = 0.35    // fração das baixas de soldados salva com atendimento
	MedicinePerSoldier = 2.0     // medicamentos por soldado salvo
)
