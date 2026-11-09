package world

import (
	"slices"
	"testing"
)

func TestGenerateIsDeterministic(t *testing.T) {
	a, b := Generate(42), Generate(42)
	if !slices.Equal(a.Tiles, b.Tiles) {
		t.Fatal("mesma semente gerou tiles diferentes")
	}
	if !slices.Equal(a.Buildings, b.Buildings) || !slices.Equal(a.Roads, b.Roads) {
		t.Fatal("mesma semente gerou prédios ou vias diferentes")
	}
	if slices.Equal(a.Tiles, Generate(7).Tiles) {
		t.Fatal("sementes diferentes geraram a mesma cidade")
	}
}

func TestGenerateHasAvenuesDividingRegions(t *testing.T) {
	c := Generate(1)
	var v, h int
	for _, r := range c.Roads {
		if r.Avenue && r.Vertical {
			v++
		} else if r.Avenue {
			h++
		}
	}
	if v != 2 || h != 1 {
		t.Fatalf("esperava 2 avenidas verticais e 1 horizontal, obteve %d e %d", v, h)
	}
}

// Toda via deve ser alcançável a partir de qualquer outra.
func TestRoadNetworkIsConnected(t *testing.T) {
	for _, seed := range []int64{1, 2, 3, 99, 2026} {
		c := Generate(seed)
		total, start := 0, -1
		for i, k := range c.Tiles {
			if k.IsRoad() {
				total++
				if start < 0 {
					start = i
				}
			}
		}
		seen := make([]bool, len(c.Tiles))
		queue := []int{start}
		seen[start] = true
		reached := 0
		for len(queue) > 0 {
			i := queue[0]
			queue = queue[1:]
			reached++
			x, y := i%c.W, i/c.W
			for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
				nx, ny := x+d[0], y+d[1]
				if c.InBounds(nx, ny) && c.At(nx, ny).IsRoad() && !seen[ny*c.W+nx] {
					seen[ny*c.W+nx] = true
					queue = append(queue, ny*c.W+nx)
				}
			}
		}
		if reached != total {
			t.Fatalf("semente %d: %d de %d tiles de via alcançáveis", seed, reached, total)
		}
	}
}

// Prédios ficam dentro do mapa, não invadem vias nem se sobrepõem.
func TestBuildingsAreValid(t *testing.T) {
	c := Generate(5)
	if len(c.Buildings) < 100 {
		t.Fatalf("poucos prédios: %d", len(c.Buildings))
	}
	for i, b := range c.Buildings {
		for y := b.Y; y < b.Y+b.H; y++ {
			for x := b.X; x < b.X+b.W; x++ {
				if !c.InBounds(x, y) {
					t.Fatalf("prédio %d fora do mapa", i)
				}
				if c.At(x, y) != Building {
					t.Fatalf("prédio %d em tile %v (%d,%d)", i, c.At(x, y), x, y)
				}
			}
		}
		for j := i + 1; j < len(c.Buildings); j++ {
			if b.Overlaps(c.Buildings[j].Rect) {
				t.Fatalf("prédios %d e %d se sobrepõem", i, j)
			}
		}
	}
}

// Todo prédio deve ter calçada ou terreno entre ele e a via.
func TestBuildingsDoNotTouchRoads(t *testing.T) {
	c := Generate(8)
	for y := 0; y < c.H; y++ {
		for x := 0; x < c.W; x++ {
			if c.At(x, y) != Building {
				continue
			}
			for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
				if c.At(x+d[0], y+d[1]).IsRoad() {
					t.Fatalf("prédio encostado na via em (%d,%d)", x, y)
				}
			}
		}
	}
}
