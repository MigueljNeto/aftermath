package sim

import (
	"errors"
	"fmt"
	"math"
)

// Erros das ordens militares.
var (
	ErrNoUnit      = errors.New("unidade inexistente")
	ErrNotYourUnit = errors.New("a unidade não é sua")
	ErrOutOfMap    = errors.New("destino fora do mapa")
	ErrPatrolSize  = errors.New("tamanho de patrulha inválido")
	ErrEmptyUnit   = errors.New("a unidade não tem soldados")
)

// MoveUnit manda uma unidade do jogador para um tile.
type MoveUnit struct {
	Unit int
	X, Y int
}

func (c MoveUnit) Validate(s *State) error {
	u := s.UnitByID(c.Unit)
	switch {
	case u == nil:
		return ErrNoUnit
	case u.Faction != s.Player:
		return ErrNotYourUnit
	case u.Soldiers == 0:
		return ErrEmptyUnit
	case !s.City.InBounds(c.X, c.Y):
		return ErrOutOfMap
	}
	return nil
}

func (c MoveUnit) apply(s *State) {
	u := s.UnitByID(c.Unit)
	u.HasTarget, u.TargetX, u.TargetY = true, float64(c.X)+0.5, float64(c.Y)+0.5
	u.State = Moving
}

// DetachPatrol separa soldados de uma unidade do jogador numa nova patrulha,
// no mesmo lugar e com o mesmo treino.
type DetachPatrol struct {
	Unit     int
	Soldiers int
}

func (c DetachPatrol) Validate(s *State) error {
	u := s.UnitByID(c.Unit)
	switch {
	case u == nil:
		return ErrNoUnit
	case u.Faction != s.Player:
		return ErrNotYourUnit
	case c.Soldiers < MinPatrol || c.Soldiers > u.Soldiers:
		return ErrPatrolSize
	}
	return nil
}

func (c DetachPatrol) apply(s *State) {
	u := s.UnitByID(c.Unit)
	u.Soldiers -= c.Soldiers
	training, equip, at := u.Training, u.Equipment, u.Tile() // copia antes do append, que pode mover s.Units
	s.addUnit(s.Player, Patrol, c.Soldiers, training, at).Equipment = equip
}

// tickMovement avança as unidades com ordem de movimento. As do jogador
// gastam combustível; sem combustível, andam na metade da velocidade.
// (Por enquanto o trajeto é em linha reta, sem seguir as ruas.)
func (s *State) tickMovement() {
	for i := range s.Units {
		u := &s.Units[i]
		if !u.HasTarget {
			continue
		}
		speed := UnitSpeed
		if u.Faction == s.Player {
			if s.Stock[s.Player][Fuel] <= 0 {
				speed /= 2
			} else {
				s.spend(Fuel, FuelPerSoldierH*float64(u.Soldiers))
			}
		}
		dx, dy := u.TargetX-u.X, u.TargetY-u.Y
		d := math.Hypot(dx, dy)
		if d <= speed {
			u.X, u.Y = u.TargetX, u.TargetY
			u.HasTarget = false
			u.State = Stationed
			if u.Faction == s.Player {
				s.event(false, fmt.Sprintf("%s chegou ao destino.", u.Kind))
			}
		} else {
			u.X += dx / d * speed
			u.Y += dy / d * speed
		}
		p := u.Tile()
		u.District = s.City.DistrictAt(p.X, p.Y)
	}
}
