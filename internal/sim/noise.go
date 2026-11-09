package sim

import "math"

// valueNoise é um ruído suave e determinístico em [0, 1): valores aleatórios
// numa grade de passo `scale` tiles, interpolados suavemente entre os pontos.
func valueNoise(x, y float64, scale float64, seed int64) float64 {
	gx, gy := x/scale, y/scale
	x0, y0 := math.Floor(gx), math.Floor(gy)
	fx, fy := smooth(gx-x0), smooth(gy-y0)
	ix, iy := int64(x0), int64(y0)
	a := hash01(ix, iy, seed)
	b := hash01(ix+1, iy, seed)
	c := hash01(ix, iy+1, seed)
	d := hash01(ix+1, iy+1, seed)
	return lerp(lerp(a, b, fx), lerp(c, d, fx), fy)
}

func smooth(t float64) float64     { return t * t * (3 - 2*t) }
func lerp(a, b, t float64) float64 { return a + (b-a)*t }

// hash01 devolve um valor pseudoaleatório em [0, 1) para uma coordenada inteira.
func hash01(x, y, seed int64) float64 {
	h := uint64(x)*0x9E3779B97F4A7C15 ^ uint64(y)*0xC2B2AE3D27D4EB4F ^ uint64(seed)*0x165667B19E3779F9
	h ^= h >> 33
	h *= 0xFF51AFD7ED558CCD
	h ^= h >> 33
	return float64(h>>11) / float64(1<<53)
}
