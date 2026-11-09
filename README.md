# AFTERMATH

Jogo de estratégia, gerenciamento e sobrevivência em um apocalipse zumbi,
inspirado na camada estratégica de jogos de grande estratégia.
Escrito em Go com [Ebitengine](https://ebitengine.org).

## Requisitos

- Go 1.27+
- Linux: CGO e bibliotecas de desenvolvimento de X11/OpenGL
  (`libx11`, `libxrandr`, `libxcursor`, `libxinerama`, `libxi`, `mesa`). Em Wayland, roda via XWayland.

## Executar

```sh
go run ./cmd/aftermath            # cidade padrão
go run ./cmd/aftermath -seed 7    # outra cidade
go build -o bin/aftermath ./cmd/aftermath
```

Opções: `-seed N` (semente da cidade), `-zoom Z` (zoom inicial),
`-mode M` (modo de mapa: 0 território, 1 infecção, 2 satélite),
`-select B` (bairro selecionado, 0–5), `-facility F` (abre a instalação F
do bairro selecionado: 0 quartel, 1 abrigo), `-screenshot arquivo.png`
(salva a tela e encerra, para validação), `-speed S` (velocidade inicial,
0 = pausado), `-hours N` (simula N horas antes de abrir), `-recruit` e `-upgrade F`
(dão essas ordens na base antes de simular), `-build 2,3` (constrói instalações
na base antes de simular), `-debug` (linha de depuração
visível), `-shotframe N` (quadro da captura) e `-pick x,y` (seleciona o que estiver
no tile, como um clique).

## Controles

| Ação | Entrada |
|---|---|
| Pausar / retomar o tempo | Espaço · botão ▶/❚❚ na barra superior |
| Velocidade do tempo | + / - · degraus ao lado do botão de pausa |
| Selecionar | clique esquerdo: unidade → horda → zona segura → grupo de infectados → bairro |
| Mover unidade | com uma unidade sua selecionada, clique direito no destino |
| Formar patrulha | botão no painel de uma unidade sua |
| Construir instalação | seção Construir no painel de um bairro ou zona seus |
| Gerenciar instalação | botão Gerenciar no painel de um bairro seu |
| Detalhar um recurso | passar o mouse sobre ele na barra superior |
| Fechar janela / painel | Esc · botão × · clicar fora da janela |
| Modo de mapa | 1 Território · 2 Infecção · 3 Satélite · Tab alterna |
| Mover o mapa | arrastar com qualquer botão · WASD · setas |
| Zoom | roda do mouse (centrado no cursor) · Q/E |
| Recentralizar | Home |
| Informações de depuração | F3 |

## Testes

```sh
go test ./...
```

## Estrutura

```
cmd/aftermath/     ponto de entrada
internal/world/    geração da cidade e bairros: dados estáticos (Go puro)
internal/sim/      estado dinâmico e regras: facções, recursos, instalações,
                   comandos, balanceamento (Go puro)
internal/render/   câmera, pré-renderização do mapa e modos de mapa
internal/ui/       barra de recursos, painel do bairro, telas de instalação
internal/game/     integração com o Ebitengine: entrada e desenho
docs/decisions.md  decisões de arquitetura
```

## Progresso

- [x] Fase 1: fundação (janela, mapa procedural, câmera e zoom)
- [x] Fase 2: cidade interativa (bairros, seleção, informações)
- [x] Fase 3: gerenciamento (UI, quartel, abrigo, recursos)
- [x] Fase 4: simulação (tempo, produção, recrutamento)
- [x] Fase 5: território e apocalipse
  - [x] Etapa 1: território por tile e zonas seguras com fronteiras orgânicas
  - [x] Etapa 2: infectados e soldados como milhares de pontos
  - [x] Etapa 3: seleção de unidades, grupos e zonas
  - [x] Etapa 4: dinâmica (migração, hordas, ataques, combate, expansão)
- [x] Guerra entre facções (combate entre humanos, ofensivas, incursões rebeldes)
- [x] Contágio, proteção do abrigo e atendimento médico
- [x] Oficina (equipamento), Centro de pesquisa, Centro logístico e Fortificações
