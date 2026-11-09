package sim

import (
	"testing"

	"aftermath/internal/world"
)

func TestScenarioPlayerStartsWithOneOutpost(t *testing.T) {
	c := world.Generate(1)
	s := NewScenario(c)
	if len(s.Districts) != len(c.Districts) {
		t.Fatalf("%d estados para %d bairros", len(s.Districts), len(c.Districts))
	}
	var owned []world.DistrictID
	for i, d := range s.Districts {
		if d.Controller == s.Player {
			owned = append(owned, world.DistrictID(i))
		}
	}
	if len(owned) != 1 || c.Districts[owned[0]].Kind != world.Military {
		t.Fatalf("o jogador deveria começar só com a base militar: %v", owned)
	}
	if len(s.Districts[owned[0]].Facilities) == 0 || s.Soldiers(s.Player, owned[0]) == 0 {
		t.Fatal("o posto avançado deveria ter instalações e guarnição")
	}
}

func TestScenarioValuesAreSane(t *testing.T) {
	s := NewScenario(world.Generate(2))
	factions := map[Faction]bool{}
	for i, d := range s.Districts {
		if d.Infection < 0 || d.Infection > 1 {
			t.Errorf("bairro %d: infecção %v fora de [0,1]", i, d.Infection)
		}
		if d.Population < 0 {
			t.Errorf("bairro %d: valores negativos", i)
		}
		factions[d.Controller] = true
	}
	if factions[Infected] {
		t.Error("infectados não deveriam controlar bairros")
	}
	// Infectados não são donos de território: o que não é zona segura fica sem controle.
	for _, f := range []Faction{Government, Rebels, Neutral} {
		if !factions[f] {
			t.Errorf("nenhum bairro controlado por %v", f)
		}
	}
}

// Cada cenário tem sua própria cópia das instalações.
func TestScenarioFacilitiesAreNotShared(t *testing.T) {
	c := world.Generate(3)
	a, b := NewScenario(c), NewScenario(c)
	for i := range a.Districts {
		if len(a.Districts[i].Facilities) > 0 {
			a.Districts[i].Facilities[0].Level = 99
			if b.Districts[i].Facilities[0].Level == 99 {
				t.Fatal("cenários compartilham a mesma lista de instalações")
			}
		}
	}
}

func TestFrontier(t *testing.T) {
	c := world.Generate(4)
	s := NewScenario(c)
	for i, d := range c.Districts {
		if d.Kind == world.Military && !s.IsFrontier(world.DistrictID(i)) {
			t.Fatal("a base militar deveria estar na fronteira")
		}
	}
	// Se todos forem do governo, não há fronteira.
	for i := range s.Districts {
		s.Districts[i].Controller = Government
	}
	if s.IsFrontier(0) {
		t.Fatal("sem facções vizinhas diferentes não há fronteira")
	}
}

func TestInfectionLevel(t *testing.T) {
	cases := map[float64]string{0: "Baixa", 0.2: "Moderada", 0.5: "Alta", 0.9: "Crítica"}
	for v, want := range cases {
		d := DistrictState{Infection: v}
		if got := d.InfectionLevel(); got != want {
			t.Errorf("infecção %v: %q, esperava %q", v, got, want)
		}
	}
}
