package sim

import (
	"fmt"
	"math"

	"aftermath/internal/world"
)

// Consultas sobre o estado usadas pela seleção e pelos painéis. Não alteram nada.

// UnitRadius é o raio (em tiles) da área ocupada por uma unidade com n soldados.
// A apresentação espalha os pontos nesse raio; a seleção usa o mesmo valor.
func UnitRadius(soldiers int) float64 { return 1.2 + math.Sqrt(float64(soldiers))*0.45 }

// UnitAt devolve a unidade cuja área contém o ponto (em tiles), ou nil.
// Havendo várias, a de centro mais próximo.
func (s *State) UnitAt(x, y float64) *Unit {
	var best *Unit
	bestDist := math.Inf(1)
	for i := range s.Units {
		u := &s.Units[i]
		if u.Soldiers == 0 {
			continue
		}
		d := math.Hypot(u.X-x, u.Y-y)
		if d <= UnitRadius(u.Soldiers)+0.5 && d < bestDist {
			best, bestDist = u, d
		}
	}
	return best
}

// UnitByID devolve a unidade com o ID, ou nil.
func (s *State) UnitByID(id int) *Unit {
	for i := range s.Units {
		if s.Units[i].ID == id {
			return &s.Units[i]
		}
	}
	return nil
}

// ZoneAt devolve a zona segura que contém o tile, ou nil.
func (s *State) ZoneAt(tx, ty int) *SafeZone {
	owner := s.Territory.At(tx, ty)
	if !owner.Human() {
		return nil
	}
	if s.zoneV != s.Territory.Version || s.zoneOf == nil {
		s.zoneOf = make([]int, len(s.Territory.Owner))
		for i := range s.zoneOf {
			s.zoneOf[i] = -1
		}
		for zi, z := range s.Zones {
			for _, p := range s.Territory.ZoneTiles(z) {
				s.zoneOf[p.Y*s.Territory.W+p.X] = zi
			}
		}
		s.zoneV = s.Territory.Version
	}
	if zi := s.zoneOf[ty*s.Territory.W+tx]; zi >= 0 {
		return &s.Zones[zi]
	}
	return nil
}

// ZoneDistrict é o bairro do núcleo da zona (onde ficam suas instalações).
func (s *State) ZoneDistrict(z *SafeZone) world.DistrictID {
	return s.City.DistrictAt(z.Core.X, z.Core.Y)
}

// ZoneUnits lista as unidades do dono da zona que estão dentro dela.
func (s *State) ZoneUnits(z *SafeZone) []*Unit {
	var out []*Unit
	for i := range s.Units {
		u := &s.Units[i]
		p := u.Tile()
		if u.Faction == z.Owner && s.ZoneAt(p.X, p.Y) == z {
			out = append(out, u)
		}
	}
	return out
}

// ZonePopulation soma a população dos bairros onde a zona tem tiles e cujo
// controlador é o dono da zona.
func (s *State) ZonePopulation(z *SafeZone) int {
	seen := map[world.DistrictID]bool{}
	n := 0
	for _, p := range s.Territory.ZoneTiles(*z) {
		d := s.City.DistrictAt(p.X, p.Y)
		if d == world.NoDistrict || seen[d] {
			continue
		}
		seen[d] = true
		if s.Districts[d].Controller == z.Owner {
			n += s.Districts[d].Population
		}
	}
	return n
}

// ThreatLevel classifica o perigo em volta de uma zona segura.
type ThreatLevel uint8

const (
	ThreatLow ThreatLevel = iota
	ThreatModerate
	ThreatHigh
	ThreatCritical
)

var threatNames = [...]string{"Baixa", "Moderada", "Alta", "Crítica"}

func (t ThreatLevel) String() string { return threatNames[t] }

// ThreatRadius é a distância (em tiles) além da fronteira considerada na ameaça.
const ThreatRadius = 8

// ZoneThreat estima quantos infectados estão a até ThreatRadius tiles da
// fronteira da zona, soma as hordas que marcham contra ela ou a atacam e
// classifica a ameaça.
func (s *State) ZoneThreat(z *SafeZone) (float64, ThreatLevel) {
	t := s.Territory
	dist := make([]int, t.W*t.H)
	for i := range dist {
		dist[i] = -1
	}
	var queue []int
	for _, p := range t.ZoneTiles(*z) {
		i := p.Y*t.W + p.X
		dist[i] = 0
		queue = append(queue, i)
	}
	near := 0.0
	perTile := float64(CellTiles * CellTiles)
	for len(queue) > 0 {
		i := queue[0]
		queue = queue[1:]
		x, y := i%t.W, i/t.W
		if dist[i] > 0 {
			near += s.Infestation.Count[s.Infestation.Cell(x, y)] / perTile
		}
		if dist[i] == ThreatRadius {
			continue
		}
		for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
			nx, ny := x+d[0], y+d[1]
			if nx < 0 || ny < 0 || nx >= t.W || ny >= t.H {
				continue
			}
			j := ny*t.W + nx
			if dist[j] < 0 {
				dist[j] = dist[i] + 1
				queue = append(queue, j)
			}
		}
	}
	for _, h := range s.Hordes {
		if h.State != HordeForming && &s.Zones[h.Target] == z {
			near += h.Count
		}
	}
	level := ThreatLow
	switch {
	case near >= 1500:
		level = ThreatCritical
	case near >= 800:
		level = ThreatHigh
	case near >= 300:
		level = ThreatModerate
	}
	return near, level
}

// InfectedGroup é uma concentração local de infectados: a célula central e
// suas vizinhas (3×3 células).
type InfectedGroup struct {
	Center   int // célula central
	Cells    []int
	Count    float64
	District world.DistrictID
}

// MinGroupSize é o mínimo de infectados para uma área ser selecionável como grupo.
const MinGroupSize = 10

// Size descreve o tamanho do grupo.
func (g InfectedGroup) Size() string {
	switch {
	case g.Count < 60:
		return "Dispersos"
	case g.Count < 250:
		return "Concentração"
	default:
		return "Grande concentração"
	}
}

// Movement descreve o que o grupo está fazendo. Até a Etapa 4 os infectados
// só vagam dentro da própria região.
func (g InfectedGroup) Movement() string { return "Vagando" }

// InfectedGroupAt devolve o grupo de infectados em volta do tile.
func (s *State) InfectedGroupAt(tx, ty int) InfectedGroup {
	inf := s.Infestation
	c := inf.Cell(tx, ty)
	g := InfectedGroup{Center: c, District: s.City.DistrictAt(tx, ty)}
	cx, cy := c%inf.CW, c/inf.CW
	for dy := -1; dy <= 1; dy++ {
		for dx := -1; dx <= 1; dx++ {
			x, y := cx+dx, cy+dy
			if x < 0 || y < 0 || x >= inf.CW || y >= inf.CH {
				continue
			}
			i := y*inf.CW + x
			g.Cells = append(g.Cells, i)
			g.Count += inf.Count[i]
		}
	}
	return g
}

// FieldStatus explica, em uma linha, o que a unidade está fazendo em relação
// ao combate e ao avanço da zona.
func (s *State) FieldStatus(u *Unit) string {
	p := u.Tile()
	switch {
	case u.HasTarget:
		return "Em marcha"
	case u.Engaged != Neutral:
		return "Em combate com " + u.Engaged.String()
	case u.Returning:
		return "Recuando"
	case s.ZoneAt(p.X, p.Y) != nil && s.ZoneAt(p.X, p.Y).Owner == u.Faction:
		return "Defendendo a zona"
	}
	here := s.Infestation.Count[s.Infestation.Cell(p.X, p.Y)]
	switch {
	case here > ClaimClearBelow:
		return fmt.Sprintf("Combatendo ~%.0f infectados", here)
	case s.distanceToOwner(u.X, u.Y, u.Faction) > ClaimReach:
		return fmt.Sprintf("Área limpa, mas longe demais da zona (máx. %d tiles)", ClaimReach)
	case u.ClaimCooldown > 0:
		return fmt.Sprintf("Consolidando a área (%dh)", u.ClaimCooldown)
	}
	return "Avançando a zona"
}
