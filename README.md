# AFTERMATH

Jogo de estratégia, gerenciamento e sobrevivência em um apocalipse zumbi:
uma base fixa com instalações que evoluem, um mapa estratégico de regiões e
expedições automatizadas com decisões. Feito em Godot 4 + GDScript; o projeto
Godot fica na raiz do repositório.

Plano, arquitetura e situação: `docs/migracao-godot.md`; decisões: `docs/decisions.md`
(ADR-017 em diante); conteúdo aprovado das fases 3 e 4: `docs/proposta-mundo-fase3.md` e
`docs/proposta-expedicoes-fase4.md`. A versão original em Go/Ebitengine (referência das
regras) está no histórico do git, commit `7247017`; os comentários que citam
`internal/sim/*.go` se referem a ela.

## Requisitos

- Godot 4.7.x (testado com 4.7.2)
- Tiled 1.12+ (apenas para editar o layout da base, a partir da Fase 2)

## Executar

```sh
godot --path .                      # abre o jogo
godot -e --path .                   # abre o editor
godot --path . -- --hours 30 --screenshot /tmp/aftermath.png
```

Opções depois de `--` (validação automatizada):

| Opção | Efeito |
|---|---|
| `--seed N` | semente da partida |
| `--upgrade ID` | ordena a melhoria/restauração da instalação (repetível): `barracks`, `shelter`, `farm`, `workshop`, `logistics` |
| `--recruit` | ordena um recrutamento |
| `--hours N` | simula N horas antes de mostrar |
| `--speed S` | velocidade inicial (0 = pausado, 1–3) |
| `--select ID` | abre o painel da instalação |
| `--screen map` | começa no mapa global (`base` é o padrão; `ops` = Central de Operações) |
| `--zoom Z` | zoom inicial da base (1 a 2,5) |
| `--ops-tab N` | aba da Central: 0 expedições, 1 soldados, 2 relatórios, 3 acontecimentos, 4 recursos |
| `--dismiss-reports` | fecha os relatórios de volta que abririam (para capturas da Central) |
| `--explore ID` | revela um local do mapa global (repetível), por exemplo `central_hospital` |
| `--reveal-all` | revela todo o mapa global |
| `--select-map ID` | seleciona uma região (`hospital`) ou um local (`central_supermarket`) no mapa |
| `--screenshot ARQ` | salva a tela em PNG e encerra |

Exemplo: `godot --path . -- --upgrade barracks --recruit --hours 30 --select barracks --screenshot /tmp/base.png`

## Testes

```sh
tools/run_tests.sh                # todos
tools/run_tests.sh res://tests/unit/core
```

Os testes usam o gdUnit4 (em `addons/gdUnit4`) e rodam sem janela. O código de saída é
diferente de 0 em caso de falha. Mensagens `ERROR`/`WARNING` durante os testes que
verificam dados inválidos são esperadas.

## Controles

| Ação | Entrada |
|---|---|
| Pausar / retomar o tempo | Espaço · botão Retomar/Pausar |
| Velocidade do tempo | `+` / `-` · botões 1, 2, 3 (2, 6 e 24 horas de jogo por segundo) |
| Selecionar instalação | clique esquerdo no prédio (abre o painel) |
| Fechar o painel | Esc · botão Fechar · clique no pátio vazio |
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
  persistence/    SaveService: JSON versionado em user://saves/
data/           definições (.tres): balance/, facilities/, scenarios/, world/
maps/base/      layout da base no Tiled (.tmx/.tsx), importado pelo YATI
assets/         pixel art gerada por tools/pixel_art.py: base/ (tiles e instalações) e world/ (fundo do mapa global)
scenes/         cenas e seus scripts: main/, base/, world_map/, ui/
tests/          unit/ (espelha src/), integration/ (cenas e sessão), content/ (dados e scripts), support/
tools/          scripts de linha de comando
addons/         gdUnit4 (testes) e YATI (importador do Tiled), versões fixadas
```

## Tema da interface

- Cores em `scenes/ui/theme/palette.gd`; estilos em `scenes/ui/theme/ui_theme.gd` (ADR-035).
- Depois de mudar qualquer um dos dois, gere o tema do projeto:
  `godot --headless --path . -s res://tools/build_theme.gd` (o teste `test_ui_theme` avisa se esquecer).

## Arte e mapa da base

- `tools/pixel_art.py` gera a pixel art (determinística, requer Pillow):
  `python3 -I tools/pixel_art.py .` e depois `godot --headless --path . --import`.
  - Instalações em vista 3/4 (telhado + fachada, luz do alto à esquerda), uma imagem por
    nível (0 = ruína): `assets/base/facilities/<id>_<nível>.png`, 192×128. Os níveis
    acrescentam anexo, janelas, antena ou caixa d'água, painéis solares e, no 5, sacos de
    areia e holofotes. A Horta planta um canteiro por nível; estufa no 4.
  - Tiles de 32 px do terreno: `assets/base/tiles/base_terrain.png` (ordem = ids do `.tmx`).
  - Fundo do mapa global: `assets/world/world_map.png` (3 px por tile, desenhado ×2), um
    tipo de bairro por região. Regiões desconhecidas ficam sob névoa.
  - Decoração da base (só visual): `assets/base/decor/<item>.png` e a coleção de imagens
    `maps/base/base_decor.tsx`. Os itens são objetos da camada `decor` do `base.tmx`
    (mova, apague ou acrescente no Tiled).
  - Arte feita à mão pode substituir os arquivos mantendo nomes e tamanhos.
- O mapa da base (`maps/base/base.tmx`) é editado no Tiled. Cada instalação é um objeto
  da camada `facilities` com classe `instance`, `res_path` apontando para
  `scenes/base/facility_view.tscn` e `facility_id` igual ao ID da definição. Propriedades
  de tile com o prefixo `data_` viram *custom data* (ADR-026). Um teste confere que o
  mapa tem exatamente as instalações do cenário.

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
