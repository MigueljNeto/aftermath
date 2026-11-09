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
	"aftermath/internal/world"
)

// Alturas das barras fixas; a câmera as desconta ao enquadrar o mapa.
const (
	TopBarHeight    = 40
	BottomBarHeight = 26
)

const (
	topBarH  = TopBarHeight
	panelW   = 340
	margin   = 10
	resX     = 480 // início dos recursos na barra superior
	resW     = 100 // largura de cada recurso
	timeW    = 200 // largura do bloco de tempo, à direita
	helpText = "Espaço: pausar | +/-: velocidade | Clique: selecionar | Clique direito: mover unidade | Arrastar: mover mapa | Roda, Q/E: zoom | 1-3: modo | Esc: fechar"
)

// ActionKind é o tipo de ação pedida pela interface.
type ActionKind uint8

const (
	ActNone          ActionKind = iota
	ActSetMode                  // trocar o modo do mapa
	ActClosePanel               // fechar o painel do bairro
	ActOpenFacility             // abrir a tela de uma instalação
	ActCloseFacility            // fechar a tela da instalação
	ActCommand                  // executar um comando da simulação
	ActTogglePause              // pausar/retomar o tempo
	ActSetSpeed                 // definir a velocidade do tempo
	ActSelect                   // trocar a seleção (ex.: "Ver bairro")
)

// Action é o resultado de um clique na interface.
type Action struct {
	Kind     ActionKind
	Mode     render.MapMode
	Facility sim.FacilityKind
	Command  sim.Command
	Speed    sim.Speed
	Select   Selection
}

// View é tudo o que a interface precisa para se desenhar em um quadro.
type View struct {
	City         *world.City
	State        *sim.State
	Cam          *render.Camera
	Mode         render.MapMode
	Hover        Selection        // o que está sob o cursor
	Sel          Selection        // o que está selecionado
	FacilityOpen bool             // tela de instalação aberta (do bairro de Sel)
	Facility     sim.FacilityKind // qual instalação
	Speed        sim.Speed        // 0 = pausado
	ResumeSpeed  sim.Speed        // velocidade ao despausar
	MouseX       int
	MouseY       int
	Toast        string  // mensagem temporária
	ToastAlpha   float64 // 0..1
	ToastError   bool
	ShowDebug    bool
	Debug        string
}

func (v View) mouse() image.Point { return image.Pt(v.MouseX, v.MouseY) }

func (v View) panelOpen() bool { return v.Sel.Kind != SelNone }

// UI guarda o layout calculado para o tamanho atual da tela.
type UI struct {
	theme       *Theme
	w, h        int
	topBar      image.Rectangle
	bottomBar   image.Rectangle
	modeButtons [render.NumMapModes]image.Rectangle
	resources   [sim.NumResources]image.Rectangle
	pauseButton image.Rectangle
	speedPips   [sim.MaxSpeed]image.Rectangle
	panel       image.Rectangle
	closeButton image.Rectangle
	window      image.Rectangle
}

func New() *UI { return &UI{theme: NewTheme()} }

// Layout recalcula as posições quando a tela muda de tamanho.
func (u *UI) Layout(w, h int) {
	if w == u.w && h == u.h {
		return
	}
	u.w, u.h = w, h
	u.topBar = image.Rect(0, 0, w, topBarH)
	u.bottomBar = image.Rect(0, h-BottomBarHeight, w, h)
	x := 150
	for i := range u.modeButtons {
		u.modeButtons[i] = image.Rect(x, 7, x+100, topBarH-7)
		x += 106
	}
	tx := w - timeW + 100 // depois do texto da data
	u.pauseButton = image.Rect(tx, 7, tx+30, topBarH-7)
	for i := range u.speedPips {
		px := tx + 38 + i*18
		u.speedPips[i] = image.Rect(px, 7, px+14, topBarH-7)
	}
	for i := range u.resources {
		u.resources[i] = image.Rect(resX+i*resW, 0, resX+(i+1)*resW, topBarH)
	}
	ph := h - topBarH - BottomBarHeight - 2*margin // até a barra inferior
	u.panel = image.Rect(w-panelW-margin, topBarH+margin, w-margin, topBarH+margin+ph)
	u.closeButton = image.Rect(u.panel.Max.X-34, u.panel.Min.Y+10, u.panel.Max.X-10, u.panel.Min.Y+34)
	ww, wh := 760, min(460, h-topBarH-BottomBarHeight-20)
	u.window = image.Rect((w-ww)/2, topBarH+(h-topBarH-BottomBarHeight-wh)/2, (w+ww)/2, topBarH+(h-topBarH-BottomBarHeight+wh)/2)
}

// Hit informa se o ponto está sobre a interface (e portanto não sobre o mapa).
// Com a tela de instalação aberta, a interface captura tudo (janela modal).
func (u *UI) Hit(x, y int, v View) bool {
	p := image.Pt(x, y)
	return v.FacilityOpen || p.In(u.topBar) || p.In(u.bottomBar) ||
		(v.panelOpen() && p.In(u.selectionPanel(nil, v).rect))
}

// Click resolve um clique em (x, y) sobre a interface.
func (u *UI) Click(x, y int, v View) Action {
	p := image.Pt(x, y)
	if v.FacilityOpen {
		l := u.drawFacilityWindow(nil, v)
		switch {
		case p.In(l.close) || !p.In(u.window):
			return Action{Kind: ActCloseFacility}
		case p.In(l.upgrade) && l.upgradeErr == nil:
			return Action{Kind: ActCommand, Command: l.upgradeCmd}
		case p.In(l.recruit) && l.recruitErr == nil:
			return Action{Kind: ActCommand, Command: l.recruitCmd}
		}
		for _, b := range l.projects {
			if p.In(b.rect) && b.err == nil {
				return Action{Kind: ActCommand, Command: b.cmd}
			}
		}
		return Action{}
	}
	for i, r := range u.modeButtons {
		if p.In(r) {
			return Action{Kind: ActSetMode, Mode: render.MapMode(i)}
		}
	}
	if p.In(u.pauseButton) {
		return Action{Kind: ActTogglePause}
	}
	for i, r := range u.speedPips {
		if p.In(r) {
			return Action{Kind: ActSetSpeed, Speed: sim.Speed(i + 1)}
		}
	}
	if v.panelOpen() {
		if p.In(u.closeButton) {
			return Action{Kind: ActClosePanel}
		}
		l := u.selectionPanel(nil, v)
		for _, m := range l.manage {
			if p.In(m.rect) {
				return Action{Kind: ActOpenFacility, Facility: m.kind}
			}
		}
		for _, b := range l.build {
			if p.In(b.rect) && b.err == nil {
				return Action{Kind: ActCommand, Command: b.cmd}
			}
		}
		if p.In(l.detach) && l.detachErr == nil {
			return Action{Kind: ActCommand, Command: l.detachCmd}
		}
		if p.In(l.toDistrict) {
			return Action{Kind: ActSelect, Select: Selection{Kind: SelDistrict, District: v.Sel.District}}
		}
	}
	return Action{}
}

// Draw desenha os rótulos do mapa e a interface por cima.
func (u *UI) Draw(dst *ebiten.Image, v View) {
	u.drawLabels(dst, v)
	if v.panelOpen() {
		u.selectionPanel(dst, v)
	}
	u.drawBottomBar(dst, v)
	if v.FacilityOpen && v.City.District(v.Sel.District) != nil {
		fillRect(dst, image.Rect(0, 0, u.w, u.h), color.RGBA{0, 0, 0, 110}) // escurece o fundo
		u.drawFacilityWindow(dst, v)
	}
	u.drawTopBar(dst, v)
	u.drawToast(dst, v)
}

func (u *UI) drawTopBar(dst *ebiten.Image, v View) {
	fillRect(dst, u.topBar, colPanel)
	fillRect(dst, image.Rect(0, topBarH-1, u.w, topBarH), colPanelBorder)
	drawText(dst, "AFTERMATH", u.theme.Face(20, true), 14, 9, colAccent, text.AlignStart)

	face := u.theme.Face(14, false)
	for i, r := range u.modeButtons {
		c := colButton
		switch {
		case render.MapMode(i) == v.Mode:
			c = colButtonOn
		case v.mouse().In(r):
			c = colButtonHover
		}
		fillRect(dst, r, c)
		strokeRect(dst, r, 1, colPanelBorder)
		label := fmt.Sprintf("%d  %s", i+1, render.MapMode(i))
		drawText(dst, label, face, float64(r.Min.X+r.Dx()/2), float64(r.Min.Y+5), colText, text.AlignCenter)
	}
	u.drawResources(dst, v)
	u.drawTime(dst, v)
}

// drawTime mostra data, hora e os controles de velocidade.
func (u *UI) drawTime(dst *ebiten.Image, v View) {
	day, hour := v.State.Day()
	x := float64(u.w - timeW)
	drawText(dst, fmt.Sprintf("Dia %d · %02d:00", day, hour), u.theme.Face(14, true), x, 4, colText, text.AlignStart)
	status, c := fmt.Sprintf("Velocidade %d", v.Speed), colMuted
	if v.Speed == 0 {
		status, c = "PAUSADO", colAccent
	}
	drawText(dst, status, u.theme.Face(11, false), x, 23, c, text.AlignStart)

	pb := u.pauseButton
	u.button(dst, pb, "", v.mouse(), true, v.Speed == 0)
	if v.Speed == 0 {
		playIcon(dst, float32(pb.Min.X+10), float32(pb.Min.Y+7), 12, colText)
	} else {
		pauseIcon(dst, float32(pb.Min.X+9), float32(pb.Min.Y+7), 12, colText)
	}
	shown := v.Speed
	if shown == 0 {
		shown = v.ResumeSpeed
	}
	for i, r := range u.speedPips {
		c := colBarBack
		if sim.Speed(i+1) <= shown {
			c = colAccent
			if v.Speed == 0 {
				c = colMuted
			}
		}
		if v.mouse().In(r) {
			strokeRect(dst, r, 1, colText)
		}
		h := 8 + i*5 // degraus crescentes, como um indicador de velocidade
		fillRect(dst, image.Rect(r.Min.X+2, r.Max.Y-2-h, r.Max.X-2, r.Max.Y-2), c)
	}
}

// drawResources mostra estoque e saldo diário; ao passar o mouse, o detalhamento.
func (u *UI) drawResources(dst *ebiten.Image, v View) {
	s := v.State
	stock := s.Stock[s.Player]
	bal := s.DailyBalance(s.Player)
	net := bal.Net()
	amount := u.theme.Face(15, true)
	small := u.theme.Face(11, false)
	capacity := s.StorageCapacity(s.Player)
	for r := sim.Resource(0); r < sim.NumResources; r++ {
		rect := u.resources[r]
		x := float64(rect.Min.X)
		resourceIcon(dst, r, float32(x+4), 12, 16)
		c := colText
		if stock[r] >= capacity {
			c = colAccent // armazém cheio
		}
		drawText(dst, fmtAmount(stock[r]), amount, x+26, 4, c, text.AlignStart)
		drawText(dst, fmtSigned(net[r])+"/dia", small, x+26, 23, signColor(net[r]), text.AlignStart)
	}
	for r := sim.Resource(0); r < sim.NumResources; r++ {
		if v.mouse().In(u.resources[r]) && !v.FacilityOpen {
			u.drawResourceTooltip(dst, r, u.resources[r], stock[r], capacity, bal)
		}
	}
}

func (u *UI) drawResourceTooltip(dst *ebiten.Image, r sim.Resource, at image.Rectangle, stock, capacity float64, bal sim.Balance) {
	body := u.theme.Face(13, false)
	net := bal.Net()[r]
	lines := []struct {
		label, value string
		c            color.Color
	}{
		{"Estoque", fmtAmount(stock) + " / " + fmtAmount(capacity), colText},
		{"Produção dos bairros", fmtSigned(bal.Production[r]), signColor(bal.Production[r])},
		{"Manutenção das instalações", fmtSigned(-bal.Upkeep[r]), signColor(-bal.Upkeep[r])},
		{"Consumo da população e tropas", fmtSigned(-bal.Consumption[r]), signColor(-bal.Consumption[r])},
		{"Combate, movimento e atendimento (24h)", fmtSigned(-bal.Combat[r]), signColor(-bal.Combat[r])},
		{"Saldo diário", fmtSigned(net), signColor(net)},
	}
	extra := ""
	if net < -0.05 {
		extra = fmt.Sprintf("Acaba em cerca de %.0f dias", stock/-net)
	}
	h := 34 + 20*len(lines)
	if extra != "" {
		h += 22
	}
	box := image.Rect(at.Min.X, topBarH+4, at.Min.X+300, topBarH+4+h)
	if box.Max.X > u.w-margin {
		box = box.Sub(image.Pt(box.Max.X-u.w+margin, 0))
	}
	panel(dst, box)
	x0, x1 := float64(box.Min.X+12), float64(box.Max.X-12)
	y := float64(box.Min.Y + 8)
	drawText(dst, r.String(), u.theme.Face(14, true), x0, y, resourceColors[r], text.AlignStart)
	y += 24
	for _, l := range lines {
		drawText(dst, l.label, body, x0, y, colMuted, text.AlignStart)
		drawText(dst, l.value, body, x1, y, l.c, text.AlignEnd)
		y += 20
	}
	if extra != "" {
		drawText(dst, extra, body, x0, y+2, colBad, text.AlignStart)
	}
}

func (u *UI) drawBottomBar(dst *ebiten.Image, v View) {
	small := u.theme.Face(12, false)
	fillRect(dst, u.bottomBar, colPanel)
	fillRect(dst, image.Rect(0, u.bottomBar.Min.Y, u.w, u.bottomBar.Min.Y+1), colPanelBorder)
	drawText(dst, helpText, small, margin, float64(u.bottomBar.Min.Y+6), colMuted, text.AlignStart)
	if s := v.Hover.Describe(v.State); s != "" {
		drawText(dst, s, u.theme.Face(13, false), float64(u.w-margin), float64(u.bottomBar.Min.Y+5), colText, text.AlignEnd)
	}
	if v.ShowDebug {
		drawTextShadow(dst, v.Debug, small, margin, float64(u.bottomBar.Min.Y-20), colText, text.AlignStart)
	}
}

// drawToast mostra uma mensagem temporária acima da barra inferior.
func (u *UI) drawToast(dst *ebiten.Image, v View) {
	if v.Toast == "" || v.ToastAlpha <= 0 {
		return
	}
	face := u.theme.Face(15, false)
	w := int(textWidth(v.Toast, face)) + 32
	r := image.Rect((u.w-w)/2, u.bottomBar.Min.Y-56, (u.w+w)/2, u.bottomBar.Min.Y-20)
	a := v.ToastAlpha
	fillRect(dst, r, color.RGBA{uint8(14 * a), uint8(16 * a), uint8(18 * a), uint8(235 * a)})
	border := colGood
	if v.ToastError {
		border = colBad
	}
	strokeRect(dst, r, 2, color.RGBA{uint8(float64(border.R) * a), uint8(float64(border.G) * a), uint8(float64(border.B) * a), uint8(255 * a)})
	tc := color.RGBA{uint8(232 * a), uint8(230 * a), uint8(222 * a), uint8(255 * a)}
	drawText(dst, v.Toast, face, float64(u.w/2), float64(r.Min.Y+9), tc, text.AlignCenter)
}

// drawLabels escreve os nomes sobre o mapa: bairros discretos (são divisões
// administrativas) e zonas seguras em destaque, na cor da facção.
func (u *UI) drawLabels(dst *ebiten.Image, v View) {
	district := u.theme.Face(15, false)
	for i := range v.City.Districts {
		d := &v.City.Districts[i]
		// No alto do bairro, para não disputar espaço com as zonas.
		cx, _ := v.Cam.WorldToScreen(d.Center())
		_, top := v.Cam.WorldToScreen(0, float64((d.Bounds.Y+3)*world.TileSize))
		drawTextShadow(dst, strings.ToUpper(d.Name), district, cx, top, color.RGBA{200, 198, 190, 200}, text.AlignCenter)
	}
	zone := u.theme.Face(18, true)
	sub := u.theme.Face(12, false)
	for _, z := range v.State.Zones {
		tiles := v.State.Territory.ZoneTiles(z)
		if len(tiles) == 0 {
			continue
		}
		// Rótulo no centro de massa da zona.
		var sx, sy float64
		for _, p := range tiles {
			sx += float64(p.X)
			sy += float64(p.Y)
		}
		n := float64(len(tiles))
		cx, cy := v.Cam.WorldToScreen((sx/n+0.5)*world.TileSize, (sy/n+0.5)*world.TileSize)
		c := render.FactionColor(z.Owner)
		lighten := func(v uint8) uint8 { return uint8(min(255, int(v)+90)) } // em int: uint8 estouraria
		light := color.RGBA{lighten(c.R), lighten(c.G), lighten(c.B), 255}
		drawTextShadow(dst, z.Name, zone, cx, cy-10, light, text.AlignCenter)
		drawTextShadow(dst, z.Owner.String(), sub, cx, cy+10, light, text.AlignCenter)
	}
}
