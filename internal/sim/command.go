package sim

import (
	"errors"
	"fmt"
	"math"
	"strings"

	"aftermath/internal/world"
)

// Command é uma ordem do jogador. A interface nunca altera o estado
// diretamente: ela cria comandos, e o estado os valida e aplica.
type Command interface {
	// Validate informa por que o comando não pode ser executado (nil se pode).
	Validate(s *State) error
	apply(s *State)
}

// Apply valida e executa o comando.
func (s *State) Apply(c Command) error {
	if err := c.Validate(s); err != nil {
		return err
	}
	c.apply(s)
	return nil
}

// Erros de validação, com mensagens prontas para o jogador.
var (
	ErrNoDistrict   = errors.New("bairro inexistente")
	ErrNotOwned     = errors.New("o bairro não é controlado por você")
	ErrNoFacility   = errors.New("não há essa instalação no bairro")
	ErrNotAvailable = errors.New("instalação ainda não disponível")
	ErrMaxLevel     = errors.New("a instalação já está no nível máximo")
	ErrBuilding     = errors.New("já há uma melhoria em obras")
	ErrNoBarracks   = errors.New("o bairro não tem quartel")
	ErrQueueFull    = errors.New("a fila de recrutamento está cheia")
	ErrNoCapacity   = errors.New("o quartel não comporta mais soldados")
	ErrNoVolunteers = errors.New("não há sobreviventes suficientes para recrutar")
)

// InsufficientError informa quais recursos faltam.
type InsufficientError struct{ Missing Resources }

func (e *InsufficientError) Error() string {
	msg := "recursos insuficientes:"
	for r := Resource(0); r < NumResources; r++ {
		if e.Missing[r] > 0 {
			msg += fmt.Sprintf(" faltam %.0f de %s;", math.Ceil(e.Missing[r]), strings.ToLower(r.String()))
		}
	}
	return msg[:len(msg)-1]
}

// UpgradeFacility melhora uma instalação do jogador em um nível.
type UpgradeFacility struct {
	District world.DistrictID
	Kind     FacilityKind
}

func (c UpgradeFacility) Validate(s *State) error {
	d := s.District(c.District)
	if d == nil {
		return ErrNoDistrict
	}
	if d.Controller != s.Player {
		return ErrNotOwned
	}
	if !Implemented(c.Kind) {
		return ErrNotAvailable
	}
	f := d.Facility(c.Kind)
	if f == nil {
		return ErrNoFacility
	}
	if f.AtMaxLevel() {
		return ErrMaxLevel
	}
	if f.UnderConstruction() {
		return ErrBuilding
	}
	return s.affordable(f.UpgradeCost())
}

// apply paga a melhoria e inicia a obra; o nível sobe quando ela termina.
func (c UpgradeFacility) apply(s *State) {
	f := s.District(c.District).Facility(c.Kind)
	s.Stock[s.Player] = s.Stock[s.Player].Sub(f.UpgradeCost())
	f.BuildTotal = f.BuildHours()
	f.BuildLeft = f.BuildTotal
}

func (s *State) affordable(cost Resources) error {
	if !s.Stock[s.Player].Covers(cost) {
		return &InsufficientError{Missing: s.Stock[s.Player].Missing(cost)}
	}
	return nil
}

// Recruit coloca um lote de RecruitBatch recrutas na fila do quartel.
// Os recrutas saem da população civil assim que a ordem é dada.
type Recruit struct {
	District world.DistrictID
}

func (c Recruit) Validate(s *State) error {
	d := s.District(c.District)
	if d == nil {
		return ErrNoDistrict
	}
	if d.Controller != s.Player {
		return ErrNotOwned
	}
	b := d.Facility(Barracks)
	if b == nil {
		return ErrNoBarracks
	}
	if len(d.RecruitQueue) >= MaxRecruitQueue(b.Level) {
		return ErrQueueFull
	}
	if s.Soldiers(s.Player, c.District)+d.QueuedSoldiers()+RecruitBatch > d.SoldierCapacity() {
		return ErrNoCapacity
	}
	if d.Population < RecruitBatch {
		return ErrNoVolunteers
	}
	return s.affordable(RecruitCost)
}

func (c Recruit) apply(s *State) {
	d := s.District(c.District)
	s.Stock[s.Player] = s.Stock[s.Player].Sub(RecruitCost)
	d.Population -= RecruitBatch
	d.RecruitQueue = append(d.RecruitQueue, RecruitOrder{Soldiers: RecruitBatch, HoursLeft: RecruitHours})
}
