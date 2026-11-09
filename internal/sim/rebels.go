package sim

import "aftermath/internal/world"

// tickRebels é o comportamento automático dos rebeldes: recrutam um soldado
// por dia enquanto houver população e, a cada RebelExpandEvery horas, se a
// ameaça em volta estiver sob controle e houver soldados suficientes para o
// território maior, expandem o reduto (limpando os infectados da área
// tomada). Não têm estoque: a munição é abstraída. Incursões: warfare.go.
func (s *State) tickRebels() {
	for zi := range s.Zones {
		z := &s.Zones[zi]
		if z.Owner != Rebels || !s.zoneAlive(zi) {
			continue
		}
		d := s.ZoneDistrict(z)
		if s.Hour%24 == 0 && s.Districts[d].Population > 100 {
			g := s.ensureGarrisonOf(Rebels, d, z.Core)
			g.Soldiers += RebelRecruitPerDay
			s.Districts[d].Population -= RebelRecruitPerDay
		}
		if s.Hour%RebelExpandEvery != 0 {
			continue
		}
		// Só expandem com a ameaça sob controle e soldados para guarnecer o
		// território maior (1 para cada RebelTilesPerSoldier tiles).
		_, lvl := s.ZoneThreat(z)
		need := (s.Territory.Count(Rebels) + RebelExpandArea) / RebelTilesPerSoldier
		if lvl > ThreatModerate || s.TotalSoldiers(Rebels) < max(20, need) {
			continue
		}
		room, _ := s.cellInfo()
		before := append([]Faction(nil), s.Territory.Owner...)
		s.Territory.GrowZone(s.City, Rebels, z.Core, RebelExpandArea, s.City.Seed+s.Hour)
		var claimed []world.Point
		for i, o := range s.Territory.Owner {
			if o == Rebels && before[i] != Rebels {
				claimed = append(claimed, world.Point{X: i % s.Territory.W, Y: i / s.Territory.W})
			}
		}
		if len(claimed) > 0 {
			s.removeInfectedFrom(claimed, room)
			s.refreshControl()
		}
	}
}

// ensureGarrisonOf devolve a guarnição da facção no bairro, criando-a no ponto dado.
func (s *State) ensureGarrisonOf(f Faction, id world.DistrictID, at world.Point) *Unit {
	for i := range s.Units {
		if u := &s.Units[i]; u.Kind == Garrison && u.Faction == f && u.District == id {
			return u
		}
	}
	return s.addUnit(f, Garrison, 0, 0, at)
}
