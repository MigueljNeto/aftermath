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

## Situação (2026-11-22)
- Feito: fases 0–5, J1 (saves), J4 (tela inicial), J3 (balanceamento), ameaças visíveis
  (ADR-042) e combate visível na base (`scenes/base/battle_*.gd`, sprites de
  `tools/char_art.py`, ver com `--attack both`) e moradores com rotina (H1,
  `scenes/base/residents_layer.gd`, ADR-043), sem commit. Balanceamento atual: jogador parado não perde em 60 dias; aguarda o
  responsável jogar.
- J2 (vitória "Zona segura", ADR-047, `src/rules/world/victory_rules.gd`) feito, sem commit.
- J5 (introdução guiada, ADR-048, `scenes/ui/hud/tutorial_panel.gd`; ver com `--tutorial N`) feito.
- Cidade procedural (ADR-049), em 5 etapas: 1 kit de peças (`tools/city_art.py`, feito), 2 gerador de
  layout (`src/world_gen/`, `scenes/world_map/city_view.gd`, feito), 3 mundo jogável
  (`src/world_gen/city_world.gd`, `--city N`, feito), 4 nova tela do mapa (`WorldMapScreen` no modo
  cidade; "Nova partida" gera cidade, feito), 5 balanceamento. Prévias: `python3 -I tools/city_art.py . PASTA`;
  cidade de uma semente: `godot --path . res://scenes/world_map/city_preview.tscn -- --seed N [--zoom Z --focus X,Y] --screenshot ARQ`.
