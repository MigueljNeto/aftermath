package sim

import (
	"strings"
	"testing"

	"aftermath/internal/world"
)

// warWorld: cenário sem infectados, para isolar o combate entre humanos.
func warWorld(t *testing.T) *State {
	t.Helper()
	s := NewScenario(world.Generate(1))
	calmWorld(s)
	s.Stock[s.Player] = Resources{500, 500, 500, 500, 500}
	return s
}

func lastUnit(s *State) *Unit { return &s.Units[len(s.Units)-1] }

// neutralSpot acha um tile sem dono longe das duas zonas.
func neutralSpot(s *State) world.Point {
	return s.City.Districts[1].Bounds.Center() // centro comercial
}

func TestHostility(t *testing.T) {
	if !Hostile(Government, Rebels) || Hostile(Government, Government) || Hostile(Government, Infected) {
		t.Fatal("só facções humanas diferentes são hostis")
	}
}

func TestUnitsFightEachOther(t *testing.T) {
	s := warWorld(t)
	p := neutralSpot(s)
	s.addUnit(Government, Patrol, 20, 0.5, p)
	gov := lastUnit(s).ID
	s.addUnit(Rebels, Patrol, 20, 0.5, world.Point{X: p.X + 3, Y: p.Y})
	reb := lastUnit(s).ID
	ammo := s.Stock[s.Player][Ammo]
	for h := 0; h < 10; h++ {
		s.Hour++
		s.tickWarfare()
	}
	g, r := s.UnitByID(gov), s.UnitByID(reb)
	if g.Soldiers >= 20 || r.Soldiers >= 20 {
		t.Fatalf("as duas unidades deveriam sofrer baixas: gov %d, reb %d", g.Soldiers, r.Soldiers)
	}
	if s.Stock[s.Player][Ammo] >= ammo {
		t.Fatal("combate do jogador deveria gastar munição")
	}
	if g.Engaged != Rebels || r.Engaged != Government {
		t.Fatal("as unidades deveriam estar engajadas uma com a outra")
	}
}

func TestStrongerSideWins(t *testing.T) {
	s := warWorld(t)
	p := neutralSpot(s)
	s.addUnit(Government, Patrol, 40, 1, p)
	gov := lastUnit(s).ID
	s.addUnit(Rebels, Patrol, 10, 0.2, world.Point{X: p.X + 2, Y: p.Y})
	reb := lastUnit(s).ID
	for h := 0; h < 72 && s.UnitByID(reb) != nil; h++ {
		s.Hour++
		s.tickWarfare()
		s.removeEmptyUnits()
	}
	if s.UnitByID(reb) != nil {
		t.Fatal("a unidade rebelde fraca deveria ser destruída")
	}
	if g := s.UnitByID(gov); g == nil || g.Soldiers < 30 {
		t.Fatalf("a unidade forte deveria vencer com poucas baixas: %+v", g)
	}
}

// Atacantes tomam território de uma zona mal defendida e saqueiam o jogador.
func TestRaidersCaptureAndLoot(t *testing.T) {
	s := warWorld(t)
	z := govZone(s)
	s.GarrisonUnit(s.ZoneDistrict(z)).Soldiers = 2
	at := s.borderPointToward(z, float64(z.Core.X), float64(z.Core.Y)-30)
	s.addUnit(Rebels, Patrol, 60, 0.6, at)
	tiles, food := len(s.Territory.ZoneTiles(*z)), s.Stock[s.Player][Food]
	s.Hour = 24 * 12
	for h := 0; h < 12; h++ {
		s.Hour++
		s.tickWarfare()
	}
	if n := len(s.Territory.ZoneTiles(*z)); n >= tiles {
		t.Fatalf("a zona mal defendida deveria perder território: %d → %d", tiles, n)
	}
	if s.Stock[s.Player][Food] >= food {
		t.Fatal("a ruptura rebelde deveria saquear comida")
	}
	found := false
	for _, e := range s.Events {
		if strings.Contains(e.Text, "saquearam") {
			found = true
		}
	}
	if !found {
		t.Fatal("o saque deveria gerar um aviso")
	}
}

// O jogador também pode tomar território rebelde.
func TestPlayerOffensiveCapturesRebelLand(t *testing.T) {
	s := warWorld(t)
	rz := &s.Zones[1]
	for i := range s.Units {
		if s.Units[i].Faction == Rebels {
			s.Units[i].Soldiers = 3
		}
	}
	at := s.borderPointToward(rz, float64(rz.Core.X), float64(rz.Core.Y)-30)
	s.addUnit(Government, Patrol, 60, 0.8, at)
	tiles := len(s.Territory.ZoneTiles(*rz))
	s.Hour = 24 * 5
	for h := 0; h < 12; h++ {
		s.Hour++
		s.tickWarfare()
	}
	if n := len(s.Territory.ZoneTiles(*rz)); n >= tiles {
		t.Fatalf("o reduto mal defendido deveria perder território: %d → %d", tiles, n)
	}
}

// Defensores dentro da própria zona sofrem menos que no campo.
func TestFortifiedDefendersSufferLess(t *testing.T) {
	s := warWorld(t)
	z := govZone(s)
	g := s.GarrisonUnit(s.ZoneDistrict(z))
	g.Soldiers, g.Training = 40, 0.5
	if !s.inOwnZone(g) || s.fortified(g) != FortifiedDamage {
		t.Fatal("a guarnição no núcleo deveria estar fortificada")
	}
	s.addUnit(Government, Patrol, 40, 0.5, neutralSpot(s))
	if s.fortified(lastUnit(s)) != 1 {
		t.Fatal("unidade em campo não é fortificada")
	}
}

func TestRebelExpansionNeedsSoldiers(t *testing.T) {
	s := warWorld(t)
	for i := range s.Units {
		if s.Units[i].Faction == Rebels {
			s.Units[i].Soldiers = 0
		}
	}
	lastUnit(s).Soldiers = 20 // 20 soldados não guarnecem mais que ~440 tiles
	tiles := s.Territory.Count(Rebels)
	for h := 0; h < 96; h++ {
		s.Hour++
		s.tickRebels()
	}
	if s.Territory.Count(Rebels) != tiles {
		t.Fatalf("sem soldados suficientes os rebeldes não deveriam expandir: %d → %d", tiles, s.Territory.Count(Rebels))
	}
}

// Rebeldes fortes atacam; com metade das baixas recuam e voltam à guarnição.
func TestRebelRaidCycle(t *testing.T) {
	s := warWorld(t)
	reb := s.homeGarrisonAt(Rebels, &s.Zones[1])
	reb.Soldiers, reb.Training = 120, 0.8
	s.Hour = int64(RebelRaidFromDay*24 + 11)
	s.Tick() // 12:00 do dia 10: avaliação diária
	var raid *Unit
	for i := range s.Units {
		if s.Units[i].Raid {
			raid = &s.Units[i]
		}
	}
	if raid == nil || !raid.HasTarget || raid.Faction != Rebels {
		t.Fatalf("rebeldes fortes deveriam partir em incursão: %+v", raid)
	}
	id, start := raid.ID, raid.RaidStart
	total := s.TotalSoldiers(Rebels)
	raid.Soldiers = start/2 - 1 // perdeu mais da metade
	s.tickRaids()
	if r := s.UnitByID(id); !r.Returning {
		t.Fatal("com metade das baixas a incursão deveria recuar")
	}
	for h := 0; h < 200 && s.UnitByID(id) != nil; h++ {
		s.Hour++
		s.tickMovement()
		s.tickRaids()
		s.removeEmptyUnits()
	}
	if s.UnitByID(id) != nil {
		t.Fatal("de volta em casa, a incursão deveria se juntar à guarnição")
	}
	if s.TotalSoldiers(Rebels) != total-(start-(start/2-1)) {
		t.Fatalf("a fusão não pode criar nem perder soldados: %d", s.TotalSoldiers(Rebels))
	}
}

func TestNoRaidBeforeDay10OrWhenWeak(t *testing.T) {
	s := warWorld(t)
	s.Hour = 5*24 + 11
	s.homeGarrisonAt(Rebels, &s.Zones[1]).Soldiers = 200
	s.Tick()
	for _, u := range s.Units {
		if u.Raid {
			t.Fatal("nenhuma incursão antes do dia 10")
		}
	}
	s2 := warWorld(t)
	s2.Hour = int64(RebelRaidFromDay*24 + 11)
	s2.GarrisonUnit(s2.ZoneDistrict(govZone(s2))).Soldiers = 200 // governo forte
	s2.Tick()
	for _, u := range s2.Units {
		if u.Raid {
			t.Fatal("rebeldes mais fracos não deveriam atacar")
		}
	}
}
