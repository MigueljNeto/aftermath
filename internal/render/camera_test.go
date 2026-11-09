package render

import (
	"math"
	"testing"
)

func near(a, b float64) bool { return math.Abs(a-b) < 1e-6 }

func TestScreenWorldRoundTrip(t *testing.T) {
	c := NewCamera(2048, 1536, 1280, 720)
	c.Zoom = 1.7
	c.X, c.Y = 512.3, 801.9
	for _, p := range [][2]float64{{0, 0}, {640, 360}, {1279, 719}, {33.5, 600.25}} {
		wx, wy := c.ScreenToWorld(p[0], p[1])
		sx, sy := c.WorldToScreen(wx, wy)
		if !near(sx, p[0]) || !near(sy, p[1]) {
			t.Fatalf("ida e volta de %v resultou em (%v, %v)", p, sx, sy)
		}
	}
}

func TestZoomAtKeepsPointUnderCursor(t *testing.T) {
	c := NewCamera(2048, 1536, 1280, 720)
	sx, sy := 300.0, 200.0
	wx := (sx-c.ViewW/2)/c.Zoom + c.X
	wy := (sy-c.ViewH/2)/c.Zoom + c.Y
	c.ZoomAt(sx, sy, 2)
	gx := (sx-c.ViewW/2)/c.Zoom + c.X
	gy := (sy-c.ViewH/2)/c.Zoom + c.Y
	if !near(wx, gx) || !near(wy, gy) {
		t.Fatalf("ponto sob o cursor mudou: (%v,%v) -> (%v,%v)", wx, wy, gx, gy)
	}
}

func TestZoomIsClamped(t *testing.T) {
	c := NewCamera(2048, 1536, 1280, 720)
	c.ZoomAt(0, 0, 1000)
	if c.Zoom != c.MaxZoom {
		t.Fatalf("zoom acima do máximo: %v", c.Zoom)
	}
	c.ZoomAt(0, 0, 1e-6)
	if c.Zoom != c.MinZoom {
		t.Fatalf("zoom abaixo do mínimo: %v", c.Zoom)
	}
}

func TestPanFollowsCursor(t *testing.T) {
	c := NewCamera(2048, 1536, 1280, 720)
	c.Zoom = 2
	wx, wy := c.ScreenToWorld(100, 100)
	c.Pan(50, -30) // arrastou o mouse 50 px à direita e 30 px para cima
	gx, gy := c.ScreenToWorld(150, 70)
	if math.Abs(wx-gx) > 0.5 || math.Abs(wy-gy) > 0.5 { // tolera o arredondamento do offset
		t.Fatalf("o mapa não acompanhou o cursor: (%v,%v) vs (%v,%v)", wx, wy, gx, gy)
	}
}

func TestClampKeepsCenterInsideWorld(t *testing.T) {
	c := NewCamera(2048, 1536, 1280, 720)
	c.X, c.Y = -500, 9999
	c.Clamp(2048, 1536)
	if c.X != 0 || c.Y != 1536 {
		t.Fatalf("centro fora do mundo: (%v,%v)", c.X, c.Y)
	}
}
