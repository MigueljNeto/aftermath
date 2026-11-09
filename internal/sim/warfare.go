package sim

import (
	"fmt"
	"math"
	"sort"

	"aftermath/internal/world"
)

// Hostile informa se duas facções humanas estão em guerra. Por enquanto o
// governo e os rebeldes estão sempre em conflito.
func Hostile(a, b Faction) bool { return a.Human() && b.Human() && a != b }

// inOwnZone informa se a unidade está dentro de uma zona da própria facção.
func (s *State) inOwnZone(u *Unit) bool {
	p := u.Tile()
	z := s.ZoneAt(p.X, p.Y)
	return z != nil && z.Owner == u.Faction
}

// tickWarfare resolve uma hora de combate entre humanos:
//  1. unidades hostis próximas trocam baixas (quem está na própria zona sofre menos);
//  2. unidades hostis junto a uma zona enfrentam os defensores dela e, se forem bem
//     mais fortes, tomam tiles da borda (o atacante pode depois reivindicá-los).
//
// Tudo em ordem fixa (por ID) para manter a simulação reproduzível.
func (s *State) tickWarfare() {
	for i := range s.Units {
		s.Units[i].Engaged = Neutral
	}
	idx := make([]int, len(s.Units))
	for i := range idx {
		idx[i] = i
	}
	sort.Slice(idx, func(a, b int) bool { return s.Units[idx[a]].ID < s.Units[idx[b]].ID })

	// 1. Unidade contra unidade. Danos calculados antes de aplicar (simultâneos).
	damage := make([]float64, len(s.Units))
	for ai, a := range idx {
		for _, b := range idx[ai+1:] {
			ua, ub := &s.Units[a], &s.Units[b]
			if ua.Soldiers == 0 || ub.Soldiers == 0 || !Hostile(ua.Faction, ub.Faction) {
				continue
			}
			reach := UnitRadius(ua.Soldiers) + UnitRadius(ub.Soldiers) + EngageRange
			if math.Hypot(ua.X-ub.X, ua.Y-ub.Y) > reach {
				continue
			}
			ua.Engaged, ub.Engaged = ub.Faction, ua.Faction
			damage[a] += s.humanForce(ub) * HumanKillRate * s.fortified(ua)
			damage[b] += s.humanForce(ua) * HumanKillRate * s.fortified(ub)
		}
	}
	for _, i := range idx {
		if damage[i] > 0 {
			u := &s.Units[i]
			s.applyLosses(2_000_000+u.ID, []*Unit{u}, damage[i])
			s.fightAmmo(u)
		}
	}

	// 2. Unidades hostis contra zonas.
	for zi := range s.Zones {
		if !s.zoneAlive(zi) {
			continue
		}
		z := &s.Zones[zi]
		var attackers []*Unit
		attack := 0.0
		for _, i := range idx {
			u := &s.Units[i]
			if u.Soldiers > 0 && Hostile(u.Faction, z.Owner) && !s.inOwnZone(u) &&
				s.distanceToOwner(u.X, u.Y, z.Owner) <= FrontRange+UnitRadius(u.Soldiers) {
				attackers = append(attackers, u)
				attack += s.humanForce(u)
			}
		}
		if len(attackers) == 0 {
			continue
		}
		defenders := s.ZoneUnits(z)
		defense := 0.0
		for _, d := range defenders {
			defense += s.humanForce(d)
			d.Engaged = attackers[0].Faction
			s.fightAmmo(d)
		}
		for _, a := range attackers {
			a.Engaged = z.Owner
			// O dano da defesa se divide entre os atacantes pela força de cada um.
			share := s.humanForce(a) / attack
			s.applyLosses(2_000_000+a.ID, []*Unit{a}, defense*HumanKillRate*share)
			s.fightAmmo(a)
		}
		s.applyLosses(3_000_000+zi, defenders, attack*HumanKillRate*FortifiedDamage*(1-FortHumanCut*float64(s.FortLevel(z))))

		if excess := attack - defense*CaptureRatio; excess > 0 {
			key := 4_000_000 + zi
			s.lossAcc[key] += excess / CapturePerForce
			if n := int(s.lossAcc[key]); n > 0 {
				s.lossAcc[key] -= float64(n)
				s.capture(zi, n, attackers[0])
			}
		}
	}
}

// humanForce é a força de combate de uma unidade contra humanos.
func (s *State) humanForce(u *Unit) float64 { return float64(u.Soldiers) * s.efficiency(u) }

// fortified devolve o multiplicador de dano sofrido: menor dentro da própria zona.
func (s *State) fortified(u *Unit) float64 {
	p := u.Tile()
	if z := s.ZoneAt(p.X, p.Y); z != nil && z.Owner == u.Faction {
		return FortifiedDamage * (1 - FortHumanCut*float64(s.FortLevel(z)))
	}
	return 1
}

// fightAmmo gasta a munição de uma hora de combate de uma unidade do jogador.
func (s *State) fightAmmo(u *Unit) {
	if u.Faction == s.Player && u.Soldiers > 0 {
		s.spend(Ammo, AmmoPerFightHour*float64(u.Soldiers))
	}
}

// capture tira n tiles da zona perto do atacante. Se o alvo for o jogador e
// o atacante for rebelde, a ruptura também saqueia o estoque.
func (s *State) capture(zi, n int, by *Unit) {
	z := &s.Zones[zi]
	focus := by.Tile()
	before := len(s.Territory.ZoneTiles(*z))
	s.erode(zi, n, &focus)
	if !s.zoneAlive(zi) || before == len(s.Territory.ZoneTiles(*z)) {
		return
	}
	if z.Owner == s.Player {
		var stolen []string
		for _, r := range []Resource{Food, Ammo} {
			take := math.Min(LootMax, s.Stock[s.Player][r]*LootFraction)
			if take >= 1 {
				s.Stock[s.Player][r] -= take
				s.spent[s.Hour%24][r] += take
				stolen = append(stolen, fmt.Sprintf("%.0f de %s", take, lower(r.String())))
			}
		}
		if len(stolen) > 0 && s.Hour-s.lastLoot >= 12 {
			s.lastLoot = s.Hour
			s.event(true, fmt.Sprintf("%s saquearam %s: %s.", by.Faction, z.Name, joinPT(stolen)))
		}
	} else if by.Faction == s.Player && s.Hour-s.lastCapture >= 12 {
		s.lastCapture = s.Hour
		s.event(false, fmt.Sprintf("Suas tropas romperam a defesa de %s.", z.Name))
	}
}

// HostilesNear soma os soldados hostis a até ThreatRadius tiles da zona.
func (s *State) HostilesNear(z *SafeZone) int {
	n := 0
	for i := range s.Units {
		u := &s.Units[i]
		if Hostile(u.Faction, z.Owner) && s.distanceToOwnerFar(u.X, u.Y, z.Owner, ThreatRadius) <= ThreatRadius {
			n += u.Soldiers
		}
	}
	return n
}

// distanceToOwnerFar é como distanceToOwner, mas com raio de busca configurável.
func (s *State) distanceToOwnerFar(x, y float64, f Faction, r int) float64 {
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

// tickRaids é a estratégia ofensiva dos rebeldes, avaliada uma vez por dia:
// a partir de RebelRaidFromDay, se estiverem bem mais fortes que a defesa da
// zona do governo mais próxima, mandam um grupo de incursão até a fronteira.
// Grupos com metade das baixas recuam e, em casa, voltam para a guarnição.
func (s *State) tickRaids() {
	for i := range s.Units {
		u := &s.Units[i]
		if !u.Raid {
			continue
		}
		u.RaidHours++
		if !u.Returning && (u.Soldiers*2 < u.RaidStart || u.RaidHours >= RebelRaidHours) {
			s.sendHome(u)
		}
		// Sem inimigo à frente (a fronteira recuou), marcha de novo até ela.
		if !u.Returning && !u.HasTarget && u.Engaged == Neutral {
			for zi := range s.Zones {
				if z := &s.Zones[zi]; Hostile(z.Owner, u.Faction) && s.zoneAlive(zi) {
					dest := s.borderPointToward(z, u.X, u.Y)
					u.HasTarget, u.TargetX, u.TargetY, u.State = true, float64(dest.X)+0.5, float64(dest.Y)+0.5, Moving
					break
				}
			}
		}
		if u.Returning && !u.HasTarget {
			if g := s.homeGarrison(u); g != nil && g != u {
				total := g.Soldiers + u.Soldiers
				g.Training = (g.Training*float64(g.Soldiers) + u.Training*float64(u.Soldiers)) / float64(total)
				g.Equipment = (g.Equipment*float64(g.Soldiers) + u.Equipment*float64(u.Soldiers)) / float64(total)
				g.Soldiers, u.Soldiers = total, 0
			}
		}
	}
	day := int(s.Hour / 24)
	if s.Hour%24 != 12 || day < RebelRaidFromDay {
		return
	}
	for i := range s.Units {
		if s.Units[i].Raid && s.Units[i].Soldiers > 0 {
			return // uma incursão de cada vez
		}
	}
	var home *SafeZone
	for zi := range s.Zones {
		if s.Zones[zi].Owner == Rebels && s.zoneAlive(zi) {
			home = &s.Zones[zi]
		}
	}
	if home == nil {
		return
	}
	target := -1
	for zi := range s.Zones {
		if s.Zones[zi].Owner == Government && s.zoneAlive(zi) {
			target = zi
		}
	}
	if target < 0 {
		return
	}
	g := s.homeGarrisonAt(Rebels, home)
	if g == nil {
		return
	}
	defense := 0.0
	for _, d := range s.ZoneUnits(&s.Zones[target]) {
		defense += s.humanForce(d)
	}
	party := int(float64(s.TotalSoldiers(Rebels)) * RebelRaidShare)
	if party < RebelRaidMin || party >= g.Soldiers || float64(party)*s.efficiency(g) < defense*RebelRaidRatio {
		return
	}
	g.Soldiers -= party
	training, at := g.Training, g.Tile()
	equip := g.Equipment
	r := s.addUnit(Rebels, Patrol, party, training, at)
	r.Equipment = equip
	r.Raid, r.RaidStart = true, party
	dest := s.borderPointToward(&s.Zones[target], float64(at.X), float64(at.Y))
	r.HasTarget, r.TargetX, r.TargetY, r.State = true, float64(dest.X)+0.5, float64(dest.Y)+0.5, Moving
	s.event(true, fmt.Sprintf("Rebeldes partem em incursão contra %s com %d soldados!", s.Zones[target].Name, party))
}

// sendHome manda uma unidade de incursão de volta ao núcleo da sua zona.
func (s *State) sendHome(u *Unit) {
	u.Returning = true
	for _, z := range s.Zones {
		if z.Owner == u.Faction {
			u.HasTarget, u.TargetX, u.TargetY, u.State = true, float64(z.Core.X)+0.5, float64(z.Core.Y)+0.5, Moving
			if u.Faction != s.Player {
				s.event(false, fmt.Sprintf("A incursão dos %s recua com %d soldados.", lower(u.Faction.String()), u.Soldiers))
			}
			return
		}
	}
}

// homeGarrison devolve a guarnição da facção da unidade no bairro onde ela está.
func (s *State) homeGarrison(u *Unit) *Unit {
	for i := range s.Units {
		g := &s.Units[i]
		if g.Kind == Garrison && g.Faction == u.Faction && g.District == u.District {
			return g
		}
	}
	return nil
}

func (s *State) homeGarrisonAt(f Faction, z *SafeZone) *Unit {
	d := s.City.DistrictAt(z.Core.X, z.Core.Y)
	for i := range s.Units {
		g := &s.Units[i]
		if g.Kind == Garrison && g.Faction == f && g.District == d {
			return g
		}
	}
	return nil
}

// borderPointToward devolve um tile sem dono logo fora da zona, do lado
// mais próximo de (x, y): é para onde uma incursão marcha.
func (s *State) borderPointToward(z *SafeZone, x, y float64) world.Point {
	best, bestD := z.Core, math.Inf(1)
	for _, p := range s.Territory.ZoneTiles(*z) {
		for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
			q := world.Point{X: p.X + d[0]*2, Y: p.Y + d[1]*2}
			if !s.City.InBounds(q.X, q.Y) || s.Territory.At(q.X, q.Y) == z.Owner {
				continue
			}
			if dist := math.Hypot(float64(q.X)-x, float64(q.Y)-y); dist < bestD {
				best, bestD = q, dist
			}
		}
	}
	return best
}

func lower(s string) string {
	r := []rune(s)
	for i, c := range r {
		if c >= 'A' && c <= 'Z' {
			r[i] = c + 32
		}
	}
	return string(r)
}

// joinPT junta itens com vírgulas e "e" ("a, b e c").
func joinPT(items []string) string {
	switch len(items) {
	case 0:
		return ""
	case 1:
		return items[0]
	}
	out := items[0]
	for _, it := range items[1 : len(items)-1] {
		out += ", " + it
	}
	return out + " e " + items[len(items)-1]
}
