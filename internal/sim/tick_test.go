package sim

import (
	"errors"
	"math"
	"testing"

	"aftermath/internal/world"
)

// setup cria um cenário com a base do jogador lotada (sem chegada de
// sobreviventes), estoques folgados e sem infectados, para isolar cada regra
// da economia sem interferência do combate.
func setup(t *testing.T) (*State, world.DistrictID, *DistrictState) {
	t.Helper()
	s := NewScenario(world.Generate(1))
	id := playerBase(t, s)
	d := s.District(id)
	d.Population = d.HousingCapacity()
	s.Stock[s.Player] = Resources{200, 200, 200, 200, 200}
	calmWorld(s)
	return s, id, d
}

func ticks(s *State, n int) {
	for i := 0; i < n; i++ {
		s.Tick()
	}
}

func TestTickAdvancesClock(t *testing.T) {
	s := NewScenario(world.Generate(1))
	if day, h := s.Day(); day != 1 || h != StartHour {
		t.Fatalf("início: dia %d, %dh", day, h)
	}
	ticks(s, 24)
	if day, h := s.Day(); day != 2 || h != StartHour {
		t.Fatalf("após 24 ticks: dia %d, %dh", day, h)
	}
}

func TestOneDayAppliesDailyBalance(t *testing.T) {
	s, _, _ := setup(t)
	start := s.Stock[s.Player]
	net := s.DailyBalance(s.Player).Net()
	ticks(s, 24)
	got := s.Stock[s.Player]
	for r := Resource(0); r < NumResources; r++ {
		// O treinamento muda pouco ao longo do dia; o saldo deve bater com folga mínima.
		if math.Abs(got[r]-(start[r]+net[r])) > 0.01 {
			t.Errorf("%v: %.3f, esperava %.3f", r, got[r], start[r]+net[r])
		}
	}
}

func TestStockRespectsStorageAndZero(t *testing.T) {
	s, _, d := setup(t)
	s.Stock[s.Player][Materials] = BaseStorage - 0.1
	d.Yield[Medicine] = 0
	s.Stock[s.Player][Medicine] = 0.01
	ticks(s, 24)
	if v := s.Stock[s.Player][Materials]; v != BaseStorage {
		t.Errorf("materiais %v, deveriam parar na capacidade %v", v, BaseStorage)
	}
	if v := s.Stock[s.Player][Medicine]; v != 0 {
		t.Errorf("medicamentos %v, deveriam parar em 0", v)
	}
}

func TestFamineKillsEveryDayWithoutFood(t *testing.T) {
	s, _, d := setup(t)
	s.Stock[s.Player][Food] = 0
	pop, gar := d.Population, gu(s).Soldiers
	ticks(s, FamineIntervalHours-1)
	if d.Population != pop || gu(s).Soldiers != gar {
		t.Fatal("ninguém deveria morrer antes de completar o intervalo")
	}
	ticks(s, 1)
	if d.Population != pop-lossOf(pop) || gu(s).Soldiers != gar-lossOf(gar) {
		t.Fatalf("após 1 dia de fome: %d sobreviventes e %d soldados", d.Population, gu(s).Soldiers)
	}
	if e := s.Events[len(s.Events)-1]; !e.Bad {
		t.Fatalf("a fome deveria gerar um evento ruim: %+v", e)
	}
}

func TestFoodResetsFamineCounter(t *testing.T) {
	s, _, d := setup(t)
	s.Stock[s.Player][Food] = 0
	ticks(s, FamineIntervalHours-1)
	s.Stock[s.Player][Food] = 100 // chegou comida
	ticks(s, 1)
	s.Stock[s.Player][Food] = 0
	pop := d.Population
	ticks(s, FamineIntervalHours-1)
	if d.Population != pop {
		t.Fatal("a contagem de fome deveria recomeçar quando há comida")
	}
}

func TestUpgradeTakesTime(t *testing.T) {
	s, id, d := setup(t)
	f := d.Facility(Shelter)
	hours := f.BuildHours()
	if err := s.Apply(UpgradeFacility{id, Shelter}); err != nil {
		t.Fatal(err)
	}
	if err := s.Apply(UpgradeFacility{id, Shelter}); !errors.Is(err, ErrBuilding) {
		t.Fatalf("segunda melhoria durante a obra: %v, esperava ErrBuilding", err)
	}
	ticks(s, hours-1)
	if f.Level != 1 || !f.UnderConstruction() {
		t.Fatalf("obra terminou cedo: nível %d, restam %dh", f.Level, f.BuildLeft)
	}
	ticks(s, 1)
	if f.Level != 2 || f.UnderConstruction() {
		t.Fatalf("obra deveria ter terminado: nível %d, restam %dh", f.Level, f.BuildLeft)
	}
	if hours2 := f.BuildHours(); hours2 != 2*hours {
		t.Fatalf("a próxima obra deveria levar o dobro: %d vs %d", hours2, hours)
	}
}

func TestRecruitment(t *testing.T) {
	s, id, d := setup(t)
	gu(s).Training = 0.6
	pop, gar := d.Population, gu(s).Soldiers
	stock := s.Stock[s.Player]
	if err := s.Apply(Recruit{id}); err != nil {
		t.Fatal(err)
	}
	if d.Population != pop-RecruitBatch || gu(s).Soldiers != gar || len(d.RecruitQueue) != 1 {
		t.Fatalf("após a ordem: pop %d, guarnição %d, fila %d", d.Population, gu(s).Soldiers, len(d.RecruitQueue))
	}
	if s.Stock[s.Player] != stock.Sub(RecruitCost) {
		t.Fatal("o custo do recrutamento deveria ser pago na ordem")
	}
	ticks(s, RecruitHours-1)
	if gu(s).Soldiers != gar {
		t.Fatal("recrutas chegaram antes do prazo")
	}
	before := gu(s).Training
	ticks(s, 1)
	if gu(s).Soldiers != gar+RecruitBatch || len(d.RecruitQueue) != 0 {
		t.Fatalf("recrutas não chegaram: guarnição %d, fila %d", gu(s).Soldiers, len(d.RecruitQueue))
	}
	// Recrutas chegam sem treino e diluem a média.
	want := before * float64(gar) / float64(gar+RecruitBatch)
	if math.Abs(gu(s).Training-want) > 0.01 {
		t.Fatalf("treinamento %v, esperava cerca de %v", gu(s).Training, want)
	}
}

func TestRecruitValidation(t *testing.T) {
	s, id, d := setup(t)
	if err := s.Apply(Recruit{id}); err != nil {
		t.Fatal(err)
	}
	// Quartel nível 1: só 1 lote na fila.
	if err := s.Apply(Recruit{id}); !errors.Is(err, ErrQueueFull) {
		t.Fatalf("fila cheia: %v", err)
	}
	d.RecruitQueue = nil

	gu(s).Soldiers = d.SoldierCapacity() - RecruitBatch + 1
	if err := s.Apply(Recruit{id}); !errors.Is(err, ErrNoCapacity) {
		t.Fatalf("sem capacidade: %v", err)
	}
	gu(s).Soldiers = 0

	d.Population = RecruitBatch - 1
	if err := s.Apply(Recruit{id}); !errors.Is(err, ErrNoVolunteers) {
		t.Fatalf("sem voluntários: %v", err)
	}
	d.Population = 100

	s.Stock[s.Player] = Resources{}
	var ie *InsufficientError
	if err := s.Apply(Recruit{id}); !errors.As(err, &ie) {
		t.Fatalf("sem recursos: %v", err)
	}
}

func TestTrainingNeedsAmmo(t *testing.T) {
	s, _, d := setup(t)
	gu(s).Training = 0
	ticks(s, 24)
	rate := TrainingRate(d.Facility(Barracks).Level)
	if math.Abs(gu(s).Training-rate) > 1e-9 {
		t.Fatalf("treinamento após 1 dia: %v, esperava %v", gu(s).Training, rate)
	}

	// Sem munição (estoque e produção zerados), o treinamento para.
	s.Stock[s.Player][Ammo] = 0
	d.Yield[Ammo] = 0
	before := gu(s).Training
	ticks(s, 24)
	if gu(s).Training != before || !d.TrainingHalted() {
		t.Fatalf("sem munição o treinamento deveria parar: %v → %v", before, gu(s).Training)
	}
	// A munição voltando retoma o treinamento.
	s.Stock[s.Player][Ammo] = 100
	ticks(s, 1)
	if gu(s).Training <= before || d.TrainingHalted() {
		t.Fatal("com munição o treinamento deveria voltar")
	}
}

func TestRefugeesArriveWhileThereIsRoom(t *testing.T) {
	s, _, d := setup(t)
	d.Population = d.HousingCapacity() - 1
	ticks(s, RefugeeIntervalHours)
	if d.Population != d.HousingCapacity() {
		t.Fatalf("deveria ter chegado 1 sobrevivente: %d/%d", d.Population, d.HousingCapacity())
	}
	ticks(s, RefugeeIntervalHours*3)
	if d.Population != d.HousingCapacity() {
		t.Fatal("abrigo lotado não deveria receber mais gente")
	}
}

func TestClock(t *testing.T) {
	c := NewClock()
	if !c.Paused() || c.Advance(10) != 0 {
		t.Fatal("o relógio começa pausado")
	}
	c.TogglePause()
	if c.Speed() != 1 {
		t.Fatalf("despausar retoma na velocidade 1, obteve %d", c.Speed())
	}
	// 1 s na velocidade 1 = HoursPerSecond[1] ticks, mesmo em passos de 1/60 s.
	n := 0
	for i := 0; i < 60; i++ {
		n += c.Advance(1.0 / 60)
	}
	if n != int(HoursPerSecond[1]) {
		t.Fatalf("1 s gerou %d ticks, esperava %v", n, HoursPerSecond[1])
	}
	c.Faster()
	c.Faster()
	c.Faster()
	if c.Speed() != MaxSpeed {
		t.Fatalf("velocidade %d acima do máximo", c.Speed())
	}
	c.TogglePause()
	c.Slower()
	if !c.Paused() || c.ResumeSpeed() != MaxSpeed-1 {
		t.Fatal("pausado, Slower só ajusta a velocidade de retomada")
	}
	c.TogglePause()
	if c.Speed() != MaxSpeed-1 {
		t.Fatalf("retomou em %d", c.Speed())
	}
}

// gu devolve a guarnição do jogador na base (busca de novo a cada chamada:
// ponteiros para s.Units podem mudar quando unidades são criadas ou removidas).
func gu(s *State) *Unit { return s.GarrisonUnit(s.Owned(s.Player)[0]) }

// calmWorld remove os infectados (e, com eles, combate, hordas e rebeldes expandindo por ameaça).
func calmWorld(s *State) {
	for i := range s.Infestation.Count {
		s.Infestation.Count[i] = 0
	}
	for i := range s.Districts {
		if s.Districts[i].Controller == Neutral {
			s.Districts[i].Population = 0 // sem sobreviventes dispersos para infectar
		}
	}
	s.Hordes = nil
}
