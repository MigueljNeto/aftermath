package sim

import (
	"math"
	"testing"

	"aftermath/internal/world"
)

func TestUnitAtPicksUnitArea(t *testing.T) {
	s := NewScenario(world.Generate(1))
	u := &s.Units[0]
	if got := s.UnitAt(u.X, u.Y); got == nil || got.ID != u.ID {
		t.Fatalf("clique no centro deveria selecionar a unidade %d: %+v", u.ID, got)
	}
	r := UnitRadius(u.Soldiers)
	if got := s.UnitAt(u.X+r, u.Y); got == nil || got.ID != u.ID {
		t.Fatal("clique na borda da área deveria selecionar a unidade")
	}
	if got := s.UnitAt(u.X+r+3, u.Y); got != nil && got.ID == u.ID {
		t.Fatal("clique longe não deveria selecionar a unidade")
	}
	if s.UnitByID(u.ID) != u || s.UnitByID(-5) != nil {
		t.Fatal("UnitByID incorreto")
	}
}

func TestZoneAt(t *testing.T) {
	s := NewScenario(world.Generate(2))
	for i := range s.Zones {
		z := &s.Zones[i]
		if got := s.ZoneAt(z.Core.X, z.Core.Y); got != z {
			t.Fatalf("núcleo de %s deveria pertencer à zona", z.Name)
		}
		if d := s.ZoneDistrict(z); s.City.Districts[d].Bounds.Contains(z.Core.X, z.Core.Y) == false {
			t.Fatal("bairro da zona deveria conter o núcleo")
		}
	}
	if s.ZoneAt(s.City.W/2, 1) != nil {
		t.Fatal("tile sem dono não pertence a zona")
	}
	// O cache acompanha mudanças no território.
	z := &s.Zones[0]
	s.Territory.set(z.Core.X, z.Core.Y, Neutral)
	if s.ZoneAt(z.Core.X, z.Core.Y) != nil {
		t.Fatal("cache de zonas não foi invalidado")
	}
}

func TestZoneSummary(t *testing.T) {
	s := NewScenario(world.Generate(3))
	gov := &s.Zones[0]
	if units := s.ZoneUnits(gov); len(units) != 1 || units[0].Soldiers != 24 {
		t.Fatalf("zona do governo deveria ter a guarnição de 24: %v", units)
	}
	if pop := s.ZonePopulation(gov); pop != 180 {
		t.Fatalf("população da zona do governo: %d, esperava 180", pop)
	}
	for i := range s.Zones {
		near, lvl := s.ZoneThreat(&s.Zones[i])
		t.Logf("%s: %.0f infectados por perto, ameaça %v", s.Zones[i].Name, near, lvl)
		if near <= 0 {
			t.Fatalf("%s deveria ter infectados por perto", s.Zones[i].Name)
		}
	}
}

// Mais infectados em volta → ameaça maior.
func TestZoneThreatGrowsWithInfected(t *testing.T) {
	s := NewScenario(world.Generate(4))
	z := &s.Zones[0]
	near, lvl := s.ZoneThreat(z)
	for i := range s.Infestation.Count {
		s.Infestation.Count[i] *= 5
	}
	near2, lvl2 := s.ZoneThreat(z)
	if math.Abs(near2-5*near) > 1e-6*near2 || lvl2 < lvl || lvl2 != ThreatCritical {
		t.Fatalf("ameaça não cresceu como esperado: %.0f %v → %.0f %v", near, lvl, near2, lvl2)
	}
}

func TestInfectedGroup(t *testing.T) {
	c := world.Generate(5)
	s := NewScenario(c)
	g := s.InfectedGroupAt(c.W/2, c.H/4)
	if len(g.Cells) != 9 || g.Count <= MinGroupSize {
		t.Fatalf("grupo no centro-norte deveria ter 9 células e infectados: %+v", g)
	}
	sum := 0.0
	for _, i := range g.Cells {
		sum += s.Infestation.Count[i]
	}
	if math.Abs(sum-g.Count) > 1e-9 {
		t.Fatal("contagem do grupo deveria somar as células")
	}
	if corner := s.InfectedGroupAt(0, 0); len(corner.Cells) != 4 {
		t.Fatalf("no canto do mapa o grupo tem 4 células, obteve %d", len(corner.Cells))
	}
	if (InfectedGroup{Count: 20}).Size() != "Dispersos" || (InfectedGroup{Count: 400}).Size() != "Grande concentração" {
		t.Fatal("classificação de tamanho incorreta")
	}
}
