package render

import (
	"image"
	"image/color"
	"math"

	"aftermath/internal/world"
)

// BakeCity desenha a cidade inteira em uma imagem RGBA, na CPU,
// com aparência de foto de satélite. O resultado é estático: é gerado
// uma vez e depois apenas transformado pela câmera.
//
// Ordem das camadas: chão → marcações viárias → veículos → sombras → prédios → árvores.
func BakeCity(c *world.City) *image.RGBA {
	pw, ph := c.PixelSize()
	b := &baker{city: c, img: image.NewRGBA(image.Rect(0, 0, pw, ph)), seed: uint32(c.Seed)}
	b.ground()
	b.roadMarkings()
	b.vehicles()
	b.shadows()
	b.buildings()
	b.trees()
	return b.img
}

const ts = world.TileSize

type baker struct {
	city *world.City
	img  *image.RGBA
	seed uint32
}

// hash é um ruído determinístico barato a partir de coordenadas.
func (b *baker) hash(x, y, salt int) uint32 {
	h := uint32(x)*374761393 + uint32(y)*668265263 + uint32(salt)*2246822519 + b.seed*3266489917
	h = (h ^ (h >> 13)) * 1274126177
	return h ^ (h >> 16)
}

// noise devolve um valor em [-amp, amp].
func (b *baker) noise(x, y, salt, amp int) int {
	if amp == 0 {
		return 0
	}
	return int(b.hash(x, y, salt)%uint32(2*amp+1)) - amp
}

func clamp8(v int) uint8 {
	if v < 0 {
		return 0
	}
	if v > 255 {
		return 255
	}
	return uint8(v)
}

func (b *baker) set(x, y int, r, g, bl int) {
	if !(image.Point{x, y}.In(b.img.Rect)) {
		return
	}
	i := b.img.PixOffset(x, y)
	b.img.Pix[i], b.img.Pix[i+1], b.img.Pix[i+2], b.img.Pix[i+3] = clamp8(r), clamp8(g), clamp8(bl), 255
}

func (b *baker) setC(x, y int, c color.RGBA, n int) {
	b.set(x, y, int(c.R)+n, int(c.G)+n, int(c.B)+n)
}

// darken multiplica o pixel por f (sombra).
func (b *baker) darken(x, y int, f float64) {
	if !(image.Point{x, y}.In(b.img.Rect)) {
		return
	}
	i := b.img.PixOffset(x, y)
	for k := 0; k < 3; k++ {
		b.img.Pix[i+k] = uint8(float64(b.img.Pix[i+k]) * f)
	}
}

var (
	colLot      = color.RGBA{94, 90, 76, 255}
	colSidewalk = color.RGBA{136, 134, 128, 255}
	colStreet   = color.RGBA{54, 57, 62, 255}
	colAvenue   = color.RGBA{46, 49, 54, 255}
	colGrass    = color.RGBA{68, 90, 50, 255}
	colRubble   = color.RGBA{102, 94, 84, 255}
	colWhite    = color.RGBA{200, 200, 192, 255}
	colYellow   = color.RGBA{196, 164, 64, 255}
)

func (b *baker) ground() {
	c := b.city
	for ty := 0; ty < c.H; ty++ {
		for tx := 0; tx < c.W; tx++ {
			kind := c.At(tx, ty)
			for py := ty * ts; py < (ty+1)*ts; py++ {
				for px := tx * ts; px < (tx+1)*ts; px++ {
					b.groundPixel(kind, px, py)
				}
			}
		}
	}
}

func (b *baker) groundPixel(kind world.TileKind, x, y int) {
	switch kind {
	case world.Street:
		b.setC(x, y, colStreet, b.noise(x, y, 1, 4))
	case world.Avenue:
		b.setC(x, y, colAvenue, b.noise(x, y, 1, 4))
	case world.Sidewalk:
		n := b.noise(x, y, 2, 4)
		if x%8 == 0 || y%8 == 0 { // juntas das placas de concreto
			n -= 14
		}
		b.setC(x, y, colSidewalk, n)
	case world.Park:
		// manchas de grama mais clara/escura em blocos de 4 px
		n := b.noise(x, y, 3, 6) + b.noise(x/4, y/4, 4, 8)
		b.setC(x, y, colGrass, n)
	case world.Rubble:
		n := b.noise(x, y, 5, 10) + b.noise(x/3, y/3, 6, 18)
		b.setC(x, y, colRubble, n)
	default: // Lot e chão sob prédios
		n := b.noise(x, y, 7, 5) + b.noise(x/6, y/6, 8, 7)
		b.setC(x, y, colLot, n)
	}
}

// crossing descreve onde uma via de outra orientação cruza (ou encosta em)
// uma via, medido ao longo do eixo da via em pixels: [a, b).
type crossing struct{ a, b int }

// crossings devolve os trechos de r ocupados por cruzamentos.
func (b *baker) crossings(r world.Road) []crossing {
	var out []crossing
	for _, o := range b.city.Roads {
		if o.Vertical == r.Vertical {
			continue
		}
		// Expande a outra via 1 tile ao longo do eixo de r para captar
		// ruas que terminam encostadas em r (junções em T).
		e := o.Rect
		if r.Vertical {
			e.Y--
			e.H += 2
			if !e.Overlaps(r.Rect) || !(o.X < r.X+r.W && r.X < o.X+o.W) {
				continue
			}
			out = append(out, crossing{o.Y * ts, (o.Y + o.H) * ts})
		} else {
			e.X--
			e.W += 2
			if !e.Overlaps(r.Rect) || !(o.Y < r.Y+r.H && r.Y < o.Y+o.H) {
				continue
			}
			out = append(out, crossing{o.X * ts, (o.X + o.W) * ts})
		}
	}
	return out
}

func (b *baker) roadMarkings() {
	for _, r := range b.city.Roads {
		cr := b.crossings(r)
		// Coordenadas ao longo (u) e através (v) da via.
		var u0, u1, v0, v1 int
		if r.Vertical {
			u0, u1, v0, v1 = r.Y*ts, (r.Y+r.H)*ts, r.X*ts, (r.X+r.W)*ts
		} else {
			u0, u1, v0, v1 = r.X*ts, (r.X+r.W)*ts, r.Y*ts, (r.Y+r.H)*ts
		}
		plot := func(u, v int, c color.RGBA) {
			n := b.noise(u, v, 9, 6)
			if b.hash(u, v, 10)%7 == 0 { // tinta gasta
				return
			}
			if r.Vertical {
				b.setC(v, u, c, n)
			} else {
				b.setC(u, v, c, n)
			}
		}
		nearCrossing := func(u, margin int) bool {
			for _, c := range cr {
				if u >= c.a-margin && u < c.b+margin {
					return true
				}
			}
			return false
		}
		mid := (v0 + v1) / 2
		for u := u0; u < u1; u++ {
			if nearCrossing(u, 10) {
				continue
			}
			if r.Avenue {
				// faixa dupla amarela no centro, faixas brancas tracejadas
				plot(u, mid-2, colYellow)
				plot(u, mid+1, colYellow)
				if u%16 < 8 {
					plot(u, v0+(v1-v0)/4, colWhite)
					plot(u, v0+3*(v1-v0)/4, colWhite)
				}
			} else if u%12 < 6 {
				plot(u, mid, colWhite)
			}
		}
		// Faixas de pedestre antes e depois de cada cruzamento.
		for _, c := range cr {
			for _, band := range [2][2]int{{c.a - 9, c.a - 3}, {c.b + 3, c.b + 9}} {
				for u := max(band[0], u0); u < min(band[1], u1); u++ {
					if nearCrossing(u, 0) {
						continue
					}
					for v := v0 + 3; v < v1-3; v++ {
						if (v-v0)%4 < 2 {
							plot(u, v, colWhite)
						}
					}
				}
			}
		}
	}
}

// vehicles espalha carros abandonados pelas vias.
func (b *baker) vehicles() {
	paints := []color.RGBA{{150, 40, 36, 255}, {40, 60, 110, 255}, {170, 170, 165, 255},
		{30, 30, 32, 255}, {120, 110, 60, 255}, {60, 58, 56, 255}}
	for i, r := range b.city.Roads {
		cr := b.crossings(r)
		var u0, u1, v0, v1 int
		if r.Vertical {
			u0, u1, v0, v1 = r.Y*ts, (r.Y+r.H)*ts, r.X*ts, (r.X+r.W)*ts
		} else {
			u0, u1, v0, v1 = r.X*ts, (r.X+r.W)*ts, r.Y*ts, (r.Y+r.H)*ts
		}
	cars:
		for u := u0 + 4; u+12 < u1; u += 14 {
			if b.hash(u, i, 11)%100 >= 7 {
				continue
			}
			for _, c := range cr {
				if u+12 >= c.a-4 && u < c.b+4 {
					continue cars
				}
			}
			lanes := (v1 - v0) / 10
			v := v0 + 2 + int(b.hash(u, i, 12)%uint32(lanes))*10
			paint := paints[b.hash(u, i, 13)%uint32(len(paints))]
			burned := b.hash(u, i, 14)%4 == 0
			b.car(r.Vertical, u, v, paint, burned)
		}
	}
}

// car desenha um carro de 12×6 px com o comprimento ao longo da via.
func (b *baker) car(vertical bool, u, v int, paint color.RGBA, burned bool) {
	px := func(du, dv int, c color.RGBA, n int) {
		if vertical {
			b.setC(v+dv, u+du, c, n)
		} else {
			b.setC(u+du, v+dv, c, n)
		}
	}
	shade := func(du, dv int) {
		if vertical {
			b.darken(v+dv, u+du, 0.6)
		} else {
			b.darken(u+du, v+dv, 0.6)
		}
	}
	for du := 1; du <= 12; du++ {
		shade(du, 6)
	}
	for dv := 1; dv <= 6; dv++ {
		shade(12, dv)
	}
	glass := color.RGBA{40, 48, 56, 255}
	for du := 0; du < 12; du++ {
		for dv := 0; dv < 6; dv++ {
			c, n := paint, b.noise(u+du, v+dv, 15, 6)
			if (du == 3 || du == 8) && dv > 0 && dv < 5 {
				c = glass // para-brisas
			}
			if du == 0 || du == 11 || dv == 0 || dv == 5 {
				n -= 25
			}
			if burned {
				c = color.RGBA{38, 34, 32, 255}
				n = b.noise(u+du, v+dv, 16, 14)
			}
			px(du, dv, c, n)
		}
	}
}

// roofHeight estima a altura do prédio (em pixels de sombra).
func roofHeight(s world.Structure) int {
	h := 2 + int(s.Shade%4)
	switch s.Style {
	case world.StyleConcrete, world.StyleDark:
		h += 2
	case world.StyleRuined:
		h = 1
	}
	if s.W*s.H >= 12 {
		h += 2
	}
	return h
}

func (b *baker) shadows() {
	for _, s := range b.city.Buildings {
		off := roofHeight(s)
		x0, y0 := s.X*ts+1, s.Y*ts+1
		x1, y1 := (s.X+s.W)*ts-1, (s.Y+s.H)*ts-1
		for y := y0 + off; y < y1+off; y++ {
			for x := x0 + off; x < x1+off; x++ {
				if x >= x1 || y >= y1 { // só a parte que não fica sob o próprio prédio
					b.darken(x, y, 0.62)
				}
			}
		}
	}
}

func roofColor(s world.Structure) color.RGBA {
	v := int(s.Shade) - 128
	base := map[world.BuildingStyle]color.RGBA{
		world.StyleConcrete: {150, 147, 138, 255},
		world.StyleBrick:    {138, 92, 72, 255},
		world.StyleMetal:    {118, 128, 136, 255},
		world.StyleDark:     {72, 74, 80, 255},
		world.StyleRuined:   {92, 84, 76, 255},
		world.StyleHospital: {206, 206, 200, 255},
		world.StyleMilitary: {88, 96, 64, 255},
	}[s.Style]
	if s.Style == world.StyleHospital || s.Style == world.StyleMilitary {
		v = 0 // marcos têm cor fixa
	}
	return color.RGBA{clamp8(int(base.R) + v/9), clamp8(int(base.G) + v/9), clamp8(int(base.B) + v/10), 255}
}

func (b *baker) buildings() {
	for i, s := range b.city.Buildings {
		col := roofColor(s)
		x0, y0 := s.X*ts+1, s.Y*ts+1
		x1, y1 := (s.X+s.W)*ts-1, (s.Y+s.H)*ts-1
		horizontal := x1-x0 >= y1-y0
		for y := y0; y < y1; y++ {
			for x := x0; x < x1; x++ {
				n := b.noise(x, y, 20, 3)
				switch {
				case x == x0 || y == y0 || x == x1-1 || y == y1-1:
					n -= 40 // contorno
				case x == x0+1 || y == y0+1:
					n += 16 // borda iluminada (luz vindo do noroeste)
				case x == x1-2 || y == y1-2:
					n -= 12 // mureta da laje
				}
				if s.Style == world.StyleMetal { // telha ondulada
					k := y
					if !horizontal {
						k = x
					}
					if k%3 == 0 {
						n -= 10
					}
				}
				b.setC(x, y, col, n)
			}
		}
		switch s.Style {
		case world.StyleRuined:
			b.ruin(s, i)
		case world.StyleMetal:
		case world.StyleHospital:
			b.redCross(s)
		case world.StyleMilitary:
			b.roofDetails(s, i, col)
			b.helipad(s) // por cima das caixas, para o heliponto ficar limpo
		default:
			b.roofDetails(s, i, col)
		}
	}
}

// roofDetails adiciona caixas d'água, ar-condicionado e claraboias.
func (b *baker) roofDetails(s world.Structure, idx int, col color.RGBA) {
	x0, y0 := s.X*ts+4, s.Y*ts+4
	w, h := s.W*ts-10, s.H*ts-10
	count := 1 + int(b.hash(idx, 0, 21)%uint32(1+s.W*s.H/3))
	for k := 0; k < count; k++ {
		bw := 3 + int(b.hash(idx, k, 22)%5)
		bh := 3 + int(b.hash(idx, k, 23)%4)
		if bw >= w || bh >= h {
			continue
		}
		bx := x0 + int(b.hash(idx, k, 24)%uint32(w-bw))
		by := y0 + int(b.hash(idx, k, 25)%uint32(h-bh))
		for y := by; y < by+bh+1; y++ { // sombra curta
			b.darken(bx+bw, y+1, 0.75)
		}
		for x := bx; x < bx+bw+1; x++ {
			b.darken(x+1, by+bh, 0.75)
		}
		for y := by; y < by+bh; y++ {
			for x := bx; x < bx+bw; x++ {
				n := 22
				if x == bx || y == by {
					n = 34
				}
				b.setC(x, y, col, n+b.noise(x, y, 26, 3))
			}
		}
	}
}

// redCross pinta a cruz vermelha no telhado do hospital.
func (b *baker) redCross(s world.Structure) {
	cx, cy := s.X*ts+s.W*ts/2, s.Y*ts+s.H*ts/2
	size := min(s.W, s.H) * ts
	arm, thick := size*3/10, max(4, size/10)
	red := color.RGBA{178, 40, 40, 255}
	for y := cy - arm; y < cy+arm; y++ {
		for x := cx - arm; x < cx+arm; x++ {
			if (x >= cx-thick && x < cx+thick) || (y >= cy-thick && y < cy+thick) {
				b.setC(x, y, red, b.noise(x, y, 60, 5))
			}
		}
	}
}

// helipad pinta um círculo com um H no telhado do quartel-general.
func (b *baker) helipad(s world.Structure) {
	fcx := float64(s.X*ts) + float64(s.W*ts)*0.35
	fcy := float64(s.Y*ts) + float64(s.H*ts)/2
	rad := float64(min(s.W, s.H)*ts) * 0.3
	paint := color.RGBA{214, 210, 190, 255}
	pad := color.RGBA{60, 64, 50, 255}
	for y := int(fcy - rad); y <= int(fcy+rad); y++ {
		for x := int(fcx - rad); x <= int(fcx+rad); x++ {
			d := math.Hypot(float64(x)-fcx, float64(y)-fcy)
			switch {
			case d < rad-3:
				b.setC(x, y, pad, b.noise(x, y, 61, 3))
			case d < rad:
				b.setC(x, y, paint, b.noise(x, y, 62, 6))
			}
		}
	}
	h := int(rad * 0.45)
	cx, cy := int(fcx), int(fcy)
	for y := cy - h; y <= cy+h; y++ {
		for x := cx - h; x <= cx+h; x++ {
			if x < cx-h+3 || x > cx+h-3 || (y >= cy-1 && y <= cy+1) {
				b.setC(x, y, paint, b.noise(x, y, 63, 6))
			}
		}
	}
}

// ruin abre buracos escuros e espalha entulho sobre o telhado.
func (b *baker) ruin(s world.Structure, idx int) {
	x0, y0 := s.X*ts+2, s.Y*ts+2
	w, h := s.W*ts-4, s.H*ts-4
	holes := 1 + int(b.hash(idx, 0, 30)%3)
	for k := 0; k < holes; k++ {
		cx := float64(x0) + float64(b.hash(idx, k, 31)%uint32(w))
		cy := float64(y0) + float64(b.hash(idx, k, 32)%uint32(h))
		rad := 3 + float64(b.hash(idx, k, 33)%6)
		for y := int(cy - rad); y <= int(cy+rad); y++ {
			for x := int(cx - rad); x <= int(cx+rad); x++ {
				if x < x0 || y < y0 || x >= x0+w || y >= y0+h {
					continue
				}
				d := math.Hypot(float64(x)-cx, float64(y)-cy)
				if d+float64(b.noise(x, y, 34, 2)) < rad {
					b.set(x, y, 30+b.noise(x, y, 35, 8), 27, 25)
				}
			}
		}
	}
	for y := y0; y < y0+h; y++ {
		for x := x0; x < x0+w; x++ {
			if b.hash(x, y, 36)%9 == 0 {
				b.setC(x, y, colRubble, b.noise(x, y, 37, 25))
			}
		}
	}
}

// trees desenha copas de árvores em praças e algumas nas calçadas.
func (b *baker) trees() {
	c := b.city
	for ty := 0; ty < c.H; ty++ {
		for tx := 0; tx < c.W; tx++ {
			kind := c.At(tx, ty)
			var n int
			var rmax uint32
			switch kind {
			case world.Park:
				n, rmax = int(b.hash(tx, ty, 40)%3), 4
			case world.Sidewalk:
				if b.hash(tx, ty, 41)%14 == 0 {
					n, rmax = 1, 1
				}
			}
			for k := 0; k < n; k++ {
				cx := float64(tx*ts) + 3 + float64(b.hash(tx, ty, 42+k)%10)
				cy := float64(ty*ts) + 3 + float64(b.hash(tx, ty, 45+k)%10)
				rad := 3 + float64(b.hash(tx, ty, 48+k)%(rmax+1))
				b.tree(cx, cy, rad)
			}
		}
	}
}

func (b *baker) tree(cx, cy, rad float64) {
	// sombra deslocada para sudeste
	for y := int(cy - rad); y <= int(cy+rad)+3; y++ {
		for x := int(cx - rad); x <= int(cx+rad)+3; x++ {
			if math.Hypot(float64(x)-cx-2.5, float64(y)-cy-2.5) < rad {
				b.darken(x, y, 0.7)
			}
		}
	}
	for y := int(cy - rad); y <= int(cy+rad); y++ {
		for x := int(cx - rad); x <= int(cx+rad); x++ {
			dx, dy := float64(x)-cx, float64(y)-cy
			d := math.Hypot(dx, dy)
			if d+float64(b.noise(x, y, 50, 1)) >= rad {
				continue
			}
			light := int(-(dx + dy) / rad * 14) // iluminação do noroeste
			n := light + b.noise(x, y, 51, 7)
			b.set(x, y, 42+n, 72+n, 36+n)
		}
	}
}
