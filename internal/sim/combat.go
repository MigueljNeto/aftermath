package sim

import (
	"fmt"
	"math"
	"sort"

	"aftermath/internal/world"
)

// efficiency é a eficácia de combate de uma unidade (0..1): treino e munição.
// Só o jogador tem estoque; sem munição, luta corpo a corpo.
func (s *State) efficiency(u *Unit) float64 {
	e := (0.4 + 0.6*u.Training) * (0.85 + 0.35*u.Equipment)
	if u.Faction == s.Player && s.Stock[s.Player][Ammo] <= 0 {
		e *= NoAmmoEfficiency
	}
	return e
}

// spend tira recursos do estoque do jogador por combate ou movimento e
// registra o gasto na janela das últimas 24 h (mostrada no saldo).
func (s *State) spend(r Resource, amount float64) {
	actual := math.Min(amount, s.Stock[s.Player][r])
	s.Stock[s.Player][r] -= actual
	s.spent[s.Hour%24][r] += actual
}

// cellWeight é a fração (em tiles/16) de uma célula dentro de uma faixa.
type cellWeight struct {
	cell int
	w    float64
}

// frontWeights devolve, para cada célula, a fração dela (em tiles/16) que
// fica na faixa de FrontRange tiles fora da zona: é onde os defensores alcançam.
// Em ordem de célula: somar num map daria ordens diferentes a cada execução e,
// com ponto flutuante, resultados diferentes (a simulação deixaria de ser reproduzível).
func (s *State) frontWeights(tiles []world.Point, owner Faction) []cellWeight {
	t := s.Territory
	seen := make(map[int]bool, len(tiles))
	frontier := make([]int, 0, len(tiles))
	for _, p := range tiles {
		i := p.Y*t.W + p.X
		seen[i] = true
		frontier = append(frontier, i)
	}
	w := map[int]float64{}
	per := 1.0 / float64(CellTiles*CellTiles)
	for step := 0; step < FrontRange; step++ {
		var next []int
		for _, i := range frontier {
			x, y := i%t.W, i/t.W
			for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
				nx, ny := x+d[0], y+d[1]
				if nx < 0 || ny < 0 || nx >= t.W || ny >= t.H {
					continue
				}
				j := ny*t.W + nx
				if seen[j] || t.Owner[j] == owner {
					continue
				}
				seen[j] = true
				next = append(next, j)
				w[s.Infestation.Cell(nx, ny)] += per
			}
		}
		frontier = next
	}
	out := make([]cellWeight, 0, len(w))
	for c, v := range w {
		out = append(out, cellWeight{c, v})
	}
	sort.Slice(out, func(i, j int) bool { return out[i].cell < out[j].cell })
	return out
}

// tickZoneDefense resolve uma hora de combate em cada zona: os soldados dentro
// dela abatem os infectados da faixa de fronteira e das hordas que atacam; os
// que sobram causam baixas e, se superarem a defesa, tomam território.
func (s *State) tickZoneDefense() {
	for zi := range s.Zones {
		if !s.zoneAlive(zi) {
			continue
		}
		z := &s.Zones[zi]
		tiles := s.Territory.ZoneTiles(*z)
		front := s.frontWeights(tiles, z.Owner)

		var attackers []*Horde
		threat := 0.0
		for _, f := range front {
			threat += s.Infestation.Count[f.cell] * f.w
		}
		for i := range s.Hordes {
			if h := &s.Hordes[i]; h.State == HordeAttacking && h.Target == zi {
				attackers = append(attackers, h)
				threat += h.Count
			}
		}
		s.contagion(zi, front)
		if threat <= 0 {
			continue
		}
		units := s.ZoneUnits(z)
		force, trained, soldiers := 0.0, 0.0, 0
		for _, u := range units {
			force += float64(u.Soldiers) * s.efficiency(u)
			trained += u.Training * float64(u.Soldiers)
			soldiers += u.Soldiers
		}
		kills := math.Min(threat, force*s.killsPerSoldier(z.Owner))
		if z.Owner == s.Player && s.Stock[s.Player][Ammo] > 0 {
			s.spend(Ammo, kills*AmmoPerKill)
		}
		// Abates proporcionais à participação de cada fonte na ameaça.
		k := kills / threat
		for _, f := range front {
			s.Infestation.Count[f.cell] -= s.Infestation.Count[f.cell] * f.w * k
		}
		for _, h := range attackers {
			h.Count -= h.Count * k
		}
		s.Infestation.Version++

		left := threat - kills
		avgTrain := 0.0
		if soldiers > 0 {
			avgTrain = trained / float64(soldiers)
		}
		// Baixas só pelo excedente que a defesa não segura (os engajados estão sendo abatidos).
		fort := float64(s.FortLevel(z))
		s.applyLosses(zi, units, math.Max(0, left-force)*SoldierLossRate*(1-0.5*avgTrain)*(1-FortLossCut*fort))
		// Ruptura: a pressão restante passa de BreachRatio × a força. Sem horda, o
		// acúmulo comum de infectados na fronteira precisa de uma margem extra.
		breach := left - force*(BreachRatio+fort)
		if len(attackers) == 0 {
			breach -= AmbientBreachMargin
		}
		if breach > 0 {
			var focus *world.Point
			if len(attackers) > 0 {
				focus = &world.Point{X: int(attackers[0].X), Y: int(attackers[0].Y)}
			}
			s.lossAcc[-500-zi] += breach / BreachPerTile
			if n := int(s.lossAcc[-500-zi]); n > 0 {
				s.lossAcc[-500-zi] -= float64(n)
				s.erode(zi, n, focus)
			}
		}
	}
}

// applyLosses mata soldados das unidades (os mais numerosos primeiro),
// acumulando frações entre horas. key identifica a fonte das baixas.
// Soldados do jogador com medicamentos no estoque têm atendimento: parte
// das baixas vira feridos recuperados, ao custo de remédios.
func (s *State) applyLosses(key int, units []*Unit, expected float64) {
	s.lossAcc[key] += expected
	for s.lossAcc[key] >= 1 {
		sort.SliceStable(units, func(i, j int) bool {
			if units[i].Soldiers != units[j].Soldiers {
				return units[i].Soldiers > units[j].Soldiers
			}
			return units[i].ID < units[j].ID
		})
		if len(units) == 0 || units[0].Soldiers == 0 {
			s.lossAcc[key] = 0 // ninguém para morrer: a pressão vai para o território
			return
		}
		s.lossAcc[key]--
		if units[0].Faction == s.Player && s.Stock[s.Player][Medicine] >= MedicinePerSoldier {
			s.medSave += s.medicalSave()
			if s.medSave >= 1 {
				s.medSave--
				s.spend(Medicine, MedicinePerSoldier)
				continue // ferido, mas salvo
			}
		}
		units[0].Soldiers--
	}
}

// contagion: os infectados em volta da zona (a mesma área de ameaça do painel,
// incluindo hordas) contaminam sobreviventes do jogador, por quem sai em busca
// de recursos e pelos refugiados que chegam. O abrigo reduz a taxa; cada caso é
// tratado com medicamentos ou, sem eles, o sobrevivente morre e vira infectado
// na célula da frente mais infestada.
func (s *State) contagion(zi int, front []cellWeight) {
	z := &s.Zones[zi]
	if z.Owner != s.Player {
		return // rebeldes: atendimento abstraído
	}
	d := s.District(s.ZoneDistrict(z))
	if d == nil || d.Population == 0 {
		return
	}
	prot := 0.0
	if sh := d.Facility(Shelter); sh != nil {
		prot = ShelterProtection(sh.Level)
	}
	key := 5_000_000 + zi
	near, _ := s.ZoneThreat(z)
	s.lossAcc[key] += near * s.contagionRate() * (1 - prot)
	untreated := 0
	for s.lossAcc[key] >= 1 && d.Population > 0 {
		s.lossAcc[key]--
		if s.Stock[s.Player][Medicine] >= MedicinePerCase {
			s.spend(Medicine, MedicinePerCase)
			continue
		}
		d.Population--
		untreated++
		if len(front) > 0 {
			worst := front[0]
			for _, f := range front {
				if s.Infestation.Count[f.cell]*f.w > s.Infestation.Count[worst.cell]*worst.w {
					worst = f
				}
			}
			s.Infestation.Count[worst.cell]++
		}
	}
	if untreated > 0 && s.Hour-s.lastContagion >= 24 {
		s.lastContagion = s.Hour
		s.event(true, fmt.Sprintf("Sem medicamentos: sobreviventes contaminados em %s estão morrendo.", z.Name))
	}
}

// ContagionPerDay estima os casos de contágio por dia na zona com a ameaça atual.
func (s *State) ContagionPerDay(z *SafeZone) float64 {
	d := s.District(s.ZoneDistrict(z))
	if d == nil {
		return 0
	}
	prot := 0.0
	if sh := d.Facility(Shelter); sh != nil {
		prot = ShelterProtection(sh.Level)
	}
	near, _ := s.ZoneThreat(z)
	return near * s.contagionRate() * (1 - prot) * 24
}

// erode tira n tiles da borda da zona: os mais próximos do foco do ataque
// (horda) ou, sem foco, os vizinhos das células mais infestadas. Leva junto
// parte da população. Se a zona ficar pequena demais, cai inteira.
func (s *State) erode(zi int, n int, focus *world.Point) {
	z := &s.Zones[zi]
	t := s.Territory
	tiles := t.ZoneTiles(*z)
	before := len(tiles)
	type cand struct {
		p     world.Point
		score float64
	}
	var border []cand
	for _, p := range tiles {
		if p == z.Core {
			continue
		}
		edge := false
		for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
			if t.At(p.X+d[0], p.Y+d[1]) != z.Owner {
				edge = true
			}
		}
		if !edge {
			continue
		}
		score := s.Infestation.Count[s.Infestation.Cell(p.X, p.Y)]
		if focus != nil {
			score = -math.Hypot(float64(p.X-focus.X), float64(p.Y-focus.Y))
		}
		border = append(border, cand{p, score})
	}
	sort.Slice(border, func(i, j int) bool {
		if border[i].score != border[j].score {
			return border[i].score > border[j].score
		}
		return border[i].p.Y*t.W+border[i].p.X < border[j].p.Y*t.W+border[j].p.X
	})
	lost := 0
	for _, c := range border {
		if lost == n {
			break
		}
		t.set(c.p.X, c.p.Y, Neutral)
		lost++
	}
	if before-lost <= 10 {
		s.loseZone(zi)
		return
	}
	s.pruneDisconnected(z.Owner)
	after := len(t.ZoneTiles(*z))
	// População perdida na mesma proporção do território.
	if d := s.District(s.ZoneDistrict(z)); d != nil && before > 0 {
		key := -700 - zi
		s.lossAcc[key] += float64(d.Population) * float64(before-after) / float64(before)
		dead := int(s.lossAcc[key])
		s.lossAcc[key] -= float64(dead)
		d.Population = max(0, d.Population-dead)
	}
	s.refreshControl()
	if s.Hour-s.lastBreach(zi) >= 12 {
		s.lossAcc[-900-zi] = float64(s.Hour)
		s.event(z.Owner == s.Player, fmt.Sprintf("A defesa de %s foi rompida: território perdido.", z.Name))
	}
}

func (s *State) lastBreach(zi int) int64 {
	if v, ok := s.lossAcc[-900-zi]; ok {
		return int64(v)
	}
	return -1 << 40
}

// loseZone entrega a zona inteira aos infectados.
func (s *State) loseZone(zi int) {
	z := &s.Zones[zi]
	for _, p := range s.Territory.ZoneTiles(*z) {
		s.Territory.set(p.X, p.Y, Neutral)
	}
	s.Territory.set(z.Core.X, z.Core.Y, Neutral)
	s.pruneDisconnected(z.Owner)
	s.refreshControl()
	s.event(true, fmt.Sprintf("%s caiu para os infectados.", z.Name))
	if z.Owner == s.Player {
		alive := false
		for i := range s.Zones {
			if s.Zones[i].Owner == s.Player && s.zoneAlive(i) {
				alive = true
			}
		}
		if !alive && !s.Lost {
			s.Lost = true
			s.event(true, "Derrota: o governo perdeu todas as zonas seguras.")
		}
	}
}

// pruneDisconnected devolve a ninguém os tiles da facção que não estão
// ligados ao núcleo de nenhuma zona dela.
func (s *State) pruneDisconnected(f Faction) {
	t := s.Territory
	keep := make([]bool, len(t.Owner))
	for _, z := range s.Zones {
		if z.Owner == f {
			for _, p := range t.ZoneTiles(z) {
				keep[p.Y*t.W+p.X] = true
			}
		}
	}
	for i, o := range t.Owner {
		if o == f && !keep[i] {
			t.set(i%t.W, i/t.W, Neutral)
		}
	}
}

// tickFieldCombat: unidades fora das próprias zonas enfrentam os infectados
// da célula onde estão (4×4 tiles). Parado numa célula limpa e perto do
// próprio território, o grupo a reivindica: a zona cresce organicamente até ele.
func (s *State) tickFieldCombat() {
	for i := range s.Units {
		u := &s.Units[i]
		if u.Soldiers == 0 {
			continue
		}
		if u.ClaimCooldown > 0 {
			u.ClaimCooldown--
		}
		p := u.Tile()
		if z := s.ZoneAt(p.X, p.Y); z != nil && z.Owner == u.Faction {
			if u.State == Fighting {
				u.State = Stationed
			}
			continue // dentro da zona, a defesa da zona cuida
		}
		cell := s.Infestation.Cell(p.X, p.Y)
		here := s.Infestation.Count[cell]
		if here > ClaimClearBelow {
			force := float64(u.Soldiers) * s.efficiency(u)
			kills := math.Min(here, force*s.killsPerSoldier(u.Faction))
			if u.Faction == s.Player && s.Stock[s.Player][Ammo] > 0 {
				s.spend(Ammo, kills*AmmoPerKill)
			}
			s.Infestation.Count[cell] -= kills
			s.Infestation.Version++
			s.applyLosses(1_000_000+u.ID, []*Unit{u}, math.Max(0, here-kills-force)*FieldLossRate*(1-0.5*u.Training))
			if u.State != Moving {
				u.State = Fighting
			}
			continue
		}
		if u.State == Fighting {
			u.State = Stationed
		}
		if u.State == Stationed && u.ClaimCooldown == 0 && s.distanceToOwner(u.X, u.Y, u.Faction) <= ClaimReach {
			s.claim(u)
		}
	}
}

// claim faz o território da facção crescer a partir da posição da unidade.
func (s *State) claim(u *Unit) {
	u.ClaimCooldown = ClaimCooldownH
	room, _ := s.cellInfo()
	before := append([]Faction(nil), s.Territory.Owner...)
	p := u.Tile()
	// A mancha cresce a partir da unidade e precisa encostar no território
	// existente (senão seria uma ilha, descartada): área ≈ π·(distância+1)².
	dist := s.distanceToOwner(u.X, u.Y, u.Faction)
	area := max(ClaimArea, int(math.Pi*(dist+1)*(dist+1)))
	s.Territory.GrowZone(s.City, u.Faction, p, area, s.City.Seed+int64(s.Hour))
	s.pruneDisconnected(u.Faction)
	var claimed []world.Point
	for i, o := range s.Territory.Owner {
		if o == u.Faction && before[i] != u.Faction {
			claimed = append(claimed, world.Point{X: i % s.Territory.W, Y: i / s.Territory.W})
		}
	}
	if len(claimed) == 0 {
		return
	}
	s.removeInfectedFrom(claimed, room)
	s.refreshControl()
	if u.Faction == s.Player {
		where := "a cidade"
		if d := s.City.District(u.District); d != nil {
			where = d.Name
		}
		s.event(false, fmt.Sprintf("Área limpa: a zona segura avança em %s (+%d tiles).", where, len(claimed)))
	}
}

// killsPerSoldier: abates por soldado por hora contra infectados (pesquisa de munição).
func (s *State) killsPerSoldier(f Faction) float64 {
	if f == s.Player && s.Researched(ResHollowPoint) {
		return KillsPerSoldier * 1.25
	}
	return KillsPerSoldier
}

// medicalSave: fração das baixas salva pelo atendimento (pesquisa de tratamento de campo).
func (s *State) medicalSave() float64 {
	if s.Researched(ResFieldCare) {
		return 0.55
	}
	return MedicalSave
}

// contagionRate: taxa de contágio (pesquisa da vacina).
func (s *State) contagionRate() float64 {
	if s.Researched(ResVaccine) {
		return ContagionRate * 0.6
	}
	return ContagionRate
}
