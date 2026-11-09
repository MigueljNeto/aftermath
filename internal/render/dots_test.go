package render

import (
	"math"
	"testing"

	"aftermath/internal/sim"
	"aftermath/internal/world"
)

func newDotsFixture() (*sim.State, *Dots) {
	c := world.Generate(1)
	s := sim.NewScenario(c)
	d := NewDots(c, 1)
	d.Sync(s)
	return s, d
}

// A quantidade de pontos reflete os dados da simulação.
func TestDotCountFollowsSimulation(t *testing.T) {
	s, d := newDotsFixture()
	inf, sol := d.Count()
	want := s.Infestation.Total() / InfectedPerDot
	if math.Abs(float64(inf)-want) > float64(len(s.Infestation.Count)) { // arredondamento por célula
		t.Fatalf("%d pontos verdes para %.0f esperados", inf, want)
	}
	if sol != s.TotalSoldiers(sim.Government)+s.TotalSoldiers(sim.Rebels) {
		t.Fatalf("%d pontos de soldados para %d soldados", sol, s.TotalSoldiers(sim.Government)+s.TotalSoldiers(sim.Rebels))
	}

	// Mudou a simulação → mudam os pontos.
	for i := range s.Infestation.Count {
		s.Infestation.Count[i] /= 2
	}
	s.Units[0].Soldiers += 10
	d.Sync(s)
	inf2, sol2 := d.Count()
	if math.Abs(float64(inf2)-float64(inf)/2) > float64(len(s.Infestation.Count)) {
		t.Fatalf("metade dos infectados deveria dar ~metade dos pontos: %d → %d", inf, inf2)
	}
	if sol2 != sol+10 {
		t.Fatalf("10 soldados a mais deveriam dar 10 pontos a mais: %d → %d", sol, sol2)
	}

	// Unidade que some leva seus pontos junto.
	s.Units = s.Units[1:]
	d.Sync(s)
	_, sol3 := d.Count()
	if len(d.units) != len(s.Units) || sol3 != s.TotalSoldiers(sim.Government)+s.TotalSoldiers(sim.Rebels) {
		t.Fatalf("após remover uma unidade: %d grupos para %d unidades, %d pontos", len(d.units), len(s.Units), sol3)
	}
}

// Infectados nunca circulam dentro das zonas seguras; soldados ficam no
// território da sua facção.
func TestDotsRespectTerritory(t *testing.T) {
	s, d := newDotsFixture()
	for step := 0; step < 300; step++ {
		d.Update(s, 1.0/60, 2.5)
	}
	owner := func(x, y float32) sim.Faction {
		return s.Territory.At(int(x)/world.TileSize, int(y)/world.TileSize)
	}
	for i := range d.cells {
		for _, p := range d.cells[i].parts {
			// A partícula anda em linha reta entre destinos permitidos; o destino nunca é zona segura.
			if owner(p.tx, p.ty).Human() {
				t.Fatalf("destino de infectado dentro de zona segura: (%.0f,%.0f)", p.tx, p.ty)
			}
		}
	}
	outside, total := 0, 0
	for _, g := range d.units {
		for _, p := range g.parts {
			total++
			if owner(g.px+p.x, g.py+p.y) != g.faction { // posição relativa ao centro do grupo
				outside++
			}
		}
	}
	if outside > total/20 {
		t.Fatalf("%d de %d soldados fora do próprio território", outside, total)
	}
}

func TestDotsFreezeWhenPaused(t *testing.T) {
	s, d := newDotsFixture()
	before := d.cells[100].parts
	snapshot := append([]particle(nil), before...)
	d.Update(s, 1, 0)
	for i := range snapshot {
		if snapshot[i] != d.cells[100].parts[i] {
			t.Fatal("com o jogo pausado os pontos não deveriam se mover")
		}
	}
}

func TestVerticesCullAndLOD(t *testing.T) {
	_, d := newDotsFixture()
	cam := NewCamera(2048, 1536, 1280, 720)
	inf, sol := d.Count()

	cam.Zoom = 0.4 // mapa inteiro visível (819×614 px numa tela de 1280×720)
	v, idx := d.BuildVertices(cam)
	if len(idx) != len(v)/4*6 {
		t.Fatalf("índices inconsistentes: %d vértices, %d índices", len(v), len(idx))
	}
	if quads := len(v) / 4; quads != inf+2*sol { // soldados: halo + ponto
		t.Fatalf("zoom 0,4: %d quads, esperava %d", quads, inf+2*sol)
	}

	cam.Zoom = 0.3 // muito afastado: metade dos infectados
	v, _ = d.BuildVertices(cam)
	if quads := len(v) / 4; quads > inf/2+2*sol+1 {
		t.Fatalf("zoom 0,3 deveria amostrar os infectados: %d quads", quads)
	}

	cam.Zoom = 4 // perto: só o que está na tela
	v, _ = d.BuildVertices(cam)
	if quads := len(v) / 4; quads >= inf/4 {
		t.Fatalf("zoom 4 deveria descartar pontos fora da tela: %d quads de %d", quads, inf)
	}
}

func TestDotStyleScalesWithZoom(t *testing.T) {
	near, _, _, _ := dotStyle(3)
	far, _, farAlpha, every := dotStyle(0.3)
	if near <= far {
		t.Fatalf("pontos deveriam crescer com o zoom: perto %.1f, longe %.1f", near, far)
	}
	if far < 2.2 || farAlpha >= 0.9 || every != 2 {
		t.Fatalf("afastado: tamanho %.1f, alfa %.2f, amostragem %d", far, farAlpha, every)
	}
}

// Desempenho: atualizar e montar vértices de ~25 mil pontos por quadro.
func BenchmarkDotsFrame25k(b *testing.B) {
	c := world.Generate(1)
	s := sim.NewScenario(c)
	scale := 25000 * InfectedPerDot / s.Infestation.Total()
	for i := range s.Infestation.Count {
		s.Infestation.Count[i] *= scale
	}
	d := NewDots(c, 1)
	d.Sync(s)
	cam := NewCamera(2048, 1536, 1280, 720)
	cam.Zoom = 0.6
	inf, _ := d.Count()
	b.ReportMetric(float64(inf), "pontos")
	b.ResetTimer()
	for i := 0; i < b.N; i++ {
		d.Sync(s)
		d.Update(s, 1.0/60, 1)
		d.BuildVertices(cam)
	}
}

func TestHordesBecomeDots(t *testing.T) {
	s, d := newDotsFixture()
	before, _ := d.Count()
	s.Hordes = append(s.Hordes, sim.Horde{ID: 7, X: 60, Y: 40, Count: 300})
	d.Sync(s)
	after, _ := d.Count()
	if after-before != 300 {
		t.Fatalf("horda de 300 deveria somar 300 pontos: %d → %d", before, after)
	}
	s.Hordes = nil
	d.Sync(s)
	if n, _ := d.Count(); n != before || len(d.hordes) != 0 {
		t.Fatal("horda dispersa deveria levar seus pontos")
	}
}

// Quando a unidade anda, o grupo de pontos inteiro vai junto (centro suave).
func TestMovingGroupFollowsUnit(t *testing.T) {
	s, d := newDotsFixture()
	u := &s.Units[0]
	g := d.units[u.ID]
	u.X += 20
	d.Sync(s)
	for i := 0; i < 120; i++ {
		d.Update(s, 1.0/60, 1)
	}
	want := float32(u.X * world.TileSize)
	if diff := g.px - want; diff > 4 || diff < -4 {
		t.Fatalf("centro do grupo deveria alcançar a unidade: %.1f vs %.1f", g.px, want)
	}
}
