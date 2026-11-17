# AFTERMATH — Proposta J4: fluxo de partida

| Versão | Data | Situação |
|---|---|---|
| 1 | 2026-11-16 | Proposta (perguntas na seção 8) |
| 2 | 2026-11-16 | **Aprovada**: J4-1 a J4-4 conforme recomendado |
| 3 | 2026-11-16 | **Implementada** (ADR-040; `docs/migracao-godot.md`, seção 27) |

Contexto: item J4 da Fase 6 revista (`docs/migracao-godot.md`, seção 25). O J1 já entregou
o menu de pausa e a janela de saves; o J4 completa o fluxo com uma **tela inicial** e a
volta a ela, sem mexer nas regras da simulação nem no formato do save.

---

## 1. Situação atual

- `main.gd` cria uma partida nova em `_ready` e a mostra direto (`start_new_game` com a
  semente da linha de comando; padrão **2026**, `CommandLineOptions.DEFAULT_SEED`). Toda
  partida aberta pelo jogo tem a mesma semente.
- O J1 trouxe: menu de pausa (Continuar, Salvar, Carregar, Nova partida, Sair), janela
  de saves (`SaveDialog`), confirmação (`ConfirmDialog`), `SaveCatalog.latest()`.
- A janela "A base caiu" (`DefeatDialog`) só oferece "Nova partida".
- 6 suítes de teste instanciam `main.tscn` e esperam a partida visível logo ao abrir.

## 2. Proposta

### 2.1 Tela inicial (`TitleScreen`)
- Mostrada ao abrir o jogo. Conteúdo:
  - **AFTERMATH** e o lema "O futuro não está definido." (de `docs/narrativa.md`);
  - **Continuar**: carrega o save carregável mais recente (`SaveCatalog.latest()`), com o
    resumo embaixo ("Dia 5, 02:00 · salvo em 16/11/2026 23:01"); desabilitado se não
    houver save;
  - **Nova partida**: começa uma partida nova (semente na pergunta J4-4);
  - **Carregar partida**: abre a janela de saves do J1 no modo carregar;
  - **Sair do jogo**.
- **Implementação: camada sobre a cena principal**, não uma cena separada. A `Main`
  continua sendo a cena inicial, cria a sessão como hoje e mostra a `TitleScreen` por
  cima; escolher uma opção esconde a tela e segue. Vantagens: nada de troca de cena nem
  de estado global para passar a escolha, e as telas, o HUD e os testes continuam iguais.
  O fundo da tela inicial é decidido na pergunta J4-1.
- Enquanto a tela inicial está aberta, o tempo fica parado, os atalhos do jogo (Espaço,
  +/−, Tab, F5/F9) não agem e Esc não abre o menu de pausa.
- Carregar pela tela inicial usa as mesmas confirmações do J1, menos o aviso de
  "progresso não salvo" (ainda não há partida em jogo).

### 2.2 Voltar à tela inicial
- Menu de pausa: novo item **Menu principal** (pergunta J4-3). Faz o salvamento
  automático (como ao sair) e mostra a tela inicial.
- Janela "A base caiu": botões **Carregar partida** e **Menu principal**, além de
  "Nova partida" (pergunta J4-3).

### 2.3 Linha de comando e testes
- Qualquer opção de validação (`--hours`, `--screenshot`, `--load` etc.) **pula a tela
  inicial**, para as capturas e a validação continuarem como hoje.
- Nova opção `--title` mostra a tela inicial mesmo com outras opções (para capturas
  dela).
- `--seed N` continua fixando a semente.
- `Main.show_title` (padrão verdadeiro, ajustado pelas opções acima); as 6 suítes que
  instanciam `main.tscn` desligam antes de adicionar a cena, num helper de `Fixtures`.

### 2.4 Abertura da partida nova
- Pergunta J4-2: mostrar ou não uma "ordem de missão" curta ao começar uma partida nova
  (etapa 1 da narrativa, "A ordem"). Se aprovada, o texto é proposto e aprovado à parte;
  a orientação do governo (etapa 3, "Operação") continua no J5.

## 3. Fora do escopo

- Tela de opções (áudio, vídeo, tela cheia, idioma): não há áudio nem configurações
  ainda; pode virar um item próprio.
- Seleção de dificuldade ou de cenário (não existe mais de um).
- Tutorial e dicas (J5).
- Condição de vitória (J2, em aberto).

## 4. Arquivos

**Novos:** `scenes/ui/title/title_screen.gd` e `.tscn`;
`tests/integration/test_title_screen.gd`.

**Modificados:** `scenes/main/main.gd` e `main.tscn` (tela inicial, `show_title`,
voltar ao menu); `scenes/main/command_line_options.gd` (`--title`, "há opções de
validação"); `scenes/ui/dialogs/pause_menu.gd` (Menu principal);
`scenes/ui/dialogs/defeat_dialog.gd` (Carregar, Menu principal);
`scenes/ui/dialogs/save_dialog.gd` (sem o aviso de progresso quando vem da tela inicial);
`tests/support/fixtures.gd` (helper da cena principal) e as 6 suítes que a instanciam;
`README.md`; `docs/migracao-godot.md` (seção 27); `docs/decisions.md` (ADR-040).

## 5. Testes

- Abrir sem opções mostra a tela inicial, com o tempo parado e os atalhos inativos.
- Continuar: desabilitado sem saves; com saves, carrega o mais recente e esconde a tela.
- Nova partida: esconde a tela e começa no dia 1, 08:00, pausado (com a semente
  aprovada).
- Carregar: abre a janela de saves; fechar volta à tela inicial; carregar esconde.
- Menu de pausa → Menu principal: salva no automático e mostra a tela inicial.
- "A base caiu" → Carregar e Menu principal.
- Opções de validação pulam a tela inicial; `--title` a mostra.
- As suítes atuais continuam passando.

## 6. Riscos

| Risco | Mitigação |
|---|---|
| Testes e capturas existentes passarem a ver a tela inicial | Opções de validação pulam a tela; helper dos testes desliga |
| "Continuar" carregar um save de outra partida que o jogador não esperava | O resumo (dia e data real) aparece embaixo do botão |
| Atalhos agindo por baixo da tela inicial | Mesmo bloqueio do menu de pausa (`menu_open`) |

## 7. Entrega

Uma entrega única (J4), com commit próprio, ADR-040 e a seção 27 em
`docs/migracao-godot.md`. Validação visual por `--title --screenshot`.

## 8. Perguntas para aprovação

Respostas do responsável (2026-11-16): **todas aprovadas conforme a recomendação.**

| # | Pergunta | Decisão |
|---|---|---|
| J4-1 | Fundo da tela inicial | **A base escurecida por trás** (a cena já existe; sem arte nova) |
| J4-2 | Ordem de missão ao começar partida nova | **Não agora**: fica junto com a orientação do governo no J5 |
| J4-3 | Voltar ao menu | **"Menu principal" no menu de pausa e "Carregar" + "Menu principal" na janela de derrota** |
| J4-4 | Semente da partida nova pelo jogo | **Aleatória** (`--seed` continua fixando para validação) |
