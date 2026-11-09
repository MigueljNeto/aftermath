package sim

import (
	"errors"
	"fmt"
	"math"

	"aftermath/internal/world"
)

// --- Oficina, Centro de pesquisa, Centro logístico e Fortificações ---
//
// As quatro reusam o sistema de instalações (FacilitySpec, níveis, obras,
// manutenção). Diferente do Quartel e do Abrigo, começam inexistentes e são
// construídas com o comando BuildFacility (nível 0 em obras → nível 1).

// Balanceamento.
const (
	WorkshopRate      = 3.0  // soldados equipados por dia, por nível da oficina
	MaterialsPerEquip = 2.0  // materiais por soldado equipado
	ResearchRate      = 3.0  // pontos de pesquisa por dia, por nível do centro
	MedicinePerPoint  = 0.5  // medicamentos por ponto de pesquisa
	StoragePerLevel   = 400  // armazém extra por nível do centro logístico
	RationingPerLevel = 0.05 // redução do consumo da população por nível do centro logístico
	FortLossCut       = 0.2  // redução das baixas dos defensores por nível de fortificação
	FortHumanCut      = 0.15 // redução do dano sofrido contra humanos por nível
	StartEquipment    = 0.3  // equipamento das tropas iniciais
)

func init() {
	facilitySpecs[Workshop] = FacilitySpec{
		Description: "Fabrica e distribui equipamento aos soldados do bairro. Tropas equipadas lutam melhor.",
		MaxLevel:    5,
		BaseCost:    Resources{Materials: 60, Fuel: 20},
		Upkeep:      Resources{Fuel: 1},
		statsFunc: func(l int) []Stat {
			return []Stat{{"Soldados equipados por dia", WorkshopRate * float64(l), StatInt}}
		},
	}
	facilitySpecs[Research] = FacilitySpec{
		Description: "Estuda a infecção. Cada projeto concluído traz uma vantagem permanente.",
		MaxLevel:    3,
		BaseCost:    Resources{Materials: 50, Medicine: 10},
		Upkeep:      Resources{Food: 1},
		statsFunc: func(l int) []Stat {
			return []Stat{{"Pontos de pesquisa por dia", ResearchRate * float64(l), StatInt}}
		},
	}
	facilitySpecs[Logistics] = FacilitySpec{
		Description: "Armazena e distribui os recursos. Aumenta o armazém e raciona o consumo da população.",
		MaxLevel:    5,
		BaseCost:    Resources{Materials: 80, Fuel: 20},
		Upkeep:      Resources{Fuel: 1},
		statsFunc: func(l int) []Stat {
			return []Stat{
				{"Capacidade do armazém", BaseStorage + StoragePerLevel*float64(l), StatInt},
				{"Racionamento", -RationingPerLevel * float64(l), StatPercent},
			}
		},
	}
	facilitySpecs[Fortification] = FacilitySpec{
		Description: "Barricadas, muros e postos de tiro na fronteira da zona segura.",
		MaxLevel:    3,
		BaseCost:    Resources{Materials: 70, Fuel: 10},
		Upkeep:      Resources{Materials: 1},
		statsFunc: func(l int) []Stat {
			return []Stat{
				{"Baixas dos defensores", -FortLossCut * float64(l), StatPercent},
				{"Resistência a rupturas", float64(l), StatInt},
				{"Dano sofrido contra humanos", -FortHumanCut * float64(l), StatPercent},
			}
		},
	}
}

// Buildable lista os tipos que podem ser construídos (os que não existem desde o início).
var Buildable = []FacilityKind{Workshop, Research, Logistics, Fortification}

// built devolve o nível pronto da instalação do tipo no bairro (0 se não há ou se ainda é obra inicial).
func (d *DistrictState) built(k FacilityKind) int {
	if f := d.Facility(k); f != nil {
		return f.Level
	}
	return 0
}

// playerLevel devolve o maior nível pronto da instalação entre os bairros do jogador.
func (s *State) playerLevel(k FacilityKind) int {
	best := 0
	for i := range s.Districts {
		if d := &s.Districts[i]; d.Controller == s.Player {
			best = max(best, d.built(k))
		}
	}
	return best
}

// FortLevel é o nível de fortificação de uma zona (a instalação do bairro do núcleo).
func (s *State) FortLevel(z *SafeZone) int {
	if d := s.District(s.ZoneDistrict(z)); d != nil && d.Controller == z.Owner {
		return d.built(Fortification)
	}
	return 0
}

// --- Construção ---

var (
	ErrAlreadyBuilt = errors.New("o bairro já tem essa instalação")
	ErrNotBuildable = errors.New("essa instalação não pode ser construída")
)

// BuildCost é o custo de construir (ir ao nível 1).
func BuildCost(k FacilityKind) Resources { return SpecOf(k).BaseCost }

// BuildFacility constrói uma instalação nova num bairro do jogador.
type BuildFacility struct {
	District world.DistrictID
	Kind     FacilityKind
}

func (c BuildFacility) Validate(s *State) error {
	d := s.District(c.District)
	switch {
	case d == nil:
		return ErrNoDistrict
	case d.Controller != s.Player:
		return ErrNotOwned
	case !isBuildable(c.Kind):
		return ErrNotBuildable
	case d.Facility(c.Kind) != nil:
		return ErrAlreadyBuilt
	}
	return s.affordable(BuildCost(c.Kind))
}

func (c BuildFacility) apply(s *State) {
	d := s.District(c.District)
	s.Stock[s.Player] = s.Stock[s.Player].Sub(BuildCost(c.Kind))
	d.Facilities = append(d.Facilities, Facility{Kind: c.Kind, Level: 0, BuildLeft: BuildHoursPerLevel, BuildTotal: BuildHoursPerLevel})
}

func isBuildable(k FacilityKind) bool {
	for _, b := range Buildable {
		if b == k {
			return true
		}
	}
	return false
}

// --- Oficina ---

// workshopDemand devolve os soldados por dia que a oficina do bairro pode
// equipar agora (0 se não há oficina ou ninguém precisa de equipamento).
func (s *State) workshopDemand(id world.DistrictID) float64 {
	d := &s.Districts[id]
	lvl := d.built(Workshop)
	if lvl == 0 || d.Controller != s.Player {
		return 0
	}
	for i := range s.Units {
		if u := &s.Units[i]; u.Faction == s.Player && u.District == id && u.Soldiers > 0 && u.Equipment < 1 {
			return WorkshopRate * float64(lvl)
		}
	}
	return 0
}

// tickWorkshop equipa, por uma hora, as unidades do jogador no bairro
// (as menos equipadas primeiro). Sem materiais, a produção para.
func (s *State) tickWorkshop(id world.DistrictID) {
	rate := s.workshopDemand(id)
	if rate == 0 || s.Stock[s.Player][Materials] <= 0 {
		return
	}
	points := rate / 24 // soldados-equipamento nesta hora
	for points > 1e-9 {
		var worst *Unit
		for i := range s.Units {
			u := &s.Units[i]
			if u.Faction == s.Player && u.District == id && u.Soldiers > 0 && u.Equipment < 1 &&
				(worst == nil || u.Equipment < worst.Equipment) {
				worst = u
			}
		}
		if worst == nil {
			return
		}
		need := (1 - worst.Equipment) * float64(worst.Soldiers)
		use := math.Min(points, need)
		worst.Equipment = math.Min(1, worst.Equipment+use/float64(worst.Soldiers))
		points -= use
	}
}

// --- Pesquisa ---

// ResearchID identifica um projeto de pesquisa.
type ResearchID int

const (
	ResVaccine ResearchID = iota
	ResFieldCare
	ResHollowPoint
	ResHordeStudy
	NumResearch
	NoResearch ResearchID = -1
)

// Project descreve um projeto de pesquisa.
type Project struct {
	Name, Effect string
	Cost         float64 // pontos
}

var Projects = [NumResearch]Project{
	ResVaccine:     {"Vacina experimental", "Contágio nas zonas −40%", 30},
	ResFieldCare:   {"Tratamento de campo", "Feridos salvos: 35% → 55%", 30},
	ResHollowPoint: {"Munição de alto impacto", "Abates contra infectados +25%", 40},
	ResHordeStudy:  {"Estudo das hordas", "Hordas se formam 40% menos", 40},
}

// ResearchState guarda o progresso das pesquisas do jogador.
type ResearchState struct {
	Active   ResearchID
	Progress float64 // pontos acumulados no projeto ativo
	Done     [NumResearch]bool
}

// Researched informa se o jogador concluiu o projeto.
func (s *State) Researched(r ResearchID) bool { return s.Research.Done[r] }

var (
	ErrNoResearchCenter = errors.New("é preciso um centro de pesquisa pronto")
	ErrResearchDone     = errors.New("projeto já concluído")
	ErrResearchActive   = errors.New("este projeto já está em andamento")
)

// StartResearch escolhe o projeto em andamento (troca o atual; o progresso
// do anterior se perde).
type StartResearch struct{ Project ResearchID }

func (c StartResearch) Validate(s *State) error {
	switch {
	case c.Project < 0 || c.Project >= NumResearch:
		return ErrNotAvailable
	case s.playerLevel(Research) == 0:
		return ErrNoResearchCenter
	case s.Research.Done[c.Project]:
		return ErrResearchDone
	case s.Research.Active == c.Project:
		return ErrResearchActive
	}
	return nil
}

func (c StartResearch) apply(s *State) {
	s.Research.Active, s.Research.Progress = c.Project, 0
}

// researchRate devolve os pontos por dia da pesquisa em andamento (0 se parada).
func (s *State) researchRate() float64 {
	if s.Research.Active == NoResearch {
		return 0
	}
	return ResearchRate * float64(s.playerLevel(Research))
}

// tickResearch avança a pesquisa uma hora. Sem medicamentos, ela para.
func (s *State) tickResearch() {
	rate := s.researchRate()
	if rate == 0 || s.Stock[s.Player][Medicine] <= 0 {
		return
	}
	s.Research.Progress += rate / 24
	p := Projects[s.Research.Active]
	if s.Research.Progress >= p.Cost {
		s.Research.Done[s.Research.Active] = true
		s.event(false, fmt.Sprintf("Pesquisa concluída: %s (%s).", p.Name, p.Effect))
		s.Research.Active, s.Research.Progress = NoResearch, 0
	}
}
