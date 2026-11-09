package sim

import (
	"fmt"
	"math"

	"aftermath/internal/world"
)

// UnitKind é o tipo de unidade militar.
type UnitKind uint8

const (
	Garrison UnitKind = iota // guarnição: defende o bairro e recebe os recrutas
	Patrol                   // patrulha: grupo menor, móvel
)

var unitKindNames = [...]string{"Guarnição", "Patrulha"}

func (k UnitKind) String() string { return unitKindNames[k] }

// UnitState é o que a unidade está fazendo.
type UnitState uint8

const (
	Stationed UnitState = iota
	Moving
	Fighting
)

var unitStateNames = [...]string{"Estacionada", "Em movimento", "Em combate"}

func (s UnitState) String() string { return unitStateNames[s] }

// Unit é um grupo de soldados com posição real no mundo. É a fonte da
// verdade da presença militar: a "guarnição de um bairro" é só a soma das
// unidades que estão nele.
type Unit struct {
	ID        int
	Faction   Faction
	Kind      UnitKind
	State     UnitState
	Soldiers  int
	Training  float64 // 0..1
	Equipment float64 // 0..1: fração dos soldados equipados pela oficina
	X, Y      float64 // posição em tiles (fracionária)
	District  world.DistrictID

	HasTarget        bool    // tem ordem de movimento
	TargetX, TargetY float64 // destino, em tiles
	ClaimCooldown    int     // horas até poder reivindicar território de novo

	Engaged   Faction // facção humana com quem está combatendo nesta hora (Neutral = ninguém)
	Raid      bool    // grupo de incursão (comportamento automático dos rebeldes)
	RaidStart int     // soldados ao partir (recua com metade)
	Returning bool    // voltando para casa, para se juntar à guarnição
	RaidHours int     // horas desde o início da incursão
}

// Tile devolve o tile onde a unidade está.
func (u *Unit) Tile() world.Point {
	return world.Point{X: int(math.Floor(u.X)), Y: int(math.Floor(u.Y))}
}

// addUnit cria uma unidade na posição (centro do tile) e devolve um ponteiro
// para ela. O ponteiro só vale até o próximo append em s.Units.
func (s *State) addUnit(f Faction, k UnitKind, soldiers int, training float64, at world.Point) *Unit {
	s.nextUnitID++
	s.Units = append(s.Units, Unit{
		ID: s.nextUnitID, Faction: f, Kind: k, Soldiers: soldiers, Training: training,
		X: float64(at.X) + 0.5, Y: float64(at.Y) + 0.5, District: s.City.DistrictAt(at.X, at.Y),
	})
	return &s.Units[len(s.Units)-1]
}

// Soldiers soma os soldados da facção no bairro.
func (s *State) Soldiers(f Faction, id world.DistrictID) int {
	n := 0
	for i := range s.Units {
		if u := &s.Units[i]; u.Faction == f && u.District == id {
			n += u.Soldiers
		}
	}
	return n
}

// TotalSoldiers soma os soldados da facção em toda a cidade.
func (s *State) TotalSoldiers(f Faction) int {
	n := 0
	for i := range s.Units {
		if s.Units[i].Faction == f {
			n += s.Units[i].Soldiers
		}
	}
	return n
}

// GarrisonUnit devolve a guarnição do controlador no bairro, ou nil.
func (s *State) GarrisonUnit(id world.DistrictID) *Unit {
	d := s.District(id)
	if d == nil {
		return nil
	}
	for i := range s.Units {
		if u := &s.Units[i]; u.Kind == Garrison && u.Faction == d.Controller && u.District == id {
			return u
		}
	}
	return nil
}

// ensureGarrison devolve a guarnição do controlador no bairro, criando-a
// vazia (no núcleo da zona, se estiver no bairro; senão, no centro) se preciso.
func (s *State) ensureGarrison(id world.DistrictID) *Unit {
	if u := s.GarrisonUnit(id); u != nil {
		return u
	}
	f := s.Districts[id].Controller
	at := s.City.Districts[id].Bounds.Center()
	for _, z := range s.Zones {
		if z.Owner == f && s.City.DistrictAt(z.Core.X, z.Core.Y) == id {
			at = z.Core
		}
	}
	return s.addUnit(f, Garrison, 0, 0, at)
}

// unitTraining informa se a unidade está em treinamento: está num bairro do
// seu lado com quartel e ainda não atingiu o treino máximo.
func (s *State) unitTraining(u *Unit) bool {
	d := s.District(u.District)
	return d != nil && d.Controller == u.Faction && d.Facility(Barracks) != nil &&
		u.Soldiers > 0 && u.Training < 1
}

// removeEmptyUnits apaga unidades sem soldados (exceto guarnições, que
// continuam existindo para receber recrutas).
func (s *State) removeEmptyUnits() {
	out := s.Units[:0]
	for _, u := range s.Units {
		if u.Soldiers > 0 || u.Kind == Garrison {
			out = append(out, u)
		} else if u.Faction == s.Player {
			s.event(true, fmt.Sprintf("%s destruída pelos infectados.", u.Kind))
		}
	}
	s.Units = out
}
