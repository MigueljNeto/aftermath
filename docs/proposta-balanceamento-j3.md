# AFTERMATH — Proposta J3: balanceamento de 30–40 dias

| Versão | Data | Situação |
|---|---|---|
| 1 | 2026-11-16 | Proposta (perguntas na seção 7) |
| 2 | 2026-11-16 | **Aprovada**: B1, B2 e B5 conforme recomendado; **B3: começo mais calmo**; B4 (as 4 estratégias) segue a recomendação |
| 3 | 2026-11-16 | **J3a concluída**: ferramenta e diagnóstico (seção 8) |
| 4 | 2026-11-16 | J3b proposto: configurações A, B e C (seção 9) |
| 5 | 2026-11-16 | **Configuração B escolhida e aplicada** (ADR-041; `docs/migracao-godot.md`, seção 29) |

Contexto: item J3 da Fase 6 revista (`docs/migracao-godot.md`, seção 25). O plano original
pede partidas de **30–40 dias** (seção 9, "Polimento", como nos ADRs 13–15 do Go). Até
aqui, os números só foram calibrados com o **jogador parado** (Fase 5). O J3 mede o jogo
com jogadores que agem e propõe ajustes, sempre aprovados antes de entrar.

---

## 1. Situação medida (2026-11-16, sem ações do jogador, 60 dias no máximo)

| Semente | Comida acaba | Munição acaba | Remédio < 1 caso | Sem soldados | Hordas | Incursões | Base cai |
|---|---|---|---|---|---|---|---|
| 1 | 21 | — | 38 | 32 | 4 | 5 | 46 |
| 2 | 21 | — | 38 | 34 | 2 | 5 | 49 |
| 3 | 20 | — | 35 | 33 | 4 | 4 | 43 |
| 4 | 20 | — | 36 | 32 | 3 | 5 | 48 |
| 5 | 21 | — | 42 | 38 | 2 | 5 | 50 |
| 2026 | 22 | 15 | 26 | 25 | 4 | 5 | **35** |
| 7 | 21 | 14 | 32 | 29 | 4 | 6 | 44 |
| 8 | 20 | — | 37 | 30 | 5 | 6 | 48 |

Leitura:
- Parado, o jogador perde entre os dias **35 e 50** (mediana ~47). A semente 2026, a
  padrão da validação, é a mais dura da amostra.
- A **comida acaba sempre por volta do dia 20–22**: é a primeira crise, e vem só do
  saldo negativo do posto (−6,1/dia, de propósito, ADR-029).
- A primeira horda ataca por volta do dia 10–12; os rebeldes começam por volta do dia 16.
- **Não sabemos** o que acontece quando o jogador constrói, recruta, pesquisa e manda
  expedições: nenhuma simulação mediu isso. Já se sabe de um problema: os combates dos
  acontecimentos são letais para grupos pequenos e novos (achado da Fase 4).

## 2. Objetivo

Que uma partida de **30–40 dias** tenha pressão crescente e decisões que importam:
- o jogador parado perde (quando, pergunta B1);
- um jogador razoável sobrevive aos 40 dias, mas com perdas e escolhas difíceis
  (pergunta B2);
- nenhuma estratégia única resolve o jogo (por exemplo, só construir ou só explorar);
- as crises chegam em momentos definidos (pergunta B3).

Sem condição de vitória (J2 em aberto), a meta é a **curva de pressão**, não o tempo
até vencer.

## 3. Método

### J3a — Ferramenta e diagnóstico (sem mudar números)
1. **Jogadores automáticos** só nas ferramentas (`tools/balance/`), que usam os mesmos
   comandos da interface (`UpgradeFacilityCommand`, `RecruitCommand`,
   `LaunchExpeditionCommand`, `ChooseEventOptionCommand`, `StartResearchCommand`) e as
   mesmas consultas do planejador (`ExpeditionQueries.estimate`, `OptionEstimate`); só
   enviam uma expedição se o estoque cobre os suprimentos sugeridos. Nada
   em `src/` muda. Estratégias propostas (pergunta B4):

   | Estratégia | Regras simples |
   |---|---|
   | Parado | Nenhuma ação (a referência de hoje) |
   | Construtor | Restaura e melhora instalações por prioridade (Horta → Abrigo → Fortificações → Quartel → o resto) quando há recursos, a de menor nível primeiro; com saldo de comida negativo, a Horta antes (ajuste do J3b); recruta quando há vaga; sem expedições |
   | Explorador | Expedições contínuas (Recolher no local conhecido com mais estoque; Explorar quando não há) com os mais preparados e a sugestão de suprimentos; sem obras |
   | Equilibrado | Construtor + uma expedição por vez + pesquisa (Tratamento de campo → Estudo das hordas → o resto) |

   Nos acontecimentos, os automáticos escolhem a opção com **menos baixas estimadas**
   (`OptionEstimate`).
2. **Relatório** `tools/balance_report.gd`: roda cada estratégia em **20 sementes** por
   até 60 dias e mostra a mediana e a faixa (mínimo–máximo) de:
   - dias em que acabam comida, munição e remédios; dia da derrota (ou sobrevivência);
   - soldados e sobreviventes nos dias 10, 20, 30 e 40;
   - expedições enviadas, perdidas e voltando; recursos trazidos × gastos em suprimentos;
     baixas por expedição e por acontecimento;
   - hordas, incursões e rupturas; níveis das instalações; pesquisas concluídas.
   Com `--set campo=valor`, como no `sim_report.gd`, para comparar ajustes.
3. **Diagnóstico** em `docs/proposta-balanceamento-j3.md` (seção nova): o que cada
   estratégia mostra e os problemas encontrados. **Você revisa antes de qualquer ajuste.**

### J3b — Ajustes (depois da sua revisão)
- Cada ajuste em tabela: **número atual → proposto → origem → efeito medido**. Você
  escolhe, como na calibração da Fase 5 (configurações A/B/C).
- Os ajustes entram nos `.tres` (`balance_config.tres`, instalações, acontecimentos),
  com a origem anotada.
- Testes que fixam números calibrados são atualizados junto, com a mudança registrada.

## 4. Regras

- **Ordem de preferência** do que ajustar (pergunta B5): primeiro os números aprovados nas
  Fases 4–5 sem origem no Go (desgaste × 0,5, carga, chances dos acontecimentos,
  calibração da Fase 5); números do Go só se necessário, com a origem anotada.
- **Não remover IDs** de conteúdo (ADR-039): saves continuam carregando.
- **Sem regras novas** no J3: só números. Se um problema exigir regra nova (por exemplo,
  uma mecânica de comida nova), ele vira proposta própria.
- A narrativa (`docs/narrativa.md`) não muda.

## 5. Arquivos

**Novos:** `tools/balance_report.gd`; `tools/balance/strategy.gd` (base) e uma por
estratégia (`passive.gd`, `builder.gd`, `explorer.gd`, `balanced.gd`);
`tests/unit/tools/test_balance_strategies.gd` (os automáticos só usam comandos válidos e
são determinísticos).

**Modificados no J3b (após aprovação):** `data/balance/balance_config.tres` e outros
`.tres` de conteúdo; testes afetados; `docs/migracao-godot.md` (seção 28);
`docs/decisions.md` (ADR-041).

## 6. Riscos

| Risco | Mitigação |
|---|---|
| Automáticos jogarem muito pior ou melhor que uma pessoa | Regras simples e explícitas; o resultado é comparativo (entre estratégias e entre ajustes), não absoluto; você pode jogar uma partida para conferir |
| Ajustar para uma semente só | 20 sementes, mediana e faixa |
| Um ajuste quebrar a calibração da Fase 5 | Relatório da estratégia Parado em toda comparação |
| Tempo de simulação (4 estratégias × 20 sementes × 60 dias) | Medir na J3a; reduzir sementes se passar de alguns minutos |
| A condição de vitória (J2) mudar a meta depois | Ajuste fino quando o J2 for decidido |

## 7. Perguntas para aprovação

Respostas do responsável (2026-11-16):
- **B1:** o jogador parado perde nos **dias 25–35**.
- **B2:** o equilibrado **sobrevive aos 40 dias na maioria das sementes, com perdas**.
- **B3: começo mais calmo** (diferente da recomendação): atrasar a primeira horda e os
  rebeldes para dar tempo de organizar a base, o que combina com a etapa "Operação" da
  narrativa. Junto com B1, isso significa **início mais tranquilo e pressão que sobe mais
  rápido depois**: a meta de 25–35 dias para o parado vale com o começo atrasado.
- **B4:** as 4 estratégias da seção 3 (não perguntado; segue a recomendação).
- **B5:** primeiro os números das Fases 4–5; os do Go só se necessário.

| # | Pergunta | Recomendação original |
|---|---|---|
| B1 | Quando o jogador **parado** deve perder? | **Dias 25–35** (hoje 35–50: ficar parado é seguro demais) |
| B2 | O que o jogador **equilibrado** deve alcançar? | **Sobreviver aos 40 dias na maioria das sementes, com perdas** |
| B3 | Ritmo das crises | **Manter a ordem de hoje**: primeira horda ~dia 10, rebeldes ~dia 15, comida ~dia 20 (parado); só ajustar a intensidade |
| B4 | Estratégias automáticas | **As 4 da seção 3** |
| B5 | O que pode ser ajustado | **Primeiro os números aprovados nas Fases 4–5; os do Go só se necessário** |

---

## 8. Diagnóstico (J3a, 2026-11-16)

`godot --headless --path . -s res://tools/balance_report.gd -- --seeds 20 --days 60`
(20 sementes, até 60 dias, ~40 s). Mediana [mínimo–máximo]; nas métricas de dia, (k/n)
é em quantas partidas aconteceu.

| Métrica | parado | construtor | explorador | equilibrado |
|---|---|---|---|---|
| Base cai (dia) | 44 [29–56] (20/20) | — (0/20) | 44 [24–>60] (19/20) | — (0/20) |
| Comida acaba (dia) | 21 [20–24] (20/20) | 18 [18–20] (20/20) | 22 [20–>60] (17/20) | 19 [18–20] (20/20) |
| Munição acaba (dia) | >60 [7–>60] (8/20) | 5 [5–6] (20/20) | 10 [6–>60] (18/20) | 6 [6–6] (20/20) |
| Remédio < 1 caso (dia) | 34 [19–43] (20/20) | — (0/20) | 30 [16–47] (20/20) | — (0/20) |
| 1ª horda ataca (dia) | 11 [6–28] (20/20) | 11 [6–26] (20/20) | 13 [6–30] (20/20) | 10 [6–29] (20/20) |
| 1ª incursão ataca (dia) | 29 [13–34] (20/20) | — (0/20) | 18 [13–36] (20/20) | — (0/20) |
| Soldados no dia 10 | 22 [18–22] | 37 [33–37] | 21 [7–22] | 36 [32–37] |
| Soldados no dia 20 | 19 [0–22] | 33 [31–34] | 16 [0–22] | 33 [30–34] |
| Soldados no dia 30 | 1.5 [0–11] | 20 [18–21] | 0 [0–13] | 20 [19–21] |
| Soldados no dia 40 | 0 | 16 [14–17] | 0 | 16 [15–16] |
| Sobreviventes no dia 10 | 199 | 184 | 199 [199–200] | 184 [184–185] |
| Sobreviventes no dia 20 | 200 [199–200] | 190 [180–200] | 200 [199–200] | 190 [180–200] |
| Sobreviventes no dia 30 | 125 [0–138] | 113 [107–119] | 135 [0–154] | 113 [107–125] |
| Sobreviventes no dia 40 | 78 [0–105] | 106 [99–113] | 79 [0–93] | 106 [104–112] |
| Mortos na defesa | 14 [7–24] | 5.5 [3–8] | 20 [8–24] | 6 [4–10] |
| Rupturas | 33 [27–60] | 4.5 [2–7] | 31 [12–68] | 4 [2–7] |
| Hordas formadas | 4 [2–5] | 4 [2–6] | 4 [2–5] | 4 [2–6] |
| Incursões | 5 [3–7] | 0 | 6 [4–8] | 0 |
| Expedições enviadas | 0 | 0 | 11 [6–19] | 5 [2–6] |
| Expedições perdidas | 0 | 0 | 0 | 0 |
| Mortos em expedições | 0 | 0 | 0 [0–1] | 0 |
| Suprimentos levados | 0 | 0 | 130 [47–251] | 35 [18–50] |
| Recursos trazidos | 0 | 0 | 391 [226–668] | 259 [108–265] |
| Sobreviventes resgatados | 0 | 0 | 0 [0–2] | 0 [0–1] |
| Soma dos níveis (fim) | 0 | 5 | 0 [0–2] | 5 |
| Pesquisas concluídas | 0 | 0 | 0 | 0 |
| Comandos recusados | 0 | 0 | 0 | 0 |

### 8.1 Achados

1. **Parado perde tarde demais.** Mediana no dia **44** [29–56]; a meta aprovada (B1) é
   25–35. Ele cai pela defesa: sem recrutar, os soldados vão de 22 a ~0 no dia 30.
2. **Construir resolve o jogo.** Construtor e Equilibrado **sobrevivem aos 60 dias nas 20
   sementes**, com 37 soldados no dia 10. Com a base forte, os **rebeldes nunca atacam**
   (0 incursões) e as hordas causam poucas rupturas (4–5).
3. **Mas a economia congela cedo.** Nas estratégias que constroem:
   - a **munição acaba no dia 5–6** (recrutar custa 5 por lote, mais a manutenção do
     Quartel e o sustento dos soldados) e fica perto de zero;
   - a **comida acaba no dia 18–19** e não volta (a Horta nível 1 não cobre o déficit);
   - os **materiais zeram por volta do dia 15**: a **Oficina gasta ~6/dia** equipando
     os recrutas, toda a produção do posto. Medido: com a Oficina, os materiais caem
     1/dia; sem ela, sobem 5/dia.
   - Resultado: **soma dos níveis 5 no fim** (só restaurações), **nenhuma pesquisa** (o
     Centro de pesquisa nunca é restaurado) e a população cai de 190 para ~106 com a
     fome. Do dia ~20 em diante não há mais o que fazer.
4. **Expedições rendem pouco e não arriscam nada.**
   - O Explorador cai junto com o Parado (dia 44): expedições sem construir não salvam
     a base. Saldo: ~390 de recursos trazidos contra ~130 levados em 60 dias (~4/dia).
   - O Equilibrado envia só **~5 expedições**: sem munição em estoque, não cobre os
     suprimentos sugeridos.
   - **Nenhuma expedição perdida e quase nenhuma morte** em 20 sementes: escolhendo
     sempre a opção de menos baixas, as decisões evitam todo o risco. O achado da Fase 4
     (combates letais para grupos pequenos) só aparece para quem escolhe lutar.
5. **Ritmo do começo.** A 1ª horda ataca na mediana do dia 10–11 [6–30]; a 1ª incursão,
   no dia 29 (Parado) ou 18 (Explorador), e só contra base fraca. B3 pede começo mais
   calmo: o mínimo de 6 dias é o ponto a atrasar.

### 8.2 Correção feita durante o J3a (regra, não número)

- **Recuar antes de sair** (botão Recuar logo depois de enviar, ou uma opção de recuo no
  primeiro acontecimento) deixava a expedição "voltando" ainda na base, e o índice do
  trajeto ia a −1 no tick seguinte (erro de script). Corrigido em
  `ExpeditionRules._travel`: a expedição chega na hora. Teste em `test_travel.gd`.
- Ajuste no automático (não no jogo): só envia expedição se o estoque cobre a sugestão
  de suprimentos; antes, saía quase vazia e voltava no meio.

### 8.3 Direções para o J3b (para discutir; nenhum número escolhido ainda)

| Problema | Direções possíveis |
|---|---|
| Parado sobrevive demais (B1) | Mais pressão depois do começo calmo: hordas crescendo com os dias, incursões mais cedo contra qualquer base |
| Construir trava a economia | Oficina gastando menos material (ou equipando mais devagar); custo de recrutamento em munição; produção do posto ou da Horta |
| Construir torna a base intocável | Rebeldes atacando também bases fortes (com força proporcional) |
| Expedições sem risco e com pouco retorno | Opções seguras com custo real (tempo, carga), estoques dos locais, carga por soldado; sugestão de suprimentos mais barata |
| Começo calmo (B3) | Atrasar a carência das hordas e o início das incursões |

Na J3b, cada direção vira uma tabela "atual → proposto → origem → efeito medido" com
configurações para você escolher.

---

## 9. J3b — configurações para escolher (2026-11-16)

Medido com `tools/balance_report.gd` (20 sementes, até 60 dias), depois de dois ajustes
nos automáticos (não no jogo):
- **Construtor e Equilibrado:** com saldo de comida negativo, melhoram a Horta antes
  (antes, a regra "menor nível primeiro" deixava a Horta no 1 e a base passava fome por
  causa do automático, não do jogo).
- **Equilibrado:** o Centro de pesquisa entra na lista de obras logo depois do Quartel
  (no fim, nunca dava tempo de pesquisar).

Com esses ajustes, os números de hoje dão: Parado cai no dia **44**; Construtor e
Equilibrado **nunca caem** e chegam ao dia 40 com **37–38 soldados e 200 sobreviventes**,
quase sem perdas; a 1ª horda pode atacar já no **dia 6**.

### 9.1 Mudanças comuns às três (começo calmo + economia)

| Número | Atual | Proposto | Origem | Por quê |
|---|---|---|---|---|
| `horde_grace_days` (carência das hordas) | 3 | **10** | Go | B3: 1ª horda na mediana do dia 18 (mín. 13), não mais no dia 6 |
| `rebel_raid_from_day` (incursões a partir do dia) | 10 | **14** | Go | B3: rebeldes depois da primeira horda |
| `materials_per_equip` (material por soldado equipado) | 2,0 | **1,0** | Go | A Oficina gastava toda a produção de materiais |
| Horta: alimentos por nível | +3 | **+5** | aprovado na Fase 2b | Com a Horta melhorada, a comida deixa de acabar |
| `recruit_cost` munição (por lote) | 5 | **2** | Go | A munição acabava no dia 5 só de recrutar |
| Posto: materiais / combustível por dia | 6 / 8 | **8 / 6** | Fase 2b (medido no Go) | Combustível sobrava (500 no dia 45) e faltava material; total igual |

### 9.2 O que muda entre elas (pressão)

| Número | Atual | A — moderada | B — dura | C — dura + expedições |
|---|---|---|---|---|
| `horde_cluster_peak` (tamanho das hordas) | 1,5 | **2,5** | **2,5** | **2,5** |
| `rebel_raid_ratio` (rebeldes atacam se força ≥ × defesa) | 1,5 | **0,8** | **0,5** | **0,5** |
| `rebel_raid_share` (fração dos rebeldes que ataca) | 0,4 | 0,4 | **0,6** | **0,6** |
| `rebel_recruit_per_day` | 1 | 1 | **2** | **2** |
| Posto: munição por dia | 10 | 10 | 10 | **14** |
| `carry_per_soldier` (carga) | 10 | 10 | 10 | **20** |
| `supply_margin` (margem dos suprimentos) | 0,5 | 0,5 | 0,5 | **0,25** |

Origens: `horde_cluster_peak` e as três de expedição foram aprovadas nas Fases 4–5; as
de rebeldes são do Go; a munição do posto vem da Fase 2b.

### 9.3 Resultado (mediana [mín–máx], 20 sementes)

| Métrica | Atual | A | B | C |
|---|---|---|---|---|
| **Parado cai** (meta B1: 25–35) | 44 [29–56] | **34** [23–53] | **33** [22–52] | **33** [22–52] |
| Explorador cai | 44 [24–>60] | 33 [20–47] | 30 [20–47] | 26 [20–45] |
| **Equilibrado cai antes do dia 60** (meta B2) | 0/20 | 0/20 | **3/20** (mín. dia 36) | 0/20 |
| Equilibrado: soldados no dia 40 | 37 | 38 | 36 [0–39] | 39 |
| Equilibrado: mortos na defesa | 7 | 14 | **49** | 39 |
| Construtor: mortos na defesa | 5,5 | 12 | 23 | 22 |
| 1ª horda ataca (meta B3: começo calmo) | 11 [6–28] | 18 [13–48] | 18 [13–48] | 18 [13–48] |
| 1ª incursão ataca | 29 (só contra base fraca) | 23–25 | 17 | 17 |
| Incursões contra o Construtor | 0 | 2 | 5 | 5 |
| Equilibrado: expedições enviadas | 10 | 5 | 5 | 9 |
| Explorador: recursos trazidos | 391 | 471 | 446 | **692** |
| Soma dos níveis no fim (Construtor) | 7 | 10 | 10 | 10 |

Leitura:
- **A:** acerta o Parado e o começo calmo; quem joga ativamente ainda fica confortável
  (poucas perdas).
- **B:** acerta o Parado e é a única em que o Equilibrado **sobrevive com perdas
  reais** (49 mortos repostos por recrutas; 3 de 20 partidas caem depois do dia 36). As
  expedições continuam raras (falta munição).
- **C:** B + munição e carga: as expedições passam a render (Explorador traz quase o
  dobro; Equilibrado envia 9), e o Equilibrado volta a não cair.

### 9.4 Decisão

**Configuração B (dura)**, escolhida pelo responsável em 2026-11-16 e aplicada nos dados
(`balance_config.gd`/`.tres`, `farm.tres`, `default.tres`). O relatório sem `--set`
reproduz exatamente a tabela da B.

### 9.5 O que números não resolvem (para propostas próprias, depois)

1. **Construir é sempre seguro.** Em todas as configurações o Construtor nunca cai: as
   perdas são repostas por recrutas. Mudar isso pede regra (por exemplo, limite de
   recrutamento pela população ou custo crescente), não número.
2. **Expedições sem risco.** Escolhendo sempre a opção de menos baixas, nenhuma
   expedição se perde em 20 sementes. As opções seguras dos 16 acontecimentos (conteúdo
   aprovado na Fase 4) não custam o bastante.
3. **Expedir rende menos que guardar soldados.** O Equilibrado não vai melhor que o
   Construtor em nenhuma configuração. Na C as expedições passam a valer, mas não superam
   ficar na base.
4. **Pesquisa chega tarde.** O Centro de pesquisa só é restaurado perto do dia 40 e os
   medicamentos acabam por volta do dia 17–19 no Equilibrado (contágio + pesquisa).

