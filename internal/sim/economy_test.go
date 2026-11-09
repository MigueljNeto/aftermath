package sim

import (
	"errors"
	"math"
	"strings"
	"testing"

	"aftermath/internal/world"
)

func playerBase(t *testing.T, s *State) world.DistrictID {
	t.Helper()
	owned := s.Owned(s.Player)
	if len(owned) != 1 {
		t.Fatalf("esperava 1 bairro do jogador, obteve %d", len(owned))
	}
	return owned[0]
}

func TestResourcesArithmetic(t *testing.T) {
	a := Resources{10, 5, 0, 2, 1}
	b := Resources{3, 5, 1, 0, 0}
	if got := a.Sub(b); got != (Resources{7, 0, -1, 2, 1}) {
		t.Fatalf("Sub = %v", got)
	}
	if a.Covers(b) {
		t.Fatal("a não cobre b (falta combustível)")
	}
	if got := a.Missing(b); got != (Resources{0, 0, 1, 0, 0}) {
		t.Fatalf("Missing = %v", got)
	}
	if !a.Covers(Resources{10, 5, 0, 2, 1}) {
		t.Fatal("valores iguais devem ser cobertos")
	}
}

func TestUpgradeCostScalesWithLevel(t *testing.T) {
	f1, f3 := Facility{Kind: Barracks, Level: 1}, Facility{Kind: Barracks, Level: 3}
	if f3.UpgradeCost() != f1.UpgradeCost().Scale(3) {
		t.Fatalf("custo nv3 %v deveria ser 3× o do nv1 %v", f3.UpgradeCost(), f1.UpgradeCost())
	}
	if f3.Upkeep() != f1.Upkeep().Scale(3) {
		t.Fatal("manutenção deveria crescer com o nível")
	}
}

// O balanço diário soma rendimento, manutenção e consumo dos bairros do jogador.
func TestDailyBalance(t *testing.T) {
	s := NewScenario(world.Generate(1))
	id := playerBase(t, s)
	d := s.District(id)
	b := s.DailyBalance(s.Player)
	want := d.Yield.Scale(s.Share(s.Player, id))
	for r := Resource(0); r < NumResources; r++ {
		if math.Abs(b.Production[r]-want[r]) > 1e-9 {
			t.Fatalf("produção %v, esperava o rendimento da base × fração controlada %v", b.Production, want)
		}
	}
	wantUpkeep := Facility{Kind: Barracks, Level: 1}.Upkeep().Add(Facility{Kind: Shelter, Level: 1}.Upkeep())
	if b.Upkeep != wantUpkeep {
		t.Fatalf("manutenção %v, esperava %v", b.Upkeep, wantUpkeep)
	}
	wantFood := float64(d.Population)*CivilianUpkeep[Food] + float64(s.TotalSoldiers(s.Player))*SoldierUpkeep[Food]
	if math.Abs(b.Consumption[Food]-wantFood) > 1e-9 {
		t.Fatalf("consumo de alimentos %v, esperava %v", b.Consumption[Food], wantFood)
	}
	// Pressão de projeto: o posto inicial não se alimenta sozinho.
	if b.Net()[Food] >= 0 {
		t.Fatalf("o posto inicial deveria ter déficit de alimentos, saldo %v", b.Net()[Food])
	}
}

func TestUpgradeFacilitySpendsAndRaisesLevel(t *testing.T) {
	s := NewScenario(world.Generate(2))
	id := playerBase(t, s)
	before := s.Stock[s.Player]
	cost := s.District(id).Facility(Barracks).UpgradeCost()
	capBefore := s.District(id).SoldierCapacity()

	if err := s.Apply(UpgradeFacility{id, Barracks}); err != nil {
		t.Fatalf("melhoria deveria ser aceita: %v", err)
	}
	if s.Stock[s.Player] != before.Sub(cost) {
		t.Fatalf("o custo deveria ser pago na hora: estoque %v, esperava %v", s.Stock[s.Player], before.Sub(cost))
	}
	finishConstruction(s, id, Barracks)
	if lvl := s.District(id).Facility(Barracks).Level; lvl != 2 {
		t.Fatalf("nível %d, esperava 2", lvl)
	}

	if s.District(id).SoldierCapacity() <= capBefore {
		t.Fatal("a capacidade do quartel deveria aumentar")
	}
	// Consequência: a manutenção sobe.
	oldFood := Facility{Kind: Barracks, Level: 1}.Upkeep()[Food] + Facility{Kind: Shelter, Level: 1}.Upkeep()[Food]
	if s.DailyBalance(s.Player).Upkeep[Food] <= oldFood {
		t.Fatal("a manutenção diária deveria aumentar após a melhoria")
	}
}

func TestUpgradeRejectsInsufficientResources(t *testing.T) {
	s := NewScenario(world.Generate(3))
	id := playerBase(t, s)
	s.Stock[s.Player] = Resources{}
	before := *s.District(id).Facility(Shelter)

	err := s.Apply(UpgradeFacility{id, Shelter})
	var ie *InsufficientError
	if !errors.As(err, &ie) {
		t.Fatalf("esperava InsufficientError, obteve %v", err)
	}
	if want := "recursos insuficientes: faltam 40 de materiais; faltam 20 de alimentos; faltam 5 de medicamentos"; !sameWords(ie.Error(), want) {
		t.Fatalf("mensagem %q", ie.Error())
	}
	if ie.Missing != before.UpgradeCost() {
		t.Fatalf("faltando %v, esperava o custo inteiro %v", ie.Missing, before.UpgradeCost())
	}
	if *s.District(id).Facility(Shelter) != before || s.Stock[s.Player] != (Resources{}) {
		t.Fatal("comando rejeitado não pode alterar o estado")
	}
}

func TestUpgradeValidation(t *testing.T) {
	s := NewScenario(world.Generate(4))
	id := playerBase(t, s)
	var enemy world.DistrictID = -1
	for i, d := range s.Districts {
		if d.Controller == Rebels {
			enemy = world.DistrictID(i)
		}
	}
	s.Stock[s.Player] = Resources{9999, 9999, 9999, 9999, 9999}

	cases := []struct {
		name string
		cmd  UpgradeFacility
		want error
	}{
		{"bairro inexistente", UpgradeFacility{42, Barracks}, ErrNoDistrict},
		{"bairro inimigo", UpgradeFacility{enemy, Barracks}, ErrNotOwned},
		{"instalação ausente", UpgradeFacility{id, Workshop}, ErrNoFacility},
	}
	for _, c := range cases {
		if err := s.Apply(c.cmd); !errors.Is(err, c.want) {
			t.Errorf("%s: erro %v, esperava %v", c.name, err, c.want)
		}
	}

	// Sobe até o máximo; depois disso, recusa.
	max := SpecOf(Barracks).MaxLevel
	for s.District(id).Facility(Barracks).Level < max {
		if err := s.Apply(UpgradeFacility{id, Barracks}); err != nil {
			t.Fatalf("melhoria até o máximo falhou: %v", err)
		}
		finishConstruction(s, id, Barracks)
	}
	if err := s.Apply(UpgradeFacility{id, Barracks}); !errors.Is(err, ErrMaxLevel) {
		t.Fatalf("acima do máximo: erro %v, esperava ErrMaxLevel", err)
	}
}

func TestStartingHousingFitsPopulation(t *testing.T) {
	s := NewScenario(world.Generate(5))
	d := s.District(playerBase(t, s))
	if d.Population > d.HousingCapacity() {
		t.Fatalf("população inicial %d excede o abrigo %d", d.Population, d.HousingCapacity())
	}
	if gu(s).Soldiers > d.SoldierCapacity() {
		t.Fatalf("guarnição inicial %d excede o quartel %d", gu(s).Soldiers, d.SoldierCapacity())
	}
}

// sameWords compara mensagens ignorando a ordem das partes separadas por ";".
func sameWords(a, b string) bool {
	split := func(s string) map[string]bool {
		m := map[string]bool{}
		for _, p := range strings.Split(strings.TrimPrefix(s, "recursos insuficientes:"), ";") {
			m[strings.TrimSpace(p)] = true
		}
		return m
	}
	ma, mb := split(a), split(b)
	if len(ma) != len(mb) {
		return false
	}
	for k := range ma {
		if !mb[k] {
			return false
		}
	}
	return true
}

// finishConstruction avança só a obra (sem rodar a economia), até ela terminar.
func finishConstruction(s *State, id world.DistrictID, k FacilityKind) {
	d := s.District(id)
	for d.Facility(k).UnderConstruction() {
		s.tickConstruction(d, "teste")
	}
}
