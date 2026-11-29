# AFTERMATH — guia para o Claude

Godot 4.7 + GDScript, projeto na raiz. Base fixa com instalações, mapa global de 6
regiões e expedições com decisões; hordas e rebeldes pressionam a base.

## Comandos
- Testes: `tools/run_tests.sh [res://tests/caminho]` (só falhas e resumo; `-v` = completo).
  Durante o trabalho rode só a suíte afetada; a completa, uma vez no fim.
- Depois de criar um `class_name` ou trocar arte: `godot --headless --path . --import`.
- Captura de tela: `godot --path . -- --hours N --screenshot ARQ` (opções no README).
  Para capturas com saves, use `AFTERMATH_SAVE_DIR` numa pasta temporária.
- Balanceamento (`tools/balance_report.gd`, ~40 s): **só quando o responsável pedir**.

## Onde fica o quê
- `src/state/` estado serializável · `src/rules/{base,world,expedition}/` regras ·
  `src/definitions/` Resources · `src/simulation/` tick e `commands/` ·
  `data/` .tres (números em `data/balance` e `src/definitions/balance_config.gd`) ·
  `scenes/` interface · `tests/support/fixtures.gd` partidas prontas.
- Ordem do tick: `src/simulation/simulation.gd`.

## Convenções
- Tipagem estática; acesso inseguro a `Variant` é erro: confira com `is` e atribua a
  variável tipada. Valores do JSON passam por `StateIO` (floats com `encode_float`).
- `src/` não usa `Node`. Estado novo = campo opcional no `to_dict`/`from_dict` (saves
  antigos continuam abrindo; `SAVE_VERSION` fica 1).
- Testes: `Fixtures.data()` desliga o mundo vivo; regras de hordas, rebeldes e infecção
  usam `Fixtures.live_data()` / `live_sim()`; para mudar números num teste, `Fixtures.live_copy()`.
- Testes de interface: confira valores e estado, não frases inteiras; ao mudar um texto,
  afrouxe o teste que quebrar em vez de copiar a frase nova.
- Comentários explicam a regra e citam a origem no Go quando houver; histórico de
  aprovação fica no git, não no código.

## Como trabalhar com o responsável
- Número sem origem no Go: proponha opções (AskUserQuestion) antes de usar.
- Não mude `docs/narrativa.md` nem invente narrativa.
- Sem propostas nem planos em `docs/`: decida no chat e registre uma linha em
  `docs/decisions.md` quando a decisão for de arquitetura ou de regra.
- Commits só quando pedido.
- O jogador costuma ter o próprio jogo aberto (Wayland: xdotool não funciona); valide
  com `--screenshot` e gdUnit, sem tocar na janela dele.

## Situação (2026-11-29)
- Próxima direção (ADR-062): herói com grupo andando pela cidade, batalha tática em tempo real com pausa,
  partidas encadeadas. Etapa 1 (ADR-063) feita, sem commit: `PartyState` (`GameState.party`), `PartyRules`
  (`src/rules/party/`), `CityPaths` (A* nas ruas, `GameData.city`), comandos Launch/Move/ReturnParty,
  `PartyLauncher` (sai pelo painel da base no mapa), grupo no mapa com botão direito para mover; ver com
  `--city 7 --hero commander --party ID --screen map`. Etapa 2 (ADR-064) feita, sem commit: contato pausa e pergunta
  (`ContactDialog`, `ResolveContactCommand`), `src/rules/battle/` (passos de 0,1 s, só na memória em
  `GameSession.battle`), `BattleView` (sprites na camada de objetos da cidade) e `BattleHud`, resultado por
  `FinishBattleCommand` + 1 h; herói caído (`GameState.fallen_hero`) e grupo de resgate sem herói. Ver com
  `--party ID --battle S`. Etapa 3 (ADR-065) feita, sem commit: `EnterLocationCommand`, batalha `Enemy.LOCATION`
  (defensores pela densidade, caixas `BattleState.Crate`), botão Entrar no painel do grupo, Enviar resgate no
  painel da base, marca do herói caído no mapa; ver com `--party ID --hours 30 --enter S`. Falta mostrar ao
  responsável; próxima: etapa 4 (partidas encadeadas), depois da ocupação.
- Ocupação revista (ADR-066, substitui o caminho do ADR-053), sem commit: parte 1 (`PostState`, `PostRules`,
  `OccupyLocationCommand`, `TransferPostCommand`, `PostDialog`, bandeira no mapa) e parte 2 (`ConvoyRules`,
  objetivo `CONVOY` nas expedições, escolta pelo grupo, `SetPostOrderCommand`, nível e escolta no painel) feitas;
  ver com `--party ID --hours 30 --occupy`. Parte 3 feita: hordas (`nearest_post`) e incursões (`target_post`)
  atacam postos, `PostDefense` (fórmulas da base, rupturas matam civis, queda sem guarnição), defesa tática se o
  grupo estiver a até 6 pisos (contato `post_horde`/`post_raid`, guarnição na batalha); `RaidState.attacks_base()`
  separa os ataques à base. Ver com `--occupy --battle S`. Parte 4 feita: `scenes/post/post_screen.gd` (marco da
  cidade + decoração por nível, ronda e trabalho; botão "Ver o posto" no painel), `gate` e `post_flag` em
  `tools/iso_art.py`; ver com `--occupy --post-view`. Falta mostrar ao responsável.
- Bandos errantes e perseguição (ADR-067), sem commit: `PackState`/`PackRules` (`GameState.packs`), contato
  `pack` e batalha `Enemy.PACK`, `PursueCommand` (botão direito numa horda ou bando), bando no mapa e no painel;
  ver com `--city 7 --reveal-all --hours 6 --screen map`. Mexe na infecção das regiões: rever no balanceamento.
- Exploração andando e ruas bloqueadas (ADR-068), sem commit: névoa de 6 pisos (`PartyRules._reveal`), vasculhar
  (`PartyTaskCommand` &"search", `GameState.searched`, emboscada = bando `ambush`), `BlockRules`/`BlockState`
  (12 bloqueios, peças do kit da cidade + aviso no mapa, `CityPaths.find(..., blocked)`, limpar = tarefa &"clear").
  Ideias 1 (mais locais), 5 (expedições pelas ruas) e 6 (acontecimentos na rua, textos do responsável) pendentes.
- Feito: fases 0–5, J1 (saves), J4 (tela inicial), J3 (balanceamento), ameaças visíveis
  (ADR-042) e combate visível na base (`scenes/base/battle_*.gd`, sprites de
  `assets/characters/`, ver com `--attack both`) e moradores com rotina (H1,
  `scenes/base/residents_layer.gd`, ADR-043), sem commit. Balanceamento atual: jogador parado não perde em 60 dias; aguarda o
  responsável jogar.
- J2 (vitória "Zona segura", ADR-047, `src/rules/world/victory_rules.gd`) feito, sem commit.
- J5 (introdução guiada, ADR-048, `scenes/ui/hud/tutorial_panel.gd`; ver com `--tutorial N`) feito.
- Cidade procedural (ADR-049), em 5 etapas: 1 kit de peças (`tools/city_art.py`, feito), 2 gerador de
  layout (`src/world_gen/`, `scenes/world_map/city_view.gd`, feito), 3 mundo jogável
  (`src/world_gen/city_world.gd`, `--city N`, feito), 4 nova tela do mapa (`WorldMapScreen` no modo
  cidade; "Nova partida" gera cidade, feito), 5 balanceamento (ADR-055, feito; `balance_report.gd --city`). Prévias: `python3 -I tools/city_art.py . PASTA`;
  cidade de uma semente: `godot --path . res://scenes/world_map/city_preview.tscn -- --seed N [--zoom Z --focus X,Y] --screenshot ARQ`.
- Sons do combate (ADR-056) feito, sem commit: `scenes/base/battle_audio.gd`; refazer os arquivos com
  `python3 -I tools/sfx_art.py assets/sfx --sem-amostra` (sem a opção, grava também uma amostra para ouvir).
- Ocupação de locais (ADR-053): regras decididas, não iniciada; começa pela etapa 1.
- Momentos para o tempo lento (ADR-057), sem commit: defesa ativa (`DefenseRules` ordens,
  `SetDefenseOrderCommand`, `scenes/ui/hud/defense_banner.gd`) e oportunidades no mapa
  (`src/rules/world/opportunity_rules.gd`) e trabalho dos moradores (`src/rules/base/work_rules.gd`,
  `scenes/ui/work_control.gd`) feitos; falta acontecimentos na base (textos do responsável).
- Soldados com identidade (ADR-054) feito, sem commit: `src/rules/base/rank_rules.gd`,
  `src/definitions/soldier_names.gd`, ficha na aba Soldados. Falta avaliar o estado "ferido".
- Redesenho da interface (ADR-058), sem commit: etapa 1 (tema, HUD, painéis) feita e mostrada ao responsável.
  Etapa 2, a Central (`scenes/operations/`), feita: cartões `StatCard` no topo de Soldados e Recursos com as
  regras como dicas, eficácia explicada na dica de cada célula, ficha/ameaças/recrutamento numa coluna lateral,
  Recursos só com o controle do Posto (as outras frentes resumidas; ajuste no painel da instalação), Expedições
  com cartão vazio no lugar da lista (`OpsUi.empty_state`, também em Relatórios e Acontecimentos); Relatórios com
  resumo em cartão e seção Diário; Acontecimentos com ícone por linha; Pesquisa com cartões no topo e um cartão
  por projeto (barra de andamento). Etapa 3, diálogos, feita: `ModalFrame.header` (título + X) e
  `ModalFrame.resource_chips`; `ReportView` (cartões, fichas de recurso, decisões, diário) na janela de volta e na
  aba Relatórios; decisão com cartão da expedição e baixas ao lado dos efeitos; planejador com rota em cartão,
  colunas de treino/equipamento, ícones nos suprimentos e estimativa em grade; saves em cartões; pausa com o dia.
  Confirmação com ícone; derrota e vitória com `EndSummary` (ícone, título na cor do resultado, dia, motivo,
  cartões e botões lado a lado). Falta mostrar as etapas 2 e 3 ao responsável.
  Capturas dos diálogos: `--plan ID`, `--launch ID --hours N [--choose 0]`, `--menu`, `--saves save|load`,
  `--dialog victory|defeat|confirm`.
- Combate por setores (ADR-059), sem commit: etapa 1 (regras) feita — `src/rules/base/sector_rules.gd`,
  `src/definitions/base_layout.gd` (centros das instalações do `maps/base/base.tmx`, conferidos por teste),
  defesa e incursões por lado em `DefenseRules`/`RebelRules`, comandos `MoveSectorCommand` e
  `SetSectorAutoCommand`, ataque começando derruba a velocidade para 1 (`GameSession`). Etapa 2 (interface) feita:
  `DefenseBanner` aparece também no aviso (horda/incursão a caminho), com os 4 lados (soldados, a caminho, ameaça,
  "+5 aqui" do lado que mais sobra via `SectorRules.donor`) e o interruptor Automático; figuras de soldado da
  `BattleLayer` divididas pelos lados (`defender_sides`). Etapa 3 (ações) feita: `src/rules/base/defense_actions.gd`
  (morteiro, barricada, contra-ataque, socorro; números em `BalanceConfig`), `UseDefenseActionCommand`, linha de
  ações no `DefenseBanner` (ação de lado → escolher o lado no cartão). Falta mostrar ao responsável. Balanceamento
  não refeito (o jogador parado deve perder um pouco mais): rodar os bots quando o responsável pedir.
  Arte: `python3 -I tools/ui_art.py .` e depois `--import` e `tools/build_theme.gd`.
- Heróis (ADR-060), sem commit: base feita — `HeroDefinition` (`data/heroes/*.tres`), `BaseState.heroes` (IDs),
  `HeroRules` (bônus do elo; frente &"troops" soma à patente na força da defesa), figura na base (`ResidentsLayer`,
  papel &"hero", frente do Quartel), `--hero ID`, seção Heróis na aba Soldados (cartão por herói, eficácia com o bônus).
  Natanny (`commander`, Comandante Lendária, soldado) posta nos saves do
  responsável (cópia em `saves/backup_antes_heroi_2026-11-27`). Falta (o responsável vai pensar): surgir no mapa e resgate,
  expedições e morte; outras frentes chegam com os próximos heróis.
- Personagens em 64 px (ADR-061), sem commit: `BattleFigure` aceita 32 e 64 px; o responsável gera as folhas e elas entram com
  `python3 -I tools/sprite_import.py ORIGEM.png ID [--preview ARQ]` + `--import`. Todas as folhas são arte do
  responsável (`tools/char_art.py` removido): zombie_1–4 em 32 px, o resto em 64 px. Sombra, disco no chão, franja,
  pontilhado ou cabeça passando da célula exigem limpeza antes do import; trabalho tem 4 quadros.
