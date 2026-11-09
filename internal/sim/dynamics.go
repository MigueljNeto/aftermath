package sim

import "aftermath/internal/world"

// humanDistances devolve a distância (em passos) de cada tile ao tile humano
// mais próximo, recalculada só quando o território muda.
func (s *State) humanDistances() []int {
	if s.humanDist == nil || s.humanV != s.Territory.Version {
		s.humanDist = humanDistance(s.Territory, s.Territory.W+s.Territory.H)
		s.humanV = s.Territory.Version
	}
	return s.humanDist
}

// cellInfo resume uma célula para a dinâmica: quantos tiles não humanos ela
// tem (0 = célula toda dentro de zonas, ninguém entra) e a menor distância
// de seus tiles até os humanos.
func (s *State) cellInfo() (room []int, dist []int) {
	inf := s.Infestation
	hd := s.humanDistances()
	room = make([]int, len(inf.Count))
	dist = make([]int, len(inf.Count))
	for i := range inf.Count {
		r := inf.CellRect(i)
		best := 1 << 30
		for y := r.Y; y < r.Y+r.H; y++ {
			for x := r.X; x < r.X+r.W; x++ {
				if !s.City.InBounds(x, y) || s.Territory.At(x, y).Human() {
					continue
				}
				room[i]++
				best = min(best, hd[y*s.City.W+x])
			}
		}
		dist[i] = best
	}
	return room, dist
}

// tickInfection move os infectados por uma hora:
//   - espalhamento: uma fração de cada célula vai para as vizinhas (o total se conserva);
//   - atração: uma fração anda para a vizinha mais próxima dos humanos, então os
//     infectados se acumulam junto às fronteiras e pressionam as zonas;
//   - crescimento: sobreviventes dispersos nos bairros sem controle são infectados aos poucos.
func (s *State) tickInfection() {
	inf := s.Infestation
	room, dist := s.cellInfo()
	next := make([]float64, len(inf.Count))
	for i, n := range inf.Count {
		if n == 0 {
			continue
		}
		if room[i] == 0 { // célula tomada por uma zona: os infectados são empurrados para fora
			if j := s.bestNeighbor(i, room, dist, false); j >= 0 {
				next[j] += n
			}
			continue
		}
		stay := n
		var nb []int
		for _, j := range s.cellNeighbors(i) {
			if room[j] > 0 {
				nb = append(nb, j)
			}
		}
		if len(nb) > 0 {
			out := n * InfectedSpread
			for _, j := range nb {
				next[j] += out / float64(len(nb))
			}
			stay -= out
		}
		if j := s.bestNeighbor(i, room, dist, true); j >= 0 && dist[i] <= AttractionRange {
			move := n * InfectedAttraction
			next[j] += move
			stay -= move
		}
		next[i] += stay
	}
	inf.Count = next
	s.infectSurvivors()
	inf.Version++
}

// cellNeighbors devolve as 4 células vizinhas existentes.
func (s *State) cellNeighbors(i int) []int {
	inf := s.Infestation
	x, y := i%inf.CW, i/inf.CW
	out := make([]int, 0, 4)
	for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
		nx, ny := x+d[0], y+d[1]
		if nx >= 0 && ny >= 0 && nx < inf.CW && ny < inf.CH {
			out = append(out, ny*inf.CW+nx)
		}
	}
	return out
}

// bestNeighbor devolve a vizinha com espaço mais próxima dos humanos (-1 se
// nenhuma). Com closer, só aceita vizinhas mais próximas que a própria célula.
func (s *State) bestNeighbor(i int, room, dist []int, closer bool) int {
	best, bestD := -1, 1<<30
	if closer {
		bestD = dist[i]
	}
	for _, j := range s.cellNeighbors(i) {
		if room[j] > 0 && dist[j] < bestD {
			best, bestD = j, dist[j]
		}
	}
	return best
}

// infectSurvivors transforma, aos poucos, os sobreviventes dispersos dos
// bairros sem controle em infectados (que surgem no centro do bairro).
func (s *State) infectSurvivors() {
	for i := range s.Districts {
		d := &s.Districts[i]
		if d.Controller != Neutral || d.Population == 0 {
			continue
		}
		key := -1000 - i
		s.lossAcc[key] += float64(d.Population) * SurvivorInfection
		for s.lossAcc[key] >= 1 && d.Population > 0 {
			s.lossAcc[key]--
			d.Population--
			c := s.City.Districts[i].Bounds.Center()
			s.Infestation.Count[s.Infestation.Cell(c.X, c.Y)]++
		}
	}
}

// removeInfectedFrom tira os infectados das células proporcionalmente aos
// tiles que acabaram de virar território humano.
func (s *State) removeInfectedFrom(claimed []world.Point, roomBefore []int) {
	inf := s.Infestation
	taken := map[int]int{}
	for _, p := range claimed {
		taken[inf.Cell(p.X, p.Y)]++
	}
	for c, n := range taken {
		if roomBefore[c] > 0 {
			inf.Count[c] *= max(0, 1-float64(n)/float64(roomBefore[c]))
		}
	}
	inf.Version++
}
