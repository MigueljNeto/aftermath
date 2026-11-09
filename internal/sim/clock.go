package sim

// Speed é a velocidade do tempo: 0 = pausado, 1..MaxSpeed.
type Speed int

const MaxSpeed Speed = 3

// HoursPerSecond é quantas horas de jogo passam por segundo real em cada velocidade.
var HoursPerSecond = [MaxSpeed + 1]float64{0, 2, 6, 24}

// Clock converte tempo real em ticks de simulação (1 tick = 1 hora de jogo).
// O jogo começa pausado; a última velocidade é lembrada ao despausar.
type Clock struct {
	speed Speed
	last  Speed
	acc   float64
}

func NewClock() *Clock { return &Clock{last: 1} }

// Speed devolve a velocidade atual (0 = pausado).
func (c *Clock) Speed() Speed { return c.speed }

// Paused informa se o tempo está parado.
func (c *Clock) Paused() bool { return c.speed == 0 }

// SetSpeed define a velocidade (0 pausa).
func (c *Clock) SetSpeed(s Speed) {
	s = max(0, min(MaxSpeed, s))
	if s > 0 {
		c.last = s
	}
	c.speed = s
}

// TogglePause pausa ou retoma na última velocidade usada.
func (c *Clock) TogglePause() {
	if c.speed == 0 {
		c.speed = c.last
	} else {
		c.speed = 0
	}
}

// Faster e Slower mudam a velocidade em um passo, entre 1 e MaxSpeed.
// Com o jogo pausado, ajustam a velocidade com que ele vai retomar.
func (c *Clock) Faster() {
	if c.speed == 0 {
		c.last = min(MaxSpeed, c.last+1)
	} else {
		c.SetSpeed(c.speed + 1)
	}
}

func (c *Clock) Slower() {
	if c.speed > 1 {
		c.SetSpeed(c.speed - 1)
	} else if c.speed == 0 && c.last > 1 {
		c.last--
	}
}

// Advance recebe segundos reais e devolve quantos ticks devem ser executados.
func (c *Clock) Advance(seconds float64) int {
	if c.speed == 0 {
		return 0
	}
	c.acc += HoursPerSecond[c.speed] * seconds
	n := int(c.acc + 1e-9) // tolera o erro de somar frações (60 × 1/60 ≠ 1 exato)
	c.acc = max(0, c.acc-float64(n))
	return n
}

// ResumeSpeed é a velocidade com que o jogo retoma ao despausar.
func (c *Clock) ResumeSpeed() Speed { return c.last }
