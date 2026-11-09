package sim

import (
	"errors"
	"math"
	"testing"

	"aftermath/internal/world"
)

// richBase: base do jogador com estoques fartos e sem infectados.
func richBase(t *testing.T) (*State, world.DistrictID) {
	t.Helper()
	s := NewScenario(world.Generate(1))
	calmWorld(s)
	s.Stock[s.Player] = Resources{900, 900, 900, 900, 900}
	return s, playerBase(t, s)
}

// build constrói a instalação e avança a obra até ela ficar pronta.
func build(t *testing.T, s *State, id world.DistrictID, k FacilityKind) {
	t.Helper()
	if err := s.Apply(BuildFacility{District: id, Kind: k}); err != nil {
		t.Fatalf("construir %v: %v", k, err)
	}
	finishConstruction(s, id, k)
}

func TestBuildFacility(t *testing.T) {
	s, id := richBase(t)
	stock := s.Stock[s.Player]
	if err := s.Apply(BuildFacility{District: id, Kind: Workshop}); err != nil {
		t.Fatal(err)
	}
	f := s.District(id).Facility(Workshop)
	if f == nil || f.Level != 0 || !f.UnderConstruction() {
		t.Fatalf("a oficina deveria começar em obras no nível 0: %+v", f)
	}
	if s.Stock[s.Player] != stock.Sub(BuildCost(Workshop)) {
		t.Fatal("construir deveria pagar o custo na hora")
	}
	if f.Upkeep() != (Resources{}) {
		t.Fatal("instalação em obras não tem manutenção")
	}
	finishConstruction(s, id, Workshop)
	if f = s.District(id).Facility(Workshop); f.Level != 1 {
		t.Fatalf("pronta, a oficina deveria estar no nível 1: %d", f.Level)
	}
	cases := []struct {
		cmd  BuildFacility
		want error
	}{
		{BuildFacility{District: id, Kind: Workshop}, ErrAlreadyBuilt},
		{BuildFacility{District: id, Kind: Barracks}, ErrNotBuildable},
		{BuildFacility{District: 42, Kind: Research}, ErrNoDistrict},
	}
	for _, c := range cases {
		if err := s.Apply(c.cmd); !errors.Is(err, c.want) {
			t.Errorf("%+v: %v, esperava %v", c.cmd, err, c.want)
		}
	}
	s.Stock[s.Player] = Resources{}
	var ie *InsufficientError
	if err := s.Apply(BuildFacility{District: id, Kind: Logistics}); !errors.As(err, &ie) {
		t.Fatalf("sem recursos: %v", err)
	}
}

func TestWorkshopEquipsAndCostsMaterials(t *testing.T) {
	s, id := richBase(t)
	g := gu(s)
	before := s.efficiency(g)
	build(t, s, id, Workshop)
	if m := s.DailyBalance(s.Player).Consumption[Materials]; m < WorkshopRate*MaterialsPerEquip {
		t.Fatalf("a oficina trabalhando deveria consumir materiais: %v", m)
	}
	for h := 0; h < 24*10; h++ {
		s.Tick()
	}
	g = gu(s)
	if g.Equipment < 0.99 {
		t.Fatalf("10 dias de oficina deveriam equipar a guarnição de 24: %.2f", g.Equipment)
	}
	if s.efficiency(g) <= before*1.2 {
		t.Fatalf("equipamento deveria aumentar a eficácia: %.2f → %.2f", before, s.efficiency(g))
	}
	if s.DailyBalance(s.Player).Consumption[Materials] != 0 {
		t.Fatal("sem ninguém para equipar, a oficina não consome materiais")
	}
}

func TestRecruitsDiluteEquipment(t *testing.T) {
	s, id := richBase(t)
	gu(s).Equipment = 1
	if err := s.Apply(Recruit{id}); err != nil {
		t.Fatal(err)
	}
	ticks(s, RecruitHours)
	g := gu(s)
	if want := 24.0 / 29.0; math.Abs(g.Equipment-want) > 1e-9 {
		t.Fatalf("recrutas chegam sem equipamento: %.3f, esperava %.3f", g.Equipment, want)
	}
}

func TestResearchCompletesAndApplies(t *testing.T) {
	s, id := richBase(t)
	if err := s.Apply(StartResearch{Project: ResVaccine}); !errors.Is(err, ErrNoResearchCenter) {
		t.Fatalf("sem centro de pesquisa: %v", err)
	}
	build(t, s, id, Research)
	base := s.contagionRate()
	if err := s.Apply(StartResearch{Project: ResVaccine}); err != nil {
		t.Fatal(err)
	}
	if m := s.DailyBalance(s.Player).Consumption[Medicine]; m < ResearchRate*MedicinePerPoint {
		t.Fatalf("pesquisar deveria consumir medicamentos: %v", m)
	}
	days := int(math.Ceil(Projects[ResVaccine].Cost / ResearchRate))
	ticks(s, days*24+1)
	if !s.Researched(ResVaccine) || s.Research.Active != NoResearch {
		t.Fatalf("a vacina deveria estar pronta em %d dias: %+v", days, s.Research)
	}
	if s.contagionRate() >= base {
		t.Fatal("a vacina deveria reduzir o contágio")
	}
	if err := s.Apply(StartResearch{Project: ResVaccine}); !errors.Is(err, ErrResearchDone) {
		t.Fatalf("projeto concluído: %v", err)
	}
}

func TestResearchStopsWithoutMedicine(t *testing.T) {
	s, id := richBase(t)
	build(t, s, id, Research)
	s.Apply(StartResearch{Project: ResHollowPoint})
	s.Stock[s.Player][Medicine] = 0
	s.District(id).Yield[Medicine] = 0
	ticks(s, 48)
	if s.Research.Progress != 0 {
		t.Fatalf("sem medicamentos a pesquisa não avança: %v", s.Research.Progress)
	}
}

func TestResearchEffects(t *testing.T) {
	s, _ := richBase(t)
	k, m := s.killsPerSoldier(Government), s.medicalSave()
	s.Research.Done[ResHollowPoint] = true
	s.Research.Done[ResFieldCare] = true
	if s.killsPerSoldier(Government) <= k || s.killsPerSoldier(Rebels) != KillsPerSoldier {
		t.Fatal("a munição de alto impacto vale só para o jogador")
	}
	if s.medicalSave() <= m {
		t.Fatal("tratamento de campo deveria salvar mais feridos")
	}
}

func TestLogisticsExpandsStorageAndRations(t *testing.T) {
	s, id := richBase(t)
	food := s.DailyBalance(s.Player).Consumption[Food]
	if s.StorageCapacity(s.Player) != BaseStorage {
		t.Fatal("sem centro logístico, armazém base")
	}
	build(t, s, id, Logistics)
	if s.StorageCapacity(s.Player) != BaseStorage+StoragePerLevel {
		t.Fatalf("armazém com logística nível 1: %v", s.StorageCapacity(s.Player))
	}
	if s.DailyBalance(s.Player).Consumption[Food] >= food {
		t.Fatal("o racionamento deveria reduzir o consumo de comida")
	}
	if s.StorageCapacity(Rebels) != BaseStorage {
		t.Fatal("a logística do jogador não vale para os rebeldes")
	}
}

// Fortificações: menos baixas e mais resistência sob a mesma pressão.
func TestFortificationsHoldBetter(t *testing.T) {
	run := func(fort bool) (lostTiles, lostSoldiers int) {
		s := NewScenario(world.Generate(1))
		s.Stock[s.Player] = Resources{900, 900, 900, 900, 900}
		z := govZone(s)
		id := s.ZoneDistrict(z)
		if fort {
			if err := s.Apply(BuildFacility{District: id, Kind: Fortification}); err != nil {
				t.Fatal(err)
			}
			finishConstruction(s, id, Fortification)
			s.District(id).Facility(Fortification).Level = 3
		}
		tiles, soldiers := len(s.Territory.ZoneTiles(*z)), s.TotalSoldiers(Government)
		s.Hordes = []Horde{{ID: 1, X: float64(z.Core.X), Y: float64(z.Core.Y) - 12, Count: 1500, Target: 0, State: HordeAttacking}}
		for h := 0; h < 12; h++ {
			s.Hour++
			s.Hordes[0].Count = 1500
			s.tickZoneDefense()
		}
		return tiles - len(s.Territory.ZoneTiles(*z)), soldiers - s.TotalSoldiers(Government)
	}
	tilesNo, solNo := run(false)
	tilesFort, solFort := run(true)
	if tilesFort >= tilesNo || solFort >= solNo {
		t.Fatalf("fortificada deveria perder menos: tiles %d vs %d, soldados %d vs %d", tilesFort, tilesNo, solFort, solNo)
	}
}

func TestFortifiedAgainstHumans(t *testing.T) {
	s, id := richBase(t)
	g := gu(s)
	plain := s.fortified(g)
	build(t, s, id, Fortification)
	if s.fortified(gu(s)) >= plain {
		t.Fatal("fortificações deveriam reduzir o dano sofrido contra humanos")
	}
}
