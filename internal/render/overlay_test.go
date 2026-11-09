package render

import (
	"testing"

	"aftermath/internal/sim"
	"aftermath/internal/world"
)

// O campo de controle deve ser 1 no interior das zonas, 0 longe delas, e
// cruzar 0,5 perto da fronteira (é onde o shader desenha a linha).
func TestControlField(t *testing.T) {
	c := world.Generate(1)
	s := sim.NewScenario(c)
	pix := BuildControlField(s.Territory)
	fw := c.W * fieldScale
	if len(pix) != fw*c.H*fieldScale*4 {
		t.Fatalf("tamanho do campo: %d", len(pix))
	}
	at := func(tx, ty, ch int) uint8 {
		x, y := tx*fieldScale+fieldScale/2, ty*fieldScale+fieldScale/2
		return pix[(y*fw+x)*4+ch]
	}
	for _, z := range s.Zones {
		ch := 0
		if z.Owner == sim.Rebels {
			ch = 1
		}
		if v := at(z.Core.X, z.Core.Y, ch); v < 250 {
			t.Errorf("%s: interior deveria ser ~255, obteve %d", z.Name, v)
		}
		if v := at(z.Core.X, z.Core.Y, 1-ch); v != 0 {
			t.Errorf("%s: canal da outra facção deveria ser 0, obteve %d", z.Name, v)
		}
	}
	if v := at(c.W/2, 2, 0); v != 0 {
		t.Errorf("longe das zonas o campo deveria ser 0, obteve %d", v)
	}
	// Na fronteira (tile do dono vizinho a tile sem dono), o campo fica perto de 0,5.
	found := false
	for y := 1; y < c.H-1 && !found; y++ {
		for x := 1; x < c.W-1 && !found; x++ {
			if s.Territory.At(x, y) == sim.Government && s.Territory.At(x+1, y) == sim.Neutral {
				fx := (x+1)*fieldScale - 1 + 1 // texel logo após a borda entre os dois tiles
				v := float64(pix[((y*fieldScale+1)*fw+fx)*4]) / 255
				if v < 0.2 || v > 0.8 {
					t.Errorf("na fronteira o campo deveria ser intermediário, obteve %.2f", v)
				}
				found = true
			}
		}
	}
	if !found {
		t.Fatal("nenhuma fronteira encontrada")
	}
}

func TestBoxBlurPreservesConstant(t *testing.T) {
	v := []float32{1, 1, 1, 1, 1, 1, 1, 1, 1}
	tmp := make([]float32, 9)
	boxBlur(v, tmp, 3, 3, 1)
	for i, x := range v {
		if x < 0.999 || x > 1.001 {
			t.Fatalf("campo constante mudou no índice %d: %v", i, x)
		}
	}
}
