# AFTERMATH

Jogo de estratégia, gerenciamento e sobrevivência em um apocalipse zumbi:
uma base fixa com instalações que evoluem, um mapa estratégico de regiões e
expedições automatizadas com decisões. Feito em Godot 4 + GDScript; o projeto
Godot fica na raiz do repositório.

Decisões: `docs/decisions.md`; narrativa: `docs/narrativa.md`. A versão original em
Go/Ebitengine (referência das regras) está no histórico do git, commit `7247017`; os
comentários que citam `internal/sim/*.go` se referem a ela.

## Requisitos

- Godot 4.7.x (testado com 4.7.2)
- Tiled 1.12+ (apenas para editar o layout da base, a partir da Fase 2)

## Executar

```sh
godot --path .                      # abre o jogo
godot -e --path .                   # abre o editor
godot --path . -- --hours 30 --screenshot /tmp/aftermath.png
```

Sem opções, o jogo abre na **tela inicial** (Continuar, Nova partida, Carregar, Sair)
e cada partida nova tem semente aleatória. Qualquer opção abaixo (menos `--title`) pula
a tela inicial e usa a semente padrão, se `--seed` não for dada.

Opções depois de `--` (validação automatizada):

| Opção | Efeito |
|---|---|
| `--seed N` | semente da partida |
| `--upgrade ID` | ordena a melhoria/restauração da instalação (repetível): `barracks`, `shelter`, `farm`, `workshop`, `logistics` |
| `--recruit` | ordena um recrutamento |
| `--hero ID` | põe o herói na base no início (repetível), por exemplo `commander` |
| `--hours N` | simula N horas antes de mostrar |
| `--speed S` | velocidade inicial (0 = pausado, 1–3) |
| `--select ID` | abre o painel da instalação |
| `--screen map` | começa no mapa global (`base` é o padrão; `ops` = Central de Operações) |
| `--zoom Z` | zoom inicial da base (1 a 2,5); com `--screen map`, zoom do mapa global |
| `--tutorial N` | mostra a introdução guiada no passo N (1 a 9) |
| `--city N` | partida numa cidade procedural de semente N (sem a opção, as capturas usam o mundo fixo; "Nova partida" sempre gera uma cidade) |
| `--level ID=N` | põe a instalação no nível N no início (validação visual) |
| `--ops-tab N` | aba da Central: 0 expedições, 1 soldados, 2 relatórios, 3 acontecimentos, 4 pesquisa, 5 recursos |
| `--launch ID` | envia uma expedição (Recolher, com os mais preparados e a sugestão) para o local; com `--hours`, a decisão do caminho e o relatório de volta abrem como no jogo |
| `--choose N` | responde com a opção N (a partir de 0) a cada decisão durante as horas simuladas |
| `--plan ID` | abre a janela de planejamento de expedição para o local (use `--explore ID` antes se ele for desconhecido) |
| `--dismiss-reports` | fecha os relatórios de volta que abririam (para capturas da Central) |
| `--explore ID` | revela um local do mapa global (repetível), por exemplo `central_hospital` |
| `--reveal-all` | revela todo o mapa global |
| `--attack QUEM` | põe atacando a base agora: `horde`, `raid` ou `both` (ver o combate na tela da base) |
| `--select-map ID` | seleciona uma região (`hospital`) ou um local (`central_supermarket`) no mapa |
| `--load SLOT` | carrega um save antes das outras opções (`manual_1`…`manual_5`, `auto_1`…`auto_3`, `quick`) |
| `--save SLOT` | salva depois das outras opções e das horas simuladas |
| `--menu` | abre o menu de pausa |
| `--saves MODO` | abre a janela de saves: `save` ou `load` |
| `--dialog QUAL` | abre uma janela para conferir o visual: `victory`, `defeat` ou `confirm` |
| `--title` | mostra a tela inicial mesmo com outras opções |
| `--screenshot ARQ` | salva a tela em PNG e encerra (sem salvamento automático) |

Exemplo: `godot --path . -- --upgrade barracks --recruit --hours 30 --select barracks --screenshot /tmp/base.png`

## Testes

```sh
tools/run_tests.sh                # todos (mostra só falhas e o resumo)
tools/run_tests.sh res://tests/unit/core
tools/run_tests.sh -v             # saída completa do gdUnit4
```

Os testes usam o gdUnit4 (em `addons/gdUnit4`) e rodam sem janela. O código de saída é
diferente de 0 em caso de falha. Mensagens `ERROR`/`WARNING` durante os testes que
verificam dados inválidos são esperadas. O script grava os saves dos testes em
`user://test_saves` (variável `AFTERMATH_SAVE_DIR`), longe dos saves do jogador.

## Controles

| Ação | Entrada |
|---|---|
| Pausar / retomar o tempo | Espaço · botão Retomar/Pausar |
| Velocidade do tempo | `+` / `-` · botões 1, 2, 3 (um dia de jogo em 120, 40 e 10 s) |
| Selecionar instalação | clique esquerdo no prédio (abre o painel) |
| Fechar o painel | Esc · botão Fechar · clique no pátio vazio |
| Menu (salvar, carregar, nova partida, menu principal, sair) | Esc com nada aberto · botão Menu |
| Salvamento rápido / carregar o rápido | F5 / F9 |
| Detalhar um recurso | passar o mouse sobre ele na barra superior |
| Trocar de tela (Base → Mapa global → Operações) | Tab · abas no topo |
| Zoom na base | roda do mouse (mira no cursor) |
| Mover a vista da base | arrastar com o botão direito ou do meio |
| Ver uma região ou um local | clique no mapa global (o local tem prioridade sobre a região) |

## Estrutura

```
src/            código sem cena
  core/           tipos básicos: ResourceType, ResourceBag, GameClock, SimRng, StateIO, Faction, ThreatLevel
  definitions/    classes Resource das definições (BalanceConfig, FacilityDefinition, ScenarioDefinition,
                  WorldDefinition, RegionDefinition, LocationDefinition, RouteDefinition…)
  state/          estado da partida, serializável (GameState, BaseState, WorldState, RegionState…)
  rules/base/     regras da base (economia, obras, pessoal, população) e consultas (BaseQueries)
  rules/world/    mapa global: rotas, perigo, caminhos (WorldQueries) e descoberta (DiscoveryRules)
  simulation/     Simulation (tick e comandos) e commands/
  persistence/    SaveService (JSON versionado em user://saves/, gravação atômica) e SaveCatalog
                  (5 slots manuais, 3 automáticos em rodízio, 1 rápido)
data/           definições (.tres): balance/, facilities/, scenarios/, world/
maps/base/      layout da base no Tiled (.tmx/.tsx), importado pelo YATI
assets/         pixel art isométrica gerada por tools/iso_art.py: base/ e world/; ui/theme.tres (tema)
scenes/         cenas e seus scripts: main/, base/, world_map/, ui/
tests/          unit/ (espelha src/), integration/ (cenas e sessão), content/ (dados e scripts), support/
tools/          scripts de linha de comando
addons/         gdUnit4 (testes) e YATI (importador do Tiled), versões fixadas
```

## Tema da interface

- Cores em `scenes/ui/theme/palette.gd`; estilos em `scenes/ui/theme/ui_theme.gd`.
- Depois de mudar qualquer um dos dois, gere o tema do projeto:
  `godot --headless --path . -s res://tools/build_theme.gd` (o teste `test_ui_theme` avisa se esquecer).

## Arte e mapa da base

Pixel art isométrica 2:1, toda gerada por `tools/iso_art.py` (determinística,
requer Pillow): `python3 -I tools/iso_art.py .` e depois `godot --headless --path . --import`.

- Instalações: `assets/base/facilities/<id>_<nível>.png`, níveis 0 (ruína) a 5, área de
  5 × 3 ladrilhos; o canto norte da área fica no pixel `ORIGIN` da imagem (igual a
  `FacilityView.IMAGE_ORIGIN`).
- Chão: `assets/base/tiles/base_terrain_iso.png` (ladrilhos 64 × 32; ordem = `TERRAIN`).
- Decoração: `assets/base/decor/<item>.png`; o pé da imagem é o canto sul do item.
- Mapa global: `assets/world/world_map_iso.png` (1 ladrilho do mundo = 4 px) e ícones dos
  tipos de local em `assets/world/icons/`.
- `maps/base/base.tmx` é isométrico (20 × 20, ladrilho 64 × 32) e editado no Tiled.
  `python3 -I tools/iso_art.py . --map` o recria a partir de `BASE_LAYOUT` (apaga edições).
- Base e mapa global têm zoom (roda do mouse) e arrasto (botão direito ou do meio),
  pela `PanZoomCamera`.
- Dia e noite na base (`DayNight`): à noite acendem janelas (`*_lights.png`), postes e a
  fogueira. Para ver: `godot --path . -- --upgrade barracks --hours 38` (22 h do dia 2).

## Regras do código

- **Tipagem estática obrigatória:** declarações sem tipo e acessos inseguros a
  `Variant` são **erros** (`project.godot`, seção `[debug]`). Para ler dados de um
  `Variant` (JSON, dicionários), confira o tipo com `is` e atribua a uma variável tipada.
- **Simulação sem nós:** `src/` não usa `Node`. As cenas leem o estado, ouvem sinais e
  pedem ações pela `GameSession`.
- **Cada classe de estado** tem `to_dict()`/`from_dict()` e um teste de ida e volta
  pelo JSON. Inteiros de 64 bits (por exemplo, o estado do RNG) são salvos como texto, e
  **floats são salvos com `StateIO.encode_float`** (bits exatos): o Godot não lê de volta
  exatamente um double escrito em texto.
- **Painéis e vistas** marcam-se "sujos" no sinal `changed` e se atualizam uma vez por
  quadro (na velocidade 3 há até 48 ticks por quadro).
