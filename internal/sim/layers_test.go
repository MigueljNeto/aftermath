package sim

import (
	"testing"

	"aftermath/internal/world"
)

func TestInitialInfestation(t *testing.T) {
	c := world.Generate(1)
	s := NewScenario(c)
	inf := s.Infestation
	if total := inf.Total(); total < 10000 || total > 30000 {
		t.Fatalf("total de infectados fora do esperado: %.0f", total)
	}
	// Células inteiramente dentro de zonas seguras não têm infectados.
	for i, n := range inf.Count {
		r := inf.CellRect(i)
		human := true
		for y := r.Y; y < r.Y+r.H; y++ {
			for x := r.X; x < r.X+r.W; x++ {
				if !s.Territory.At(x, y).Human() {
					human = false
				}
			}
		}
		if human && n != 0 {
			t.Fatalf("célula %d dentro de zona segura com %.1f infectados", i, n)
		}
	}
	// O hospital é o foco: mais infectado que a base militar e que a periferia.
	lvl := map[world.DistrictKind]float64{}
	for i, d := range c.Districts {
		lvl[d.Kind] = s.Districts[i].Infection
	}
	if lvl[world.Hospital] <= lvl[world.Military] || lvl[world.Hospital] <= lvl[world.Outskirts] {
		t.Fatalf("infecção por bairro incoerente: %v", lvl)
	}
	// Infecção derivada bate com a contagem.
	for i := range c.Districts {
		if s.InfectedIn(world.DistrictID(i)) <= 0 {
			t.Fatalf("bairro %d sem infectados: toda a cidade fora das zonas deveria estar infestada", i)
		}
	}
}

func TestInfestationIsDeterministic(t *testing.T) {
	a, b := NewScenario(world.Generate(6)), NewScenario(world.Generate(6))
	for i := range a.Infestation.Count {
		if a.Infestation.Count[i] != b.Infestation.Count[i] {
			t.Fatal("mesma semente gerou infestações diferentes")
		}
	}
}

func TestInitialUnits(t *testing.T) {
	c := world.Generate(2)
	s := NewScenario(c)
	if n := s.TotalSoldiers(Government); n != 24 {
		t.Fatalf("governo deveria começar com 24 soldados, tem %d", n)
	}
	if n := s.TotalSoldiers(Rebels); n != 40 {
		t.Fatalf("rebeldes deveriam começar com 40 soldados, têm %d", n)
	}
	for _, u := range s.Units {
		p := u.Tile()
		if s.Territory.At(p.X, p.Y) != u.Faction {
			t.Errorf("unidade %d (%v %v) fora da própria zona", u.ID, u.Faction, u.Kind)
		}
		if u.District != c.DistrictAt(p.X, p.Y) {
			t.Errorf("unidade %d com bairro errado", u.ID)
		}
	}
	kinds := map[UnitKind]int{}
	for _, u := range s.Units {
		if u.Faction == Rebels {
			kinds[u.Kind]++
		}
	}
	if kinds[Garrison] != 1 || kinds[Patrol] != 1 {
		t.Fatalf("rebeldes deveriam ter 1 guarnição e 1 patrulha: %v", kinds)
	}
}

// Se a guarnição sumiu, os recrutas formam uma nova no bairro.
func TestRecruitsRecreateGarrison(t *testing.T) {
	s, id, _ := setup(t)
	if err := s.Apply(Recruit{id}); err != nil {
		t.Fatal(err)
	}
	gu(s).Soldiers = 0
	s.Units = s.Units[:0] // perdeu todas as unidades
	ticks(s, RecruitHours)
	g := s.GarrisonUnit(id)
	if g == nil || g.Soldiers != RecruitBatch || g.Training > 0.01 { // já treinou 1 hora
		t.Fatalf("recrutas deveriam formar nova guarnição: %+v", g)
	}
}

func TestEmptyPatrolsAreRemovedButGarrisonsStay(t *testing.T) {
	s, _, _ := setup(t)
	for i := range s.Units {
		s.Units[i].Soldiers = 0
	}
	s.removeEmptyUnits()
	for _, u := range s.Units {
		if u.Kind != Garrison {
			t.Fatalf("unidade vazia %v deveria ter sido removida", u.Kind)
		}
	}
	if len(s.Units) != 2 {
		t.Fatalf("as 2 guarnições deveriam continuar existindo: %d unidades", len(s.Units))
	}
}
