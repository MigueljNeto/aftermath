package sim

import (
	"errors"
	"math"
	"testing"

	"aftermath/internal/world"
)

func newWorld(t *testing.T) *State {
	t.Helper()
	return NewScenario(world.Generate(1))
}

func govZone(s *State) *SafeZone { return &s.Zones[0] }

func frontInfected(s *State, z *SafeZone) float64 {
	n := 0.0
	for _, f := range s.frontWeights(s.Territory.ZoneTiles(*z), z.Owner) {
		n += s.Infestation.Count[f.cell] * f.w
	}
	return n
}

// O espalhamento e a atração só movem infectados: o total se conserva.
func TestInfectionMovementConservesTotal(t *testing.T) {
	s := newWorld(t)
	for i := range s.Districts {
		s.Districts[i].Population = 0 // sem crescimento
	}
	before := s.Infestation.Total()
	for h := 0; h < 48; h++ {
		s.tickInfection()
	}
	if after := s.Infestation.Total(); math.Abs(after-before) > 1e-6*before {
		t.Fatalf("total mudou: %.3f → %.3f", before, after)
	}
}

// A atração acumula infectados junto às fronteiras.
func TestInfectedAreDrawnToZones(t *testing.T) {
	s := newWorld(t)
	z := govZone(s)
	before := frontInfected(s, z)
	for h := 0; h < 72; h++ {
		s.tickInfection()
	}
	if after := frontInfected(s, z); after <= before*1.2 {
		t.Fatalf("infectados na fronteira deveriam crescer: %.0f → %.0f", before, after)
	}
}

func TestSurvivorsInUncontrolledDistrictsTurn(t *testing.T) {
	s := newWorld(t)
	var id int
	for i, d := range s.Districts {
		if d.Controller == Neutral && d.Population > 500 {
			id = i
		}
	}
	pop := s.Districts[id].Population
	total := s.Infestation.Total()
	for h := 0; h < 48; h++ {
		s.infectSurvivors()
	}
	lost := pop - s.Districts[id].Population
	if lost == 0 || s.Infestation.Total() < total+float64(lost)-1e-9 {
		t.Fatalf("sobreviventes dispersos deveriam virar infectados: perdeu %d", lost)
	}
}

// Os defensores abatem infectados na fronteira e gastam munição, que aparece no saldo.
func TestZoneDefenseKillsAndSpendsAmmo(t *testing.T) {
	s := newWorld(t)
	z := govZone(s)
	front := frontInfected(s, z)
	ammo := s.Stock[s.Player][Ammo]
	s.Hour++
	s.tickZoneDefense()
	if after := frontInfected(s, z); after >= front {
		t.Fatalf("defesa não abateu ninguém: %.1f → %.1f", front, after)
	}
	spent := ammo - s.Stock[s.Player][Ammo]
	if spent <= 0 {
		t.Fatal("abates deveriam gastar munição")
	}
	if c := s.DailyBalance(s.Player).Combat[Ammo]; math.Abs(c-spent) > 1e-9 {
		t.Fatalf("gasto de combate no saldo: %v, esperava %v", c, spent)
	}
}

// Sem defensores, uma horda rompe a zona, mata a população e, por fim, a toma.
func TestUndefendedZoneFalls(t *testing.T) {
	s := newWorld(t)
	z := govZone(s)
	var keep []Unit
	for _, u := range s.Units {
		if u.Faction != Government {
			keep = append(keep, u)
		}
	}
	s.Units = keep
	d := s.District(s.ZoneDistrict(z))
	pop, tiles := d.Population, len(s.Territory.ZoneTiles(*z))
	s.Hordes = []Horde{{ID: 1, X: float64(z.Core.X), Y: float64(z.Core.Y) - 12, Count: 5000, Target: 0, State: HordeAttacking}}
	for h := 0; h < 6; h++ {
		s.Hour++
		s.tickZoneDefense()
	}
	if n := len(s.Territory.ZoneTiles(*z)); n >= tiles {
		t.Fatalf("zona sem defesa deveria perder território: %d → %d tiles", tiles, n)
	}
	if d.Population >= pop {
		t.Fatalf("a população deveria cair com a ruptura: %d → %d", pop, d.Population)
	}
	for h := 0; h < 400 && !s.Lost; h++ {
		s.Hour++
		s.Hordes[0].Count = 5000
		s.tickZoneDefense()
	}
	if !s.Lost || s.zoneAlive(0) {
		t.Fatal("a zona deveria cair e o jogador perder")
	}
	if s.Territory.Count(Government) != 0 {
		t.Fatalf("sobrou território do governo: %d tiles", s.Territory.Count(Government))
	}
}

// Uma defesa forte destrói a horda quase sem perder território.
func TestStrongDefenseStopsHorde(t *testing.T) {
	s := newWorld(t)
	z := govZone(s)
	g := s.GarrisonUnit(s.ZoneDistrict(z))
	g.Soldiers, g.Training = 150, 1
	s.Stock[s.Player][Ammo] = 400
	tiles := len(s.Territory.ZoneTiles(*z))
	s.Hordes = []Horde{{ID: 1, X: float64(z.Core.X), Y: float64(z.Core.Y) - 12, Count: 600, Target: 0, State: HordeAttacking}}
	for h := 0; h < 24; h++ {
		s.Hour++
		s.tickZoneDefense()
		s.tickHordes()
	}
	if h := s.HordeByID(1); h != nil {
		t.Fatalf("a horda deveria ter sido contida: %+v", *h)
	}
	// No primeiro impacto a horda passa um pouco do triplo da força: um amassado pequeno é aceitável.
	if n := len(s.Territory.ZoneTiles(*z)); n < tiles*99/100 {
		t.Fatalf("defesa forte deveria perder no máximo 1%% do território: %d → %d", tiles, n)
	}
}

func TestHordeFormsAndMarches(t *testing.T) {
	s := newWorld(t)
	c := s.City.Districts[1].Bounds.Center() // centro comercial
	for _, i := range s.InfectedGroupAt(c.X, c.Y).Cells {
		s.Infestation.Count[i] = 400
	}
	for day := HordeGraceDays; day < 300 && len(s.Hordes) == 0; day++ {
		s.Hour = int64(day*24 + 6)
		s.formHordes()
	}
	if len(s.Hordes) == 0 {
		t.Fatal("uma grande concentração deveria formar horda")
	}
	h := &s.Hordes[0]
	z := s.Zones[h.Target]
	dist := func() float64 { return math.Hypot(float64(z.Core.X)-h.X, float64(z.Core.Y)-h.Y) }
	start := dist()
	for i := 0; i < 300 && h.State != HordeAttacking; i++ {
		s.moveHorde(h)
	}
	if h.State != HordeAttacking || dist() >= start {
		t.Fatalf("a horda deveria marchar e atacar: estado %v, distância %.1f → %.1f", h.State, start, dist())
	}
	if s.distanceToOwner(h.X, h.Y, z.Owner) > FrontRange {
		t.Fatal("a horda deveria parar na fronteira, não dentro da zona")
	}
}

func TestMoveUnit(t *testing.T) {
	s := newWorld(t)
	calmWorld(s)
	g := s.GarrisonUnit(s.ZoneDistrict(govZone(s)))
	var rebel Unit
	for _, u := range s.Units {
		if u.Faction == Rebels {
			rebel = u
		}
	}
	cases := []struct {
		cmd  MoveUnit
		want error
	}{
		{MoveUnit{Unit: 999}, ErrNoUnit},
		{MoveUnit{Unit: rebel.ID, X: 5, Y: 5}, ErrNotYourUnit},
		{MoveUnit{Unit: g.ID, X: -1, Y: 5}, ErrOutOfMap},
	}
	for _, c := range cases {
		if err := s.Apply(c.cmd); !errors.Is(err, c.want) {
			t.Errorf("%+v: %v, esperava %v", c.cmd, err, c.want)
		}
	}
	fuel := s.Stock[s.Player][Fuel]
	tx, ty := int(g.X)+10, int(g.Y)
	if err := s.Apply(MoveUnit{Unit: g.ID, X: tx, Y: ty}); err != nil {
		t.Fatal(err)
	}
	hours := int(math.Ceil(10 / UnitSpeed))
	for h := 0; h < hours; h++ {
		s.Hour++
		s.tickMovement()
	}
	g = s.UnitByID(g.ID)
	if g.HasTarget || g.State != Stationed || g.Tile() != (world.Point{X: tx, Y: ty}) {
		t.Fatalf("a unidade deveria ter chegado em %dh: %+v", hours, g)
	}
	if s.Stock[s.Player][Fuel] >= fuel {
		t.Fatal("mover a unidade deveria gastar combustível")
	}
}

func TestDetachPatrol(t *testing.T) {
	s := newWorld(t)
	g := s.GarrisonUnit(s.ZoneDistrict(govZone(s)))
	id, total := g.ID, g.Soldiers
	if err := s.Apply(DetachPatrol{Unit: id, Soldiers: MinPatrol - 1}); !errors.Is(err, ErrPatrolSize) {
		t.Fatalf("patrulha pequena demais: %v", err)
	}
	if err := s.Apply(DetachPatrol{Unit: id, Soldiers: total + 1}); !errors.Is(err, ErrPatrolSize) {
		t.Fatalf("patrulha maior que a unidade: %v", err)
	}
	if err := s.Apply(DetachPatrol{Unit: id, Soldiers: 10}); err != nil {
		t.Fatal(err)
	}
	if s.UnitByID(id).Soldiers != total-10 || s.TotalSoldiers(Government) != total {
		t.Fatal("formar patrulha não pode criar nem perder soldados")
	}
	p := s.Units[len(s.Units)-1]
	if p.Kind != Patrol || p.Soldiers != 10 || p.Faction != Government {
		t.Fatalf("patrulha errada: %+v", p)
	}
}

// Uma patrulha parada numa área limpa, junto à fronteira, faz a zona crescer até ela.
func TestPatrolClaimsClearedGround(t *testing.T) {
	s := newWorld(t)
	calmWorld(s)
	z := govZone(s)
	// Acha um tile sem dono a 2 tiles do território do governo.
	var spot world.Point
	found := false
	for y := 0; y < s.City.H && !found; y++ {
		for x := 0; x < s.City.W && !found; x++ {
			if s.Territory.At(x, y) == Neutral && s.distanceToOwner(float64(x)+0.5, float64(y)+0.5, Government) == 2 {
				spot, found = world.Point{X: x, Y: y}, true
			}
		}
	}
	before := s.Territory.Count(Government)
	s.addUnit(Government, Patrol, 10, 0.5, spot)
	s.tickFieldCombat()
	if s.Territory.At(spot.X, spot.Y) != Government {
		t.Fatal("o tile da patrulha deveria virar território do governo")
	}
	if after := s.Territory.Count(Government); after <= before || after != len(s.Territory.ZoneTiles(*z)) {
		t.Fatalf("a zona deveria crescer conectada: %d → %d (zona %d)", before, after, len(s.Territory.ZoneTiles(*z)))
	}
	// Recarga: não reivindica de novo na hora seguinte.
	mid := s.Territory.Count(Government)
	s.tickFieldCombat()
	if s.Territory.Count(Government) != mid {
		t.Fatal("reivindicação deveria respeitar a recarga")
	}
}

// Longe do próprio território, a patrulha luta mas não reivindica (ilhas não existem).
func TestPatrolFarAwayDoesNotClaim(t *testing.T) {
	s := newWorld(t)
	calmWorld(s)
	before := s.Territory.Count(Government)
	s.addUnit(Government, Patrol, 10, 0.5, s.City.Districts[2].Bounds.Center())
	s.tickFieldCombat()
	if s.Territory.Count(Government) != before {
		t.Fatal("patrulha longe da zona não deveria reivindicar")
	}
}

func TestFieldCombatKillsAndHurts(t *testing.T) {
	s := newWorld(t)
	c := s.City.Districts[4].Bounds.Center() // hospital: muitos infectados
	s.addUnit(Government, Patrol, 10, 0.2, world.Point{X: c.X, Y: c.Y - 8})
	u := &s.Units[len(s.Units)-1]
	p := u.Tile()
	before := s.InfectedGroupAt(p.X, p.Y).Count
	for h := 0; h < 24; h++ {
		s.Hour++
		s.tickFieldCombat()
	}
	u = &s.Units[len(s.Units)-1]
	if s.InfectedGroupAt(p.X, p.Y).Count >= before {
		t.Fatal("a patrulha deveria abater infectados em volta")
	}
	if u.Soldiers >= 10 {
		t.Fatal("lutar no meio de muitos infectados deveria custar soldados")
	}
}

func TestRebelsRecruitAndExpand(t *testing.T) {
	s := newWorld(t)
	calmWorld(s)
	for i := range s.Districts {
		if s.Districts[i].Controller == Rebels {
			s.Districts[i].Population = 640
		}
	}
	soldiers, tiles := s.TotalSoldiers(Rebels), s.Territory.Count(Rebels)
	for h := 0; h < 96; h++ {
		s.Tick()
	}
	if s.TotalSoldiers(Rebels) < soldiers+3 {
		t.Fatalf("rebeldes deveriam recrutar ~1/dia: %d → %d", soldiers, s.TotalSoldiers(Rebels))
	}
	if s.Territory.Count(Rebels) <= tiles {
		t.Fatal("com ameaça baixa os rebeldes deveriam expandir")
	}
}

// A simulação inteira é reproduzível: mesma semente, mesmo mundo após dias.
func TestSimulationIsDeterministic(t *testing.T) {
	a, b := newWorld(t), newWorld(t)
	for h := 0; h < 240; h++ {
		a.Tick()
		b.Tick()
	}
	for i := range a.Infestation.Count {
		if a.Infestation.Count[i] != b.Infestation.Count[i] {
			t.Fatal("infestação divergiu")
		}
	}
	for i := range a.Territory.Owner {
		if a.Territory.Owner[i] != b.Territory.Owner[i] {
			t.Fatal("território divergiu")
		}
	}
	if len(a.Hordes) != len(b.Hordes) || len(a.Units) != len(b.Units) || len(a.Events) != len(b.Events) {
		t.Fatal("hordas, unidades ou eventos divergiram")
	}
}

// Regressão (visto na janela): uma patrulha inicial levada para junto da
// fronteira precisa sobreviver e conseguir avançar a zona.
func TestStarterPatrolCanExpand(t *testing.T) {
	s := NewScenario(world.Generate(2026))
	g := s.GarrisonUnit(s.ZoneDistrict(govZone(s)))
	if err := s.Apply(DetachPatrol{Unit: g.ID, Soldiers: 10}); err != nil {
		t.Fatal(err)
	}
	patrol := s.Units[len(s.Units)-1].ID
	if err := s.Apply(MoveUnit{Unit: patrol, X: 20, Y: 56}); err != nil { // ~4 tiles da fronteira
		t.Fatal(err)
	}
	before := s.Territory.Count(Government)
	for h := 0; h < 48; h++ {
		s.Tick()
	}
	p := s.UnitByID(patrol)
	if p == nil || p.Soldiers < 8 {
		t.Fatalf("a patrulha deveria sobreviver quase inteira: %+v", p)
	}
	if s.Territory.Count(Government) <= before || s.Territory.At(20, 56) != Government {
		t.Fatalf("a zona deveria avançar até a patrulha: %d → %d tiles", before, s.Territory.Count(Government))
	}
}

// Longe demais da zona, a unidade explica por que não avança.
func TestFieldStatusExplainsReach(t *testing.T) {
	s := NewScenario(world.Generate(2026))
	calmWorld(s)
	s.addUnit(Government, Patrol, 10, 0.3, world.Point{X: 20, Y: 45})
	u := &s.Units[len(s.Units)-1]
	if st := s.FieldStatus(u); st != "Área limpa, mas longe demais da zona (máx. 5 tiles)" {
		t.Fatalf("status: %q", st)
	}
}
