package ui

import (
	"image"
	"testing"

	"aftermath/internal/render"
	"aftermath/internal/sim"
	"aftermath/internal/world"
)

func center(r image.Rectangle) image.Point { return r.Min.Add(r.Size().Div(2)) }

// fixture monta uma UI 1280×720 e uma visão sem seleção.
func fixture(t *testing.T) (*UI, View) {
	t.Helper()
	u := New()
	u.Layout(1280, 720)
	c := world.Generate(1)
	return u, View{City: c, State: sim.NewScenario(c), Hover: None, Sel: None}
}

func playerBase(v View) world.DistrictID { return v.State.Owned(v.State.Player)[0] }

func TestClickModeButtons(t *testing.T) {
	u, v := fixture(t)
	for i, r := range u.modeButtons {
		p := center(r)
		a := u.Click(p.X, p.Y, v)
		if a.Kind != ActSetMode || a.Mode != render.MapMode(i) {
			t.Fatalf("botão %d devolveu %+v", i, a)
		}
	}
}

func TestCloseButtonOnlyWhenPanelOpen(t *testing.T) {
	u, v := fixture(t)
	p := center(u.closeButton)
	if a := u.Click(p.X, p.Y, v); a.Kind != ActNone {
		t.Fatalf("com painel fechado não deveria haver ação, obteve %+v", a)
	}
	v.Sel = Selection{Kind: SelDistrict, District: 0}
	if a := u.Click(p.X, p.Y, v); a.Kind != ActClosePanel {
		t.Fatalf("com painel aberto esperava fechar, obteve %+v", a)
	}
}

// Cliques sobre a interface não podem vazar para o mapa, e vice-versa.
func TestHit(t *testing.T) {
	u, v := fixture(t)
	p := center(u.panel)
	if !u.Hit(640, 10, v) || !u.Hit(640, 715, v) {
		t.Error("barras superior e inferior devem capturar o clique")
	}
	if u.Hit(p.X, p.Y, v) {
		t.Error("com painel fechado, a área do painel é mapa")
	}
	v.Sel = Selection{Kind: SelDistrict, District: 0}
	if !u.Hit(p.X, p.Y, v) || u.Hit(400, 400, v) {
		t.Error("painel aberto captura só a própria área")
	}
	v.FacilityOpen = true
	if !u.Hit(400, 400, v) {
		t.Error("com a tela de instalação aberta, a interface captura tudo")
	}
}

// Só os bairros do jogador oferecem "Gerenciar".
func TestManageButtonsOnlyForPlayer(t *testing.T) {
	u, v := fixture(t)
	v.Sel = Selection{Kind: SelDistrict, District: playerBase(v)}
	l := u.selectionPanel(nil, v)
	if len(l.manage) != 2 {
		t.Fatalf("esperava Gerenciar para quartel e abrigo, obteve %d botões", len(l.manage))
	}
	for _, m := range l.manage {
		p := center(m.rect)
		if a := u.Click(p.X, p.Y, v); a.Kind != ActOpenFacility || a.Facility != m.kind {
			t.Fatalf("Gerenciar %v devolveu %+v", m.kind, a)
		}
		if !m.rect.In(u.panel) {
			t.Fatalf("botão %v fora do painel: %v", m.kind, m.rect)
		}
	}
	for i, d := range v.State.Districts {
		if d.Controller != v.State.Player {
			v.Sel = Selection{Kind: SelDistrict, District: world.DistrictID(i)}
			if n := len(u.selectionPanel(nil, v).manage); n != 0 {
				t.Fatalf("bairro %d não é do jogador e tem %d botões Gerenciar", i, n)
			}
		}
	}
}

func TestFacilityWindowUpgradeButton(t *testing.T) {
	u, v := fixture(t)
	v.Sel = Selection{Kind: SelDistrict, District: playerBase(v)}
	v.FacilityOpen, v.Facility = true, sim.Barracks
	l := u.drawFacilityWindow(nil, v)
	if !l.upgrade.In(u.window) || !l.close.In(u.window) {
		t.Fatal("botões fora da janela")
	}

	p := center(l.upgrade)
	a := u.Click(p.X, p.Y, v)
	if a.Kind != ActCommand {
		t.Fatalf("com recursos suficientes esperava comando, obteve %+v", a)
	}
	if c, ok := a.Command.(sim.UpgradeFacility); !ok || c.Kind != sim.Barracks || c.District != v.Sel.District {
		t.Fatalf("comando errado: %+v", a.Command)
	}

	// Sem recursos: botão desabilitado, clique não gera comando.
	v.State.Stock[v.State.Player] = sim.Resources{}
	if a := u.Click(p.X, p.Y, v); a.Kind != ActNone {
		t.Fatalf("sem recursos o botão deveria estar desabilitado, obteve %+v", a)
	}
	if u.drawFacilityWindow(nil, v).upgradeErr == nil {
		t.Fatal("deveria haver motivo para o botão desabilitado")
	}
}

func TestFacilityWindowCloses(t *testing.T) {
	u, v := fixture(t)
	v.Sel = Selection{Kind: SelDistrict, District: playerBase(v)}
	v.FacilityOpen, v.Facility = true, sim.Shelter
	l := u.drawFacilityWindow(nil, v)
	for _, p := range []image.Point{center(l.close), {5, 300}} { // botão × e fora da janela
		if a := u.Click(p.X, p.Y, v); a.Kind != ActCloseFacility {
			t.Fatalf("clique em %v deveria fechar, obteve %+v", p, a)
		}
	}
	// Clique dentro da janela, fora dos botões, não faz nada (nem passa para o mapa).
	p := image.Pt(u.window.Min.X+30, u.window.Min.Y+120)
	if a := u.Click(p.X, p.Y, v); a.Kind != ActNone {
		t.Fatalf("clique neutro devolveu %+v", a)
	}
}

func TestLayoutFollowsWindowSize(t *testing.T) {
	u, _ := fixture(t)
	u.Layout(1920, 1080)
	if u.panel.Max.X != 1920-margin || u.bottomBar.Max.Y != 1080 {
		t.Fatalf("layout não acompanhou a janela: painel %v, barra %v", u.panel, u.bottomBar)
	}
	if c := center(u.window); c.X != 960 {
		t.Fatalf("janela de instalação deveria ficar centralizada, centro %v", c)
	}
}

func TestFormatting(t *testing.T) {
	cases := map[float64]string{4: "+4,0", -6.1: "-6,1", 0.01: "0", -0.04: "0"}
	for v, want := range cases {
		if got := fmtSigned(v); got != want {
			t.Errorf("fmtSigned(%v) = %q, esperava %q", v, got, want)
		}
	}
	if got := fmtAmount(119.9999); got != "119" {
		t.Errorf("fmtAmount deveria truncar: %q", got)
	}
}

func TestTimeControls(t *testing.T) {
	u, v := fixture(t)
	p := center(u.pauseButton)
	if a := u.Click(p.X, p.Y, v); a.Kind != ActTogglePause {
		t.Fatalf("botão de pausa devolveu %+v", a)
	}
	for i, r := range u.speedPips {
		p := center(r)
		if a := u.Click(p.X, p.Y, v); a.Kind != ActSetSpeed || a.Speed != sim.Speed(i+1) {
			t.Fatalf("velocidade %d devolveu %+v", i+1, a)
		}
	}
	// Bloco de tempo não pode se sobrepor aos recursos, mesmo na largura mínima.
	u.Layout(1200, 640)
	if last := u.resources[sim.NumResources-1]; last.Max.X > 1200-timeW {
		t.Fatalf("recursos (até x=%d) invadem o bloco de tempo (x=%d)", last.Max.X, 1200-timeW)
	}
}

func TestRecruitButton(t *testing.T) {
	u, v := fixture(t)
	v.Sel = Selection{Kind: SelDistrict, District: playerBase(v)}
	v.FacilityOpen, v.Facility = true, sim.Barracks
	l := u.drawFacilityWindow(nil, v)
	if l.recruit.Empty() || !l.recruit.In(u.window) || l.recruit.Overlaps(l.upgrade) {
		t.Fatalf("botão de recrutar mal posicionado: %v (melhoria %v)", l.recruit, l.upgrade)
	}
	p := center(l.recruit)
	a := u.Click(p.X, p.Y, v)
	if c, ok := a.Command.(sim.Recruit); a.Kind != ActCommand || !ok || c.District != v.Sel.District {
		t.Fatalf("recrutar devolveu %+v", a)
	}
	// Abrigo não recruta.
	v.Facility = sim.Shelter
	if l := u.drawFacilityWindow(nil, v); !l.recruit.Empty() {
		t.Fatal("o abrigo não deveria ter botão de recrutar")
	}
}

// Durante a obra, o botão de melhoria fica desabilitado.
func TestUpgradeDisabledWhileBuilding(t *testing.T) {
	u, v := fixture(t)
	v.Sel = Selection{Kind: SelDistrict, District: playerBase(v)}
	v.FacilityOpen, v.Facility = true, sim.Shelter
	if err := v.State.Apply(sim.UpgradeFacility{District: v.Sel.District, Kind: sim.Shelter}); err != nil {
		t.Fatal(err)
	}
	l := u.drawFacilityWindow(nil, v)
	p := center(l.upgrade)
	if a := u.Click(p.X, p.Y, v); a.Kind != ActNone {
		t.Fatalf("durante a obra o botão deveria estar desabilitado, obteve %+v", a)
	}
}

// Prioridade do clique: unidade → zona → infectados → bairro.
func TestPickPriority(t *testing.T) {
	_, v := fixture(t)
	s := v.State
	gov := s.Units[len(s.Units)-1] // guarnição do governo (criada por último no cenário)
	for _, u := range s.Units {
		if u.Faction == sim.Government {
			gov = u
		}
	}
	if sel := Pick(s, gov.X, gov.Y); sel.Kind != SelUnit || sel.Unit != gov.ID {
		t.Fatalf("clique sobre a guarnição deveria selecionar a unidade: %+v", sel)
	}
	// Um tile da zona longe das unidades seleciona a zona.
	z := s.Zones[0]
	var inZone world.Point
	for _, p := range s.Territory.ZoneTiles(z) {
		if s.UnitAt(float64(p.X)+0.5, float64(p.Y)+0.5) == nil {
			inZone = p
			break
		}
	}
	if sel := Pick(s, float64(inZone.X)+0.5, float64(inZone.Y)+0.5); sel.Kind != SelZone || sel.Zone != z.ID {
		t.Fatalf("clique na zona deveria selecioná-la: %+v", sel)
	}
	// Área infestada densa seleciona o grupo de infectados.
	h := s.City.Districts[0]
	for _, d := range s.City.Districts {
		if d.Kind == world.Hospital {
			h = d
		}
	}
	c := h.Bounds.Center()
	if sel := Pick(s, float64(c.X)+0.5, float64(c.Y-8)+0.5); sel.Kind != SelInfected || sel.District != h.ID {
		t.Fatalf("clique no hospital deveria selecionar infectados: %+v", sel)
	}
	// Sem infectados por perto, cai no bairro.
	for i := range s.Infestation.Count {
		s.Infestation.Count[i] = 0
	}
	if sel := Pick(s, float64(c.X)+0.5, float64(c.Y-8)+0.5); sel.Kind != SelDistrict || sel.District != h.ID {
		t.Fatalf("sem infectados o clique deveria selecionar o bairro: %+v", sel)
	}
	if sel := Pick(s, -5, 3); sel.Kind != SelNone {
		t.Fatal("fora do mapa não seleciona nada")
	}
}

// A zona do jogador mostra as instalações do bairro do núcleo, com Gerenciar.
func TestZonePanelManagesFacilities(t *testing.T) {
	u, v := fixture(t)
	z := &v.State.Zones[0]
	v.Sel = Selection{Kind: SelZone, Zone: z.ID, District: v.State.ZoneDistrict(z)}
	l := u.selectionPanel(nil, v)
	if len(l.manage) != 2 {
		t.Fatalf("zona do governo deveria oferecer Gerenciar para 2 instalações, obteve %d", len(l.manage))
	}
	p := center(l.manage[0].rect)
	if a := u.Click(p.X, p.Y, v); a.Kind != ActOpenFacility {
		t.Fatalf("Gerenciar na zona devolveu %+v", a)
	}
	// Zona rebelde: sem botões.
	rz := &v.State.Zones[1]
	v.Sel = Selection{Kind: SelZone, Zone: rz.ID, District: v.State.ZoneDistrict(rz)}
	if n := len(u.selectionPanel(nil, v).manage); n != 0 {
		t.Fatalf("zona rebelde não deveria ter Gerenciar: %d", n)
	}
}

func TestInfectedPanelLinksToDistrict(t *testing.T) {
	u, v := fixture(t)
	d := v.City.Districts[1]
	c := d.Bounds.Center()
	v.Sel = Selection{Kind: SelInfected, Tile: c, District: d.ID}
	l := u.selectionPanel(nil, v)
	if l.toDistrict.Empty() || !l.toDistrict.In(l.rect) {
		t.Fatalf("botão Ver bairro ausente ou fora do painel: %v em %v", l.toDistrict, l.rect)
	}
	p := center(l.toDistrict)
	a := u.Click(p.X, p.Y, v)
	if a.Kind != ActSelect || a.Select.Kind != SelDistrict || a.Select.District != d.ID {
		t.Fatalf("Ver bairro devolveu %+v", a)
	}
}

// O painel tem a altura do conteúdo: o de uma unidade é bem menor que o de um bairro.
func TestPanelHeightFollowsContent(t *testing.T) {
	u, v := fixture(t)
	v.Sel = Selection{Kind: SelUnit, Unit: v.State.Units[0].ID, District: v.State.Units[0].District}
	unit := u.selectionPanel(nil, v).rect
	v.Sel = Selection{Kind: SelDistrict, District: playerBase(v)}
	district := u.selectionPanel(nil, v).rect
	if unit.Dy() >= district.Dy() || unit.Dy() < 150 {
		t.Fatalf("alturas: unidade %d, bairro %d", unit.Dy(), district.Dy())
	}
	// Fora do painel curto (mas dentro da área máxima), o clique vai para o mapa.
	below := image.Pt(unit.Min.X+20, unit.Max.Y+20)
	v.Sel = Selection{Kind: SelUnit, Unit: v.State.Units[0].ID, District: v.State.Units[0].District}
	if u.Hit(below.X, below.Y, v) {
		t.Fatal("abaixo do painel curto o clique deveria ir para o mapa")
	}
}

func TestSelectionValidity(t *testing.T) {
	_, v := fixture(t)
	s := v.State
	sel := Selection{Kind: SelUnit, Unit: s.Units[0].ID}
	if !sel.Valid(s) {
		t.Fatal("unidade existente deveria ser válida")
	}
	s.Units = s.Units[1:]
	if sel.Valid(s) {
		t.Fatal("unidade removida deveria invalidar a seleção")
	}
	if None.Valid(s) {
		t.Fatal("seleção vazia não é válida")
	}
}

func TestPickHordeBeforeZoneAndInfected(t *testing.T) {
	_, v := fixture(t)
	s := v.State
	z := s.Zones[0]
	s.Hordes = []sim.Horde{{ID: 3, X: float64(z.Core.X) + 6, Y: float64(z.Core.Y), Count: 400, State: sim.HordeAttacking}}
	sel := Pick(s, float64(z.Core.X)+6, float64(z.Core.Y))
	if sel.Kind != SelHorde || sel.Horde != 3 || !sel.Valid(s) {
		t.Fatalf("clique na horda deveria selecioná-la: %+v", sel)
	}
	v.Sel = sel
	if l := u0(t).selectionPanel(nil, v); l.rect.Dy() < 150 {
		t.Fatalf("painel da horda vazio: %v", l.rect)
	}
	if h := sel.Highlight(s); !h.Circle {
		t.Fatal("horda selecionada deveria ganhar círculo")
	}
	s.Hordes = nil
	if sel.Valid(s) {
		t.Fatal("horda dispersa deveria invalidar a seleção")
	}
}

func u0(t *testing.T) *UI { u, _ := fixture(t); return u }

func TestDetachButtonOnlyForPlayerUnits(t *testing.T) {
	u, v := fixture(t)
	for _, un := range v.State.Units {
		v.Sel = Selection{Kind: SelUnit, Unit: un.ID, District: un.District}
		l := u.selectionPanel(nil, v)
		if un.Faction != v.State.Player {
			if !l.detach.Empty() {
				t.Fatalf("unidade rebelde não deveria ter Formar patrulha")
			}
			continue
		}
		if l.detach.Empty() || !l.detach.In(l.rect) {
			t.Fatalf("botão Formar patrulha ausente ou fora do painel: %v", l.detach)
		}
		p := center(l.detach)
		a := u.Click(p.X, p.Y, v)
		if c, ok := a.Command.(sim.DetachPatrol); a.Kind != ActCommand || !ok || c.Unit != un.ID || c.Soldiers != 10 {
			t.Fatalf("Formar patrulha devolveu %+v", a)
		}
	}
}

func TestRouteHighlightForMovingUnit(t *testing.T) {
	_, v := fixture(t)
	s := v.State
	var id int
	for _, un := range s.Units {
		if un.Faction == sim.Government {
			id = un.ID
		}
	}
	if err := s.Apply(sim.MoveUnit{Unit: id, X: 30, Y: 60}); err != nil {
		t.Fatal(err)
	}
	h := Selection{Kind: SelUnit, Unit: id}.Highlight(s)
	if !h.Route || h.TX != 30.5 || h.TY != 60.5 {
		t.Fatalf("unidade em movimento deveria mostrar a rota: %+v", h)
	}
}

func TestBuildButtons(t *testing.T) {
	u, v := fixture(t)
	z := &v.State.Zones[0]
	for _, sel := range []Selection{
		{Kind: SelZone, Zone: z.ID, District: v.State.ZoneDistrict(z)},
		{Kind: SelDistrict, District: v.State.ZoneDistrict(z)},
	} {
		v.Sel = sel
		l := u.selectionPanel(nil, v)
		if len(l.build) != len(sim.Buildable) {
			t.Fatalf("%v: esperava %d botões Construir, obteve %d", sel.Kind, len(sim.Buildable), len(l.build))
		}
		for _, b := range l.build {
			if !b.rect.In(l.rect) {
				t.Fatalf("%v: botão Construir fora do painel visível: %v em %v", sel.Kind, b.rect, l.rect)
			}
		}
		p := center(l.build[0].rect)
		if a := u.Click(p.X, p.Y, v); a.Kind != ActCommand {
			t.Fatalf("Construir devolveu %+v", a)
		} else if c, ok := a.Command.(sim.BuildFacility); !ok || c.Kind != sim.Buildable[0] {
			t.Fatalf("comando errado: %+v", a.Command)
		}
	}
	// Bairro rebelde: nada para construir.
	rz := &v.State.Zones[1]
	v.Sel = Selection{Kind: SelZone, Zone: rz.ID, District: v.State.ZoneDistrict(rz)}
	if n := len(u.selectionPanel(nil, v).build); n != 0 {
		t.Fatalf("zona rebelde não deveria oferecer construção: %d", n)
	}
}

func TestResearchProjectButtons(t *testing.T) {
	u, v := fixture(t)
	s := v.State
	id := playerBase(v)
	s.Stock[s.Player] = sim.Resources{900, 900, 900, 900, 900}
	if err := s.Apply(sim.BuildFacility{District: id, Kind: sim.Research}); err != nil {
		t.Fatal(err)
	}
	f := s.District(id).Facility(sim.Research)
	f.Level, f.BuildLeft = 1, 0 // obra pronta
	v.Sel = Selection{Kind: SelDistrict, District: id}
	v.FacilityOpen, v.Facility = true, sim.Research
	l := u.drawFacilityWindow(nil, v)
	if len(l.projects) != int(sim.NumResearch) {
		t.Fatalf("esperava %d projetos, obteve %d", sim.NumResearch, len(l.projects))
	}
	for _, b := range l.projects {
		if !b.rect.In(u.window) {
			t.Fatalf("botão de projeto fora da janela: %v", b.rect)
		}
	}
	p := center(l.projects[0].rect)
	a := u.Click(p.X, p.Y, v)
	if c, ok := a.Command.(sim.StartResearch); a.Kind != ActCommand || !ok || c.Project != 0 {
		t.Fatalf("Pesquisar devolveu %+v", a)
	}
}
