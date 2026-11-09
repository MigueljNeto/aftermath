// Package render desenha a cidade e controla a câmera.
package render

import "math"

// Camera converte coordenadas de mundo em coordenadas de tela.
// (X, Y) é o ponto do mundo exibido no centro da tela.
type Camera struct {
	X, Y         float64
	Zoom         float64
	ViewW, ViewH float64
	MinZoom      float64
	MaxZoom      float64
}

// NewCamera cria uma câmera centrada no mundo, com zoom que mostra o mapa inteiro.
func NewCamera(worldW, worldH, viewW, viewH float64) *Camera {
	c := &Camera{X: worldW / 2, Y: worldH / 2, ViewW: viewW, ViewH: viewH, MinZoom: 0.25, MaxZoom: 4}
	c.Zoom = c.clampZoom(math.Min(viewW/worldW, viewH/worldH))
	return c
}

// WorldToScreen converte um ponto do mundo em um ponto da tela.
func (c *Camera) WorldToScreen(wx, wy float64) (float64, float64) {
	ox, oy := c.Offset()
	return wx*c.Zoom + ox, wy*c.Zoom + oy
}

// ScreenToWorld converte um ponto da tela em um ponto do mundo.
func (c *Camera) ScreenToWorld(sx, sy float64) (float64, float64) {
	ox, oy := c.Offset()
	return (sx - ox) / c.Zoom, (sy - oy) / c.Zoom
}

// Offset devolve a translação de tela aplicada após a escala.
// É arredondada para pixels inteiros, evitando tremulação do mapa.
func (c *Camera) Offset() (float64, float64) {
	return math.Round(c.ViewW/2 - c.X*c.Zoom), math.Round(c.ViewH/2 - c.Y*c.Zoom)
}

// Pan desloca a câmera por um movimento em pixels de tela
// (por exemplo, o arrasto do mouse): o mapa acompanha o cursor.
func (c *Camera) Pan(dxScreen, dyScreen float64) {
	c.X -= dxScreen / c.Zoom
	c.Y -= dyScreen / c.Zoom
}

// ZoomAt multiplica o zoom por factor mantendo fixo o ponto do mundo
// que está sob a posição de tela (sx, sy).
func (c *Camera) ZoomAt(sx, sy, factor float64) {
	// Usa conversões sem arredondamento para não acumular erro.
	wx := (sx-c.ViewW/2)/c.Zoom + c.X
	wy := (sy-c.ViewH/2)/c.Zoom + c.Y
	c.Zoom = c.clampZoom(c.Zoom * factor)
	c.X = wx - (sx-c.ViewW/2)/c.Zoom
	c.Y = wy - (sy-c.ViewH/2)/c.Zoom
}

// Clamp mantém o centro da câmera dentro dos limites do mundo.
func (c *Camera) Clamp(worldW, worldH float64) {
	c.X = math.Max(0, math.Min(worldW, c.X))
	c.Y = math.Max(0, math.Min(worldH, c.Y))
}

// SetViewport atualiza o tamanho da tela (por exemplo, ao redimensionar a janela).
func (c *Camera) SetViewport(w, h float64) { c.ViewW, c.ViewH = w, h }

func (c *Camera) clampZoom(z float64) float64 {
	return math.Max(c.MinZoom, math.Min(c.MaxZoom, z))
}
