// Package game liga entrada, simulação e renderização ao Ebitengine.
package game

import (
	"bytes"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"math"
	"os"

	"github.com/hajimehoshi/ebiten/v2"
	"github.com/hajimehoshi/ebiten/v2/inpututil"

	"aftermath/internal/render"
	"aftermath/internal/sim"
	"aftermath/internal/ui"
	"aftermath/internal/world"
)

const (
	panSpeed      = 720.0 // pixels de tela por segundo no movimento por teclado
	wheelStep     = 1.15  // fator de zoom por "clique" da roda
	keyZoomPPS    = 2.0   // fator de zoom por segundo com as teclas Q/E
	dragThreshold = 5     // pixels que o botão esquerdo precisa andar para virar arrasto
)

// Options controla parâmetros de inicialização.
type Options struct {
	Seed       int64
	Zoom       float64      // 0 = automático (mostra o mapa inteiro)
	Select     int          // bairro selecionado no início (-1 = nenhum)
	Mode       int          // modo de mapa inicial
	Facility   int          // instalação aberta no início, no bairro selecionado (-1 = nenhuma)
	Speed      int          // velocidade inicial (0 = pausado)
	Hours      int          // horas simuladas antes de começar (validação)
	Recruit    bool         // ordena um recrutamento na base antes de simular (validação)
	Upgrade    int          // inicia a melhoria desta instalação na base antes de simular (-1 = nenhuma)
	Build      []int        // constrói estas instalações na base antes de simular (validação)
	Screenshot string       // se definido, salva a tela neste PNG e encerra
	ShotFrame  int          // quadro em que a captura é feita
	Debug      bool         // começa com a linha de depuração visível
	Pick       *world.Point // seleciona o que estiver neste tile (validação)
}

// dotPace é a velocidade visual dos pontos em cada velocidade do jogo.
// Não acompanha a simulação ao pé da letra (24 h/s seria um borrão).
var dotPace = [sim.MaxSpeed + 1]float64{0, 1, 1.6, 2.5}

// Game implementa ebiten.Game.
type Game struct {
	city   *world.City
	state  *sim.State
	mapImg *ebiten.Image
	terr   *render.TerritoryLayer
	heat   *render.HeatLayer
	dots   *render.Dots
	cam    *render.Camera
	ui     *ui.UI
	worldW float64
	worldH float64

	mode  render.MapMode
	hover ui.Selection // o que está sob o cursor
	sel   ui.Selection // o que está selecionado

	facilityOpen bool             // tela de instalação aberta
	facility     sim.FacilityKind // instalação exibida (do bairro selecionado)

	clock      *sim.Clock
	seenEvents int // quantos eventos da simulação já viraram mensagem

	toasts     []toast // fila de mensagens; a primeira está na tela
	toastUntil int     // tick em que a mensagem atual some

	// Estado do mouse.
	lastMouseX, lastMouseY int
	panning                bool // botão direito/meio pressionado
	rightX, rightY         int  // onde o botão direito foi pressionado
	rightMoved             bool // o botão direito arrastou (então não é ordem)
	lostShown              bool // a derrota já foi anunciada
	leftDown               bool
	leftOnUI               bool // o clique esquerdo começou sobre a interface
	leftDragged            bool
	pressX, pressY         int

	showDebug bool
	ticks     int

	opts   Options
	frames int
	done   bool
}

// New gera a cidade, o cenário inicial e o mapa pré-renderizado.
func New(opts Options) *Game {
	city := world.Generate(opts.Seed)
	pw, ph := city.PixelSize()
	g := &Game{
		city:      city,
		state:     sim.NewScenario(city),
		clock:     sim.NewClock(),
		mapImg:    ebiten.NewImageFromImage(render.BakeCity(city)),
		terr:      render.NewTerritoryLayer(),
		heat:      render.NewHeatLayer(),
		dots:      render.NewDots(city, opts.Seed),
		ui:        ui.New(),
		worldW:    float64(pw),
		worldH:    float64(ph),
		hover:     ui.None,
		sel:       ui.None,
		opts:      opts,
		showDebug: opts.Debug,
	}
	if g.city.District(world.DistrictID(opts.Select)) != nil {
		g.sel = ui.Selection{Kind: ui.SelDistrict, District: world.DistrictID(opts.Select)}
	}
	if opts.Pick != nil {
		g.sel = ui.Pick(g.state, float64(opts.Pick.X)+0.5, float64(opts.Pick.Y)+0.5)
	}
	if opts.Mode >= 0 && opts.Mode < int(render.NumMapModes) {
		g.mode = render.MapMode(opts.Mode)
	}
	g.clock.SetSpeed(sim.Speed(opts.Speed))
	g.prepare(opts)
	// Depois da preparação: -build pode ter criado a instalação pedida em -facility.
	if g.sel.Kind != ui.SelNone && opts.Facility >= 0 &&
		g.state.District(g.sel.District).Facility(sim.FacilityKind(opts.Facility)) != nil {
		g.facilityOpen, g.facility = true, sim.FacilityKind(opts.Facility)
	}
	g.resetCamera(1280, 720)
	return g
}

func (g *Game) resetCamera(viewW, viewH float64) {
	// Enquadra o mapa inteiro na área livre entre as barras da interface.
	top, bottom := float64(ui.TopBarHeight), float64(ui.BottomBarHeight)
	g.cam = render.NewCamera(g.worldW, g.worldH, viewW, viewH-top-bottom)
	g.cam.SetViewport(viewW, viewH)
	if g.opts.Zoom > 0 {
		g.cam.Zoom = g.opts.Zoom
		if d := g.city.District(world.DistrictID(g.opts.Select)); d != nil {
			g.cam.X, g.cam.Y = d.Center() // validação: aproxima no bairro escolhido
		}
	}
	g.cam.Y -= (top - bottom) / 2 / g.cam.Zoom
}

// pickAtScreen devolve o que está sob um ponto da tela.
func (g *Game) pickAtScreen(sx, sy int) ui.Selection {
	wx, wy := g.cam.ScreenToWorld(float64(sx), float64(sy))
	return ui.Pick(g.state, wx/world.TileSize, wy/world.TileSize)
}

// view monta o retrato do estado que a interface usa para desenhar e resolver cliques.
func (g *Game) view() ui.View {
	mx, my := ebiten.CursorPosition()
	v := ui.View{
		City: g.city, State: g.state, Cam: g.cam, Mode: g.mode,
		Hover: g.hover, Sel: g.sel,
		FacilityOpen: g.facilityOpen, Facility: g.facility,
		MouseX: mx, MouseY: my,
		Speed: g.clock.Speed(), ResumeSpeed: g.clock.ResumeSpeed(),
		ShowDebug: g.showDebug, Debug: g.debugLine(mx, my),
	}
	if len(g.toasts) > 0 {
		left := g.toastUntil - g.ticks
		v.Toast, v.ToastError = g.toasts[0].text, g.toasts[0].bad
		v.ToastAlpha = min(1, float64(left)/30) // some nos últimos 0,5 s
	}
	return v
}

// selectThing troca a seleção; a tela de instalação pertence à seleção antiga.
func (g *Game) selectThing(sel ui.Selection) {
	if sel != g.sel {
		g.facilityOpen = false
	}
	g.sel = sel
}

func (g *Game) showToast(msg string, isError bool) {
	if len(g.toasts) == 0 {
		g.toastUntil = g.ticks + toastTicks
	}
	g.toasts = append(g.toasts, toast{msg, isError})
	if len(g.toasts) > maxToasts { // em velocidade alta, descarta as mais antigas em espera
		g.toasts = append(g.toasts[:1], g.toasts[len(g.toasts)-maxToasts+1:]...)
	}
}

type toast struct {
	text string
	bad  bool
}

const (
	toastTicks = 180 // 3 s a 60 TPS
	maxToasts  = 4
)

// updateToasts passa para a próxima mensagem quando a atual expira.
func (g *Game) updateToasts() {
	if len(g.toasts) > 0 && g.ticks >= g.toastUntil {
		g.toasts = g.toasts[1:]
		g.toastUntil = g.ticks + toastTicks
	}
}

// advanceTime roda os ticks da simulação correspondentes ao tempo real
// e transforma os eventos novos em mensagens.
func (g *Game) advanceTime() {
	const maxTicksPerFrame = 48 // evita travar se um quadro demorar muito
	n := min(g.clock.Advance(1/float64(ebiten.TPS())), maxTicksPerFrame)
	for i := 0; i < n; i++ {
		g.state.Tick()
	}
	for _, e := range g.state.Events[g.seenEvents:] {
		g.showToast(e.Text, e.Bad)
	}
	g.seenEvents = len(g.state.Events)
	if g.state.Lost && !g.lostShown {
		g.lostShown = true
		g.clock.SetSpeed(0) // derrota: o tempo para; o jogador ainda pode olhar o mapa
	}
}

// Update processa a entrada. A simulação do tempo entra na Fase 4.
func (g *Game) Update() error {
	if g.done {
		return ebiten.Termination
	}
	g.ticks++
	g.advanceTime()
	if g.sel.Kind != ui.SelNone && !g.sel.Valid(g.state) {
		g.selectThing(ui.None) // o selecionado deixou de existir
	}
	g.dots.Sync(g.state)
	g.dots.Update(g.state, 1/float64(ebiten.TPS()), dotPace[g.clock.Speed()])
	g.updateToasts()
	g.handleMouse()
	g.handleKeyboard()
	g.cam.Clamp(g.worldW, g.worldH)
	return nil
}

func (g *Game) handleMouse() {
	mx, my := ebiten.CursorPosition()
	dx, dy := float64(mx-g.lastMouseX), float64(my-g.lastMouseY)
	g.lastMouseX, g.lastMouseY = mx, my
	overUI := g.ui.Hit(mx, my, g.view())

	// Botão direito/meio: arrastar move o mapa. Clique direito sem arrastar,
	// com uma unidade sua selecionada, é ordem de movimento (como no HOI4).
	pan := ebiten.IsMouseButtonPressed(ebiten.MouseButtonRight) ||
		ebiten.IsMouseButtonPressed(ebiten.MouseButtonMiddle)
	if pan && g.panning {
		g.cam.Pan(dx, dy)
	}
	g.panning = pan
	if inpututil.IsMouseButtonJustPressed(ebiten.MouseButtonRight) {
		g.rightX, g.rightY, g.rightMoved = mx, my, false
	}
	if ebiten.IsMouseButtonPressed(ebiten.MouseButtonRight) &&
		(abs(mx-g.rightX) > dragThreshold || abs(my-g.rightY) > dragThreshold) {
		g.rightMoved = true
	}
	if inpututil.IsMouseButtonJustReleased(ebiten.MouseButtonRight) && !g.rightMoved && !overUI {
		g.orderMove(mx, my)
	}

	// Botão esquerdo: clique seleciona; arrastar move o mapa.
	if inpututil.IsMouseButtonJustPressed(ebiten.MouseButtonLeft) {
		g.leftDown, g.leftOnUI, g.leftDragged = true, overUI, false
		g.pressX, g.pressY = mx, my
	}
	if g.leftDown && !g.leftOnUI {
		if !g.leftDragged && (abs(mx-g.pressX) > dragThreshold || abs(my-g.pressY) > dragThreshold) {
			g.leftDragged = true
			g.cam.Pan(float64(mx-g.pressX)-dx, float64(my-g.pressY)-dy) // recupera o trecho inicial
		}
		if g.leftDragged {
			g.cam.Pan(dx, dy)
		}
	}
	if inpututil.IsMouseButtonJustReleased(ebiten.MouseButtonLeft) && g.leftDown {
		g.leftDown = false
		switch {
		case g.leftOnUI:
			g.applyAction(g.ui.Click(mx, my, g.view()))
		case !g.leftDragged:
			g.selectThing(g.pickAtScreen(mx, my))
		}
	}

	// Zoom pela roda, centrado no cursor (não quando o cursor está sobre a interface).
	if _, wy := ebiten.Wheel(); wy != 0 && !overUI {
		g.cam.ZoomAt(float64(mx), float64(my), math.Pow(wheelStep, wy))
	}

	g.hover = ui.None
	if !overUI && !g.leftDragged && !g.panning {
		g.hover = g.pickAtScreen(mx, my)
	}
}

func (g *Game) handleKeyboard() {
	dt := 1.0 / float64(ebiten.TPS())
	var dx, dy float64
	if ebiten.IsKeyPressed(ebiten.KeyA) || ebiten.IsKeyPressed(ebiten.KeyArrowLeft) {
		dx++
	}
	if ebiten.IsKeyPressed(ebiten.KeyD) || ebiten.IsKeyPressed(ebiten.KeyArrowRight) {
		dx--
	}
	if ebiten.IsKeyPressed(ebiten.KeyW) || ebiten.IsKeyPressed(ebiten.KeyArrowUp) {
		dy++
	}
	if ebiten.IsKeyPressed(ebiten.KeyS) || ebiten.IsKeyPressed(ebiten.KeyArrowDown) {
		dy--
	}
	g.cam.Pan(dx*panSpeed*dt, dy*panSpeed*dt)

	cx, cy := g.cam.ViewW/2, g.cam.ViewH/2
	if ebiten.IsKeyPressed(ebiten.KeyE) {
		g.cam.ZoomAt(cx, cy, math.Pow(keyZoomPPS, dt))
	}
	if ebiten.IsKeyPressed(ebiten.KeyQ) {
		g.cam.ZoomAt(cx, cy, math.Pow(keyZoomPPS, -dt))
	}

	for i, k := range []ebiten.Key{ebiten.Key1, ebiten.Key2, ebiten.Key3} {
		if inpututil.IsKeyJustPressed(k) {
			g.mode = render.MapMode(i)
		}
	}
	// Tempo: Espaço pausa, +/- mudam a velocidade (como no HOI4).
	if inpututil.IsKeyJustPressed(ebiten.KeySpace) {
		g.clock.TogglePause()
	}
	if inpututil.IsKeyJustPressed(ebiten.KeyEqual) || inpututil.IsKeyJustPressed(ebiten.KeyNumpadAdd) {
		g.clock.Faster()
	}
	if inpututil.IsKeyJustPressed(ebiten.KeyMinus) || inpututil.IsKeyJustPressed(ebiten.KeyNumpadSubtract) {
		g.clock.Slower()
	}
	if inpututil.IsKeyJustPressed(ebiten.KeyTab) {
		g.mode = (g.mode + 1) % render.NumMapModes
	}
	if inpututil.IsKeyJustPressed(ebiten.KeyEscape) {
		if g.facilityOpen {
			g.facilityOpen = false
		} else {
			g.selectThing(ui.None)
		}
	}
	if inpututil.IsKeyJustPressed(ebiten.KeyHome) {
		g.resetCamera(g.cam.ViewW, g.cam.ViewH)
	}
	if inpututil.IsKeyJustPressed(ebiten.KeyF3) {
		g.showDebug = !g.showDebug
	}
}

func (g *Game) applyAction(a ui.Action) {
	switch a.Kind {
	case ui.ActSetMode:
		g.mode = a.Mode
	case ui.ActClosePanel:
		g.selectThing(ui.None)
	case ui.ActOpenFacility:
		g.facilityOpen, g.facility = true, a.Facility
	case ui.ActCloseFacility:
		g.facilityOpen = false
	case ui.ActCommand:
		g.runCommand(a.Command)
	case ui.ActTogglePause:
		g.clock.TogglePause()
	case ui.ActSelect:
		g.selectThing(a.Select)
	case ui.ActSetSpeed:
		g.clock.SetSpeed(a.Speed)
	}
}

// orderMove manda a unidade selecionada (se for do jogador) ao ponto da tela.
func (g *Game) orderMove(sx, sy int) {
	if g.sel.Kind != ui.SelUnit {
		return
	}
	u := g.state.UnitByID(g.sel.Unit)
	if u == nil || u.Faction != g.state.Player {
		return
	}
	wx, wy := g.cam.ScreenToWorld(float64(sx), float64(sy))
	g.runCommand(sim.MoveUnit{Unit: u.ID, X: int(math.Floor(wx / world.TileSize)), Y: int(math.Floor(wy / world.TileSize))})
}

// runCommand executa um comando e informa o resultado ao jogador.
func (g *Game) runCommand(c sim.Command) {
	if err := g.state.Apply(c); err != nil {
		g.showToast(err.Error(), true)
		return
	}
	switch c := c.(type) {
	case sim.UpgradeFacility:
		f := g.state.District(c.District).Facility(c.Kind)
		g.showToast(fmt.Sprintf("Obra iniciada: %s nível %d em %dh.", c.Kind, f.Level+1, f.BuildLeft), false)
	case sim.Recruit:
		g.showToast(fmt.Sprintf("%d recrutas em formação (%dh).", sim.RecruitBatch, sim.RecruitHours), false)
	case sim.MoveUnit:
		u := g.state.UnitByID(c.Unit)
		dist := math.Hypot(u.TargetX-u.X, u.TargetY-u.Y)
		g.showToast(fmt.Sprintf("%s a caminho: %.0f tiles, ~%.0fh.", u.Kind, dist, math.Ceil(dist/sim.UnitSpeed)), false)
	case sim.DetachPatrol:
		p := &g.state.Units[len(g.state.Units)-1]
		g.selectThing(ui.Selection{Kind: ui.SelUnit, Unit: p.ID, District: p.District})
		g.showToast(fmt.Sprintf("Patrulha de %d soldados formada. Clique direito no mapa para movê-la.", c.Soldiers), false)
	}
}

var background = color.RGBA{18, 20, 22, 255}

// Draw desenha mapa, sobreposição e interface.
func (g *Game) Draw(screen *ebiten.Image) {
	screen.Fill(background)

	op := &ebiten.DrawImageOptions{}
	op.GeoM.Scale(g.cam.Zoom, g.cam.Zoom)
	ox, oy := g.cam.Offset()
	op.GeoM.Translate(ox, oy)
	// Ampliado: pixels nítidos. Reduzido: filtro linear com mipmaps.
	if g.cam.Zoom >= 1 {
		op.Filter = ebiten.FilterNearest
	} else {
		op.Filter = ebiten.FilterLinear
	}
	screen.DrawImage(g.mapImg, op)

	render.DrawOverlay(screen, render.OverlayView{
		City: g.city, State: g.state, Cam: g.cam, Territory: g.terr, Heat: g.heat, Mode: g.mode,
		Hover: g.hover.Highlight(g.state), Sel: g.sel.Highlight(g.state), Time: float64(g.ticks) / float64(ebiten.TPS()),
	})

	g.dots.Draw(screen, g.cam)
	g.ui.Draw(screen, g.view())

	g.frames++
	if g.opts.Screenshot != "" && g.frames == max(10, g.opts.ShotFrame) {
		if err := saveScreenshot(screen, g.opts.Screenshot); err != nil {
			fmt.Fprintln(os.Stderr, "screenshot:", err)
		}
		g.done = true
	}
}

func (g *Game) debugLine(mx, my int) string {
	wx, wy := g.cam.ScreenToWorld(float64(mx), float64(my))
	tx, ty := int(math.Floor(wx/world.TileSize)), int(math.Floor(wy/world.TileSize))
	tile := "-"
	if g.city.InBounds(tx, ty) {
		tile = fmt.Sprintf("(%d,%d) %v", tx, ty, g.city.At(tx, ty))
	}
	inf, sol := g.dots.Count()
	return fmt.Sprintf("FPS %.0f  TPS %.0f  zoom %.2fx  tile %s  pontos %d+%d  infectados %.0f  hordas %d  semente %d",
		ebiten.ActualFPS(), ebiten.ActualTPS(), g.cam.Zoom, tile, inf, sol, g.state.Infestation.Total(), len(g.state.Hordes), g.city.Seed)
}

// Layout usa o tamanho real da janela como resolução lógica.
func (g *Game) Layout(outsideW, outsideH int) (int, int) {
	g.cam.SetViewport(float64(outsideW), float64(outsideH))
	g.ui.Layout(outsideW, outsideH)
	return outsideW, outsideH
}

func saveScreenshot(screen *ebiten.Image, path string) error {
	img := image.NewRGBA(screen.Bounds())
	screen.ReadPixels(img.Pix)
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		return err
	}
	return os.WriteFile(path, buf.Bytes(), 0o644)
}

func abs(v int) int {
	if v < 0 {
		return -v
	}
	return v
}

// prepare aplica as ordens e a simulação pedidas pela linha de comando.
func (g *Game) prepare(opts Options) {
	base := g.state.Owned(g.state.Player)[0]
	if opts.Upgrade >= 0 {
		if err := g.state.Apply(sim.UpgradeFacility{District: base, Kind: sim.FacilityKind(opts.Upgrade)}); err != nil {
			fmt.Fprintln(os.Stderr, "melhoria:", err)
		}
	}
	for _, k := range opts.Build {
		if err := g.state.Apply(sim.BuildFacility{District: base, Kind: sim.FacilityKind(k)}); err != nil {
			fmt.Fprintln(os.Stderr, "construir:", err)
		}
	}
	if opts.Recruit {
		if err := g.state.Apply(sim.Recruit{District: base}); err != nil {
			fmt.Fprintln(os.Stderr, "recrutamento:", err)
		}
	}
	for i := 0; i < opts.Hours; i++ {
		g.state.Tick()
	}
	g.seenEvents = len(g.state.Events) // eventos da pré-simulação não viram mensagens
}
