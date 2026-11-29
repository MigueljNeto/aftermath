# AFTERMATH — Proposta H1: habitantes da base (MVP)

| Versão | Data | Situação |
|---|---|---|
| 1 | 2026-11-17 | **Aprovada** (H1-1 a H1-4 conforme recomendado) |
| 2 | 2026-11-17 | H1-3 revista: estilo chibi 32 × 32 do infográfico de direção de arte; prévia na seção 6 aguardando aprovação |

Contexto: pedido do responsável em 2026-11-17, fora da ordem J1–J6 da Fase 6
(`docs/migracao-godot.md`, seção 25). O J2 continua esperando a condição de vitória.

Pedido: sistema híbrido (habitantes individuais e grupos), rotinas por horário e
atividade, personagens em pixel art com animações, movimentação entre as instalações,
atividades (trabalhar, descansar, patrulhar, comer), rotina interrompida por
acontecimentos do mundo. MVP: alguns individuais, um grupo de trabalhadores, movimento
entre instalações e uma rotina diária simples.

---

## 1. Situação atual

| Área | Hoje | Consequência |
|---|---|---|
| Personagens | Civis agregados (`BaseState.population`, 180 no início); soldados individuais (`SoldierState`: id, treino, equipamento; 24 no início; Q2). Ninguém tem nome, posição ou rotina | O habitante é um conceito novo |
| Instalações | 7 `FacilityState` (id, nível, obra); na tela, `FacilityView` posta pelo Tiled, área 5 × 3 ladrilhos. No início só Quartel e Abrigo funcionam | Áreas viram obstáculos; destinos saem das views; a rotina precisa prever instalação inoperante |
| Tempo | Tick de 1 h, ordem fixa (`Simulation.tick`); relógio a 2, 6 ou 24 h/s; sinais `hour_passed`/`changed` (ADR-023/024) | Rotina por hora casa com o tick; a caminhada (minutos de jogo) é menor que um tick e fica na apresentação |
| Mapa | `base.tmx` 20 × 20, ladrilho 64 × 32 (YATI); camada `objects` com `y_sort_enabled`; mundo → tela em `FacilityView.iso()` | Personagens filhos de `objects` são ordenados com os prédios sem código novo |
| Caminhos | Não existem; ruas (ladrilhos 9–11) e decoração são só visuais | Grade de navegação montada a partir do mapa |
| Sprites | Arte gerada por código, determinística (`tools/iso_art.py`, ADR-036); nenhum sprite animado | Gerador próprio, mesma paleta e luz |
| Save | JSON v1, `to_dict`/`from_dict` por classe; campos novos opcionais (5b–5d) | Habitantes como chaves opcionais, `SAVE_VERSION` inalterado |

## 2. Princípio

**A simulação guarda quem são os habitantes e diz o que cada um faz em cada hora; a
apresentação decide onde estão a cada quadro.** Mesmo princípio dos pontos do Go
(ADR-011).

- Nada muda no `Simulation.tick` e nada usa `state.rng`: o balanceamento (ADR-041) e o
  "salvar no meio" continuam valendo. Conferência: `tools/balance_report.gd` com números
  idênticos antes e depois.
- A atividade é uma **função pura**: `(habitante, hora do dia, estado) → (atividade, lugar)`.
- Posição, caminho e animação **não são salvos**; ao carregar, cada um aparece onde a
  atividade atual manda.

## 3. Componentes (ADR-019)

**Definições** (`.tres`, carregadas por `GameData` como as instalações):
- `InhabitantDefinition`: id, nome, papel (civil, soldado), folha de sprite, rotina.
- `RoutineDefinition`: faixas `(hora inicial, atividade, lugar)`. Atividades `WORK`,
  `REST`, `EAT`, `PATROL`, `SLEEP`. Lugar = ID de instalação ou ponto do mapa
  (`eat`, `patrol`, `rest`, `rally`).
- O elenco inicial (individuais e grupo) fica no `ScenarioDefinition`.

**Estado:** `InhabitantState` (id, definição, `alive`) e `WorkGroupState` (id,
instalação, membros), em `BaseState.inhabitants`/`work_groups` (chaves opcionais; save
antigo recebe o elenco do cenário).

**Regras:** `RoutineRules` (`src/rules/base/routine_rules.gd`), só consultas, sem tick.
Interrupções do MVP, tiradas do estado existente, na ordem:
1. **Alerta** (horda ou incursão atacando a base): soldados aos portões, civis ao abrigo.
2. **Obra em andamento:** a turma vai à instalação em obras.
3. **Instalação inoperante:** quem trabalharia lá descansa no acampamento.
4. **Sem comida:** a refeição vira descanso.

**Apresentação** (`scenes/base/inhabitants/`):
- `BaseNav`: `AStarGrid2D` com células de 16 unidades (40 × 40); bloqueia as áreas das
  `FacilityView`, a decoração e a cerca; abre as portas e os vãos dos portões.
- `InhabitantView` (Node2D + Sprite2D com `hframes`/`vframes`): anda o caminho, escolhe a
  direção (sw/nw = espelho), toca a animação, some ao entrar para dormir.
- `WorkGroupView`: até 6 `InhabitantView` seguindo o mesmo caminho com deslocamentos;
  uma figura representa N pessoas.
- `InhabitantLayer`: criado pela `BaseScreen`, põe as views na camada `objects`; a cada
  `hour_passed`/`changed`, recalcula as atividades e manda cada um ao destino.
- Tempo: avanço em horas de jogo do quadro (`delta × HOURS_PER_SECOND`); pausado,
  congela; atraso de saída fixo por id (alguns minutos de jogo); parada com a Central
  de Operações aberta.

**Mapa:** camada de pontos `anchors` no `base.tmx` (propriedade `anchor`); propriedade
opcional `door` nas instalações (padrão: meio da borda sul da área).

## 4. Decisões (aprovadas em 2026-11-17)

| # | Pergunta | Decisão |
|---|---|---|
| H1-1 | Os habitantes afetam a economia? | **Não no MVP**: mostram a economia atual, sem mudar produção nem balanceamento |
| H1-2 | Ligação com a população | A turma tira os membros de `population` (figuras = dados, até 6); os individuais são personagens fixos do cenário e não morrem no MVP |
| H1-3 | Tamanho e estilo do sprite | **32 × 32 px, chibi** (direção de arte "Habitantes de Aftermath" v1.1, do responsável), 4 direções diagonais (2 desenhadas + espelho). Substitui a primeira prévia de 16 × 32 |
| H1-4 | Prioridade | Entra agora, antes do J5 |

## 5. Elenco e rotina do MVP

| Quem | Papel | Rotina |
|---|---|---|
| Sargento | soldado | patrulha os portões de dia; dorme no Quartel |
| Médica | civil | trabalha no Abrigo; come na fogueira; dorme no Abrigo |
| Cozinheira | civil | prepara as refeições na fogueira; dorme no Abrigo |
| Mecânico | civil | Oficina (pátio de veículos enquanto a Oficina estiver no nível 0) |
| Turma de trabalho (grupo) | civis | Horta (ou a obra em andamento); refeições; dorme no Abrigo |

Dia base: 6h acordar · 7h–12h trabalho · 12h refeição · 13h–18h trabalho · 19h refeição ·
20h descanso · 22h dormir. A cozinheira começa uma hora antes de cada refeição.

## 6. Arte (H1a)

Direção de arte: infográfico "Habitantes de Aftermath" v1.1 (sprite 32 × 32, cabeça grande,
três tons, contorno forte, cores sóbrias, leitura clara da função). A referência é
pintada; o gerador chega perto com acabamento de pixel art montada.

`tools/char_art.py` (separado do `iso_art.py`, que já tem ~1.500 linhas): luz da
esquerda, determinístico, **montagem por camadas** a partir de uma ficha por personagem
(pernas, tronco e roupa, braços, cabeça, cabelo, rosto, chapéu, ferramenta). Variações
(barba, óculos, cabelo, chapéu, roupa) saem da ficha, sem desenhar cada pessoa.

- Quadro de 32 × 32 px, pé no pixel (16, 30); cabeça ~40% da altura.
- Folha por personagem: linhas `idle_se, idle_ne, walk_se, walk_ne, work_se, work_ne`;
  quadros: parado 2 (respira), andando 6 (contato, descida, passagem × 2, com o corpo
  subindo e descendo), trabalho 4.
- Direções: a referência usa cima/baixo/lados; a base é isométrica, então são as 4
  diagonais (se e ne desenhadas; sw e nw espelhadas).
- Trabalho por ferramenta: pá/enxada (ergue, crava, puxa), chave (gira), fuzil (vigia
  para os lados e mira), concha (mexe a panela no chão, com vapor), prancheta (anota),
  caixote (levanta).
- Elenco: Sargento, Médica, Cozinheira, Mecânico e 4 variantes da turma.
- A noite escurece os personagens pelo `CanvasModulate` existente.

## 7. Etapas

1. **H1a** — esta proposta e o gerador de sprites (prévia para aprovação).
2. **H1b** — definições, estado, save opcional, `RoutineRules`; testes (ida e volta,
   save antigo, rotina por hora, cada interrupção) e `balance_report` idêntico.
3. **H1c** — camada `anchors` e `BaseNav`; testes (caminho entre todas as portas e
   pontos; nenhuma célula livre dentro de um prédio).
4. **H1d** — views, animação e integração na `BaseScreen`; testes de integração (aparecem;
   alerta; pausado não mexe) e captura com `--screenshot`.
5. Fechamento: ADR-042 e seção no `docs/migracao-godot.md`.

**Fora do MVP:** clicar num habitante; mortes ligadas a soldados; habitantes na
produção; patrulha de grupo de soldados; mais grupos.
