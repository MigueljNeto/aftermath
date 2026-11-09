package sim

import (
	"container/heap"
	"math"

	"aftermath/internal/world"
)

// Territory guarda o dono de cada tile da cidade. Neutral significa
// "nenhuma facção humana": terra de ninguém, dominada pelos infectados.
//
// Essa camada é só controle territorial. Infestação e presença militar
// ficam em camadas separadas.
type Territory struct {
	W, H    int
	Owner   []Faction // índice y*W + x
	Version int       // muda a cada alteração; a apresentação usa para saber quando redesenhar
}

func NewTerritory(w, h int) *Territory {
	return &Territory{W: w, H: h, Owner: make([]Faction, w*h)}
}

// At devolve o dono do tile (Neutral fora do mapa).
func (t *Territory) At(x, y int) Faction {
	if x < 0 || y < 0 || x >= t.W || y >= t.H {
		return Neutral
	}
	return t.Owner[y*t.W+x]
}

func (t *Territory) set(x, y int, f Faction) {
	if t.Owner[y*t.W+x] != f {
		t.Owner[y*t.W+x] = f
		t.Version++
	}
}

// Count devolve quantos tiles a facção controla.
func (t *Territory) Count(f Faction) int {
	n := 0
	for _, o := range t.Owner {
		if o == f {
			n++
		}
	}
	return n
}

// SafeZone é uma zona segura de uma facção humana: a área conectada de
// tiles da facção que contém o núcleo.
type SafeZone struct {
	ID    int
	Name  string
	Owner Faction
	Core  world.Point // tile de origem (ex.: o quartel-general)
}

// growCost é o custo de expandir uma zona para um tile: vias são baratas
// (a zona "escorre" pelas ruas), prédios caros.
func growCost(k world.TileKind) float64 {
	switch k {
	case world.Street, world.Avenue:
		return 1.0
	case world.Sidewalk:
		return 1.3
	case world.Park:
		return 1.5
	case world.Lot:
		return 1.6
	case world.Rubble:
		return 2.2
	default: // prédio
		return 2.6
	}
}

// GrowZone expande o território da facção a partir de core até somar `area`
// tiles novos, sem tomar tiles de outras facções humanas. O crescimento é
// um Dijkstra ponderado pelo tipo de tile e por um ruído suave, o que gera
// fronteiras irregulares que acompanham a malha urbana. Devolve quantos
// tiles foram tomados.
func (t *Territory) GrowZone(c *world.City, owner Faction, core world.Point, area int, seed int64) int {
	dist := make([]float64, t.W*t.H)
	for i := range dist {
		dist[i] = -1
	}
	pq := &tileQueue{}
	push := func(x, y int, d float64) {
		i := y*t.W + x
		if dist[i] >= 0 && dist[i] <= d {
			return
		}
		dist[i] = d
		heap.Push(pq, tileItem{i, d})
	}
	push(core.X, core.Y, 0)
	done := make([]bool, t.W*t.H)
	taken := 0
	for pq.Len() > 0 && taken < area {
		it := heap.Pop(pq).(tileItem)
		if done[it.idx] {
			continue
		}
		done[it.idx] = true
		x, y := it.idx%t.W, it.idx/t.W
		switch t.Owner[it.idx] {
		case owner: // já era nosso: só atravessa
		case Neutral:
			t.set(x, y, owner)
			taken++
		default:
			continue // território de outra facção bloqueia
		}
		// 8 vizinhos (diagonais custam √2): contornos arredondados, não losangos.
		for _, d := range [8][3]float64{{1, 0, 1}, {-1, 0, 1}, {0, 1, 1}, {0, -1, 1},
			{1, 1, math.Sqrt2}, {1, -1, math.Sqrt2}, {-1, 1, math.Sqrt2}, {-1, -1, math.Sqrt2}} {
			nx, ny := x+int(d[0]), y+int(d[1])
			if nx < 0 || ny < 0 || nx >= t.W || ny >= t.H || done[ny*t.W+nx] {
				continue
			}
			push(nx, ny, it.dist+d[2]*growCost(c.At(nx, ny))*organicFactor(nx, ny, seed))
		}
	}
	taken += t.fillHoles(owner)
	return taken
}

// maxHole é o maior bolsão sem dono que uma zona absorve ao crescer:
// buracos pequenos poluiriam o mapa com anéis de fronteira.
const maxHole = 24

type pocket struct {
	tiles      []int
	enclosedBy Faction // Neutral se toca a borda do mapa ou mais de um dono
}

// neutralPockets lista as regiões conectadas de tiles sem dono.
func (t *Territory) neutralPockets() []pocket {
	seen := make([]bool, len(t.Owner))
	var out []pocket
	for start, o := range t.Owner {
		if o != Neutral || seen[start] {
			continue
		}
		p := pocket{enclosedBy: Neutral}
		first, mixed := true, false
		stack := []int{start}
		seen[start] = true
		for len(stack) > 0 {
			i := stack[len(stack)-1]
			stack = stack[:len(stack)-1]
			p.tiles = append(p.tiles, i)
			x, y := i%t.W, i/t.W
			for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
				nx, ny := x+d[0], y+d[1]
				if nx < 0 || ny < 0 || nx >= t.W || ny >= t.H {
					mixed = true // toca a borda do mapa: não está cercado
					continue
				}
				j := ny*t.W + nx
				switch n := t.Owner[j]; {
				case n == Neutral:
					if !seen[j] {
						seen[j] = true
						stack = append(stack, j)
					}
				case first:
					p.enclosedBy, first = n, false
				case n != p.enclosedBy:
					mixed = true
				}
			}
		}
		if mixed {
			p.enclosedBy = Neutral
		}
		out = append(out, p)
	}
	return out
}

// fillHoles absorve os bolsões pequenos cercados apenas pela facção.
func (t *Territory) fillHoles(owner Faction) int {
	n := 0
	for _, p := range t.neutralPockets() {
		if p.enclosedBy == owner && len(p.tiles) <= maxHole {
			for _, i := range p.tiles {
				t.set(i%t.W, i/t.W, owner)
			}
			n += len(p.tiles)
		}
	}
	return n
}

// organicFactor multiplica o custo de expansão por um ruído suave em duas
// escalas (manchas grandes + recortes menores). O contraste exponencial faz
// a zona avançar muito em alguns rumos e quase nada em outros.
func organicFactor(x, y int, seed int64) float64 {
	n := 0.65*valueNoise(float64(x), float64(y), 10, seed) + 0.35*valueNoise(float64(x), float64(y), 4, seed+1)
	return math.Exp((n - 0.5) * 3.2)
}

// ZoneTiles devolve os tiles conectados (4-vizinhança) ao núcleo da zona
// que pertencem ao dono. Vazio se o núcleo foi perdido.
func (t *Territory) ZoneTiles(z SafeZone) []world.Point {
	if t.At(z.Core.X, z.Core.Y) != z.Owner {
		return nil
	}
	seen := make([]bool, t.W*t.H)
	stack := []world.Point{z.Core}
	seen[z.Core.Y*t.W+z.Core.X] = true
	var out []world.Point
	for len(stack) > 0 {
		p := stack[len(stack)-1]
		stack = stack[:len(stack)-1]
		out = append(out, p)
		for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
			nx, ny := p.X+d[0], p.Y+d[1]
			if t.At(nx, ny) == z.Owner && !seen[ny*t.W+nx] {
				seen[ny*t.W+nx] = true
				stack = append(stack, world.Point{X: nx, Y: ny})
			}
		}
	}
	return out
}

// Shares devolve, para cada bairro, a fração dos seus tiles controlada por cada facção.
func (t *Territory) Shares(c *world.City) [][NumFactions]float64 {
	counts := make([][NumFactions]int, len(c.Districts))
	totals := make([]int, len(c.Districts))
	for i, d := range c.TileDistrict {
		if d == world.NoDistrict {
			continue
		}
		counts[d][t.Owner[i]]++
		totals[d]++
	}
	out := make([][NumFactions]float64, len(c.Districts))
	for d := range out {
		for f := range out[d] {
			if totals[d] > 0 {
				out[d][f] = float64(counts[d][f]) / float64(totals[d])
			}
		}
	}
	return out
}

// tileQueue é uma fila de prioridade de tiles por distância.
type tileItem struct {
	idx  int
	dist float64
}

type tileQueue []tileItem

func (q tileQueue) Len() int { return len(q) }
func (q tileQueue) Less(i, j int) bool {
	if q[i].dist != q[j].dist {
		return q[i].dist < q[j].dist
	}
	return q[i].idx < q[j].idx // desempate estável: resultado determinístico
}
func (q tileQueue) Swap(i, j int) { q[i], q[j] = q[j], q[i] }
func (q *tileQueue) Push(x any)   { *q = append(*q, x.(tileItem)) }
func (q *tileQueue) Pop() any {
	old := *q
	it := old[len(old)-1]
	*q = old[:len(old)-1]
	return it
}
