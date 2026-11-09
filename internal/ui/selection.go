package ui

import (
	"fmt"
	"image"
	"image/color"
	"math"
	"strings"

	"github.com/hajimehoshi/ebiten/v2"
	"github.com/hajimehoshi/ebiten/v2/text/v2"

	"aftermath/internal/render"
	"aftermath/internal/sim"
	"aftermath/internal/world"
)

// SelKind é o tipo do que está selecionado.
type SelKind uint8

const (
	SelNone SelKind = iota
	SelDistrict
	SelZone
	SelUnit
	SelInfected
	SelHorde
)

// Selection identifica o que o jogador selecionou. District é sempre o
// bairro relacionado (o da unidade, o do grupo, o do núcleo da zona): é
// nele que ficam as instalações abertas pela seleção.
type Selection struct {
	Kind     SelKind
	District world.DistrictID
	Zone     int         // SelZone: índice em State.Zones
	Unit     int         // SelUnit: Unit.ID
	Tile     world.Point // SelInfected: tile clicado (centro do grupo)
	Horde    int         // SelHorde: Horde.ID
}

// None é a seleção vazia.
var None = Selection{District: world.NoDistrict}

// Pick decide o que está sob um ponto do mundo (em tiles), na ordem de
// prioridade: unidade militar → horda → zona segura → grupo de infectados → bairro.
func Pick(s *sim.State, x, y float64) Selection {
	tx, ty := int(math.Floor(x)), int(math.Floor(y))
	if !s.City.InBounds(tx, ty) {
		return None
	}
	if u := s.UnitAt(x, y); u != nil {
		return Selection{Kind: SelUnit, Unit: u.ID, District: u.District}
	}
	if h := s.HordeAt(x, y); h != nil {
		return Selection{Kind: SelHorde, Horde: h.ID, District: s.City.DistrictAt(tx, ty)}
	}
	if z := s.ZoneAt(tx, ty); z != nil {
		return Selection{Kind: SelZone, Zone: z.ID, District: s.ZoneDistrict(z)}
	}
	if g := s.InfectedGroupAt(tx, ty); g.Count >= sim.MinGroupSize && !s.Territory.At(tx, ty).Human() {
		return Selection{Kind: SelInfected, Tile: world.Point{X: tx, Y: ty}, District: s.City.DistrictAt(tx, ty)}
	}
	if d := s.City.DistrictAt(tx, ty); d != world.NoDistrict {
		return Selection{Kind: SelDistrict, District: d}
	}
	return None
}

// Valid informa se a seleção ainda aponta para algo que existe
// (unidades podem ser destruídas, zonas perdidas).
func (sel Selection) Valid(s *sim.State) bool {
	switch sel.Kind {
	case SelUnit:
		return s.UnitByID(sel.Unit) != nil
	case SelHorde:
		return s.HordeByID(sel.Horde) != nil
	case SelZone:
		return sel.Zone < len(s.Zones) && len(s.Territory.ZoneTiles(s.Zones[sel.Zone])) > 0
	case SelInfected, SelDistrict:
		return s.City.District(sel.District) != nil || sel.Kind == SelInfected
	}
	return false
}

// Describe é um resumo de uma linha (barra inferior, ao passar o mouse).
func (sel Selection) Describe(s *sim.State) string {
	switch sel.Kind {
	case SelUnit:
		if u := s.UnitByID(sel.Unit); u != nil {
			return fmt.Sprintf("%s (%s) · %d soldados · %s", u.Kind, u.Faction, u.Soldiers, strings.ToLower(u.State.String()))
		}
	case SelZone:
		z := &s.Zones[sel.Zone]
		_, lvl := s.ZoneThreat(z)
		return fmt.Sprintf("%s · %s · ameaça %s", z.Name, z.Owner, strings.ToLower(lvl.String()))
	case SelInfected:
		g := s.InfectedGroupAt(sel.Tile.X, sel.Tile.Y)
		return fmt.Sprintf("Infectados · ~%d · %s", roundTo(g.Count, 10), strings.ToLower(g.Size()))
	case SelHorde:
		if h := s.HordeByID(sel.Horde); h != nil {
			return fmt.Sprintf("Horda · ~%d infectados · %s %s", roundTo(h.Count, 10), strings.ToLower(h.State.String()), s.Zones[max(0, h.Target)].Name)
		}
	case SelDistrict:
		d := s.City.District(sel.District)
		st := s.District(sel.District)
		return fmt.Sprintf("%s · %s · infecção %.0f%%", d.Name, st.Controller, st.Infection*100)
	}
	return ""
}

// Highlight traduz a seleção no destaque desenhado sobre o mapa.
func (sel Selection) Highlight(s *sim.State) render.Highlight {
	h := render.Highlight{District: world.NoDistrict, ZoneOwner: sim.Neutral}
	switch sel.Kind {
	case SelDistrict:
		h.District = sel.District
	case SelZone:
		h.ZoneOwner = s.Zones[sel.Zone].Owner
	case SelUnit:
		if u := s.UnitByID(sel.Unit); u != nil {
			h.Circle, h.CX, h.CY, h.R = true, u.X, u.Y, sim.UnitRadius(u.Soldiers)+0.6
			h.Color = render.FactionColor(u.Faction)
			if u.HasTarget {
				h.Route, h.TX, h.TY = true, u.TargetX, u.TargetY
			}
		}
	case SelHorde:
		if hd := s.HordeByID(sel.Horde); hd != nil {
			h.Circle, h.CX, h.CY, h.R = true, hd.X, hd.Y, sim.HordeRadius(hd.Count)+0.8
			h.Color = render.FactionColor(sim.Infected)
			if hd.State == sim.HordeMigrating && hd.Target >= 0 {
				z := s.Zones[hd.Target]
				h.Route, h.TX, h.TY = true, float64(z.Core.X)+0.5, float64(z.Core.Y)+0.5
			}
		}
	case SelInfected:
		g := s.InfectedGroupAt(sel.Tile.X, sel.Tile.Y)
		r := s.Infestation.CellRect(g.Cells[0])
		last := s.Infestation.CellRect(g.Cells[len(g.Cells)-1])
		h.HasArea, h.Area = true, world.Rect{X: r.X, Y: r.Y, W: last.X + last.W - r.X, H: last.Y + last.H - r.Y}
		h.Color = render.FactionColor(sim.Infected)
	}
	return h
}

// panelLayout são as áreas do painel de seleção.
type panelLayout struct {
	rect       image.Rectangle // fundo do painel (altura conforme o conteúdo)
	manage     []manageButton  // "Gerenciar" de cada instalação
	toDistrict image.Rectangle // "Ver bairro" (painel de infectados)
	detach     image.Rectangle // "Formar patrulha" (painel de unidade do jogador)
	detachCmd  sim.Command
	detachErr  error
	build      []cmdButton // "Construir" de cada instalação que falta
}

// cmdButton é um botão que executa um comando (habilitado se err == nil).
type cmdButton struct {
	rect image.Rectangle
	cmd  sim.Command
	err  error
}

// manageButton é um botão "Gerenciar" de uma instalação.
type manageButton struct {
	rect image.Rectangle
	kind sim.FacilityKind
}

// selectionPanel desenha o painel da seleção atual. Com dst nil, só mede.
// Mede primeiro para saber a altura do fundo e então desenha por cima.
func (u *UI) selectionPanel(dst *ebiten.Image, v View) panelLayout {
	l := u.panelBody(nil, v)
	l.rect = image.Rect(u.panel.Min.X, u.panel.Min.Y, u.panel.Max.X, min(u.panel.Max.Y, l.rect.Max.Y+14))
	if dst != nil {
		panel(dst, l.rect)
		u.panelBody(dst, v)
	}
	return l
}

func (u *UI) panelBody(dst *ebiten.Image, v View) panelLayout {
	c := &column{u: u, dst: dst, x0: float64(u.panel.Min.X + 16), x1: float64(u.panel.Max.X - 16), y: float64(u.panel.Min.Y + 12)}
	var l panelLayout
	u.button(dst, u.closeButton, "×", v.mouse(), true, false)
	switch v.Sel.Kind {
	case SelDistrict:
		l = u.districtBody(c, v)
	case SelZone:
		l = u.zoneBody(c, v)
	case SelUnit:
		l = u.unitBody(c, v)
	case SelHorde:
		u.hordeBody(c, v)
	case SelInfected:
		l = u.infectedBody(c, v)
	}
	l.rect.Max.Y = int(c.y)
	return l
}

// header escreve título e subtítulo do painel; o título pode ter cor própria.
func (c *column) header(title, subtitle string, clr color.Color) {
	drawText(c.dst, title, c.u.theme.Face(20, true), c.x0, c.y, clr, text.AlignStart)
	c.y += 28
	drawText(c.dst, subtitle, c.u.theme.Face(14, false), c.x0, c.y, colMuted, text.AlignStart)
	c.y += 26
}

// chip escreve um quadradinho colorido seguido de texto.
func (c *column) chip(clr color.RGBA, label string) {
	fillRect(c.dst, image.Rect(int(c.x0), int(c.y)+3, int(c.x0)+12, int(c.y)+15), clr)
	drawText(c.dst, label, c.u.theme.Face(14, false), c.x0+20, c.y, clr, text.AlignStart)
	c.y += 20
}

func (u *UI) unitBody(c *column, v View) panelLayout {
	var l panelLayout
	un := v.State.UnitByID(v.Sel.Unit)
	if un == nil {
		return l
	}
	title := un.Kind.String()
	if un.Raid {
		title = "Grupo de incursão"
	}
	c.header(title, "Unidade militar · "+un.Faction.String(), colText)
	c.section("FACÇÃO")
	c.chip(render.FactionColor(un.Faction), un.Faction.String())
	c.y += 6
	c.section("TROPA")
	c.row("Soldados", fmt.Sprint(un.Soldiers), colText)
	bar(c.dst, c.x0, c.y+4, c.x1-c.x0-110, 10, un.Training, colGood)
	drawText(c.dst, fmt.Sprintf("Treino %.0f%%", un.Training*100), u.theme.Face(14, false), c.x1, c.y, colText, text.AlignEnd)
	c.y += 22
	bar(c.dst, c.x0, c.y+4, c.x1-c.x0-110, 10, un.Equipment, colAccent)
	drawText(c.dst, fmt.Sprintf("Equipamento %.0f%%", un.Equipment*100), u.theme.Face(14, false), c.x1, c.y, colText, text.AlignEnd)
	c.y += 22
	c.row("Estado", un.State.String(), colText)
	c.note(v.State.FieldStatus(un), colAccent)
	c.y += 6
	c.section("LOCALIZAÇÃO")
	where := "Fora dos bairros"
	if d := v.City.District(un.District); d != nil {
		where = d.Name
	}
	c.row("Bairro", where, colText)
	p := un.Tile()
	if z := v.State.ZoneAt(p.X, p.Y); z != nil {
		c.row("Zona", z.Name, render.FactionColor(z.Owner))
	} else {
		c.row("Zona", "Fora das zonas seguras", colBad)
	}
	if un.HasTarget {
		dist := math.Hypot(un.TargetX-un.X, un.TargetY-un.Y)
		c.row("Destino", fmt.Sprintf("%.0f tiles · ~%.0fh", dist, math.Ceil(dist/sim.UnitSpeed)), colText)
	}
	if un.Faction == v.State.Player {
		c.y += 6
		c.section("ORDENS")
		c.note("Clique direito no mapa: mover. Em campo, a unidade combate os infectados em volta; parada numa área limpa junto à fronteira, a zona avança até ela.", colMuted)
		c.y += 4
		n := min(10, un.Soldiers)
		cmd := sim.DetachPatrol{Unit: un.ID, Soldiers: n}
		l.detach = image.Rect(int(c.x0), int(c.y), int(c.x1), int(c.y)+30)
		l.detachCmd, l.detachErr = cmd, cmd.Validate(v.State)
		u.button(c.dst, l.detach, fmt.Sprintf("Formar patrulha de %d soldados", n), v.mouse(), l.detachErr == nil, false)
		c.y += 38
	}
	return l
}

func (u *UI) hordeBody(c *column, v View) {
	h := v.State.HordeByID(v.Sel.Horde)
	if h == nil {
		return
	}
	c.header("Horda", "Infectados · "+h.State.String(), render.FactionColor(sim.Infected))
	c.section("HORDA")
	c.row("Quantidade estimada", fmt.Sprintf("~%d", roundTo(h.Count, 10)), colText)
	c.row("Estado", h.State.String(), colBad)
	if h.Target >= 0 {
		z := v.State.Zones[h.Target]
		c.row("Alvo", z.Name, lighten(render.FactionColor(z.Owner)))
		c.row("Distância do alvo", fmt.Sprintf("%.0f tiles", math.Hypot(float64(z.Core.X)-h.X, float64(z.Core.Y)-h.Y)), colText)
	}
	c.y += 4
	c.note("Hordas se formam nas maiores concentrações e marcham até a zona segura mais próxima. Reforce a defesa: soldados treinados e munição.", colMuted)
}

func (u *UI) infectedBody(c *column, v View) panelLayout {
	var l panelLayout
	g := v.State.InfectedGroupAt(v.Sel.Tile.X, v.Sel.Tile.Y)
	c.header("Infectados", "Grupo · "+g.Size(), render.FactionColor(sim.Infected))
	c.section("GRUPO")
	c.row("Quantidade estimada", fmt.Sprintf("~%d", roundTo(g.Count, 10)), colText)
	c.row("Tamanho", g.Size(), colText)
	c.row("Movimentação", g.Movement(), colText)
	c.y += 6
	c.section("REGIÃO")
	region := "Avenida"
	if d := v.City.District(g.District); d != nil {
		region = d.Name
		c.row("Bairro", region, colText)
		st := v.State.District(g.District)
		c.row("Infecção do bairro", fmt.Sprintf("%.0f%% · %s", st.Infection*100, st.InfectionLevel()), colText)
		c.y += 8
		l.toDistrict = image.Rect(int(c.x0), int(c.y), int(c.x1), int(c.y)+30)
		u.button(c.dst, l.toDistrict, "Ver bairro "+region, v.mouse(), true, false)
		c.y += 38
	} else {
		c.row("Local", region, colText)
	}
	c.note("A simulação acompanha os infectados por região; cada ponto verde é um infectado.", colMuted)
	return l
}

func (u *UI) zoneBody(c *column, v View) panelLayout {
	var l panelLayout
	z := &v.State.Zones[v.Sel.Zone]
	light := lighten(render.FactionColor(z.Owner))
	c.header(z.Name, "Zona segura · "+z.Owner.String(), light)

	c.section("SITUAÇÃO")
	c.chip(render.FactionColor(z.Owner), z.Owner.String())
	if d := v.City.District(v.Sel.District); d != nil {
		c.row("Área", fmt.Sprintf("%.0f%% de %s", v.State.Share(z.Owner, d.ID)*100, d.Name), colText)
	}
	c.row("População", fmt.Sprint(v.State.ZonePopulation(z)), colText)
	near, lvl := v.State.ZoneThreat(z)
	lc := colText
	switch lvl {
	case sim.ThreatHigh:
		lc = colAccent
	case sim.ThreatCritical:
		lc = colBad
	}
	c.row("Nível de ameaça", lvl.String(), lc)
	c.note(fmt.Sprintf("~%d infectados a até %d tiles da fronteira.", roundTo(near, 10), sim.ThreatRadius), colMuted)
	if z.Owner == v.State.Player {
		c.row("Contágio", strings.Replace(fmt.Sprintf("~%.1f casos/dia", v.State.ContagionPerDay(z)), ".", ",", 1), colText)
	}
	if n := v.State.HostilesNear(z); n > 0 {
		c.row("Tropas hostis por perto", fmt.Sprintf("%d soldados", n), colBad)
	}
	c.y += 6

	c.section("PRESENÇA MILITAR")
	units := v.State.ZoneUnits(z)
	if len(units) == 0 {
		c.note("Nenhuma tropa dentro da zona.", colBad)
	}
	for _, un := range units {
		c.row(un.Kind.String(), fmt.Sprintf("%d soldados · treino %.0f%%", un.Soldiers, un.Training*100), colText)
	}
	c.y += 6

	d := v.Sel.District
	l.manage, l.build = u.facilityList(c, v, d, z.Owner == v.State.Player)
	return l
}

// facilityList escreve as instalações do bairro; para o jogador, com
// "Gerenciar" nas existentes e "Construir" nas que faltam.
func (u *UI) facilityList(c *column, v View, d world.DistrictID, own bool) ([]manageButton, []cmdButton) {
	var out []manageButton
	var builds []cmdButton
	st := v.State.District(d)
	c.section("INSTALAÇÕES")
	if len(st.Facilities) == 0 {
		c.note("Nenhuma", colMuted)
	}
	body := u.theme.Face(14, false)
	for _, f := range st.Facilities {
		drawText(c.dst, shortName(f.Kind), body, c.x0, c.y+3, colText, text.AlignStart)
		lvl := fmt.Sprintf("Nível %d", f.Level)
		if f.UnderConstruction() {
			lvl = fmt.Sprintf("Em obras · %dh", f.BuildLeft)
		}
		drawText(c.dst, lvl, body, c.x1-100, c.y+3, colMuted, text.AlignEnd)
		if own && sim.Implemented(f.Kind) {
			r := image.Rect(int(c.x1)-90, int(c.y), int(c.x1), int(c.y)+24)
			u.button(c.dst, r, "Gerenciar", v.mouse(), true, false)
			out = append(out, manageButton{r, f.Kind})
		}
		c.y += 28
	}
	if !own {
		return out, nil
	}
	first := true
	for _, k := range sim.Buildable {
		if st.Facility(k) != nil {
			continue
		}
		if first {
			c.y += 4
			c.section("CONSTRUIR")
			first = false
		}
		cmd := sim.BuildFacility{District: d, Kind: k}
		err := cmd.Validate(v.State)
		// Nome, custo e botão numa linha só, para o painel caber na tela.
		drawText(c.dst, shortName(k), body, c.x0, c.y+3, colText, text.AlignStart)
		cost := &column{u: u, dst: c.dst, x0: c.x0 + 98, x1: c.x1 - 96, y: c.y + 3}
		cost.costLine(sim.BuildCost(k), v.State.Stock[v.State.Player])
		r := image.Rect(int(c.x1)-90, int(c.y), int(c.x1), int(c.y)+24)
		u.button(c.dst, r, "Construir", v.mouse(), err == nil, false)
		builds = append(builds, cmdButton{r, cmd, err})
		c.y += 28
	}
	return out, builds
}

// lighten clareia uma cor (para textos na cor da facção sobre fundo escuro).
func lighten(c color.RGBA) color.RGBA {
	l := func(v uint8) uint8 { return uint8(min(255, int(v)+90)) } // em int: uint8 estouraria
	return color.RGBA{l(c.R), l(c.G), l(c.B), 255}
}

// shortName é o nome da instalação para listas estreitas.
func shortName(k sim.FacilityKind) string {
	switch k {
	case sim.Research:
		return "Pesquisa"
	case sim.Logistics:
		return "Logística"
	}
	return k.String()
}
