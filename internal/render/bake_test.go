package render

import (
	"bytes"
	"testing"

	"aftermath/internal/world"
)

func TestBakeCitySizeAndDeterminism(t *testing.T) {
	c := world.Generate(3)
	a, b := BakeCity(c), BakeCity(c)
	pw, ph := c.PixelSize()
	if a.Bounds().Dx() != pw || a.Bounds().Dy() != ph {
		t.Fatalf("imagem %v, esperava %dx%d", a.Bounds(), pw, ph)
	}
	if !bytes.Equal(a.Pix, b.Pix) {
		t.Fatal("o mesmo mapa gerou imagens diferentes")
	}
	for i := 3; i < len(a.Pix); i += 4 {
		if a.Pix[i] != 255 {
			t.Fatal("pixel transparente no mapa")
		}
	}
}
