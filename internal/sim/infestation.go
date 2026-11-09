package sim

import (
	"math"

	"aftermath/internal/world"
)

// CellTiles é o lado de uma célula de infestação, em tiles.
const CellTiles = 4

// MaxInfectedPerTile é a densidade de referência (infecção 100%).
const MaxInfectedPerTile = 4.0

// Infestation é a camada de infectados: uma contagem por célula de
// CellTiles×CellTiles tiles. A simulação é coletiva (não há infectados
// individuais); a apresentação desenha pontos proporcionais à contagem.
type Infestation struct {
	CW, CH  int
	Count   []float64 // infectados por célula
	Version int       // muda quando as contagens mudam
}

// Cell devolve o índice da célula que contém o tile.
func (inf *Infestation) Cell(tx, ty int) int {
	return (ty/CellTiles)*inf.CW + tx/CellTiles
}

// CellRect devolve o retângulo de tiles coberto pela célula.
func (inf *Infestation) CellRect(i int) world.Rect {
	return world.Rect{X: (i % inf.CW) * CellTiles, Y: (i / inf.CW) * CellTiles, W: CellTiles, H: CellTiles}
}

// Total soma todos os infectados.
func (inf *Infestation) Total() float64 {
	t := 0.0
	for _, c := range inf.Count {
		t += c
	}
	return t
}

// newInfestation distribui os infectados iniciais: densidade proporcional à
// infecção do bairro, variando com um ruído suave, mais forte em volta do
// hospital, zero dentro das zonas seguras e rarefeita junto às fronteiras
// (os humanos limparam os arredores).
func newInfestation(c *world.City, t *Territory, base []float64, seed int64) *Infestation {
	inf := &Infestation{CW: (c.W + CellTiles - 1) / CellTiles, CH: (c.H + CellTiles - 1) / CellTiles}
	inf.Count = make([]float64, inf.CW*inf.CH)
	near := humanDistance(t, 4)
	var hospital world.Point
	for _, b := range c.Buildings {
		if b.Style == world.StyleHospital {
			hospital = b.Center()
		}
	}
	for y := 0; y < c.H; y++ {
		for x := 0; x < c.W; x++ {
			if t.At(x, y).Human() {
				continue
			}
			level := avenueLevel
			if d := c.DistrictAt(x, y); d != world.NoDistrict {
				level = base[d]
			}
			density := level * MaxInfectedPerTile * (0.35 + 1.3*valueNoise(float64(x), float64(y), 6, seed))
			if c.At(x, y) == world.Building {
				density *= 1.15
			}
			if dist := near[y*c.W+x]; dist <= 4 {
				density *= 0.15 + 0.2*float64(dist) // arredores das zonas: rarefeitos
			}
			if h := math.Hypot(float64(x-hospital.X), float64(y-hospital.Y)); h < 10 {
				density *= 1 + (10-h)/10*1.5 // foco do surto
			}
			inf.Count[inf.Cell(x, y)] += density
		}
	}
	return inf
}

// avenueLevel é a infecção usada nas avenidas (que não pertencem a bairros).
const avenueLevel = 0.4

// humanDistance devolve, para cada tile, a distância (em passos, até limit+1)
// ao tile humano mais próximo.
func humanDistance(t *Territory, limit int) []int {
	dist := make([]int, t.W*t.H)
	var queue []int
	for i, o := range t.Owner {
		if o.Human() {
			queue = append(queue, i)
		} else {
			dist[i] = limit + 1
		}
	}
	for len(queue) > 0 {
		i := queue[0]
		queue = queue[1:]
		if dist[i] >= limit {
			continue
		}
		x, y := i%t.W, i/t.W
		for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
			nx, ny := x+d[0], y+d[1]
			if nx < 0 || ny < 0 || nx >= t.W || ny >= t.H {
				continue
			}
			j := ny*t.W + nx
			if dist[j] > dist[i]+1 {
				dist[j] = dist[i] + 1
				queue = append(queue, j)
			}
		}
	}
	return dist
}

// InfectedIn estima os infectados no bairro (células atribuídas pelo tile central).
func (s *State) InfectedIn(id world.DistrictID) float64 {
	total := 0.0
	for i, n := range s.Infestation.Count {
		r := s.Infestation.CellRect(i)
		if s.City.DistrictAt(r.X+CellTiles/2, r.Y+CellTiles/2) == id {
			total += n
		}
	}
	return total
}

// refreshInfection recalcula o nível de infecção de cada bairro a partir
// da contagem de infectados.
func (s *State) refreshInfection() {
	tiles := districtTileCounts(s.City)
	for i := range s.Districts {
		lvl := s.InfectedIn(world.DistrictID(i)) / (float64(tiles[i]) * MaxInfectedPerTile)
		s.Districts[i].Infection = math.Min(1, lvl)
	}
}
