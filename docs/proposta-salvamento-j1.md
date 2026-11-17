# AFTERMATH — Proposta J1: salvar e carregar no jogo

| Versão | Data | Situação |
|---|---|---|
| 1 | 2026-11-16 | Proposta (perguntas na seção 9) |
| 2 | 2026-11-16 | **Aprovada**: S1–S5 conforme recomendado |
| 3 | 2026-11-16 | **Implementada** (ADR-039; `docs/migracao-godot.md`, seção 26) |

Contexto: item J1 da Fase 6 revista (`docs/migracao-godot.md`, seção 25). Objetivo:
permitir partidas longas, com salvamento manual, automático e carregamento pela
interface, **sem mudar o formato do save** (continua `SAVE_VERSION = 1`) e sem tocar nas
regras da simulação.

---

## 1. O que já existe

- `src/persistence/save_service.gd` (ADR-025): JSON versionado
  `{"save_version": 1, "state": GameState.to_dict()}`, floats com precisão total,
  `save_slot`/`load_slot` em `user://saves/<slot>.json`, recusa de JSON malformado,
  versão futura e estado corrompido, ponto de migração `_migrate`.
- Testes: ida e volta em texto e em arquivo, **"salvar no meio dá o mesmo resultado"**,
  erros (`tests/unit/persistence/`).
- `GameSession.use_state(state)` troca a partida carregada: recria a `Simulation`,
  pausa o tempo e emite `session_started`.
- Ao trocar de partida, as janelas já se ajustam: `DecisionDialog` reabre a decisão
  pendente (o `pending_event` está no estado) e `DefeatDialog` reaparece se a partida
  salva estava perdida.

## 2. O que falta

1. **Nenhum acesso pelo jogo:** `main.gd` só chama `start_new_game`; não há menu,
   botão nem atalho para salvar ou carregar.
2. **Listar saves exige ler o estado inteiro:** o arquivo não tem um resumo (dia, data
   real, tipo).
3. **Gravação não atômica:** `save_to` escreve direto no arquivo final; se o jogo fechar
   no meio, o save fica corrompido. Com salvamento automático isso passa a importar.
4. **Relatório de volta perdido ao carregar:** `ReportDialog._reset()` marca como vistas
   todas as expedições encerradas. Se a partida for salva logo depois de uma expedição
   voltar e antes de o relatório aparecer, ao carregar a janela não abre (o relatório
   continua na aba Relatórios da Central).

## 3. Proposta

### 3.1 Formato (sem mudar a versão)
- O envelope ganha uma chave **opcional** `meta`, ignorada por `deserialize`:
  `{"kind": "manual"|"auto"|"quick", "saved_at_ms": <unix em ms>, "hour": int,
  "soldiers": int, "survivors": int, "defeated": bool}`. (Implementação: milissegundos,
  porque na velocidade máxima o rodízio pode gravar mais de uma vez por segundo; o dia
  sai da hora.)
- Saves sem `meta` (os de hoje) continuam válidos; a lista mostra só o dia, lido do estado.
- `SAVE_VERSION` continua 1; nenhuma migração.

### 3.2 Gravação segura
- Grava em `<slot>.json.tmp` e depois renomeia para `<slot>.json`. Uma falha no meio
  deixa o save anterior intacto.

### 3.3 Slots (números na seção 9)
| Tipo | Arquivos | Como |
|---|---|---|
| Manual | `manual_1` … `manual_N` | O jogador escolhe o slot; sobrescrever pede confirmação |
| Automático | `auto_1` … `auto_M` (rodízio) | Sobrescreve o mais antigo |
| Rápido | `quick` | Atalho de teclado, se aprovado |

Nova classe **`SaveCatalog`** (`src/persistence/save_catalog.gd`): lista os slots com o
`meta`, encontra o mais recente, escolhe o próximo automático do rodízio e apaga. Fica
separada do `SaveService`, que continua cuidando só do formato.

### 3.4 Sessão
- `GameSession.save_game(slot, kind) -> String` e `load_game(slot) -> String` (devolvem
  "" ou o motivo, como `apply`). Carregar usa `use_state`.
- **Não salva** com a partida perdida. Salvar com uma decisão pendente é permitido: ela
  reaparece ao carregar.
- Salvar acontece entre ticks (a simulação só avança em `_process`), então o estado
  gravado é sempre consistente.

### 3.5 Salvamento automático
- Disparado por `day_passed` (o sinal já existe), no intervalo aprovado. Nada é gravado
  com a partida perdida.
- Opcional: salvar ao fechar a janela (`NOTIFICATION_WM_CLOSE_REQUEST`).

### 3.6 Interface
- **Menu de pausa** (Esc quando nada estiver aberto para fechar; hoje Esc fecha painéis
  e isso continua com prioridade): Continuar, Salvar, Carregar, Nova partida, Sair. Abrir
  o menu pausa o tempo, e fechar restaura a velocidade anterior.
- **Botão "Menu"** no HUD superior, para quem não conhece o atalho.
- **Janela de saves** (`SaveDialog`, no padrão do `ModalFrame`), em dois modos:
  - Salvar: slots manuais com dia, hora do jogo, data real, soldados e sobreviventes;
    vazio → grava, ocupado → confirma.
  - Carregar: todos os slots (manuais, automáticos, rápido), do mais recente para o mais
    antigo; avisa que o progresso não salvo será perdido; botão Apagar com confirmação.
  - Erros aparecem na janela, com a mensagem do `last_error`.
- **Aviso breve "Partida salva"** no HUD, sem entrar no registro de acontecimentos.
- A tela inicial com "Continuar" fica para o **J4**, que reaproveita esta janela.

### 3.7 Correção do relatório (item 4 da seção 2)
- `ExpeditionState` ganha `report_seen: bool`. A leitura de saves antigos usa `true`
  quando o campo falta, o que mantém o formato 1 compatível. `ReportDialog` passa a usar
  esse campo em vez do dicionário `_seen` em memória, e fechar o relatório o marca como
  visto.
- O campo é **estado de apresentação**: a simulação não lê esse campo.

### 3.8 Linha de comando (validação)
- `--load SLOT`: carrega o slot no início, antes das outras opções.
- `--save SLOT`: grava depois das opções e das horas simuladas (para gerar saves de teste
  e capturas).

## 4. Fora do escopo

- Tela inicial e "Continuar" (J4).
- Migração de formato (não há mudança de formato).
- Saves na nuvem, perfis, modo de save único ("ironman").
- Compatibilidade com mudanças de dados do balanceamento (J3): um save carrega com os
  números atuais dos `.tres`. Remover IDs de conteúdo (instalações, locais, eventos)
  quebraria saves; isso fica registrado como regra para o J3.

## 5. Arquivos

**Novos:** `src/persistence/save_catalog.gd`; `scenes/ui/dialogs/save_dialog.gd` e
`.tscn`; `scenes/ui/dialogs/pause_menu.gd` e `.tscn`;
`tests/unit/persistence/test_save_catalog.gd`; `tests/integration/test_save_ui.gd`.

**Modificados:** `src/persistence/save_service.gd` (`meta`, gravação atômica, apagar);
`scenes/main/game_session.gd` (`save_game`, `load_game`, salvamento automático);
`scenes/main/main.gd` e `main.tscn` (menu, janela, atalhos, `--load`/`--save`);
`scenes/main/command_line_options.gd`; `src/state/expedition_state.gd` (`report_seen`);
`scenes/ui/dialogs/report_dialog.gd`; `scenes/ui/hud/screen_tabs.gd` ou `time_panel.gd`
(botão Menu); `project.godot` (ações de atalho, se aprovadas);
`docs/migracao-godot.md`; `docs/decisions.md` (ADR-039); `README.md`.

## 6. Testes

- `SaveCatalog`: lista vazia; ordem pelo mais recente; rodízio do automático; apagar;
  save sem `meta` listado pelo dia do estado; arquivo corrompido listado como
  "corrompido", sem travar a lista.
- Gravação atômica: o `.tmp` não fica para trás; o save anterior sobrevive se a gravação
  falhar.
- Sessão: salvar → avançar → carregar volta ao mesmo estado; recusa com a partida
  perdida; carregar com decisão pendente reabre a decisão; salvamento automático no
  intervalo aprovado.
- `report_seen`: relatório não visto reaparece depois de carregar; save antigo sem o
  campo não reabre relatórios.
- Interface (scene_runner): Esc abre e fecha o menu e pausa; salvar num slot e carregar
  pela janela; confirmação de sobrescrever e apagar.
- Os 238 testes atuais continuam passando.

## 7. Riscos

| Risco | Mitigação |
|---|---|
| Esc passar a abrir o menu quando o jogador queria fechar algo | O menu só abre se nada foi fechado por aquele Esc |
| Salvamento automático travar o jogo por um quadro | O JSON atual é pequeno; medir na implementação e registrar |
| Saves de teste sujarem `user://saves` do jogador | Os testes usam uma pasta própria (`SAVE_DIR` configurável no `SaveCatalog`) |
| O jogador perder progresso ao carregar por engano | Confirmação com o aviso de progresso não salvo |

## 8. Entrega

Uma entrega única (J1), com commit próprio, ADR-039 e a seção 26 em
`docs/migracao-godot.md`. Validação visual por `--screenshot` (sessão Wayland).

## 9. Perguntas para aprovação

Respostas do responsável (2026-11-16): **todas aprovadas conforme a recomendação.**

| # | Pergunta | Decisão |
|---|---|---|
| S1 | Quantos slots manuais? | **5** |
| S2 | Salvamento automático: intervalo e rodízio | **1 vez por dia de jogo (00:00), rodízio de 3** |
| S3 | Formas de acesso | **Menu de pausa (Esc) + botão Menu no HUD + F5/F9 (rápido)** |
| S4 | Salvar automaticamente ao fechar a janela? | **Sim**, no rodízio automático |
| S5 | Corrigir o relatório perdido ao carregar (3.7)? | **Sim** |
