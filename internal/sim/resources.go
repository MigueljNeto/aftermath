package sim

// Add devolve r + o.
func (r Resources) Add(o Resources) Resources {
	for i := range r {
		r[i] += o[i]
	}
	return r
}

// Sub devolve r - o.
func (r Resources) Sub(o Resources) Resources {
	for i := range r {
		r[i] -= o[i]
	}
	return r
}

// Scale devolve r multiplicado por k.
func (r Resources) Scale(k float64) Resources {
	for i := range r {
		r[i] *= k
	}
	return r
}

// Covers informa se r tem pelo menos cost de cada recurso.
func (r Resources) Covers(cost Resources) bool {
	for i := range r {
		if r[i] < cost[i] {
			return false
		}
	}
	return true
}

// Missing devolve quanto falta de cada recurso para pagar cost (0 se sobra).
func (r Resources) Missing(cost Resources) Resources {
	var m Resources
	for i := range r {
		if cost[i] > r[i] {
			m[i] = cost[i] - r[i]
		}
	}
	return m
}

// IsZero informa se todos os valores são zero.
func (r Resources) IsZero() bool { return r == Resources{} }
