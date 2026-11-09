package sim

import (
	"fmt"
	"math"

	"aftermath/internal/world"
)

// HordeState é a fase de uma horda.
type HordeState uint8

const (
	HordeForming   HordeState = iota // reunindo-se no local de origem
	HordeMigrating                   // marchando até a zona alvo
	HordeAttacking                   // atacando a fronteira da zona
)

var hordeStateNames = [...]string{"Reunindo", "Migrando", "Atacando"}

func (h HordeState) String() string { return hordeStateNames[h] }

// Horda é um grande grupo de infectados que se move junto. Enquanto existe,
// seus infectados saem da contagem por célula; ao se dispersar, voltam a ela.
type Horde struct {
	ID     int
	X, Y   float64 // posição em tiles
	Count  float64
	Target int // índice da zona alvo em State.Zones
	State  HordeState
	Hours  int  // horas no estado atual
	Struck bool // já anunciou o ataque (evita repetir o aviso)
}

// HordeByID devolve a horda com o ID, ou nil.
func (s *State) HordeByID(id int) *Horde {
	for i := range s.Hordes {
		if s.Hordes[i].ID == id {
			return &s.Hordes[i]
		}
	}
	return nil
}

// HordeAt devolve a horda cuja área contém o ponto (em tiles), ou nil.
func (s *State) HordeAt(x, y float64) *Horde {
	for i := range s.Hordes {
		h := &s.Hordes[i]
		if math.Hypot(h.X-x, h.Y-y) <= HordeRadius(h.Count)+0.5 {
			return h
		}
	}
	return nil
}

// HordeRadius é o raio (em tiles) ocupado por uma horda; a apresentação usa o mesmo.
func HordeRadius(count float64) float64 { return 1.5 + math.Sqrt(count)*0.09 }

// tickHordes forma novas hordas (uma vez por dia), move as existentes e
// dispersa as que ficaram pequenas.
func (s *State) tickHordes() {
	if s.Hour%24 == 6 {
		s.formHordes()
	}
	out := s.Hordes[:0]
	for _, h := range s.Hordes {
		if h.Count < HordeMinSize {
			s.dissolve(&h)
			continue
		}
		s.moveHorde(&h)
		out = append(out, h)
	}
	s.Hordes = out
}

// formHordes forma no máximo uma horda por dia, na maior concentração
// elegível, com chance HordeDailyChance e depois de HordeGraceDays dias.
func (s *State) formHordes() {
	if len(s.Zones) == 0 || s.Hour < HordeGraceDays*24 {
		return
	}
	inf := s.Infestation
	best, bestCount := -1, 0.0
	for c := range inf.Count {
		r := inf.CellRect(c)
		g := s.InfectedGroupAt(r.X+CellTiles/2, r.Y+CellTiles/2)
		if g.Count >= HordeMinCluster && g.Count > bestCount &&
			!s.hordeNear(float64(r.X+CellTiles/2), float64(r.Y+CellTiles/2), 12) {
			best, bestCount = c, g.Count
		}
	}
	chance := HordeDailyChance
	if s.Researched(ResHordeStudy) {
		chance *= 0.6
	}
	if best < 0 || s.rng.Float64() >= chance {
		return
	}
	{
		r := inf.CellRect(best)
		cx, cy := r.X+CellTiles/2, r.Y+CellTiles/2
		g := s.InfectedGroupAt(cx, cy)
		target := s.nearestZone(float64(cx), float64(cy))
		if target < 0 {
			return
		}
		h := Horde{X: float64(cx) + 0.5, Y: float64(cy) + 0.5, Target: target}
		for _, i := range g.Cells {
			take := inf.Count[i] * HordeTake
			inf.Count[i] -= take
			h.Count += take
		}
		s.nextHordeID++
		h.ID = s.nextHordeID
		s.Hordes = append(s.Hordes, h)
		inf.Version++
		where := "nas avenidas"
		if d := s.City.District(s.City.DistrictAt(cx, cy)); d != nil {
			where = "em " + d.Name
		}
		s.event(s.Zones[target].Owner == s.Player,
			fmt.Sprintf("Uma horda de ~%d infectados se forma %s e ameaça %s.", int(h.Count/10)*10, where, s.Zones[target].Name))
	}
}

func (s *State) hordeNear(x, y, dist float64) bool {
	for _, h := range s.Hordes {
		if math.Hypot(h.X-x, h.Y-y) < dist {
			return true
		}
	}
	return false
}

// nearestZone devolve a zona viva de núcleo mais próximo, ou -1.
func (s *State) nearestZone(x, y float64) int {
	best, bestD := -1, math.Inf(1)
	for i, z := range s.Zones {
		if !s.zoneAlive(i) {
			continue
		}
		if d := math.Hypot(float64(z.Core.X)-x, float64(z.Core.Y)-y); d < bestD {
			best, bestD = i, d
		}
	}
	return best
}

// zoneAlive informa se a zona existe e ainda tem o núcleo (índice inválido = não).
func (s *State) zoneAlive(i int) bool {
	if i < 0 || i >= len(s.Zones) {
		return false
	}
	z := s.Zones[i]
	return s.Territory.At(z.Core.X, z.Core.Y) == z.Owner
}

func (s *State) moveHorde(h *Horde) {
	h.Hours++
	if !s.zoneAlive(h.Target) {
		if h.Target = s.nearestZone(h.X, h.Y); h.Target < 0 {
			h.State = HordeForming // sem alvo: fica parada
			return
		}
		h.State = HordeMigrating
	}
	switch h.State {
	case HordeForming:
		if h.Hours >= HordeFormingHours {
			h.State, h.Hours = HordeMigrating, 0
		}
	case HordeMigrating:
		z := s.Zones[h.Target]
		dx, dy := float64(z.Core.X)+0.5-h.X, float64(z.Core.Y)+0.5-h.Y
		if d := math.Hypot(dx, dy); d > 0 {
			step := math.Min(HordeSpeed, d)
			h.X += dx / d * step
			h.Y += dy / d * step
		}
		// Chegou à fronteira quando há território do alvo no alcance de ataque.
		if s.distanceToOwner(h.X, h.Y, z.Owner) <= FrontRange {
			h.State, h.Hours = HordeAttacking, 0
			if !h.Struck {
				h.Struck = true
				s.event(z.Owner == s.Player, fmt.Sprintf("A horda chegou e ataca %s!", z.Name))
			}
		}
	case HordeAttacking:
		z := s.Zones[h.Target]
		if s.distanceToOwner(h.X, h.Y, z.Owner) > FrontRange+2 { // folga: evita oscilar
			// A fronteira recuou: avança até ela de novo.
			h.State = HordeMigrating
		}
	}
}

// distanceToOwner é a distância (em tiles, aproximada) do ponto ao tile mais
// próximo da facção, procurando num raio pequeno.
func (s *State) distanceToOwner(x, y float64, f Faction) float64 {
	const r = 6
	tx, ty := int(math.Floor(x)), int(math.Floor(y))
	best := math.Inf(1)
	for dy := -r; dy <= r; dy++ {
		for dx := -r; dx <= r; dx++ {
			if s.Territory.At(tx+dx, ty+dy) == f {
				best = math.Min(best, math.Hypot(float64(dx), float64(dy)))
			}
		}
	}
	return best
}

// dissolve devolve os infectados restantes da horda à célula onde ela está.
func (s *State) dissolve(h *Horde) {
	p := world.Point{X: int(h.X), Y: int(h.Y)}
	if !s.City.InBounds(p.X, p.Y) {
		return
	}
	s.Infestation.Count[s.Infestation.Cell(p.X, p.Y)] += h.Count
	s.Infestation.Version++
	if h.State == HordeAttacking {
		z := s.Zones[h.Target]
		s.event(false, fmt.Sprintf("A horda que atacava %s foi contida.", z.Name))
	}
}

// HordesTotal soma os infectados em hordas.
func (s *State) HordesTotal() float64 {
	t := 0.0
	for _, h := range s.Hordes {
		t += h.Count
	}
	return t
}
