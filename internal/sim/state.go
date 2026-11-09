// Package sim contém o estado dinâmico do jogo e suas regras.
// Não depende de renderização nem do Ebitengine.
package sim

import (
	"math/rand"

	"aftermath/internal/world"
)

// Faction identifica quem controla um território.
type Faction uint8

const (
	Neutral    Faction = iota // nenhuma facção humana (terra infestada)
	Government                // governo azul (jogador)
	Rebels                    // rebeldes vermelhos
	Infected                  // infectados
	NumFactions
)

var factionNames = [...]string{"Sem controle", "Governo", "Rebeldes", "Infectados"}

// Human informa se a facção é humana (pode ter zonas seguras).
func (f Faction) Human() bool { return f == Government || f == Rebels }

func (f Faction) String() string { return factionNames[f] }

// Resource é um tipo de recurso.
type Resource uint8

const (
	Food Resource = iota
	Materials
	Fuel
	Medicine
	Ammo
	NumResources
)

var resourceNames = [...]string{"Alimentos", "Materiais", "Combustível", "Medicamentos", "Munição"}

func (r Resource) String() string { return resourceNames[r] }

// Resources é uma quantidade de cada recurso.
type Resources [NumResources]float64

// FacilityKind é o tipo de uma instalação.
type FacilityKind uint8

const (
	Barracks      FacilityKind = iota // Quartel
	Shelter                           // Abrigo
	Workshop                          // Oficina
	Research                          // Centro de pesquisa
	Logistics                         // Centro logístico
	Fortification                     // Fortificações da zona segura
)

var facilityNames = [...]string{"Quartel", "Abrigo", "Oficina", "Centro de pesquisa", "Centro logístico", "Fortificações"}

func (k FacilityKind) String() string { return facilityNames[k] }

// Facility é uma instalação construída em um bairro.
type Facility struct {
	Kind  FacilityKind
	Level int

	// Obra de melhoria em andamento (0 = nenhuma).
	BuildLeft  int // horas restantes
	BuildTotal int // duração total da obra
}

// UnderConstruction informa se há uma melhoria em obras.
func (f Facility) UnderConstruction() bool { return f.BuildLeft > 0 }

// RecruitOrder é um lote de recrutas em formação no quartel.
type RecruitOrder struct {
	Soldiers  int
	HoursLeft int
}

// DistrictState é a parte dinâmica de um bairro.
type DistrictState struct {
	// Controller é derivado do território: a facção humana com mais tiles no
	// bairro (Neutral se nenhuma). Recalculado por State.refreshControl.
	Controller Faction
	Infection  float64   // 0..1
	Population int       // sobreviventes
	Yield      Resources // produção potencial por dia
	Facilities []Facility

	RecruitQueue []RecruitOrder // fila do quartel; só o primeiro lote avança

	famineHours  int  // horas seguidas sem comida
	refugeeHours int  // horas desde a última chegada de sobrevivente
	trainingStop bool // treinamento suspenso por falta de munição
}

// TrainingHalted informa se o treinamento está suspenso por falta de munição.
func (d *DistrictState) TrainingHalted() bool { return d.trainingStop }

// QueuedSoldiers soma os recrutas ainda em formação.
func (d *DistrictState) QueuedSoldiers() int {
	n := 0
	for _, o := range d.RecruitQueue {
		n += o.Soldiers
	}
	return n
}

// NextRefugeeIn devolve em quantas horas chega o próximo sobrevivente.
func (d *DistrictState) NextRefugeeIn() int { return RefugeeIntervalHours - d.refugeeHours }

// InfectionLevel descreve a infecção em palavras.
func (d *DistrictState) InfectionLevel() string {
	switch {
	case d.Infection < 0.15:
		return "Baixa"
	case d.Infection < 0.4:
		return "Moderada"
	case d.Infection < 0.7:
		return "Alta"
	default:
		return "Crítica"
	}
}

// State é o estado completo da simulação.
type State struct {
	City      *world.City
	Districts []DistrictState // mesmo índice de City.Districts
	Player    Faction
	Stock     [NumFactions]Resources // estoque de cada facção

	Hour   int64   // horas de jogo desde a meia-noite do dia 1
	Events []Event // histórico de acontecimentos, em ordem

	Territory     *Territory
	Zones         []SafeZone
	Infestation   *Infestation
	Units         []Unit
	nextUnitID    int
	Hordes        []Horde
	nextHordeID   int
	Lost          bool          // o jogador perdeu todas as zonas seguras
	Research      ResearchState // pesquisas do jogador
	lastLoot      int64         // hora do último aviso de saque
	lastCapture   int64         // hora do último aviso de ruptura causada pelo jogador
	lastContagion int64         // hora do último aviso de contágio sem tratamento
	medSave       float64       // fração acumulada de soldados salvos pelo atendimento

	rng       *rand.Rand             // aleatoriedade da simulação (semeada: reproduzível)
	spent     [24]Resources          // gasto em combate/movimento nas últimas 24 h (anel por hora)
	lossAcc   map[int]float64        // frações acumuladas de baixas, por zona ou unidade
	humanDist []int                  // distância de cada tile ao tile humano mais próximo (cache)
	humanV    int                    // versão do território usada em humanDist
	shares    [][NumFactions]float64 // fração de cada bairro por facção (cache)
	zoneOf    []int                  // zona de cada tile, -1 se nenhuma (cache)
	zoneV     int                    // versão do território usada em zoneOf
}

// Share é a fração dos tiles do bairro controlada pela facção.
func (s *State) Share(f Faction, id world.DistrictID) float64 {
	if id < 0 || int(id) >= len(s.shares) {
		return 0
	}
	return s.shares[id][f]
}

// refreshControl recalcula frações e controladores a partir do território.
// Deve ser chamado sempre que o território mudar.
func (s *State) refreshControl() {
	s.shares = s.Territory.Shares(s.City)
	for i := range s.Districts {
		best, bestShare := Neutral, 0.0
		for _, f := range []Faction{Government, Rebels} {
			if sh := s.shares[i][f]; sh > bestShare {
				best, bestShare = f, sh
			}
		}
		s.Districts[i].Controller = best
	}
}

// Event é um acontecimento relevante para o jogador.
type Event struct {
	Hour int64
	Text string
	Bad  bool
}

func (s *State) event(bad bool, text string) {
	s.Events = append(s.Events, Event{Hour: s.Hour, Text: text, Bad: bad})
}

// Day devolve o dia atual (começando em 1) e a hora do dia.
func (s *State) Day() (day int, hour int) { return int(s.Hour/24) + 1, int(s.Hour % 24) }

// District devolve o estado do bairro, ou nil.
func (s *State) District(id world.DistrictID) *DistrictState {
	if id < 0 || int(id) >= len(s.Districts) {
		return nil
	}
	return &s.Districts[id]
}

// IsFrontier informa se uma fronteira de zona segura passa pelo bairro:
// ele tem tiles de uma facção humana e também tiles de outro dono.
func (s *State) IsFrontier(id world.DistrictID) bool {
	if id < 0 || int(id) >= len(s.shares) {
		return false
	}
	sh := s.shares[id]
	human := sh[Government] + sh[Rebels]
	return human > 0 && human < 1 || (sh[Government] > 0 && sh[Rebels] > 0)
}
