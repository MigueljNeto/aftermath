// Comando aftermath inicia o jogo.
package main

import (
	"flag"
	"fmt"
	"log"
	"strings"

	"github.com/hajimehoshi/ebiten/v2"

	"aftermath/internal/game"
	"aftermath/internal/world"
)

func main() {
	var opts game.Options
	flag.Int64Var(&opts.Seed, "seed", 2026, "semente da geração da cidade")
	flag.Float64Var(&opts.Zoom, "zoom", 0, "zoom inicial (0 = mostrar o mapa inteiro)")
	flag.IntVar(&opts.Select, "select", -1, "bairro selecionado no início (0-5, validação)")
	flag.IntVar(&opts.Mode, "mode", 0, "modo de mapa inicial: 0 território, 1 infecção, 2 satélite")
	flag.IntVar(&opts.Facility, "facility", -1, "abre a instalação no bairro selecionado: 0 quartel, 1 abrigo (validação)")
	flag.IntVar(&opts.Speed, "speed", 0, "velocidade inicial do tempo: 0 pausado, 1-3")
	flag.IntVar(&opts.Hours, "hours", 0, "horas simuladas antes de começar (validação)")
	flag.BoolVar(&opts.Recruit, "recruit", false, "ordena um recrutamento na base antes de simular (validação)")
	flag.IntVar(&opts.Upgrade, "upgrade", -1, "inicia a melhoria da instalação na base antes de simular: 0 quartel, 1 abrigo (validação)")
	flag.IntVar(&opts.ShotFrame, "shotframe", 10, "quadro em que -screenshot captura a tela")
	flag.BoolVar(&opts.Debug, "debug", false, "começa com a linha de depuração (F3) visível")
	build := flag.String("build", "", "constrói na base antes de simular, ex.: 2,3 (2 oficina, 3 pesquisa, 4 logística, 5 fortificações)")
	pick := flag.String("pick", "", "seleciona o que estiver no tile x,y, como um clique (validação)")
	flag.StringVar(&opts.Screenshot, "screenshot", "", "salva a tela neste arquivo PNG e encerra (validação)")
	flag.Parse()
	for _, part := range strings.Split(*build, ",") {
		if part != "" {
			var k int
			if _, err := fmt.Sscanf(part, "%d", &k); err != nil {
				log.Fatalf("-build: use números separados por vírgula: %v", err)
			}
			opts.Build = append(opts.Build, k)
		}
	}
	if *pick != "" {
		var p world.Point
		if _, err := fmt.Sscanf(*pick, "%d,%d", &p.X, &p.Y); err != nil {
			log.Fatalf("-pick: use x,y (ex.: 20,67): %v", err)
		}
		opts.Pick = &p
	}

	ebiten.SetWindowTitle("AFTERMATH")
	ebiten.SetWindowSize(1280, 720)
	ebiten.SetWindowResizingMode(ebiten.WindowResizingModeEnabled)
	ebiten.SetWindowSizeLimits(1200, 720, -1, -1) // painéis medidos para caber em 720 px (ver ui_test)

	if err := ebiten.RunGame(game.New(opts)); err != nil {
		log.Fatal(err)
	}
}
