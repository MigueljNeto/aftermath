package ui

import (
	"fmt"
	"image"
	"image/color"
	"strings"

	"github.com/hajimehoshi/ebiten/v2"
	"github.com/hajimehoshi/ebiten/v2/text/v2"

	"aftermath/internal/render"
	"aftermath/internal/sim"
)

// facilityLayout são as áreas clicáveis da tela de instalação.
type facilityLayout struct {
	close image.Rectangle

	upgrade    image.Rectangle
	upgradeCmd sim.Command
	upgradeErr error // motivo de o botão estar desabilitado (nil = habilitado)

	recruit    image.Rectangle // vazio se a instalação não recruta
	recruitCmd sim.Command
	recruitErr error

	projects []cmdButton // "Pesquisar" de cada projeto (centro de pesquisa)
}

func fmtStat(s sim.Stat) string {
	if s.Format == sim.StatPercent {
		return fmt.Sprintf("%.0f%%", s.Value*100)
	}
	return fmt.Sprintf("%.0f", s.Value)
}

// capitalize põe a primeira letra em maiúscula (mensagens de erro vêm em minúsculas).
func capitalize(s string) string {
	if s == "" {
		return s
	}
	r := []rune(s)
	return strings.ToUpper(string(r[0])) + string(r[1:])
}

// column é um cursor vertical de texto dentro de uma coluna da janela.
type column struct {
	u      *UI
	dst    *ebiten.Image
	x0, x1 float64
	y      float64
}

func (c *column) section(name string) {
	fillRect(c.dst, image.Rect(int(c.x0), int(c.y), int(c.x1), int(c.y)+1), colPanelBorder)
	c.y += 8
	drawText(c.dst, name, c.u.theme.Face(12, true), c.x0, c.y, colMuted, text.AlignStart)
	c.y += 18
}

func (c *column) row(left, right string, rc color.Color) {
	body := c.u.theme.Face(14, false)
	drawText(c.dst, left, body, c.x0, c.y, colText, text.AlignStart)
	drawText(c.dst, right, body, c.x1, c.y, rc, text.AlignEnd)
	c.y += 20
}

func (c *column) note(s string, clr color.Color) {
	face := c.u.theme.Face(13, false)
	for _, line := range wrap(s, face, c.x1-c.x0) {
		drawText(c.dst, line, face, c.x0, c.y, clr, text.AlignStart)
		c.y += 18
	}
}

// costLine desenha ícones e quantidades de um custo, em vermelho o que falta.
func (c *column) costLine(cost, stock sim.Resources) {
	body := c.u.theme.Face(13, false)
	x := c.x0
	for r := sim.Resource(0); r < sim.NumResources; r++ {
		if cost[r] == 0 {
			continue
		}
		clr := colText
		if stock[r] < cost[r] {
			clr = colBad
		}
		resourceIcon(c.dst, r, float32(x), float32(c.y+2), 13)
		label := fmtAmount(cost[r])
		drawText(c.dst, label, body, x+18, c.y, clr, text.AlignStart)
		x += 18 + textWidth(label, body) + 14
	}
	c.y += 22
}

// drawFacilityWindow desenha a tela de gerenciamento de uma instalação do
// bairro selecionado. Com dst nil, só calcula o layout.
func (u *UI) drawFacilityWindow(dst *ebiten.Image, v View) facilityLayout {
	st := v.State.District(v.Sel.District)
	d := v.City.District(v.Sel.District)
	f := st.Facility(v.Facility)
	spec := sim.SpecOf(v.Facility)
	w := u.window
	x0, x1 := float64(w.Min.X+20), float64(w.Max.X-20)
	xm := float64(w.Min.X + w.Dx()/2)
	btnY := w.Max.Y - 58

	up := sim.UpgradeFacility{District: v.Sel.District, Kind: v.Facility}
	l := facilityLayout{
		close:      image.Rect(w.Max.X-34, w.Min.Y+10, w.Max.X-10, w.Min.Y+34),
		upgrade:    image.Rect(int(x0), btnY, int(xm)-15, btnY+34),
		upgradeCmd: up,
		upgradeErr: up.Validate(v.State),
	}
	if v.Facility == sim.Barracks {
		rc := sim.Recruit{District: v.Sel.District}
		l.recruit = image.Rect(int(xm)+15, btnY, int(x1), btnY+34)
		l.recruitCmd, l.recruitErr = rc, rc.Validate(v.State)
	}
	if f == nil {
		return l
	}

	// Cabeçalho.
	panel(dst, w)
	strokeRect(dst, w, 2, colAccent)
	title := u.theme.Face(22, true)
	body := u.theme.Face(14, false)
	u.button(dst, l.close, "×", v.mouse(), true, false)
	y := float64(w.Min.Y + 14)
	drawText(dst, f.Kind.String(), title, x0, y, colText, text.AlignStart)
	drawText(dst, d.Name, body, x0+textWidth(f.Kind.String(), title)+12, y+7, colMuted, text.AlignStart)
	y += 34
	for _, line := range wrap(spec.Description, body, x1-x0-40) {
		drawText(dst, line, body, x0, y, colMuted, text.AlignStart)
		y += 18
	}
	y += 10

	left := &column{u: u, dst: dst, x0: x0, x1: xm - 15, y: y}
	right := &column{u: u, dst: dst, x0: xm + 15, x1: x1, y: y}
	fillRect(dst, image.Rect(int(xm), int(y), int(xm)+1, btnY-10), colPanelBorder)

	u.drawUpgradeColumn(left, v, f, spec, &l)
	switch v.Facility {
	case sim.Barracks:
		u.drawBarracksColumn(right, v, st, f, &l)
	case sim.Shelter:
		u.drawShelterColumn(right, v, st)
	case sim.Workshop:
		u.drawWorkshopColumn(right, v, f)
	case sim.Research:
		u.drawResearchColumn(right, v, f, &l)
	case sim.Logistics:
		u.drawLogisticsColumn(right, v, f)
	case sim.Fortification:
		u.drawFortColumn(right, v, f)
	}
	return l
}

func (u *UI) drawWorkshopColumn(c *column, v View, f *sim.Facility) {
	c.section("EQUIPAMENTO DAS TROPAS")
	found := false
	for i := range v.State.Units {
		un := &v.State.Units[i]
		if un.Faction != v.State.Player || un.District != v.Sel.District || un.Soldiers == 0 {
			continue
		}
		found = true
		drawText(c.dst, fmt.Sprintf("%s (%d)", un.Kind, un.Soldiers), u.theme.Face(14, false), c.x0, c.y, colText, text.AlignStart)
		bar(c.dst, c.x1-160, c.y+4, 110, 10, un.Equipment, colAccent)
		drawText(c.dst, fmt.Sprintf("%.0f%%", un.Equipment*100), u.theme.Face(14, false), c.x1, c.y, colText, text.AlignEnd)
		c.y += 20
	}
	if !found {
		c.note("Nenhuma unidade sua neste bairro.", colMuted)
	}
	c.y += 6
	switch {
	case f.Level == 0:
		c.note("A oficina começa a trabalhar quando a obra terminar.", colMuted)
	case v.State.Stock[v.State.Player][sim.Materials] <= 0:
		c.note("Sem materiais: a produção está parada.", colBad)
	default:
		c.note(fmt.Sprintf("Equipa %.0f soldados por dia, gastando %.0f de materiais por soldado. Recrutas chegam sem equipamento.",
			sim.WorkshopRate*float64(f.Level), sim.MaterialsPerEquip), colMuted)
		c.note("Tropas equipadas lutam até 40% melhor.", colMuted)
	}
}

func (u *UI) drawResearchColumn(c *column, v View, f *sim.Facility, l *facilityLayout) {
	rs := v.State.Research
	c.section("PROJETOS")
	body := u.theme.Face(14, false)
	for id := sim.ResearchID(0); id < sim.NumResearch; id++ {
		p := sim.Projects[id]
		drawText(c.dst, p.Name, body, c.x0, c.y, colText, text.AlignStart)
		c.y += 18
		drawText(c.dst, p.Effect, u.theme.Face(12, false), c.x0, c.y, colMuted, text.AlignStart)
		r := image.Rect(int(c.x1)-100, int(c.y)-16, int(c.x1), int(c.y)+10)
		switch {
		case rs.Done[id]:
			drawText(c.dst, "Concluída", body, c.x1, c.y-14, colGood, text.AlignEnd)
		case rs.Active == id:
			bar(c.dst, c.x1-100, c.y-10, 100, 8, rs.Progress/p.Cost, colAccent)
			drawText(c.dst, fmt.Sprintf("%.0f/%.0f", rs.Progress, p.Cost), u.theme.Face(12, false), c.x1-104, c.y-14, colText, text.AlignEnd)
		default:
			cmd := sim.StartResearch{Project: id}
			err := cmd.Validate(v.State)
			u.button(c.dst, r, "Pesquisar", v.mouse(), err == nil, false)
			l.projects = append(l.projects, cmdButton{r, cmd, err})
		}
		c.y += 22
	}
	switch {
	case f.Level == 0:
		c.note("Os projetos ficam disponíveis quando a obra terminar.", colMuted)
	case v.State.Stock[v.State.Player][sim.Medicine] <= 0 && rs.Active != sim.NoResearch:
		c.note("Sem medicamentos: a pesquisa está parada.", colBad)
	default:
		c.note(strings.Replace(fmt.Sprintf("%.0f pontos por dia; cada ponto gasta %.1f de medicamentos. Trocar de projeto perde o progresso.",
			sim.ResearchRate*float64(f.Level), sim.MedicinePerPoint), ".", ",", 1), colMuted)
	}
}

func (u *UI) drawLogisticsColumn(c *column, v View, f *sim.Facility) {
	c.section("ARMAZÉM")
	stock := v.State.Stock[v.State.Player]
	capacity := v.State.StorageCapacity(v.State.Player)
	body := u.theme.Face(14, false)
	for r := sim.Resource(0); r < sim.NumResources; r++ {
		resourceIcon(c.dst, r, float32(c.x0), float32(c.y+2), 13)
		drawText(c.dst, r.String(), body, c.x0+20, c.y, colText, text.AlignStart)
		bar(c.dst, c.x1-160, c.y+4, 110, 10, stock[r]/capacity, resourceColors[r])
		drawText(c.dst, fmtAmount(stock[r]), body, c.x1, c.y, colText, text.AlignEnd)
		c.y += 20
	}
	c.note(fmt.Sprintf("Capacidade: %s por recurso.", fmtAmount(capacity)), colMuted)
	if f.Level > 0 {
		c.note(fmt.Sprintf("Racionamento: a população consome %.0f%% menos.", sim.RationingPerLevel*float64(f.Level)*100), colGood)
	}
}

func (u *UI) drawFortColumn(c *column, v View, f *sim.Facility) {
	c.section("DEFESA DA ZONA")
	for zi := range v.State.Zones {
		z := &v.State.Zones[zi]
		if z.Owner != v.State.Player || v.State.ZoneDistrict(z) != v.Sel.District {
			continue
		}
		near, lvl := v.State.ZoneThreat(z)
		c.row("Zona", z.Name, lighten(render.FactionColor(z.Owner)))
		c.row("Nível de ameaça", lvl.String(), colText)
		c.note(fmt.Sprintf("~%d infectados por perto.", roundTo(near, 10)), colMuted)
	}
	c.y += 6
	l := float64(f.Level)
	c.note(fmt.Sprintf("Com o nível atual: defensores sofrem %.0f%% menos baixas contra infectados e %.0f%% menos dano contra humanos; a zona só é rompida com %.0f× a força da defesa.",
		sim.FortLossCut*l*100, sim.FortHumanCut*l*100, sim.BreachRatio+l), colMuted)
}

// drawUpgradeColumn: nível, efeitos atuais e do próximo nível, obra ou custo.
func (u *UI) drawUpgradeColumn(c *column, v View, f *sim.Facility, spec sim.FacilitySpec, l *facilityLayout) {
	body := u.theme.Face(14, false)
	drawText(c.dst, fmt.Sprintf("Nível %d de %d", f.Level, spec.MaxLevel), body, c.x0, c.y, colText, text.AlignStart)
	levelPips(c.dst, float32(c.x1)-float32(spec.MaxLevel*16), float32(c.y+3), f.Level, spec.MaxLevel)
	c.y += 26

	maxed := f.AtMaxLevel()
	c.section("EFEITOS")
	colNext, colNow := c.x1, c.x1-80
	if maxed {
		colNow = c.x1
	} else {
		drawText(c.dst, fmt.Sprintf("nível %d", f.Level+1), u.theme.Face(12, true), colNext, c.y-18, colGood, text.AlignEnd)
	}
	line := func(label, now, next string, cc color.Color) {
		drawText(c.dst, label, body, c.x0, c.y, colText, text.AlignStart)
		drawText(c.dst, now, body, colNow, c.y, cc, text.AlignEnd)
		if !maxed {
			drawText(c.dst, "→", body, colNow+20, c.y, colMuted, text.AlignCenter)
			drawText(c.dst, next, body, colNext, c.y, cc, text.AlignEnd)
		}
		c.y += 20
	}
	now, next := f.Stats(f.Level), f.Stats(f.Level+1)
	for i, s := range now {
		nx := ""
		if !maxed {
			nx = fmtStat(next[i])
		}
		line(s.Label, fmtStat(s), nx, colText)
	}
	upNow, upNext := f.Upkeep(), sim.Facility{Kind: f.Kind, Level: f.Level + 1}.Upkeep()
	for r := sim.Resource(0); r < sim.NumResources; r++ {
		if upNow[r] != 0 {
			line("Manutenção: "+strings.ToLower(r.String())+"/dia", fmtSigned(-upNow[r]), fmtSigned(-upNext[r]), colBad)
		}
	}
	c.y += 6

	switch {
	case maxed:
		u.button(c.dst, l.upgrade, "Nível máximo atingido", v.mouse(), false, true)
	case f.UnderConstruction():
		c.section("OBRA EM ANDAMENTO")
		done := 1 - float64(f.BuildLeft)/float64(f.BuildTotal)
		u.progress(c.dst, c.x0, c.x1, c.y, done, fmt.Sprintf("nível %d em %dh", f.Level+1, f.BuildLeft))
		u.button(c.dst, l.upgrade, "Em obras…", v.mouse(), false, true)
	default:
		c.section(fmt.Sprintf("CUSTO DA MELHORIA · %dh DE OBRA", f.BuildHours()))
		c.costLine(f.UpgradeCost(), v.State.Stock[v.State.Player])
		u.button(c.dst, l.upgrade, fmt.Sprintf("Melhorar para o nível %d", f.Level+1), v.mouse(), l.upgradeErr == nil, true)
		u.buttonError(c.dst, l.upgrade, l.upgradeErr)
	}
}

// drawBarracksColumn: treinamento e recrutamento.
func (u *UI) drawBarracksColumn(c *column, v View, st *sim.DistrictState, f *sim.Facility, l *facilityLayout) {
	soldiers := v.State.Soldiers(st.Controller, v.Sel.District)
	training := 0.0
	if g := v.State.GarrisonUnit(v.Sel.District); g != nil {
		training = g.Training
	}
	c.section("GUARNIÇÃO")
	c.row("Soldados", fmt.Sprintf("%d / %d", soldiers, st.SoldierCapacity()), colText)
	bar(c.dst, c.x0, c.y+4, c.x1-c.x0-110, 10, training, colGood)
	drawText(c.dst, fmt.Sprintf("Treino %.0f%%", training*100), u.theme.Face(14, false), c.x1, c.y, colText, text.AlignEnd)
	c.y += 22
	switch {
	case soldiers == 0:
		c.note("Sem soldados para treinar.", colMuted)
	case st.TrainingHalted():
		c.note("Treinamento suspenso: sem munição.", colBad)
	case training >= 1:
		c.note("Tropas no treinamento máximo.", colGood)
	default:
		c.note(fmt.Sprintf("+%.1f%% por dia · gasta %s de munição/dia",
			sim.TrainingRate(f.Level)*100, strings.TrimPrefix(fmtSigned(sim.TrainingAmmoPerDay*float64(soldiers)), "+")), colMuted)
	}
	c.y += 4

	c.section(fmt.Sprintf("RECRUTAMENTO · FILA %d/%d", len(st.RecruitQueue), sim.MaxRecruitQueue(f.Level)))
	c.note(fmt.Sprintf("Lote de %d sobreviventes, %dh de formação.", sim.RecruitBatch, sim.RecruitHours), colMuted)
	c.costLine(sim.RecruitCost, v.State.Stock[v.State.Player])
	for i, o := range st.RecruitQueue {
		label := fmt.Sprintf("%d recrutas · %dh", o.Soldiers, o.HoursLeft)
		if i > 0 {
			label = fmt.Sprintf("%d recrutas · aguardando", o.Soldiers)
		}
		u.progress(c.dst, c.x0, c.x1, c.y, 1-float64(o.HoursLeft)/sim.RecruitHours, label)
		c.y += 20
	}
	u.button(c.dst, l.recruit, fmt.Sprintf("Recrutar %d soldados", sim.RecruitBatch), v.mouse(), l.recruitErr == nil, true)
	u.buttonError(c.dst, l.recruit, l.recruitErr)
}

// drawShelterColumn: lotação, chegada de sobreviventes e consumo.
func (u *UI) drawShelterColumn(c *column, v View, st *sim.DistrictState) {
	c.section("POPULAÇÃO")
	capacity := st.HousingCapacity()
	full := float64(st.Population) / float64(max(1, capacity))
	clr := colGood
	if st.Population >= capacity {
		clr = colAccent
	}
	bar(c.dst, c.x0, c.y+4, c.x1-c.x0-110, 10, full, clr)
	drawText(c.dst, fmt.Sprintf("%d / %d", st.Population, capacity), u.theme.Face(14, false), c.x1, c.y, colText, text.AlignEnd)
	c.y += 24
	foodOut := v.State.Stock[v.State.Player][sim.Food] <= 0
	switch {
	case foodOut:
		c.note("Sem comida: ninguém chega, e a fome mata parte da população a cada dia.", colBad)
	case st.Population >= capacity:
		c.note("Abrigo lotado: novos sobreviventes não serão aceitos. Melhore o abrigo para crescer.", colAccent)
	default:
		c.note(fmt.Sprintf("Próximo sobrevivente chega em %dh.", st.NextRefugeeIn()), colMuted)
	}
	c.y += 4
	c.section("CONSUMO DIÁRIO DA POPULAÇÃO")
	for r := sim.Resource(0); r < sim.NumResources; r++ {
		if v := sim.CivilianUpkeep[r] * float64(st.Population); v > 0 {
			c.row(r.String(), fmtSigned(-v), colBad)
		}
	}
	c.note("Sobreviventes são a fonte de recrutas do quartel.", colMuted)

	// Contágio: a pressão na fronteira contamina sobreviventes; o abrigo protege.
	for zi := range v.State.Zones {
		z := &v.State.Zones[zi]
		if z.Owner != v.State.Player || v.State.ZoneDistrict(z) != v.Sel.District {
			continue
		}
		c.y += 4
		c.section("CONTÁGIO")
		prot := 0.0
		if sh := st.Facility(sim.Shelter); sh != nil {
			prot = sim.ShelterProtection(sh.Level)
		}
		c.row("Casos por dia", strings.Replace(fmt.Sprintf("~%.1f", v.State.ContagionPerDay(z)), ".", ",", 1), colText)
		c.row("Proteção do abrigo", fmt.Sprintf("%.0f%%", prot*100), colGood)
		if v.State.Stock[v.State.Player][sim.Medicine] < sim.MedicinePerCase {
			c.note("Sem medicamentos: os contaminados morrem e viram infectados.", colBad)
		} else {
			c.note(strings.Replace(fmt.Sprintf("Cada caso é tratado com %.1f de medicamentos.", sim.MedicinePerCase), ".", ",", 1), colMuted)
		}
	}
}

// buttonError escreve o motivo de um botão desabilitado logo abaixo dele.
func (u *UI) buttonError(dst *ebiten.Image, r image.Rectangle, err error) {
	if err == nil {
		return
	}
	drawText(dst, capitalize(err.Error()), u.theme.Face(12, false),
		float64(r.Min.X+r.Dx()/2), float64(r.Max.Y+4), colBad, text.AlignCenter)
}
