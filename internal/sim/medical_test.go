package sim

import (
	"strings"
	"testing"

	"aftermath/internal/world"
)

// contagionWorld: zona do governo sob pressão constante na fronteira, sem
// soldados (para os abates não reduzirem a pressão) e sem rebeldes por perto.
func contagionWorld(t *testing.T, medicine float64, shelterLevel int) (*State, *DistrictState) {
	t.Helper()
	s := NewScenario(world.Generate(1))
	z := govZone(s)
	d := s.District(s.ZoneDistrict(z))
	d.Facility(Shelter).Level = shelterLevel
	s.Stock[s.Player][Medicine] = medicine
	for i := range s.Units {
		if s.Units[i].Faction == Government {
			s.Units[i].Soldiers = 0
		}
	}
	return s, d
}

// pressure mantém a frente da zona com a mesma quantidade de infectados por N horas.
func pressure(s *State, hours int, perCell float64) {
	z := govZone(s)
	front := s.frontWeights(s.Territory.ZoneTiles(*z), z.Owner)
	for h := 0; h < hours; h++ {
		for _, f := range front {
			s.Infestation.Count[f.cell] = perCell
		}
		s.Hour++
		s.contagion(0, front)
	}
}

func TestContagionTreatedWithMedicine(t *testing.T) {
	s, d := contagionWorld(t, 200, 1)
	pop := d.Population
	pressure(s, 48, 40)
	if d.Population != pop {
		t.Fatalf("com medicamentos ninguém deveria morrer de contágio: %d → %d", pop, d.Population)
	}
	if s.Stock[s.Player][Medicine] >= 200 {
		t.Fatal("tratar os casos deveria gastar medicamentos")
	}
}

func TestContagionKillsWithoutMedicine(t *testing.T) {
	s, d := contagionWorld(t, 0, 1)
	pop := d.Population
	total := s.Infestation.Total()
	pressure(s, 48, 40)
	if d.Population >= pop {
		t.Fatal("sem medicamentos o contágio deveria matar sobreviventes")
	}
	if s.Infestation.Total() <= total {
		t.Fatal("os mortos pelo contágio deveriam virar infectados")
	}
	found := false
	for _, e := range s.Events {
		if strings.Contains(e.Text, "Sem medicamentos") {
			found = true
		}
	}
	if !found {
		t.Fatal("contágio sem tratamento deveria gerar aviso")
	}
}

// A proteção do abrigo reduz o contágio na proporção anunciada na interface.
func TestShelterProtectionReducesContagion(t *testing.T) {
	low, dl := contagionWorld(t, 0, 1)
	high, dh := contagionWorld(t, 0, 5)
	popL, popH := dl.Population, dh.Population
	pressure(low, 96, 40)
	pressure(high, 96, 40)
	lostL, lostH := popL-dl.Population, popH-dh.Population
	if lostH >= lostL {
		t.Fatalf("abrigo nível 5 deveria proteger mais: perdas %d (nv1) vs %d (nv5)", lostL, lostH)
	}
	ratio := float64(lostH) / float64(lostL)
	want := (1 - ShelterProtection(5)) / (1 - ShelterProtection(1))
	if ratio < want-0.15 || ratio > want+0.15 {
		t.Fatalf("redução %.2f, esperava ~%.2f", ratio, want)
	}
	if low.ContagionPerDay(govZone(low)) <= high.ContagionPerDay(govZone(high)) {
		t.Fatal("a estimativa diária deveria refletir a proteção")
	}
}

func TestNoContagionWithoutPressure(t *testing.T) {
	s, d := contagionWorld(t, 0, 1)
	calmWorld(s) // nenhum infectado em volta
	d.Population = 180
	pressure(s, 48, 0)
	if d.Population != 180 {
		t.Fatal("sem infectados em volta da zona não há contágio")
	}
}

// Atendimento médico salva parte dos soldados, gastando medicamentos.
func TestMedicalCareSavesSoldiers(t *testing.T) {
	run := func(medicine float64) (int, float64) {
		s := NewScenario(world.Generate(1))
		s.Stock[s.Player][Medicine] = medicine
		g := s.GarrisonUnit(s.ZoneDistrict(govZone(s)))
		g.Soldiers = 100
		s.applyLosses(42, []*Unit{g}, 40)
		return 100 - g.Soldiers, s.Stock[s.Player][Medicine]
	}
	deadWith, medLeft := run(500)
	deadWithout, _ := run(0)
	if deadWithout != 40 {
		t.Fatalf("sem medicamentos, 40 baixas esperadas: %d", deadWithout)
	}
	saved := deadWithout - deadWith
	if saved < 12 || saved > 16 { // ~35% de 40
		t.Fatalf("o atendimento deveria salvar ~35%% das baixas: salvou %d", saved)
	}
	if spent := 500 - medLeft; spent != float64(saved)*MedicinePerSoldier {
		t.Fatalf("cada soldado salvo custa %v de medicamentos: gastou %v para %d", MedicinePerSoldier, spent, saved)
	}
}
