# AFTERMATH — Migração para Godot 4: conceito, arquitetura e plano

| Versão | Data | Mudança |
|---|---|---|
| 1 | 2026-11-09 | Auditoria do projeto Go e plano para migrar a **cidade simulada** |
| 2 | 2026-11-09 | **Novo conceito**: base fixa + mapa global de regiões + expedições automáticas com decisões. Arquitetura, plano e MVP revistos. |
| 3 | 2026-11-09 | Q2–Q14 **aprovadas** conforme proposto (Q1 continua pendente). **Fase 0 concluída** (seção 14). |
| 4 | 2026-11-09 | **Fase 1 concluída** (seção 15). |
| 5 | 2026-11-09 | **Fase 2a concluída** (seção 16). |
| 6 | 2026-11-09 | **Q1 decidida** (opção d) e **Fase 2b concluída** (seção 17): produção do posto e Horta. |
| 7 | 2026-11-09 | Conteúdo do mundo aprovado (`docs/proposta-mundo-fase3.md`) e **Fase 3 concluída** (seção 18). |
| 8 | 2026-11-09 | Proposta das expedições aprovada e **Fase 4a (regras) concluída** (seção 19). |
| 9 | 2026-11-11 | **Fase 4b-1 (MVP jogável) concluída** (seção 20): planejamento, decisão com baixas estimadas, expedições no mapa e relatório. |
| 10 | 2026-11-15 | Código Go removido e projeto Godot na raiz (ADR-033). **Fase 4b-2 concluída** (seção 22): Central de Operações. |
| 11 | 2026-11-15 | Repaginação visual (seção 23). **Fase 5 concluída** (seção 24; proposta em `docs/proposta-mundo-vivo-fase5.md`): infecção dinâmica, defesa, hordas, rebeldes, pesquisa e fortificações. |
| 12 | 2026-11-16 | **Plano da Fase 6 revisto** (seção 25): jogabilidade primeiro (J1–J6); cidade procedural adiada como arquitetura futura (ADR-038, Proposta). Narrativa inicial em `docs/narrativa.md`. |
| 13 | 2026-11-16 | **J1 concluído** (seção 26): salvar e carregar no jogo. |
| 14 | 2026-11-16 | **J4 concluído** (seção 27): tela inicial e volta a ela. |
| 15 | 2026-11-16 | **J3a concluída** (seção 28): jogadores automáticos e diagnóstico do balanceamento. |
| 16 | 2026-11-16 | **J3b concluída** (seção 29): configuração B de balanceamento aplicada. |

Base auditada: commit `7247017` (Go 1.27, Ebitengine 2.10.6, ~10,6 mil linhas, 126 testes
que passam). O código Go **não foi alterado** e continua como referência executável.

Convenções deste documento:
- **Confirmado**: decidido pelo responsável pelo projeto.
- **Proposta**: recomendação técnica que aguarda aprovação.
- **Pendente**: questão aberta (seção 10).
- Valores numéricos só aparecem quando **vêm do código Go** (com o arquivo citado).
  Nenhuma regra de balanceamento nova foi criada; onde faltam números, aparece **TBD**.

---

## 1. Novo conceito do jogo (confirmado)

O jogador controla uma organização (o governo autoritário, facção azul) que mantém uma
**base** em um mundo pós-apocalíptico. A base é o centro de todas as operações: recursos,
instalações, soldados, pesquisas e melhorias.

O mundo exterior é um **mapa estratégico dividido em regiões**, com locais de interesse,
recursos, ameaças e facções. O jogador envia **expedições** que rodam sozinhas, mas
apresentam **acontecimentos** em que ele precisa decidir.

**Fora da primeira versão:** controle tático direto de soldados (está previsto para o
futuro, e a arquitetura não pode impedi-lo).

**Decisões narrativas que continuam valendo:** governo autoritário (azul); rebeldes
(vermelho) em conflito com o governo, com o objetivo de obter recursos; origem da
infecção desconhecida.

### O que muda em relação ao conceito anterior
| Antes (cidade simulada) | Agora |
|---|---|
| Cidade de 128×96 tiles com 6 bairros | Uma base fixa + mapa global de regiões |
| Zonas seguras que crescem tile a tile | A base é o ponto seguro; o controle é por **região** |
| Unidades se movem no mapa por ordens do jogador | Expedições automáticas entre locais, por rotas |
| Infectados como contagem por célula de 4×4 tiles | Infecção/ameaça como valor **por região** |
| Construção de instalações em bairros | Instalações **fixas** da base, que evoluem por nível |

---

## 2. Decisões de design confirmadas

- **D1 — Base fixa com melhorias.** A base existe desde o início. Não há construção
  livre. O jogador melhora instalações, desbloqueia níveis, aumenta produção e
  armazenamento, pesquisa, treina soldados, melhora a defesa e gerencia habitantes e
  recursos. A aparência de cada instalação muda com o nível, e a base pode sofrer danos e
  deterioração. Uma melhoria é a evolução de uma instalação, não uma construção nova.
- **D2 — Mapa global dividido em regiões**, com locais de interesse, rotas, territórios,
  áreas desconhecidas, recursos, ameaças e presença de facções. Ele é uma representação
  estratégica dos **dados** do mundo; regiões não são cenas.
- **D3 — Expedições automáticas com decisões.** O jogador escolhe soldados,
  equipamentos, suprimentos, destino e objetivo. A simulação executa; acontecimentos
  podem pedir decisões com consequências. Tudo fica registrado (estado, integrantes,
  consumo, progresso, acontecimentos, decisões, resultado, recompensas, perdas).
- **Tecnologia (mantida):** Godot 4.x, GDScript, pixel art detalhado, top-down, tiles de
  referência de 32×32.
- **Decisões anteriores resolvidas pelo novo conceito:**
  - A antiga D1 (`Person`) fica resolvida: não haverá `Person`, e os civis continuam
    agregados. Para soldados há uma proposta própria (seção 4.4).
  - A antiga D2 (mapa à mão × procedural) deixa de existir, porque não há mais mapa
    urbano. O Tiled fica restrito ao **layout da base** e a futuros mapas táticos.
  - A antiga D3 (escala) muda: os 32 px valem para a **tela da base**; o mapa global não
    é uma grade de tiles.

---

## 3. Diagnóstico da nova direção

### Pontos a favor da mudança
- **A simulação encolhe muito.** Antes eram ~12 mil tiles, ~20 mil infectados como
  pontos e Dijkstra/BFS a cada hora. Agora são dezenas de regiões, alguns locais e poucas
  expedições ativas. **O risco de desempenho do GDScript, antes o maior, praticamente
  some.**
- **Boa parte das regras Go continua útil.** Economia, instalações, comandos validados,
  relógio, recrutamento, treino, equipamento, pesquisa, contágio e atendimento médico se
  aplicam diretamente à base. As fórmulas de força e de combate servem para resolver os
  encontros das expedições.
- **A arte fica mais controlável.** Em vez de uma cidade inteira: uma base, as variantes
  de nível e dano de cada instalação, e um mapa estratégico.

### Lacunas que o novo conceito cria (não existem no Go)
1. **Origem da produção da base.** No Go, **toda** a produção vem do território
   (`economy.go:27-28`: `Yield` do bairro × fração controlada); as instalações só geram
   manutenção. Com uma base fixa, essa fonte desaparece. Falta definir de onde a base
   produz (questão Q1).
2. **Expedições e acontecimentos com decisões** são inteiramente novos. O Go só tem um
   registro de eventos em texto (`State.Events`), sem escolhas.
3. **Regiões, locais de interesse e rotas** não existem; o mais próximo são os 6 bairros
   com tipo e vizinhança.
4. **Soldados individuais.** No Go, soldados são uma contagem por unidade, com treino e
   equipamento **médios**. Registrar "integrantes", tratar feridos e permitir controle
   tático no futuro exige soldados individuais (proposta na seção 4.4, questão Q2).
5. **Danos à base** não têm regra (era a antiga D6). Há um candidato natural no Go: a
   ruptura da defesa da zona (questão Q6).
6. **Salvar e carregar** não existe no Go.

### Problemas do código Go que não devem ser repetidos
Vêm da auditoria (seção 12): acumulador `lossAcc` com chaves mágicas, ponteiros
invalidados por `append`, referências por índice de slice, assimetria entre facções
embutida nas regras, `State` como objeto único e specs registradas em dois lugares.

---

## 4. Arquitetura atualizada (proposta)

### 4.1 Quatro camadas

```
 DEFINIÇÕES (Resource, .tres)    ESTADO (RefCounted, serializável)    REGRAS (RefCounted, sem estado próprio)    APRESENTAÇÃO (Node/Scene)
 imutáveis em jogo; editadas     muda durante a partida; é o          leem e alteram o estado em ordem fixa      lê o estado, ouve sinais,
 no editor                       que se salva                                                                    envia comandos
 ─────────────────────────────   ──────────────────────────────────   ────────────────────────────────────────   ──────────────────────────
 FacilityDefinition              GameState (raiz fina)                Simulation (coordenador do tick)          Main
  └ FacilityLevel[]              ├ ClockState                         ├ base/  EconomyRules, ConstructionRules,  ├ GameSession (Node)
 RegionDefinition                ├ BaseState                          │        RecruitmentRules, TrainingRules,  ├ HUD (sempre visível)
 LocationTypeDefinition          │  ├ FacilityState[]                 │        ResearchRules, DefenseRules,      ├ BaseScreen
 LocationDefinition              │  ├ SoldierState[]  (Q2)            │        MedicalRules                      ├ WorldMapScreen
 RouteDefinition                 │  └ stock, population…              ├ world/ InfectionRules, HordeRules,       ├ OperationsScreen
 FactionDefinition               ├ WorldState                         │        FactionRules, DiscoveryRules      └ DecisionDialog
 EventDefinition                 │  ├ RegionState[]                   ├ expedition/ ExpeditionRules,
  └ EventOption[] → Effect[]     │  ├ LocationState[]                 │        TravelRules, EncounterResolver,
 ResearchDefinition              │  └ FactionState[]                  │        EventRunner, ResultRules
 ScenarioDefinition              ├ ExpeditionState[]                  └ commands/ (validate + apply)
 BalanceConfig                   ├ ResearchState
                                 ├ GameLog
                                 └ RngState
```

- **Definições** (`Resource`): o *que é* algo (custos por nível, texto de um
  acontecimento, tipo de local). Nunca são alteradas durante a partida. O estado
  referencia definições por **ID estável** (`StringName`), não por caminho de arquivo.
- **Estado** (`RefCounted`): o *como está* agora (nível atual, obras em andamento,
  progresso da expedição). Cada classe tem `to_dict()` e `from_dict()`. Não há `Node`
  nem referência a definições por objeto, só por ID.
- **Regras** (`RefCounted`): funções que recebem o estado e o `BalanceConfig`. Cada
  domínio tem as suas e são testáveis isoladamente.
- **`GameState` é uma raiz fina**: só agrega os estados de cada domínio, que são
  independentes. Isso responde a "não concentrar tudo em um objeto gigante" e corrige o
  problema do `sim.State` do Go.
- **Nenhum elemento da simulação é `Node`.** Nós só existem na apresentação.

### 4.2 Comunicação
- **Dentro do tick: chamadas diretas em ordem fixa, sem sinais.** O determinismo
  depende da ordem (preserva ADR-009 e ADR-013).
- **Da simulação para fora: sinais.** `Simulation` (`RefCounted`) declara, por exemplo,
  `hour_passed(hour)`, `day_passed(day)`, `stock_changed`, `facility_changed(id)`,
  `expedition_changed(id)`, `decision_required(expedition_id, event_instance)`,
  `expedition_finished(report)` e `log_entry_added(entry)`. A apresentação só ouve.
- **Da interface para a simulação: comandos.** O padrão do Go se mantém (ADR-008):
  `Command.validate(state) -> String` (vazio = ok) e `apply(state)`. A UI usa `validate`
  para desabilitar botões e mostrar o motivo. Comandos novos: `UpgradeFacility`,
  `RecruitSoldiers`, `PrepareExpedition`/`LaunchExpedition`, `ChooseEventOption`,
  `RecallExpedition` e `SetResearch`.
- **Autoload: nenhum.** O `GameSession` é um nó dentro de `Main` que guarda a
  `Simulation`. As telas são filhas de `Main` e o recebem por injeção. Um autoload só se
  justifica se, no futuro, a cena tática precisar trocar a cena raiz (veja 5.12).

### 4.3 Tempo (preserva ADR-009)
- **O tick continua sendo de 1 hora de jogo**, e o `Clock` do Go (pausa; 2, 6 e 24 horas
  por segundo; começa pausado) é portado como está. O `GameSession` chama
  `clock.advance(delta)` em `_process`, com o mesmo teto de 48 ticks por quadro.
- **Cadência por domínio:**
  - Base e expedições: todo tick.
  - Mundo (infecção, facções, hordas): **diária**, nas horas fixas do Go (incursões ao
    meio-dia, `warfare.go`).
- **Decisões pausam o tempo** (proposta; veja Q3).

### 4.4 Soldados (questão Q2)
**Proposta:** `SoldierState` **individual** (ID, nome, treino 0..1, equipamento 0..1,
saúde/estado: disponível, em expedição, ferido, morto).

Justificativa:
- "integrantes" e "perdas" de cada expedição precisam ser registrados;
- a Central de Operações deve "gerenciar soldados";
- o controle tático futuro precisa de soldados individuais.

A escala é pequena: a capacidade do quartel no Go é `20 + 20 × nível`, ou seja, 120
soldados no nível 5 (`balance.go`).

As regras do Go continuam valendo:
- treino ganho por hora;
- equipamento distribuído pela oficina (menos equipados primeiro);
- eficácia de cada soldado: `(0,4 + 0,6·treino) × (0,85 + 0,35·equipamento)`, ×0,3 sem
  munição (`combat.go`).

**Civis continuam agregados** (`population: int`). Não se cria `Person`: nada no novo
conceito exige civis individuais.

---

## 5. Respostas às questões arquiteturais

### 5.1 Como representar a base fixa e suas instalações evolutivas?
- **Definição:** `FacilityDefinition` (`.tres`), com `id`, nome, descrição e
  `levels: Array[FacilityLevel]`. Cada `FacilityLevel` traz custo, manutenção, horas de
  obra, efeitos e o **visual daquele nível**.
- **Fórmulas do Go como valor inicial:** custo de L→L+1 = `BaseCost × L`, manutenção =
  `Upkeep × L`, obra = `24 h × L` (`facility.go`, `balance.go`). Elas podem ser geradas
  como tabela por nível, e a tabela então permite ajuste fino nível a nível.
- **Estado:** `FacilityState` com `id`, `level`, `build_hours_left`, `build_total` e
  `condition` (para danos, Q6). **Uma instalação = um estado**, que evolui. Nenhuma
  melhoria cria instalação nova.
- **Visual:** a cena `BaseScreen` tem o layout fixo, um `TileMapLayer` vindo do Tiled.
  Para cada instalação há um `FacilityView` (cena reutilizável) colocado num ponto fixo
  (`Marker2D` com `facility_id`). O `FacilityView` mostra o visual do nível atual e a
  sobreposição do estado: obras (andaimes), danificada ou em ruínas. Há duas
  alternativas para o visual por nível:

| Alternativa | Quando usar |
|---|---|
| **a. Textura por nível** (`FacilityLevel.texture`) + camadas de dano | instalações cuja silhueta só muda de detalhe; o mais barato de produzir |
| **b. `PackedScene` por nível** (`FacilityLevel.scene`) | quando o nível muda a estrutura (anexos, torres, luzes animadas) |

  **Proposta:** suportar as duas no `FacilityLevel`, com a cena tendo prioridade sobre a
  textura, e começar com (a).
- **Instalações do Go que começavam inexistentes** (Oficina, Pesquisa, Logística,
  Fortificações) viram **nível 0 = inoperante** no ponto fixo, e restaurá-las é o
  "nível 1". Isso preserva o comando `BuildFacility` do Go como "restaurar" (Q4).

### 5.2 Como modelar regiões e locais de interesse?
- **Definições:**
  - `RegionDefinition`: `id`, nome, contorno no mapa (`PackedVector2Array`), regiões
    vizinhas, ameaça inicial, facção presente, potencial de recursos.
  - `LocationTypeDefinition`: hospital, supermercado, base militar, distrito industrial,
    posto de combustível, acampamento de sobreviventes, instalação de pesquisa. Cada tipo
    tem ícone, recursos típicos e o **conjunto de acontecimentos** possíveis.
  - `LocationDefinition`: `id`, tipo, região, posição, estoque de recursos.
- **Estado:**
  - `RegionState`: conhecimento (desconhecida, avistada, explorada), infecção/ameaça,
    controle e influência por facção, `last_updated_hour`.
  - `LocationState`: descoberto, revistado, recursos restantes, ocupante.
- **Todo o mundo é um `WorldDefinition`** (`.tres`) com listas dessas definições. Para
  expandir o mapa, basta adicionar dados; nenhuma região é uma cena.
- **Dados que o Go já tem e servem de ponto de partida:**
  - os tipos de bairro (Industrial, Comercial, Residencial, Hospitalar, Militar,
    Periferia);
  - seus potenciais de produção (`scenario.go`, `startSetup`), como **referência** para o
    potencial dos tipos de local;
  - os rótulos de ameaça (Baixa, Moderada, Alta, Crítica) de `query.go`. Os limiares
    numéricos precisarão ser recalibrados para a escala de região.
- **Mundo autoral × procedural:** proposta de um **mapa autoral fixo** para o MVP
  (controle narrativo, conteúdo testável). A estrutura de dados não impede gerar o
  `WorldDefinition` proceduralmente no futuro.

### 5.3 Como representar rotas e tempo de deslocamento?

| Alternativa | Prós | Contras |
|---|---|---|
| **a. Grafo de rotas** (`RouteDefinition`: origem, destino, distância, perigo, tipo de via) | trajeto e tempo previsíveis; caminho por Dijkstra em poucos nós; cada trecho tem perigo próprio; fácil de desenhar e de explicar ao jogador | rotas precisam ser criadas como dados |
| b. Deslocamento livre em linha reta (como as unidades do Go) | sem dados de rota | não há "rotas" no mapa; perigo só por região; menos legível |

**Proposta: (a).**
- Nós = a base + os locais de interesse (+ pontos de passagem se necessário).
- O tempo de cada trecho é `distância / velocidade da expedição`.
- O Go tem velocidade em tiles por hora (2,5) e combustível por soldado-hora (0,01;
  `balance.go`, metade da velocidade sem combustível). **O modelo** (velocidade,
  consumo por soldado-hora, penalidade sem combustível) é reaproveitado; **os números**
  precisam de nova unidade de distância (TBD).
- O progresso da expedição é `route_index + progress_hours` no trecho atual, o que dá a
  posição exata para mostrar no mapa.

### 5.4 Como organizar soldados e grupos de expedição?
- **Soldados** ficam no `BaseState` como `SoldierState` (veja 4.4). Quem está em
  expedição tem `assignment = expedition_id` e não conta na defesa da base.
- **`ExpeditionState`:**
  - `id`, `objective` (enum: explorar, recolher recursos, investigar; outros TBD);
  - `destination_location_id`, `route` (lista de IDs), `phase`;
  - `member_ids`, `supplies` (vetor de recursos levado), `equipment`;
  - `progress`, `seed` (aleatoriedade própria), `log` (entradas);
  - `pending_event`, `results`.
- **Fases:** `PREPARING → TRAVELING_OUT → AT_DESTINATION → TRAVELING_BACK → RETURNED`,
  além de `FAILED` e `LOST`. O retorno antecipado (`RecallExpedition`) leva a
  `TRAVELING_BACK`.
- **Equipamento:** a proposta para o MVP é manter o modelo do Go (nível 0..1 por soldado,
  vindo da oficina). Um inventário de itens fica como questão Q5.

### 5.5 Como implementar acontecimentos com decisões?
Dirigidos por dados:
- **`EventDefinition`** (`.tres`): `id`, título, texto, **condições** (tipo de local,
  fase da expedição, ameaça mínima da região, requisitos como "tem medicamentos" ou
  "≥ N soldados") e `options: Array[EventOption]`.
- **`EventOption`:** texto, requisitos para aparecer ou estar habilitada, e
  `outcomes: Array[EventOutcome]`. Cada resultado tem um **teste** (sempre, sorteio com
  peso, ou comparação força da expedição × dificuldade) e `effects: Array[Effect]`.
- **`Effect`** é um `Resource` com subclasses tipadas e um método
  `apply(ctx: EffectContext)`:
  - `GainResources`, `ConsumeSupplies`;
  - `InjureSoldiers`, `KillSoldiers`;
  - `AddSurvivors` (população da base);
  - `RevealLocation`, `ChangeRegionThreat`;
  - `StartEncounter` (combate resolvido pelo `EncounterResolver`);
  - `AddClue` (pista sobre a origem da infecção, sem resolvê-la; veja Q10);
  - `EndExpedition`.
- **`EventRunner`:** a cada tick, verifica gatilhos (chegada a um local, trechos de
  viagem, falta de suprimentos). Elegíveis são os eventos cujas condições batem; um deles
  é sorteado com o RNG da expedição.
  - Se o evento tiver **uma** opção, aplica direto.
  - Se tiver várias, grava `pending_event` (com as opções já avaliadas), emite
    `decision_required` e a expedição **espera**.
  - `ChooseEventOption` resolve, aplica os efeitos e registra no log
    `{hora, evento, opção, resultado, efeitos}`.
- **Alternativas de formato:**

| Formato | Prós | Contras |
|---|---|---|
| **a. `.tres` com efeitos tipados** | tipagem, edição no inspetor, validação no carregamento | edição no inspetor é lenta para dezenas de eventos |
| b. JSON/CSV importado | escrever em massa num editor de texto ou planilha | sem tipagem; precisa de validador próprio |
| c. Um script por evento | liberdade total | lógica espalhada; difícil de testar e de salvar |

  **Proposta: (a)**, com um teste que carrega **todos** os eventos e valida referências.
  Se o volume de conteúdo crescer, (b) pode virar uma etapa de importação que **gera**
  `.tres` (Q8).

### 5.6 Como calcular os resultados das expedições?
- **Força da expedição** = Σ eficácia dos integrantes (a fórmula do Go em 4.4).
- **Encontros com infectados:** adaptação do combate em campo do Go (`combat.go`):
  - abates = `min(ameaça, força)`;
  - baixas só sobre o **excedente** de ameaça, à taxa de campo `FieldLossRate` (0,004);
  - munição gasta por abate (`AmmoPerKill`, 0,05);
  - pesquisa "Munição de alto impacto": +25% de abates.
  O "valor de ameaça" do encontro vem da região e do evento (TBD).
- **Encontros com rebeldes:** adaptação de `warfare.go`: baixas trocadas a
  `força inimiga × HumanKillRate` (0,05) por hora, calculadas simultaneamente, e
  munição por soldado-hora de combate (0,05).
- **Feridos:** o atendimento médico do Go (`MedicalSave` 35%, 55% com Tratamento de
  campo, 2 medicamentos por soldado salvo) define quantas baixas viram feridos em vez de
  mortos, com os medicamentos levados.
- **Recolha:** limitada aos recursos restantes do `LocationState` (que se **esgota**) e à
  capacidade de carga (TBD).
- **Encapsulamento:** tudo passa por `EncounterResolver.resolve(spec) -> EncounterResult`
  (veja 5.12).
- **Relatório final** (`ExpeditionReport`): integrantes (vivos, feridos, mortos),
  suprimentos levados × consumidos, recursos trazidos, descobertas, decisões tomadas e
  efeitos na região. Fica em `GameLog` e aparece na Central de Operações.

### 5.7 Como integrar a economia da base aos resultados?
- **Ao partir:** os suprimentos saem do estoque da base (`LaunchExpedition.validate`
  usa o mesmo `affordable()`/`InsufficientError` do Go).
- **Durante:** a expedição consome **do que leva**, não da base. O consumo por soldado
  do Go (`SoldierUpkeep`: 0,15 de alimento e 0,05 de munição por dia) é o ponto de
  partida. Se faltar, dispara o gatilho "falta de suprimentos". Os soldados fora da base
  saem do consumo dela.
- **Ao voltar:** o saque entra no estoque, limitado à capacidade do armazém (o
  `StorageCapacity` do Go: 500 + 400 × nível do Centro logístico). Sobreviventes
  encontrados entram na população, se o abrigo comportar (`ShelterCapacity` =
  100 + 100 × nível).
- **Saldo diário** (ADR-008) ganha uma linha de expedições, como a janela de gastos de
  combate do Go (`Balance.Combat`).
- **Origem da produção da base:** em aberto (Q1). Todo o resto do saldo (manutenção,
  consumo, racionamento, demanda da oficina e da pesquisa) migra como está.

### 5.8 Como representar facções no mapa global?
- **Definições:** `FactionDefinition` (`id`, nome, cor, hostilidades). Governo (azul,
  jogador), Rebeldes (vermelho) e, como hoje, os Infectados como **força** do mundo, não
  como facção com território (ADR-010).
- **Estado:**
  - `RegionState.control` (dono ou nenhum) + `influence: Dictionary[StringName, float]`
    (presença por facção);
  - `FactionState` por facção humana: estoque, soldados, postura da IA.
- **O território por tile do Go vira controle por região.** As regras rebeldes do Go
  migram adaptadas:
  - recrutar 1 soldado por dia enquanto houver população;
  - expandir a cada 48 h quando a ameaça está sob controle, agora para uma **região
    vizinha**;
  - incursões a partir do dia 10, quando 40% dos soldados rebeldes superam 1,5× a defesa
    do alvo; alvo = **base ou expedições**.
- **Visual:** cada região é um `Polygon2D` gerado do contorno, colorido pelo controle e
  com borda pela influência. O shader de território do Go (`territory.kage`) pode ser
  portado para bordas suaves, mas **não** é necessário no MVP.
- **Economia rebelde** (antiga D4): o saque do Go só tira do jogador. Continua pendente
  (Q7).

### 5.9 Como simular a passagem do tempo?
Veja 4.3. Ordem proposta do tick horário, como extensão da ordem do Go (ADR-009):

1. economia da base (1/24 do saldo);
2. obras;
3. recrutamento;
4. treinamento;
5. oficina;
6. pesquisa;
7. chegada de sobreviventes;
8. fome;
9. contágio na base;
10. **expedições** (deslocamento → gatilhos → encontros);
11. *(diário)* mundo: infecção nas regiões, facções, hordas, incursões;
12. limpeza e registro.

O determinismo é mantido com um RNG semeado por domínio: o mundo usa um, e cada
expedição tem o seu (`seed` própria). Assim, salvar e carregar no meio de uma expedição
não muda o resultado.

### 5.10 Como salvar e restaurar o estado?

| Alternativa | Prós | Contras |
|---|---|---|
| **a. Dicionários → JSON versionado** (`to_dict`/`from_dict` por classe de estado) | formato legível; migrações entre versões são código simples; não executa código ao carregar | escrever a serialização à mão (mitigado por testes de ida e volta) |
| b. Estado como `Resource` + `ResourceSaver` (`.tres`/`.res`) | quase automático | acopla o save a caminhos e nomes de classe; renomear quebra saves; `.tres` pode embutir scripts (risco ao carregar saves de terceiros); migrações difíceis |
| c. `FileAccess.store_var` (binário do Godot) | rápido e compacto | opaco; migração difícil |

**Proposta: (a).**
- `SaveService` grava `{save_version, game_version, created_at, state: GameState.to_dict()}`
  em `user://saves/<slot>.json`.
- `Migrations` sobe `save_version` passo a passo.
- Definições são referenciadas **por ID**; ao carregar, um ID inexistente gera um erro
  claro.
- O estado dos RNGs (`RandomNumberGenerator.state`) é salvo.
- **Testes obrigatórios:**
  - ida e volta (`from_dict(to_dict(x)) == x`) por classe;
  - **"salvar no meio"**: rodar N + M horas tem de dar o mesmo resultado que rodar N,
    salvar, carregar e rodar M.

### 5.11 Como evitar processamento de regiões não visitadas?
Na escala prevista (dezenas de regiões, atualização diária), o custo é desprezível.
A regra serve para **crescer** sem refazer a arquitetura:
- **Ativas** (com expedição, vizinhas da base ou em conflito): tick diário completo.
- **Dormentes:** guardam `last_updated_hour` e são **atualizadas sob demanda** (ao serem
  vistas, alvo de expedição ou de facção), aplicando os dias pendentes em lote.
- Estado derivado (ameaça exibida, controle) é calculado por **versão**, como o Go já faz
  com `Territory.Version`.

A alternativa (sempre simular tudo) é mais simples e fica aceitável até ~100 regiões.
**Proposta:** começar com "sempre simular" e manter `last_updated_hour` no estado desde
já, para trocar sem migrar saves.

### 5.12 Como preservar o controle tático futuro?
Três decisões de hoje mantêm essa porta aberta:
1. **Soldados individuais** (4.4): uma cena tática precisa de quem controlar.
2. **O encontro é descrito como dados** (`EncounterSpec`: inimigos, tipo de local, região,
   condições, e futuramente o modelo de mapa). A resolução fica atrás de uma interface:
   `EncounterResolver` com `AutoResolver` hoje. No futuro, um `TacticalResolver` abre uma
   cena tática (com mapa do Tiled em 32 px), converte integrantes em personagens
   controláveis e devolve o **mesmo** `EncounterResult`. O resto da expedição não muda.
3. **A expedição pode esperar.** O mesmo mecanismo de `pending_event` que espera uma
   decisão espera o fim de um combate tático.

O que **não** fazer agora: `CharacterBody2D`, IA de combate em tempo real, mapas táticos.

---

## 6. Organização visual: Base, Mapa global e Central de operações

```
Main (Node)
├── GameSession (Node)           ← guarda a Simulation e o Clock; repassa comandos; reemite sinais
├── ScreenHost (Node)            ← uma tela visível por vez (as outras ficam fora da árvore ou ocultas)
│   ├── BaseScreen (Node2D)      ← TileMapLayer da base + FacilityView × N + Camera2D
│   ├── WorldMapScreen (Node2D)  ← RegionLayer (Polygon2D), RouteLayer (Line2D), LocationMarkers, ExpeditionMarkers, Camera2D
│   └── OperationsScreen (Control) ← abas: Expedições, Soldados, Relatórios, Acontecimentos, Pesquisa, Recursos
└── HUD (CanvasLayer)            ← barra superior (tempo, velocidade, recursos com dica de saldo), troca de tela, notificações
    └── DecisionDialog           ← modal; abre com decision_required, de qualquer tela
```

- **As telas não mudam a cena raiz** (`change_scene_to_file` não é usado). A `Simulation`
  continua viva, e o tempo pode correr enquanto o jogador olha qualquer tela.
- **Cada tela recebe o `GameSession`** (injeção em `setup(session)`), lê o estado, ouve
  sinais e envia comandos. Não há regra de jogo em scripts de cena.
- **Painéis de informação** (instalação selecionada, região, local) são cenas `Control`
  reutilizáveis, alimentadas por consultas puras (`BaseQueries`, `WorldQueries`), como o
  `query.go` do Go.
- **Testes de interface** instanciam a tela com um `GameState` montado no teste e
  verificam o que aparece e quais botões ficam desabilitados.

---

## 7. Mapeamento dos sistemas Go

Legenda da coluna "Destino": **Mantém** (continua necessário) · **Adapta** (muda de
escala ou forma) · **Divide** (vai para mais de um domínio) · **Futuro** (sem uso no MVP,
mas reutilizável) · **Perde finalidade**.

| Sistema Go (onde) | Destino | Para onde vai e como |
|---|---|---|
| Recursos: vetor de 5 com aritmética (`resources.go`) | **Mantém** | `core/ResourceBag`; os mesmos 5 recursos |
| Saldo diário: produção, manutenção, consumo e janela de gastos (`economy.go`) | **Adapta** | Base/`EconomyRules`. Manutenção, consumo de civis e soldados, racionamento e demandas da oficina/pesquisa migram como estão. **A produção por território perde a fonte** (Q1). Gastos de expedição entram como linha nova. |
| Armazém e capacidade (`economy.go`, `facilities_ext.go`) | **Mantém** | Base: 500 + 400 × nível do Centro logístico |
| Fome e chegada de sobreviventes (`tick.go`) | **Mantém** | Base. A chegada espontânea de sobreviventes convive com os sobreviventes encontrados por expedições; o equilíbrio entre os dois fica TBD. |
| Relógio e velocidades (`clock.go`) | **Mantém** | `core/GameClock`, idêntico |
| Tick e ordem dos sistemas (`tick.go`) | **Adapta** | `Simulation.tick()`, com a ordem da seção 5.9 |
| Instalações: specs, níveis, obras, manutenção (`facility.go`, `balance.go`) | **Mantém** | Base: `FacilityDefinition` + `FacilityState` + visual por nível |
| Quartel: capacidade e bônus de treino | **Mantém** | Base |
| Abrigo: capacidade de civis e proteção contra contágio | **Mantém** | Base |
| Oficina: equipa soldados, gasta materiais (`facilities_ext.go`) | **Mantém** | Base; o equipamento pesa nos encontros |
| Centro de pesquisa e 4 projetos (`facilities_ext.go`) | **Divide** | Base/`ResearchRules`. Efeitos: Vacina → contágio na base; Tratamento de campo → feridos em expedições; Munição de alto impacto → encontros com infectados; Estudo das hordas → Mundo/hordas |
| Centro logístico: armazém e racionamento | **Mantém** | Base |
| Fortificações: −baixas, +razão de ruptura, −dano de humanos (`facilities_ext.go`) | **Adapta** | Base/`DefenseRules`: defesa da base contra hordas e incursões (pós-MVP) |
| `BuildFacility` (construir do zero) | **Adapta** | Vira **restaurar** uma instalação de nível 0 no ponto fixo (Q4) |
| Comandos validados e erros em português (`command.go`, `orders.go`) | **Mantém** | `simulation/commands/`; o padrão é idêntico e entram comandos novos |
| Recrutamento: lotes de 5, 24 h, fila, tirados da população (`tick.go`, `command.go`) | **Mantém** | Base; cada lote gera `SoldierState` individuais (Q2) |
| Treinamento por unidade, gasta munição (`tick.go`) | **Adapta** | Base; passa a ser **por soldado** |
| Unidades: guarnição e patrulha (`units.go`) | **Divide** | Guarnição → soldados na base (defesa). Patrulha → **expedição**. A agregação por unidade dá lugar a soldados individuais. |
| Ordens `MoveUnit` e `DetachPatrol` (`orders.go`) | **Adapta** | Viram `LaunchExpedition` (destino por rota). O movimento livre por clique perde finalidade. |
| Velocidade e combustível por soldado-hora (`orders.go`, `balance.go`) | **Adapta** | Expedition/`TravelRules`: o modelo se mantém; distâncias e números são TBD |
| Território por tile, `GrowZone`, bolsões (`territory.go`, `noise.go`) | **Perde finalidade** (algoritmo) · **Adapta** (conceito) | O controle territorial passa a ser **por região** (World). O Dijkstra orgânico e o ruído não têm uso; ficam no Go como referência. |
| Zonas seguras (`territory.go`, `query.go`) | **Adapta** | A base é a única zona segura. Perder a base é a candidata a condição de derrota (Q9). |
| Infestação por célula 4×4, espalhamento e atração (`infestation.go`, `dynamics.go`) | **Adapta** | World/`InfectionRules`: contagem **por região**, espalhando-se às **vizinhas** e atraída para regiões com humanos. O modelo (2% e 0,8%, conservação do total) se mantém; os números serão recalibrados. |
| Níveis de ameaça (`query.go`) | **Adapta** | Rótulos Baixa/Moderada/Alta/Crítica por região; limiares TBD |
| Hordas: formação, marcha, ataque, dispersão (`hordes.go`) | **Divide** · **Futuro** | World (formação em região com alta infestação; marcha **pelas rotas** até a base) + Base (ataque à defesa) + Expedition (encontro com horda). Pós-MVP. |
| Defesa de zona, ruptura, erosão, perda de zona (`combat.go`) | **Adapta** · **Futuro** | Base/`DefenseRules`: ameaça × força. A **ruptura** passa a causar **dano às instalações** e mortes civis (Q6); a erosão de tiles perde finalidade. Pós-MVP. |
| Combate em campo e reivindicação de área (`combat.go`) | **Divide** | Combate → `AutoResolver` (encontros com infectados). Reivindicação → "estabelecer controle de região" (Futuro; Q11). |
| Contágio, tratamento, feridos (`combat.go`) | **Divide** | Contágio e tratamento → Base (a ameaça vem da região da base, reduzida pelo abrigo). Feridos salvos → Base e Expedition. |
| Guerra entre facções: unidade × unidade e × zona (`warfare.go`) | **Divide** | Unidade × unidade → `AutoResolver` (emboscadas rebeldes). Unidade × zona → incursão rebelde à base (pós-MVP). |
| Incursões rebeldes e saque (`warfare.go`) | **Adapta** · **Futuro** | World/`FactionRules`; alvo é a base ou expedições. O saque segue pendente (Q7). |
| IA rebelde: recruta e expande (`rebels.go`) | **Adapta** · **Futuro** | World/`FactionRules`; expansão para regiões vizinhas |
| Eventos: registro em texto (`state.go`) | **Adapta** | `GameLog` com entradas tipadas (base, expedição, mundo). Os acontecimentos **com decisões** são novos (5.5). |
| Consultas puras para a UI (`query.go`) | **Adapta** | `BaseQueries`, `WorldQueries`, `ExpeditionQueries` |
| Cenário inicial (`scenario.go`) | **Adapta** | `ScenarioDefinition`. Os números da base militar inicial servem de **ponto de partida**: 180 civis, Quartel 1, Abrigo 1, 24 soldados, treino 0,3, equipamento 0,3 e estoque inicial 120/150/60/30/80 (`balance.go`). |
| Bairros, tipos e vizinhança (`world/district.go`) | **Adapta** | Os tipos de bairro alimentam os **tipos de local** e regiões; a vizinhança vira vizinhança de regiões |
| Gerador procedural da cidade (`world/gen.go`) | **Perde finalidade** · **Futuro** | Sem uso no mapa estratégico. Pode servir para gerar mapas **táticos** urbanos no futuro. |
| Mapa pintado na CPU (`render/bake.go`) | **Perde finalidade** | A paleta e as regras visuais servem de referência de arte |
| Shader de fronteiras (`render/territory.go`, `.kage`) | **Futuro** | Bordas suaves de controle entre regiões no mapa global |
| Mapa de calor (`render/heat.go`) | **Adapta** | Modo de mapa "Infecção": cor por região |
| Pontos de multidão (`render/dots.go`) | **Futuro** | Sem uso no MVP; candidato a efeitos de ataque à base e à cena tática |
| Câmera (`render/camera.go`) | **Adapta** | `Camera2D` na base e no mapa global; os limites de zoom são TBD |
| Destaques e linhas de frente (`render/overlay.go`) | **Adapta** | Seleção de região, local e instalação |
| UI desenhada à mão (`ui/*.go`) | **Adapta** | Cenas `Control`. Ficam os **padrões**: botão desabilitado com o motivo vindo de `validate`, dica de recurso com o detalhamento do saldo, painéis com altura do conteúdo. |
| Seleção por prioridade (`ui/selection.go`) | **Adapta** | Seleção por tela (instalação, região, local, expedição) |
| Entrada, toasts e flags de validação (`game/game.go`, `main.go`) | **Adapta** | `GameSession` + HUD; flags via `OS.get_cmdline_user_args()` (`--hours`, `--screenshot`…) |
| 126 testes Go | **Divide** | Portados como especificação para as regras que se mantêm; os de tiles/render perdem finalidade |

**Resumo:** nenhum sistema é descartado sem destino. Só **perdem finalidade** o
algoritmo de território por tile, o gerador de cidade (que pode voltar como gerador
tático), o mapa pintado na CPU e o movimento livre por clique.

---

## 8. Estrutura de diretórios

O projeto Godot fica em `godot/` dentro do repositório. O Go permanece onde está.

```
aftermath/
├── cmd/ internal/ go.mod …           ← Go: referência executável, intocado
├── docs/                             ← decisions.md, este documento
└── godot/
    ├── project.godot
    ├── addons/                       ← framework de testes (Q12); YATI se o layout da base vier do Tiled
    ├── assets/                       ← recursos gráficos (só criar a pasta quando houver arquivo)
    │   ├── base/                     ← terreno da base, instalações (nível × estado), objetos
    │   ├── world_map/                ← fundo, ícones de tipos de local, marcadores
    │   ├── portraits/                ← (futuro) retratos de soldados
    │   ├── ui/                       ← ícones de recursos, tema
    │   └── fonts/
    ├── maps/
    │   └── base/                     ← .tmx/.tsx do layout da base (fonte do Tiled)
    ├── data/                         ← DEFINIÇÕES (.tres): conteúdo e configuração
    │   ├── balance/                  ← balance_config.tres
    │   ├── facilities/
    │   ├── world/                    ← world.tres, regions/, locations/, location_types/, routes
    │   ├── factions/
    │   ├── events/                   ← um .tres por acontecimento
    │   ├── research/
    │   └── scenarios/
    ├── src/                          ← código sem cena
    │   ├── core/                     ← tipos/enums, ResourceBag, GameClock, Rng, Ids
    │   ├── definitions/              ← classes Resource das definições (FacilityDefinition, EventDefinition, effects/…)
    │   ├── state/                    ← classes de ESTADO (RefCounted): game/, base/, world/, expedition/
    │   ├── rules/                    ← REGRAS por domínio: base/, world/, expedition/
    │   ├── simulation/               ← Simulation (tick), commands/, queries/
    │   └── persistence/              ← SaveService, migrations/
    ├── scenes/                       ← cenas + scripts de cena, lado a lado
    │   ├── main/                     ← main.tscn, game_session.gd
    │   ├── base/                     ← base_screen, facility_view
    │   ├── world_map/                ← world_map_screen, region/route/location layers
    │   ├── operations/               ← operations_screen e abas
    │   └── ui/                       ← hud, decision_dialog, painéis e componentes
    └── tests/
        ├── unit/                     ← espelha src/ (rules, state, persistence)
        ├── content/                  ← valida todos os .tres (IDs, referências, condições)
        └── integration/              ← nova partida → N dias; salvar no meio; expedição completa
```

Em relação à versão 1 deste documento:
- saíram `neighborhoods/`, `world/` urbano, `buildings/` por bairro, `characters/` e as
  camadas de cidade;
- `scripts/` virou `src/`, separado em definições, estado, regras, simulação e
  persistência, como pedido;
- scripts de cena ficam ao lado das cenas;
- `data/` guarda definições; `resources/` foi evitado para não confundir com o tipo
  `Resource` nem com os recursos do jogo;
- `maps/` agora só contém o layout da base (e, no futuro, mapas táticos).

---

## 9. Plano de migração revisto

Ajustes em relação à proposta recebida, e por quê:
1. **Fase 0 (ambiente) separada.** Godot e Tiled não estão instalados, e sem eles nada
   pode ser validado.
2. **A economia sai da fase de integração e vai para a Fase 2.** Ela é o núcleo da base,
   e a Fase 4 depende dela (suprimentos e saque).
3. **Persistência por contrato desde a Fase 1.** Cada classe de estado nasce com
   `to_dict`/`from_dict` e teste de ida e volta; os slots e o salvamento automático ficam
   no polimento. Fazer a serialização só no fim exigiria revisitar todas as classes.
4. **Infecção como valor fixo na Fase 3 e dinâmica na Fase 5.** As expedições precisam de
   ameaça regional para os encontros, mas não da dinâmica de espalhamento.
5. **Territórios e facções saem da Fase 3.** No MVP, o controle de região pode ser só um
   dado inicial; a dinâmica (IA rebelde, expansão) vai para a Fase 5.
6. **O conteúdo vira um item explícito** na Fase 4: escrever acontecimentos é trabalho de
   design e precisa de validação automática.
7. **O MVP fecha nas Fases 1–4.** A Fase 5 é a primeira expansão pós-MVP.

| Fase | Conteúdo | Pronto quando |
|---|---|---|
| **0 — Ambiente** ✅ | Instalar Godot 4.7.x e Tiled; escolher o framework de testes (Q12); spike: layout da base no Tiled → `TileMapLayer` | `godot --headless` roda um teste; o spike responde se o Tiled vale para a base. **Concluída em 2026-11-09** (seção 14). |
| **1 — Fundação** ✅ | `project.godot` (pixel art: filtro *nearest*, `snap_2d`, 1280×720, avisos de tipagem estática); `core/` (enums, `ResourceBag`, `GameClock`, `Rng`); padrão Definição × Estado; contrato `to_dict`/`from_dict` + `SaveService` mínimo; `Simulation` vazia com tick; `GameSession`; runner de testes | testes de recursos e relógio (portados do Go) e de ida e volta passando; o projeto abre e roda o tick com HUD de tempo |
| **2 — Base** ✅ (2a e 2b) | `FacilityDefinition`/`FacilityState`; obras e melhorias; economia (saldo, armazém, fome, sobreviventes); recrutamento e treino; oficina; soldados (Q2); `BaseScreen` com `FacilityView` (visual por nível, arte provisória); HUD de recursos com dica de saldo; painel de instalação | testes de economia, instalações e recrutamento portados; melhorar uma instalação troca o visual; 30 dias simulados sem ações com o comportamento esperado |
| **3 — Mundo global** ✅ | `WorldDefinition`, regiões, tipos de local, locais, rotas; `RegionState`/`LocationState` (descoberta, ameaça **fixa**, recursos que se esgotam); `WorldMapScreen` (regiões, rotas, ícones, desconhecido); consultas | teste de conteúdo (IDs e referências); caminho entre locais por Dijkstra testado; o mapa mostra regiões e locais conforme o conhecimento |
| **4 — Expedições** | Preparação e validação (soldados, suprimentos, destino, objetivo); deslocamento; `EventRunner` + `EventDefinition`/`Effect`; `DecisionDialog`; `AutoResolver` (fórmulas do Go); relatório; integração com o estoque; `OperationsScreen` (expedições, soldados, relatórios); **conteúdo inicial de acontecimentos** | uma expedição completa e determinística em teste de integração; "salvar no meio" dá o mesmo resultado; **o MVP é jogável** |
| **5 — Mundo vivo (pós-MVP)** | Infecção dinâmica por região; facções e IA rebelde; incursões; hordas; defesa e **danos à base** (Q6); pesquisa completa; fortificações | testes portados de `phase5_test`, `warfare_test` e `medical_test` adaptados |
| **6 — Polimento** | Arte final, animações, interface, balanceamento (30–40 dias, como nos ADRs 13–15), salvamento completo (slots, automático, migrações) | jogo completo de ponta a ponta; o Go pode ir para `legacy-go/` em outra decisão |

---

## 10. Definição do MVP

**Objetivo:** iniciar uma partida, melhorar a base, preparar uma expedição, tomar decisões
durante ela e receber os resultados, com salvamento e carregamento.

| Inclui | Detalhe |
|---|---|
| Uma base fixa | layout único; arte provisória aceitável |
| Instalações com melhorias | **Quartel, Abrigo, Centro logístico e Oficina** (regras que já existem no Go e afetam diretamente as expedições). Níveis com visual distinto. |
| Recursos | os 5 do Go: alimentos, materiais, combustível, medicamentos e munição |
| Soldados | recrutamento, treino e equipamento; feridos e mortos |
| Mapa global pequeno | **TBD pelo design**: proposta de 4–6 regiões e 8–12 locais de 4–5 tipos da lista do conceito |
| Descoberta | regiões e locais desconhecidos são revelados por expedições |
| Expedições automáticas | objetivos **Explorar** e **Recolher recursos**; suprimentos consumidos; retorno |
| Acontecimentos com decisões | **TBD pelo design**: proposta de ~15–20 eventos (encontro com infectados, falta de suprimentos, descoberta de recursos, de sobreviventes, de instalação abandonada, e o exemplo do hospital), cobrindo os efeitos da seção 5.5 |
| Consequências | recursos trazidos, feridos e mortos, sobreviventes para a população, locais esgotados, mudança de ameaça |
| Tempo | pausa, 3 velocidades; decisões pausam (Q3) |
| Salvar e carregar | um slot, JSON |

| Fica fora do MVP | Por quê |
|---|---|
| Pesquisa, Fortificações | a pesquisa depende de projetos com efeito em sistemas pós-MVP; fortificações dependem de ataques à base |
| Danos e deterioração da base | não há regra definida (Q6); o `FacilityView` já suporta os estados visuais |
| IA de facções, incursões, hordas, infecção dinâmica | Fase 5 |
| Emboscadas rebeldes | dependem da presença dinâmica de facções; no MVP os rebeldes podem existir só como presença fixa em regiões (Q7) |
| Controle tático | decidido como futuro |

**Números do MVP:** onde o Go tem valor, o valor do Go é usado como ponto de partida e
marcado no `BalanceConfig`. Onde não tem (distâncias, chances de evento, recompensas),
os valores ficam **TBD** e serão propostos ao responsável antes de entrarem no jogo.

---

## 11. Riscos técnicos

| Risco | Impacto | Mitigação |
|---|---|---|
| **Volume de conteúdo** (acontecimentos, locais) | o MVP depende de conteúdo escrito, não só de código | eventos como dados; teste de conteúdo; importação em massa (Q8) se necessário |
| **Balanceamento sem a fonte de produção** (Q1) | a economia da base pode não fechar | decidir Q1 antes da Fase 2; reaproveitar números do Go; simulação de 30 dias sem ações como teste |
| **Combinações de arte** (instalações × níveis × estados) | 4 instalações × 5 níveis × 3 estados = 60 variantes | dano como **sobreposição** reutilizável, não como sprite por combinação; níveis com mudanças incrementais |
| **Compatibilidade de saves** | renomear um ID ou campo quebra saves | IDs estáveis; `save_version` + migrações; testes de ida e volta |
| **Determinismo** com RNG e decisões | resultados diferentes após carregar | RNG por expedição e mundo, com estado salvo; teste "salvar no meio" |
| **Edição de eventos no inspetor** | produção lenta | começar com `.tres`; reavaliar com ~20 eventos |
| **Crescimento para o tático** | arquitetura que não comporta | `EncounterResolver` e soldados individuais desde já; nada tático é implementado |
| **Plugin do Tiled (YATI)** | dependência de terceiros só para o layout da base | aprovado no spike da Fase 0 (seção 14), com a versão fixada no repositório. Se o plugin deixar de ser mantido, as cenas já importadas continuam funcionando, e a base passa a ser editada no editor de `TileMapLayer` do Godot. |
| **Desempenho do GDScript** | baixo no novo conceito | medir no teste de 30 dias |
| ~~Ambiente~~ | ~~Godot e Tiled não estão instalados~~ | Resolvido na Fase 0: Godot 4.7.2 e Tiled 1.12.2 |

---

## 12. Questões de design

**Situação em 2026-11-09:** todas as questões foram decididas.
- **Q2–Q14** foram aprovadas conforme a proposta abaixo.
- A **Q14** foi decidida pelo spike da Fase 0: Tiled + YATI (seção 14).
- A **Q1** foi decidida depois, pela **opção (d)** (seção 17 e ADR-029).

| # | Questão | Decisão |
|---|---|---|
| **Q1** | **De onde vem a produção da base?** No Go, só do território. | Opções: (a) instalações produtoras (por exemplo, horta e oficina de reciclagem, que seriam instalações **novas**); (b) regiões controladas rendem por dia; (c) só expedições trazem recursos, e a base apenas consome; (d) combinação. → **Decidido: (d).** Produção do posto com os valores do Go (4/6/8/2/10 por dia) + **Horta** (nova, +3 alimentos/dia por nível); expedições como fonte principal (Fase 4); regiões controladas depois (Q11). Ver seção 17. |
| **Q2** | Soldados individuais (`SoldierState`)? | **Sim**, pelas razões da seção 4.4. Civis continuam agregados. Não existe `Person`. |
| **Q3** | O tempo pausa quando um acontecimento pede decisão? | **Sim, pausa automática** (com opção de configuração no futuro). Alternativa: a expedição espera enquanto o tempo corre. |
| **Q4** | Oficina, Pesquisa, Logística e Fortificações começam inoperantes (nível 0, restaurar = nível 1) ou já em nível 1? | **Nível 0 inoperante**, o que preserva o `BuildFacility` do Go como "restaurar" |
| **Q5** | Equipamento: nível 0..1 por soldado (Go) ou inventário de itens? | **0..1 no MVP**; itens ficam para depois |
| **Q6** | O que danifica a base? | Candidata: **ruptura da defesa** (regra do Go) por hordas e incursões causa dano às instalações (Fase 5). Os números são TBD. |
| **Q7** | Rebeldes têm estoque, e o saque vai para eles? (era a antiga D4) | **Sim**, coerente com "objetivo: obter recursos"; o balanceamento é TBD. Pós-MVP. |
| **Q8** | Formato dos acontecimentos | **`.tres` tipados**; reavaliar com ~20 eventos |
| **Q9** | Condição de derrota | Candidata (do Go): **perder a base**. Outras (população zero, sem soldados) são TBD. |
| **Q10** | "Evidências sobre a origem da infecção": como usar sem revelar a origem? | Registrar **pistas** (`AddClue`) em um arquivo de descobertas, sem nenhuma conclusão, até haver decisão narrativa |
| **Q11** | O jogador pode **controlar regiões** (postos avançados)? O conceito cita "territórios controlados". | Fica para depois do MVP; no MVP, o controle é dado inicial e visual |
| **Q12** | Framework de testes: gdUnit4 ou GUT | **gdUnit4** |
| **Q13** | Tamanho do mundo e do conteúdo do MVP (regiões, locais, eventos) | 4–6 regiões, 8–12 locais, 15–20 eventos |
| **Q14** | Usar o Tiled para o layout da base, ou o editor de `TileMap` do Godot? | Decidir pelo spike da Fase 0 → **Tiled + YATI** (seção 14) |

### Documentação desatualizada fora deste escopo
O **`README.md`** descreve só o jogo Go e o conceito de cidade. Ele **não foi alterado**,
porque ainda documenta corretamente o código que existe. Quando o projeto Godot existir
(Fase 1), estas seções precisarão de revisão:
- o parágrafo inicial ("Escrito em Go com Ebitengine", "camada estratégica");
- **Requisitos** e **Executar** (passam a valer para `godot/`; o Go vira "referência");
- **Controles** (modos de mapa, ordens de unidade e seleção por bairro deixam de existir);
- **Estrutura**;
- **Progresso** (as fases 1–5 do Go dão lugar às fases desta seção 9).

---

## 13. Próxima implementação prática: Fase 4 (Expedições), que fecha o MVP

As Fases 0 a 3 foram concluídas (seções 14 a 18). A Fase 4 liga a base ao mapa:
- preparar e enviar uma expedição (soldados, suprimentos, destino, objetivo);
- deslocamento pelas rotas, com consumo de suprimentos;
- acontecimentos com decisões, que pausam o tempo (Q3);
- encontros resolvidos pelas fórmulas do Go;
- relatório e retorno de recursos e consequências;
- a Central de Operações.

**Conteúdo e números: aprovados em 2026-11-09** (`docs/proposta-expedicoes-fase4.md`):
- desgaste na viagem com as regras do Go × 0,5;
- carga de 10 por soldado, coleta de 6 h e margem de suprimentos de 50%;
- 16 acontecimentos, com chance de 10/20/30/40% por trecho e sempre um ao chegar;
- 3 pistas;
- grupo mínimo de 5 (Go).

**Já existe no Go e será reaproveitado:**
- eficácia por treino e equipamento;
- combate em campo (`FieldLossRate`, `KillsPerSoldier`, `AmmoPerKill`);
- combate entre humanos (`HumanKillRate`);
- atendimento a feridos (`MedicalSave`, `MedicinePerSoldier`);
- combustível por soldado-hora (`FuelPerSoldierH`);
- consumo por soldado (`SoldierUpkeep`).

---

## 14. Resultado da Fase 0 (2026-11-09)

### Ambiente
| Ferramenta | Versão | Observação |
|---|---|---|
| Godot | 4.7.2.stable (pacote `godot` do Manjaro) | headless funciona: importação, scripts e testes |
| Tiled | 1.12.2 (pacote `tiled`) | inclui o exportador `tscn`; a linha de comando roda com `QT_QPA_PLATFORM=offscreen` |
| gdUnit4 | 6.2.3 (copiado do *release* do GitHub para `godot/addons/gdUnit4`) | Q12 |

### Projeto criado
```
godot/
├── project.godot              ← nome, recursos 4.7, plugin gdUnit4, avisos de tipagem
├── .gitignore                 ← .godot/ e reports/
├── addons/gdUnit4/            ← framework de testes (versão fixada)
├── tests/smoke/test_smoke.gd  ← 2 testes: runner e versão do Godot (≥ 4.7)
└── tools/run_tests.sh         ← importa os recursos e roda os testes sem janela
```
- **Tipagem estática obrigatória:** `untyped_declaration` = erro;
  `unsafe_property_access`, `unsafe_method_access`, `unsafe_cast` e
  `unsafe_call_argument` = aviso. Os addons ficam fora das verificações
  (`exclude_addons`).
- **Os arquivos `.uid`** (gerados pelo Godot 4.4+) devem ir para o controle de versão.
- Configurações de pixel art, janela e cena principal ficam para a Fase 1.

### Validação
| Verificação | Resultado |
|---|---|
| `godot/tools/run_tests.sh` num checkout limpo (sem `.godot/`) | 2 testes passam, código de saída 0 |
| Um teste que falha | código de saída diferente de 0 (105) |
| Variável sem tipo (`var x = 3`) | erro de parse: *"has no static type (Warning treated as error)"* |

### Spike: layout da base no Tiled → Godot (Q14)
Mapa de teste: 24×16 tiles de 32 px, com um tileset provisório de 8 tiles e as
propriedades `kind` e `blocks`. Tem duas camadas de tiles (`ground`, `structures`) e uma
camada de objetos `facilities` com 4 slots, cada um com a propriedade `facility_id`.
Os arquivos do spike ficaram fora do repositório (eram descartáveis).

| Critério | A. Exportador `tscn` do Tiled | B. YATI 2.2.9 (plugin de importação) |
|---|---|---|
| Tipo de nó gerado | **`TileMap`** (obsoleto desde o Godot 4.3) | **`TileMapLayer`**, um por camada |
| Propriedades dos tiles → *custom data* | ✅ | ✅ com o prefixo `data_` (opção `custom_data_prefix`) |
| Camada de objetos (slots das instalações) | ❌ **descartada** | ✅ nós com metadados; o tipo do nó vem da classe do objeto |
| Instanciar a cena da instalação no slot | ❌ | ✅ classe `instance` + propriedade `res_path`: gera uma instância da cena com o script |
| Fluxo de atualização | exportação manual a cada mudança | reimportação automática ao salvar o `.tmx` (confirmada após editar um tile) |
| Renderização em janela | não testada (descartado antes) | ✅ captura de tela correta (cerca, portão, pátio, via) |

Ressalvas do YATI:
- Objetos sem classe reconhecida viram `StaticBody2D` com colisão. A convenção abaixo
  evita isso.
- Ao sair do editor headless, o Godot imprime avisos de vazamento de RIDs. Isso não afeta
  o resultado da importação.
- O README do YATI pede que os arquivos do mapa estejam dentro do projeto.

**Decisão (Q14): Tiled + YATI** para o layout da base. O exportador nativo foi descartado
porque gera o nó obsoleto e perde os slots. O editor de `TileMapLayer` do Godot continua
sendo a alternativa, caso o plugin deixe de ser mantido. O YATI será adicionado a
`godot/addons/` na Fase 2, quando a tela da base for construída.

### Convenções do layout da base (para a Fase 2)
- O `.tmx` e o `.tsx` ficam **dentro** do projeto: `godot/maps/base/`.
- Propriedades de tile que viram *custom data* usam o prefixo **`data_`**
  (`data_kind`, `data_blocks`).
- Cada slot de instalação é um objeto da camada `facilities` com **classe `instance`** e
  as propriedades `res_path` (a cena `FacilityView`) e `facility_id` (o ID da
  `FacilityDefinition`). O `BaseScreen` liga cada `FacilityView` ao `FacilityState` pelo
  `facility_id`.
- A simulação **não** lê o mapa da base: ele é só apresentação, mais as posições dos
  slots.

---

## 15. Resultado da Fase 1 (2026-11-09)

### O que foi implementado (`godot/`)
| Arquivo | Responsabilidade | Origem no Go |
|---|---|---|
| `src/core/resource_type.gd` | os 5 tipos de recurso, com nome e **ID estável** para o save | `sim/state.go` |
| `src/core/resource_bag.gd` | vetor de recursos: `add`, `sub`, `scale`, `covers`, `missing`, `is_zero`; `to_dict`/`from_dict` | `sim/resources.go` |
| `src/core/game_clock.gd` | pausa, 3 velocidades (2, 6 e 24 h/s), velocidade de retomada, `advance` com tolerância | `sim/clock.go` (porte direto) |
| `src/core/sim_rng.gd` | RNG determinístico; estado de 64 bits salvo como texto | novo (ADR-023) |
| `src/definitions/balance_config.gd` + `data/balance/balance_config.tres` | primeira definição: `start_hour = 8` | `StartHour` em `sim/balance.go` |
| `src/state/game_state.gd` | raiz fina do estado: hora + RNG; dia e hora do dia | `State.Hour`, `State.Day()` |
| `src/simulation/simulation.gd` | tick de 1 h; sinais `hour_passed` e `day_passed` | `State.Tick` (ainda sem sistemas) |
| `src/persistence/save_service.gd` | JSON versionado (`save_version` 1) em `user://saves/<slot>.json`; erros em português; recusa saves de versões futuras | novo (ADR-025) |
| `scenes/main/game_session.gd` | mantém `Simulation` + `GameClock`; teto de 48 ticks por quadro; reemite sinais; carregar uma partida pausa o tempo | `game.advanceTime` |
| `scenes/main/command_line_options.gd` | `--seed`, `--hours`, `--speed`, `--screenshot` | flags de `cmd/aftermath` (ADR-005) |
| `scenes/main/main.tscn` | cena principal: sessão, fundo, HUD; atalhos Espaço e `+`/`-`; janela mínima de 1200×720 | `game.Game` |
| `scenes/ui/hud/time_panel.tscn` | "Dia N · HH:00", PAUSADO/Velocidade N, pausar/retomar, degraus 1–3 | `ui.drawTime` |
| `project.godot` | cena principal, 1280×720, filtro *nearest*, *snap* 2D, mapa de entrada, tipagem estrita | ADR-004/009 |
| `godot/README.md` | como rodar, testar e as regras do código | — |

### Testes: 45, todos passando (`godot/tools/run_tests.sh`, checkout limpo)
| Suíte | Testes | Destaques |
|---|---|---|
| `unit/core/test_resource_bag.gd` | 8 | porte de `TestResourcesArithmetic`; ida e volta pelo JSON; dados inválidos recusados |
| `unit/core/test_game_clock.gd` | 4 | porte de `TestClock` |
| `unit/core/test_sim_rng.gd` | 4 | mesma semente, mesma sequência; restaurar pelo JSON continua a sequência |
| `unit/state/test_game_state.gd` | 4 | dia 1 às 08:00; ida e volta; dados inválidos |
| `unit/simulation/test_simulation.gd` | 2 | porte de `TestTickAdvancesClock`; sinais de hora e de dia |
| `unit/persistence/test_save_service.gd` | 7 | ida e volta em texto e em arquivo; **"salvar no meio" dá o mesmo resultado**; JSON malformado, versão futura, estado corrompido, save inexistente |
| `integration/test_game_session.gd` | 5 | velocidade 3 por 1 s = 1 dia; teto de 48 ticks; troca de partida |
| `integration/test_time_panel.gd` | 4 | textos, botão de pausa, degraus, atualização com o tempo |
| `integration/test_main.gd` | 4 | a cena abre com partida nova pausada; atalho de pausa pela fila de entrada; opções de linha de comando |
| `content/test_scripts_compile.gd` | 1 | **todo** script de `src/` e `scenes/` compila com a tipagem estrita |
| `smoke/test_smoke.gd` | 2 | runner e versão do Godot |

### Validações adicionais
- **Janela real** (sem interagir com outras janelas; o jogo captura o próprio quadro):
  - `-- --hours 30 --screenshot …` mostra "Dia 2 · 14:00 · PAUSADO";
  - `-- --speed 3` faz o tempo avançar na janela ("Dia 1 · 09:00 · Velocidade 3" em
    ~10 quadros).
- **Regressões são detectadas:** um teste com erro de tipagem e um script de cena
  quebrado que nenhum teste carrega fazem o runner sair com código diferente de 0
  (verificado e revertido).

### Decisões tomadas na Fase 1 (ADR-027)
- Os avisos de acesso inseguro a `Variant` passaram de aviso a **erro**. Ao promovê-los
  temporariamente, apareceram 30+ conversões inseguras que o runner escondia. Todas
  foram corrigidas com o padrão "`is` + variável tipada".
- O `GameClock` é estado da **sessão**, não da partida: não é salvo, e uma partida
  carregada começa pausada, como uma partida nova no Go.

### Fora do escopo (de propósito)
- Ainda não há botões de salvar e carregar: o `SaveService` existe e é testado, e a
  interface de slots fica para o polimento (Fase 6), como no plano.
- Tema visual do HUD: o painel usa o tema padrão do Godot.
- O `README.md` da raiz ainda descreve o projeto Go (seção 12). O do projeto Godot é
  `godot/README.md`.

---

## 16. Resultado da Fase 2a (2026-11-09)

### O que foi implementado (`godot/`)
| Camada | Arquivos | Origem no Go |
|---|---|---|
| Definições | `ResourceAmounts`, `FacilityEffect` (efeito = base + por nível × L), `FacilityDefinition` (custo, manutenção, efeitos, imagem por nível), `ScenarioDefinition`, `BalanceConfig` ampliado, `GameData` | `balance.go`, `facility.go`, `facilities_ext.go`, `scenario.go` |
| Dados | `data/facilities/{barracks,shelter,workshop,logistics}.tres`, `data/scenarios/default.tres`, `data/balance/balance_config.tres` | números do Go, sem valores novos |
| Estado | `BaseState` (estoque, população, instalações, soldados, fila, fome, sobreviventes), `FacilityState`, `SoldierState`, `RecruitOrder`, `GameLog`; `GameState` agrega base + registro | `DistrictState`, `Unit`, `State.Events` |
| Regras | `EconomyRules`, `ConstructionRules`, `PersonnelRules` (recrutamento, treino, oficina), `PopulationRules` (sobreviventes, fome), `BaseQueries`, `DailyBalance` | `tick.go`, `economy.go`, `facilities_ext.go` |
| Comandos | `Command` (base), `UpgradeFacilityCommand` (melhorar e restaurar), `RecruitCommand` | `command.go`, `BuildFacility` |
| Tela da base | `maps/base/base.tmx` (40×23 tiles, Tiled + YATI), `BaseScreen`, `FacilityView` (imagem do nível, barra de obra, seleção) | — |
| HUD | `ResourceBar` (estoque/capacidade/saldo, dica com o detalhamento), `FacilityPanel` (efeitos atual → próximo, situação, custo, botões com o motivo da recusa), `EventFeed` | `ui/ui.go`, `ui/facility.go` |
| Ferramentas | `tools/placeholder_art.py` (arte provisória determinística; trocado por `tools/pixel_art.py` em 2026-11-12, seção 21); opções `--upgrade`, `--recruit`, `--select` | flags do Go |

**Tick da base** (mesma ordem do Go): economia → obras → recrutamento → treinamento →
sobreviventes → fome → oficina.

### Adaptações em relação ao Go (sem regras novas)
- **Treino e equipamento por soldado**, com as mesmas taxas. A média evolui como a média
  da unidade no Go, e os testes portados (diluição de 24/29 etc.) dão os mesmos números.
- **Fome:** a quantidade de soldados mortos é a do Go (`lossOf`). Quais morrem é sorteado
  com o RNG da partida, que é determinístico e salvo.
- **Restaurar = melhorar do nível 0:** custo `BaseCost` e 24 h, como o `BuildFacility`
  do Go (Q4).
- **Produção = 0** até a Q1. O saldo e a dica mostram a linha "Produção: 0".
- **Armazém:** 500 + 400 × nível do Centro logístico; o mesmo vale para o racionamento
  (5% por nível).

### Testes: 104, todos passando (checkout limpo)
Portados do Go: `TestUpgradeCostScalesWithLevel`, `TestDailyBalance` (adaptado: produção
zero), `TestOneDayAppliesDailyBalance`, `TestStockRespectsStorageAndZero`,
`TestLogisticsExpandsStorageAndRations`, `TestUpgradeTakesTime`,
`TestUpgradeFacilitySpendsAndRaisesLevel`, `TestUpgradeRejectsInsufficientResources`
(mesma mensagem), `TestUpgradeValidation`, `TestBuildFacility` (como restaurar),
`TestRecruitment`, `TestRecruitValidation`, `TestTrainingNeedsAmmo`,
`TestWorkshopEquipsAndCostsMaterials` (sem a eficácia, que é da Fase 4),
`TestRecruitsDiluteEquipment`, `TestFamineKillsEveryDayWithoutFood`,
`TestFoodResetsFamineCounter`, `TestRefugeesArriveWhileThereIsRoom` e
`TestStartingHousingFitsPopulation`.

Novos:
- conteúdo: todo `.tres` é válido, e o mapa da base tem exatamente as instalações do
  cenário, sem sobreposição e com o *custom data* de terreno;
- persistência: "salvar no meio" com regras reais e fome, e floats exatos;
- interface: painel, barra, feed e tela da base.

### Problema encontrado e corrigido: floats no save
O teste "salvar no meio" falhou quando a base passou a ter floats que mudam com o tempo
(treino, estoque). Medido no Godot 4.7: **34% dos doubles mudam** numa ida e volta por
JSON, mesmo com `full_precision`, e 49% com `var_to_str`. Os floats do estado passaram a
ser gravados como os bits IEEE-754 em texto (`StateIO.encode_float`, 0 erros em 20 mil
valores). Saves ficam menos legíveis nesses campos, mas exatos (ADR-028).

### Validação em janela real (captura feita pelo próprio jogo)
- **Base inicial:** saldo −10,1 alimentos, −4,6 munição e −1,4 medicamentos por dia,
  igual à conta das regras do Go. O painel do Quartel mostra 24 de 40 soldados.
- **`--upgrade workshop --upgrade shelter --hours 12`:** barras de obra no Abrigo e na
  Oficina, "faltam 12 h", botão desabilitado com "Já há uma obra em andamento" e estoque
  descontado.
- **`--upgrade barracks --upgrade workshop --recruit --hours 30`:**
  - o Quartel aparece no nível 2 (visual com anexo) e a Oficina no nível 1;
  - 29 de 60 soldados;
  - consumo de materiais da oficina −6/dia;
  - o feed mostra os 3 acontecimentos;
  - a melhoria para o nível 3 é recusada com "faltam 67 de materiais; faltam 6 de
    combustível".

### Pendências conhecidas (pequenas)
- O painel de instalação cresce para a esquerda quando o texto do botão Recrutar é
  longo. Isso não quebra nada; o tema visual fica para a Fase 6.
- Não há botão de salvar e carregar (Fase 6, como planejado).

---

## 17. Resultado da Fase 2b (2026-11-09): Q1, opção (d)

### Decisão
- **Produção do posto** (`ScenarioDefinition.base_production`): 4 alimentos, 6 materiais,
  8 combustível, 2 medicamentos e 10 munição por dia. É o que a base do jogador produzia
  no início no Go (rendimento do distrito Militar × fração inicial da zona). Foi medido
  numa cópia do projeto Go, sem alterar o original: semente 2026, fração 0,330, produção
  [3,96 5,93 7,91 1,98 9,89], arredondada. O saldo de alimentos continua negativo de
  propósito (Go: −6,14/dia; aqui: −6,1/dia), e agora essa pressão empurra para as
  expedições.
- **Horta** (`data/facilities/farm.tres`, nova). Números **propostos e aprovados**:
  - começa inoperante;
  - +3 alimentos/dia por nível, nível máximo 5;
  - restaurar custa 40 materiais e 10 combustível (× nível nas melhorias, regra do Go);
  - manutenção de 0,5 combustível/dia por nível;
  - obras de 24 h × nível.
- **Expedições** serão a fonte principal (Fase 4). **Regiões controladas** rendem depois
  (Q11).

### Implementação
- **Produção como efeito de instalação:** `production_<recurso>` (por exemplo,
  `production_food`). Futuras instalações produtoras são só dados.
- O saldo diário passa a ser `produção (posto + instalações) − manutenção − consumo`.
- A Horta ocupa um novo ponto no mapa da base (ao lado do Abrigo), tem arte provisória
  própria (canteiros que se enchem por nível) e uma linha no painel com o saldo de
  alimentos da base.

### Testes: 110, todos passando
- **Produção:** valores do Go; saldo de alimentos de −6,1/dia; números da Horta;
  a Horta restaurada soma +3.
- **30 dias sem ações** (critério da Fase 2, semente 2026):
  - sem ações, a comida zera no **dia 19** e a fome começa no **dia 20**; materiais,
    combustível, medicamentos e munição não acabam. No Go, com território e infecção, a
    comida acabava por volta do dia 23 (ADR-013).
  - com a **Horta no nível 2**, não há fome em 30 dias, e a população chega à
    capacidade do abrigo.
- Os testes do Go que zeravam o `Yield` (por exemplo, `TestTrainingNeedsAmmo`) usam uma
  cópia das definições sem produção do posto (`Fixtures.sim_without_production`).

### Validação em janela real
`--upgrade farm --hours 30 --select farm`:
- a Horta aparece no nível 1;
- alimentos −3,1/dia (−6,1 + 3) e combustível +7,5/dia (8 − 0,5);
- o painel mostra "Alimentos produzidos por dia: 3 → 6" e o saldo de alimentos;
- o feed mostra "Restauração concluída: Horta em operação (nível 1)".

---

## 18. Resultado da Fase 3 (2026-11-09): mapa global

Conteúdo: `docs/proposta-mundo-fase3.md` (aprovado). A cidade do Go virou o mapa
estratégico: 6 regiões, 9 locais, 8 tipos de local e 11 rotas. Os recursos de cada local
são 10 dias do rendimento do bairro no Go, e o conhecimento inicial é só a base.

### O que foi implementado
| Camada | Arquivos |
|---|---|
| Tipos | `Faction` (governo, rebeldes, sem controle), `ThreatLevel` (limiares do Go) |
| Definições | `WorldDefinition`, `RegionDefinition`, `LocationTypeDefinition` (com marcador provisório), `LocationDefinition`, `RouteDefinition` (sem duração guardada: ela é derivada da distância e de `travel_speed` = 2,5 tiles/h do Go); `data/world/world.tres` |
| Estado | `WorldState` (regiões e locais, `version`), `RegionState` (conhecimento, infecção, infectados, sobreviventes, controle, soldados da facção, `last_updated_hour`), `LocationState` (descoberto, recursos restantes); dentro do `GameState` e do save |
| Regras | `WorldQueries` (duração e perigo de rota, rotas visíveis, local no mapa, Dijkstra com "só rotas conhecidas"), `DiscoveryRules` (explorar um local revela o local, a região e as vizinhas como avistadas, e a região como explorada quando todos os locais são conhecidos) |
| Telas | `WorldMapScreen` (desenhada a partir dos dados: regiões por infecção, borda por facção, rotas com duração e perigo, marcadores, "?" para o desconhecido), `WorldPanel` (região ou local: controle, infectados, sobreviventes, recursos, caminho da base, perigo no caminho), `ScreenTabs` (Base / Mapa global, Tab) |
| Opções | `--screen map`, `--explore ID`, `--reveal-all`, `--select-map ID` |

**Decisão de dados:** a população da base (180) fica no `BaseState`. A região Base
Militar tem 0 sobreviventes dispersos, para não contar a mesma gente duas vezes.

### Testes: 142, todos passando
- **Rotas:** as 11 durações e o perigo conferidos com a tabela aprovada; os 8 caminhos
  mais curtos a partir da base (7, 17, 18, 23, 35, 38, 50 e 56 h); só rotas conhecidas.
- **Descoberta:**
  - o conhecimento inicial é só a base: 4 rotas visíveis e o Reduto escondido;
  - explorar o hospital avista as vizinhas e libera o caminho de 35 h até o supermercado;
  - explorar os dois locais explora a região;
  - repetir a exploração não muda nada.
- **Conteúdo:**
  - IDs únicos e referências válidas; vizinhança simétrica;
  - locais dentro das regiões; rotas só entre regiões vizinhas; grafo conexo;
  - estoques iguais a 10 dias do Go por região; níveis de infecção da proposta;
  - 4–6 regiões e 8–12 locais (Q13).
- **Estado:** valores iniciais do Go; ida e volta pelo JSON; dados inválidos recusados.
- **Telas:**
  - clique em local tem prioridade sobre a região, e local escondido não é clicável;
  - os textos do painel batem com as regras;
  - a troca de tela pelas abas e pelo Tab fecha o painel da outra tela.

### Validação em janela real
- **Início:** só a Base Militar está colorida. Aparecem 4 rotas (7, 13, 18 h e a rota
  crítica de 17 h), dois "?" e o painel "Da base: 17 h · Caminho: Posto Avançado → ? ·
  Perigo: Crítica".
- **`--reveal-all`:** as 6 regiões aparecem com nível e facção (borda azul no governo,
  vermelha nos rebeldes), as 11 rotas e os 9 locais. O Supermercado central mostra os
  recursos e o caminho de 35 h pelo hospital.
- Um defeito de legibilidade foi corrigido (o título da região ficava sob um marcador).
  A arte do mapa é provisória.

---

## 19. Resultado da Fase 4a (2026-11-09): regras das expedições

Conteúdo e números: `docs/proposta-expedicoes-fase4.md` (aprovada). A interface
(planejamento, diálogo de decisão, expedições no mapa, Central de Operações) é a Fase 4b.

### O que foi implementado
| Camada | Arquivos |
|---|---|
| Números | `BalanceConfig`: combate do Go (abates, perdas de campo, munição por abate, eficácia sem munição, limiar de 3, combate humano, atendimento, combustível, emboscada de 10 rebeldes) e os aprovados (desgaste × 0,5, carga 10/soldado, coleta de 6 h, margem de 50%, chances de 10/20/30/40%, grupo mínimo de 5) |
| Definições | `EventDefinition` (viagem, chegada ou situação), `EventOption` (requisitos de suprimentos, "decide a coleta", efeitos), `EventEffect` com **14 efeitos tipados** (demora, combate com infectados ou rebeldes, coleta, pista, sobreviventes, voluntários, suprimentos ±, perder suprimentos, achado na carga, chance, revelar local vizinho, recuar, observar rebeldes) e `ClueDefinition`; os dados são **16 acontecimentos** em `data/events/` e **3 pistas** em `data/clues/` |
| Estado | `ExpeditionState` (objetivo, caminho, fase, posição no trecho, espera, membros, suprimentos, carga, sobreviventes, fome, situações disparadas, acontecimento pendente, **RNG próprio**) e `ExpeditionReport` (integrantes, mortes, salvos, abates, suprimentos levados, entregue, descobertas, decisões, pistas e linhas do diário); `GameState` guarda as expedições e as pistas encontradas |
| Regras | `ExpeditionRules` (envio; por hora: consumo, desgaste, situações, viagem com sorteio de acontecimento por trecho, chegada, coleta, volta e entrega), `ExpeditionCombat` (eficácia, hora de combate de campo, combate integral, emboscada até metade, atendimento e mortes sorteadas), `EventRunner`, `ExpeditionQueries` (região atual, densidade, carga, soldados fora, **estimativa** de horas, perdas e suprimentos), `EffectContext` |
| Comandos | `LaunchExpeditionCommand`, `ChooseEventOptionCommand`, `RecallExpeditionCommand`; o `RecruitCommand` conta os soldados fora na capacidade do quartel |
| Tempo | `Simulation.decision_required` → a `GameSession` **pausa o relógio** (Q3), inclusive no meio de um quadro com vários ticks |

### Testes: 182, todos passando (checkout limpo, ~2 s)
- **Envio:** validação (destino, base, rota conhecida, mínimo de 5, soldado repetido ou
  inexistente, recursos) e efeitos na base; soldados fora contam no quartel.
- **Andamento:**
  - ida, chegada, acontecimento, coleta e volta em 15–17 h ao posto de combustível;
  - explorar sem recolher;
  - coleta padrão quando a escolha não a decide;
  - recuo no meio do trecho, consumo do Go, metade da velocidade sem combustível;
  - situação de comida disparando uma vez, fome a cada 24 h;
  - decisão que pausa só a própria expedição.
- **Combate:** eficácia e hora de campo com os números do Go, limiar de 3, atendimento de
  35%, mortes inteiras, abates reduzindo a infestação, combate integral, emboscada até
  metade.
- **Efeitos:** requisitos, registro da decisão, coleta parcial, limite de carga, pistas
  únicas e em ordem, sobreviventes e voluntários, perder suprimentos e recuar, resumo
  das opções.
- **Estimativa:** horas e perdas da tabela aprovada (posto 0,1, fábrica 0,4,
  hospital 1,4), suprimentos com 50% de margem.
- **Persistência:** salvar no meio de duas expedições com acontecimentos sorteados dá
  exatamente o mesmo resultado (cortes em 1, 10, 30, 47, 60 e 90 h verificados); o
  acontecimento pendente sobrevive ao save.
- **Conteúdo:** 16 acontecimentos (6 de viagem; emboscada só perto dos rebeldes), um de
  chegada por tipo de local, as 3 situações e as 3 pistas.

### Interpretações registradas
- No laboratório, "Copiar os registros" encerra a coleta: sem arrombar, não há como
  recolher.
- No acampamento, "Oferecer comida" e "Pedir voluntários" mantêm a coleta padrão de 6 h;
  só "Seguir caminho" a encerra.
- A população da região perde os sobreviventes e voluntários que saem dela.
- Um combate de acontecimento é resolvido de uma vez, em rodadas de 1 h, sem avançar o
  relógio do jogo.
- Um achado na viagem (por exemplo, combustível do veículo) vai para a carga mesmo com o
  objetivo Explorar. Só a **coleta** depende do objetivo Recolher.

### Defeitos encontrados e corrigidos durante a fase
1. **Aliasing de soldados:** ao voltar, o mesmo objeto `SoldierState` ficava na base e na
   lista da expedição encerrada. O teste "salvar no meio" pegou: depois de carregar, o
   treino divergia. Agora a expedição esvazia `members` na volta e guarda os IDs em
   `report.member_ids`.
2. **Recuar quando já voltando** zerava o progresso do trecho. Agora é ignorado.
3. Mensagens com ruído de arredondamento ("Não coube no armazém: 0 alimentos") e achado
   sem espaço na carga ("Achado: 0").
4. Dois testes meus que repetiam uma escolha recusada (laço infinito). Os comandos
   recusavam corretamente; o defeito era do teste.

### Achados de balanceamento (com os números aprovados, nada foi mudado)
- **Combates de acontecimento integrais são letais para grupos pequenos e novos.**
  "Investigar o hospital" (combate 2× ≈ 115 infectados) **dizimou** 6 soldados novos
  (treino 0,3, equipamento 0,3) numa simulação, e 8 soldados voltaram com 2. "Lutar" numa
  emboscada (10 rebeldes, regra do Go) matou os 6. Com soldados treinados e equipados, ou
  grupos maiores, o resultado muda bastante.
- **A interface da 4b precisa mostrar as baixas estimadas de cada opção** antes da
  decisão. Se, jogando, isso continuar duro demais, a alavanca é o multiplicador desses
  combates (hoje 1,0), a decidir com você.
- As perdas reais de viagem bateram com a estimativa aprovada: posto de combustível 0
  (estimativa 0,1), hospital só com medicamentos 1 (1,4), acampamento com 8 soldados 4
  (3,8, com acontecimentos no caminho).

---

## 20. Resultado da Fase 4b-1 (2026-11-11): MVP jogável

A 4b foi dividida em duas entregas. A **4b-1** fecha o ciclo jogável: melhorar a base →
enviar expedição pelo mapa → decidir os acontecimentos → receber o resultado. A
**4b-2** (Central de Operações com as cinco abas, recuo pela lista e histórico de
relatórios) vem depois e não bloqueia o jogo.

### O que foi implementado
| Peça | Arquivos |
|---|---|
| Regra nova: baixas estimadas por opção | `OptionEstimate` (ver abaixo) |
| Consultas para a interface | `ExpeditionQueries.remaining_hours`, `map_position`, `most_prepared`, `path_leg_hours`; `GameData.clue` |
| Diálogo de decisão | `DecisionDialog`: abre sozinho quando uma expedição pede decisão; mostra situação, suprimentos, texto, e para cada opção os efeitos, as **baixas estimadas** (verde: nenhuma; amarelo: < 1; vermelho: ≥ 1, com aviso "o grupo pode ser dizimado") e o requisito de suprimentos que falta. Uma decisão por vez; teclas 1–4 escolhem. |
| Planejamento | `ExpeditionPlanner`: aberto por **"Enviar expedição"** no painel do local; objetivo, soldados um a um ou "os N mais preparados" (padrão: o mínimo de 5), suprimentos preenchidos com a sugestão (limitada ao estoque), estimativa (duração, baixas na viagem, carga máxima) e o motivo da recusa vindo de `LaunchExpeditionCommand.validate`. |
| Expedições no mapa | `WorldMapScreen`: losango numerado andando pela rota (vermelho com "!" quando espera decisão), trajeto tracejado; clique seleciona. `WorldPanel` mostra fase, posição, soldados, tempo até voltar, suprimentos, carga, últimos registros e o botão **Recuar**. |
| Relatório na volta | `ReportDialog`: resumo (destino, duração, vivos e mortos, salvos, abates, levado, entregue, sobreviventes, descobertas, pistas, decisões) e o diário completo. Não pausa o tempo. Partidas carregadas não reabrem relatórios antigos. |
| Tempo | `GameSession`: com decisão pendente, o tempo **não volta a correr** (Q3), nem por atalho. |
| Opções | `--launch ID` (repetível), `--choose N`, `--plan ID` |

### Regra nova: estimativa de baixas por opção
Não é um número novo de balanceamento; é a forma de calcular o que a tela mostra.
- A opção é aplicada numa **cópia da partida** com as regras de verdade: combates
  (infectados ou rebeldes) resolvidos como seriam; esperas (+N h) contam o desgaste da
  viagem dessas horas na região atual; efeitos com chance entram pelo **valor
  esperado** (perdas × chance).
- As baixas são as **líquidas**, depois do atendimento com os medicamentos levados.
- Não conta o resto da viagem nem acontecimentos futuros. Não altera o estado nem o RNG.
- Exemplo (5 soldados novos no hospital): Investigar ≈ 4,6 (grupo dizimado); só os
  medicamentos ≈ 0,1; evitar 0.

### Testes: 206, todos passando
- **Estimativa por opção:** hospital letal para 5 novos; não altera o estado; bate
  exatamente com o combate real; espera = desgaste real das mesmas horas; chance pelo
  valor esperado; sem decisão pendente.
- **Consultas:** horas restantes começam na estimativa e caem 1 por hora; na volta;
  posição no meio do trecho; ordem dos mais preparados.
- **Sessão:** decisão pendente impede despausar.
- **Interface:** botão do painel (e o motivo com menos de 5 soldados); planejamento com
  os mais preparados, sugestão e recusas; envio cria expedição e marcador; recuar pelo
  painel; diálogo abre, mostra baixas e fecha ao escolher (também quando a decisão vem
  de fora); relatório ao voltar; partida carregada com decisão pendente reabre o
  diálogo e não reabre relatórios antigos.
- **Cliques de verdade** na cena principal (eventos de mouse pela interface): enviar →
  decidir → clicar no marcador. Conferido que o teste falha se a moldura engolir cliques.

### Validação em janela real (capturas com `--screenshot`)
- Diálogo do posto de combustível e do hospital (≈ 4,6 de 5 em vermelho).
- Janela de planejamento para o hospital desconhecido (caminho "Posto Avançado → ?",
  duração 40 h, baixas na viagem ≈ 1,4).
- Duas expedições andando (fábrica e hospital) com o painel da expedição.
- Relatório após `--choose 0 --hours 40` no posto de combustível.

### Defeitos encontrados e corrigidos durante a fase
1. Decisão tomada fora do diálogo (ex.: `--choose`) deixava o diálogo aberto.
2. Carregar uma partida com a mesma expedição pendente mantinha o conteúdo antigo.
3. Suprimentos entre 0 e 1 apareciam como "0" (agora "<1").

### Observações para a 4b-2 ou para decidir
- O relatório mostra frações nas quantidades entregues ("0,3 alimentos"), herdado de
  `ResourceBag.describe`.
- Mudar os soldados ou o objetivo no planejamento refaz a sugestão de suprimentos
  (sobrescreve o que foi digitado).

---

## 21. Arte em pixel art (2026-11-12)

Pedido do usuário: mapa, prédios mais modernos e bonitos, vista 3/4 (frente + topo) e
visual por melhoria. Segue o estilo "B" escolhido em 2026-11-11.

- `tools/pixel_art.py` substitui o `tools/placeholder_art.py`. Ele gera as 30 imagens
  das instalações (5 × níveis 0–5, 192×128, mesmos nomes), os 8 tiles do terreno (mesma
  ordem de ids) e o novo `assets/world/world_map.png`.
- Instalações: cada uma tem material próprio. O Quartel tem concreto e telha verde-oliva;
  o Abrigo, tijolo e chaminé; a Oficina, metal e portão de enrolar; o Centro logístico,
  laje, docas e caixas; a Horta, canteiros elevados. Os níveis mudam assim: 0 é a ruína
  destelhada com entulho; 1 tem janelas tapadas com tábuas e ferrugem; 2 ganha anexo e
  janelas com grade; 3 ganha antena ou caixa d'água; 4 ganha painéis solares e luz
  acesa; 5 ganha sacos de areia e holofotes.
- `FacilityView`: o nome da instalação passou para baixo da área (y 126–146), para não
  cobrir a fachada.
- `WorldMapScreen`: desenha o fundo em pixel art (industrial, comercial, residencial,
  militar, hospitalar e periferia), com a tinta da infecção a 16% nas regiões conhecidas
  e névoa (90%) nas desconhecidas. As regras e os dados não mudaram.
- Decoração da base (pedida em seguida): 18 itens, cada um num PNG próprio
  (`assets/base/decor/`), reunidos na coleção de imagens `maps/base/base_decor.tsx`
  (firstgid 9). São caminhão, jipe, carro destruído, barraca, torre de vigia, caixas,
  tambores, gerador, árvores, arbusto, poste, barreira, fogueira, pneus, alvo, heliponto e
  mancha de óleo. Ficam como objetos na camada `decor` do `base.tmx`, abaixo das
  instalações. Os pontos de uso são o acampamento na grama de cima, o pátio de veículos,
  o heliponto na grama de baixo, as torres no portão e os postes na avenida. Os itens não
  têm regra nem clique.
- 206 testes passando.

## 22. Resultado da Fase 4b-2 (2026-11-15): Central de Operações

Fecha a Fase 4. Aprovado em 2026-11-15: tela cheia com abas no topo, as cinco abas
propostas (Pesquisa continua fora do MVP) e as duas correções observadas na 4b-1. Nenhum
número de balanceamento novo: a Central só lê o estado e usa comandos que já existiam.

### O que foi implementado
| Peça | Arquivos |
|---|---|
| Tela | `scenes/operations/operations_screen.gd`: terceira tela (**Operações**), abaixo da barra superior. O tempo continua correndo; só a aba visível é refeita, uma vez por quadro, quando o estado muda. O **Tab** percorre Base → Mapa → Operações. Na Central o feed de acontecimentos some (a aba Acontecimentos tem o registro completo). |
| Expedições | `expeditions_tab.gd`: primeiro as que esperam decisão, depois as em andamento e as encerradas (mais recentes primeiro). Detalhes com `ExpeditionText.status_lines` (o mesmo texto do painel do mapa) e destino. Ações: **Ver no mapa** (troca de tela e seleciona o marcador), **Recuar** (com o motivo vindo de `validate`) e **Ver relatório** (encerradas). A decisão continua no `DecisionDialog`, que abre sozinho. |
| Soldados | `soldiers_tab.gd`: tabela com todos os soldados (treino, equipamento, eficácia do `combat.go` com munição e onde estão), total, capacidade do quartel, fila de recrutamento, treinamento por dia e o aviso de treinamento suspenso. |
| Relatórios | `reports_tab.gd`: histórico das expedições encerradas com o resumo e o diário completo (`ExpeditionText.report_summary`). |
| Acontecimentos | `log_tab.gd`: `GameLog` inteiro, do mais novo para o mais antigo, com o filtro **Só notícias ruins**. |
| Recursos | `resources_tab.gd`: estoque e capacidade, produção, manutenção, consumo e saldo por dia (`BaseQueries.daily_balance`), em quanto tempo o estoque acaba com o saldo atual, e a população no abrigo. |
| Consultas | `ExpeditionQueries.finished` e `expedition_of` |
| Opções | `--screen ops`, `--ops-tab N` (0–4) e `--dismiss-reports` (fecha os relatórios de volta, para capturas) |

### Correções da 4b-1
- **Quantidades inteiras:** `ResourceBag.describe_whole` ("<1 alimentos, 12 materiais")
  no relatório (levado, entregue), na carga do painel e nas linhas do diário de
  recolhimento e retorno. Custos e efeitos continuam com `describe` (valores exatos).
- **Planejamento:** mudar o grupo ou o objetivo só refaz a sugestão dos suprimentos que o
  jogador não editou. "Usar a sugestão" descarta as edições. Reabrir a janela também.

### Testes: 226, todos passando
- Central: cinco abas; botão e Tab; lista vazia e com a expedição; pendente primeiro;
  recuar pela lista; ver no mapa; relatório pela aba Expedições; histórico de relatórios;
  quantidades inteiras; soldados e onde estão (eficácia igual à do combate); fila de
  recrutamento; acontecimentos com filtro; recursos iguais ao saldo diário; dias até
  acabar; só atualiza quando visível; opções de linha de comando.
- Consultas, `describe_whole` e o planejamento que preserva o que foi editado.

### Validação em janela real (capturas com `--screenshot`)
- As cinco abas depois de `--launch avenue_fuel_station --launch factory_complex --recruit
  --choose 0 --hours 30 --dismiss-reports --screen ops --ops-tab N`.

### Observações
- Ainda não há estado de soldado ferido: as baixas evitadas pelo atendimento aparecem
  como "salvos" no relatório, como na 4b-1.

---

## 23. Repaginação visual (2026-11-15, em andamento)

Pedido do usuário: repaginar interface e arte. Escolhas feitas com amostras
(AskUserQuestion e imagens abertas na tela do usuário). Etapas, cada uma conferida em
capturas:

- **Etapa 1 — interface "militar tático"** (ADR-035): `Palette` + `UiTheme` →
  `assets/ui/theme.tres`, tema do projeto.
- **Etapa 2 — base isométrica** (ADR-036). Primeiro foi testada uma versão 3/4 terrosa
  (direção "A", estilo B refinado), rejeitada: o usuário não gostou do clima, do
  acabamento e das cores. Entre quatro estilos (top-down, 3/4 sombrio, isométrico e
  ilustrado), escolheu o **isométrico**, aprovado depois de um teste em pixel art com
  faces texturizadas, contorno, paleta de dia nublado e noite com luzes.
  - `tools/iso_art.py` gera as 5 instalações nos níveis 0–5 (área de 5 × 3 ladrilhos), os
    ladrilhos do chão (64 × 32) e 22 itens de decoração; com `--map`, reescreve o
    `maps/base/base.tmx` isométrico (20 × 20) e os `.tsx`. Sem a opção, o mapa é editado
    no Tiled.
  - `tools/pixel_art.py` passou a gerar só o fundo do mapa global.
  - Layout: duas ruas em cruz; Quartel e Abrigo em cima, Horta e acampamento à direita,
    Oficina e Centro logístico à esquerda, pátio de veículos e heliponto embaixo; cerca
    com arame, portões com barreira e torres, postes nas ruas.
  - Zoom e arrasto (`PanZoomCamera`, reaproveitada no mapa global).
- **Etapa 3 — mapa global isométrico:** `WorldMapScreen.to_screen` passou a projetar em
  iso (1 ladrilho = 8 × 4 px); regiões são losangos (clique por polígono); o fundo
  `world_map_iso.png` sai do `iso_art.py` com os seis bairros em volume (fábricas e
  chaminés, prédios comerciais, casas, quartéis e hangares, hospital com cruz e
  estacionamentos, periferia com campos), entulho e carros abandonados; locais com ícone
  por tipo (`assets/world/icons/<tipo>.png`, por convenção de nome). `pixel_art.py`
  e o fundo antigo saíram.
- **Etapa 4 — dia e noite na base:** `DayNight` (CanvasModulate) segue a hora do jogo:
  dia nublado das 7 h às 18 h, crepúsculo alaranjado até as 20 h, noite azulada até as
  5 h, amanhecer até as 7 h, com transição suave entre horas. À noite acendem as janelas
  das instalações (máscaras `<id>_<nível>_lights.png` do `iso_art.py`, níveis 2–5, somadas
  e sem sombra) com um halo no chão, os postes (`lamp_lights.png` + halo) e a fogueira.
  Rótulos não escurecem. O mapa global e a interface não mudam. Só visual.
- Repaginação concluída (etapas 1–4).

## 24. Fase 5 — mundo vivo (2026-11-15)

Proposta aprovada (ADR-037) em `docs/proposta-mundo-vivo-fase5.md`, com o registro da
calibração.

- **5a — infecção dinâmica:** `InfectionRules` (espalhamento, atração para as regiões com
  humanos, sobreviventes dispersos infectados, nível recalculado) e contágio na base.
- **5b — defesa, hordas, dano e derrota:** `DefenseRules` (abate na fronteira e de hordas
  atacando, munição, baixas com atendimento, ruptura → instalação perde nível, derrota
  Q9), `HordeRules` e `HordeState` (formação diária, reunião, marcha pelas rotas, ataque,
  dispersão). Interface: hordas no mapa (clique abre painel com origem e chegada),
  situação da defesa na aba Soldados, janela "A base caiu" com nova partida.
- **Testes:** o fixture padrão desliga o mundo vivo (testes das Fases 1–4 isolados);
  os da Fase 5 usam `Fixtures.live_data()`. Ferramenta de calibração:
  `godot --headless --path . -s res://tools/sim_report.gd -- [--set campo=valor]`.
- **5c — rebeldes:** `RebelRules` e `RaidState`: recrutamento diário, incursões contra a
  base pelas rotas (combate humano, saque de alimentos e munição para o estoque rebelde,
  dano por ruptura) e recuo. Sem expansão territorial (decisão do responsável). Interface:
  incursões no mapa com painel, na aba Soldados, e o saque no painel da região rebelde.
- **5d — pesquisa e fortificações** (números do Go): Centro de pesquisa (3 níveis, 3
  pontos/dia/nível, 0,5 medicamento por ponto no consumo diário) com os 4 projetos
  (`ResearchRules`, `StartResearchCommand`, aba **Pesquisa** na Central) e Fortificações
  (3 níveis; efeitos nos dados: baixas −20%/nível, resistência à ruptura +1/nível, dano
  de humanos −15%/nível). Arte isométrica nova: Centro de pesquisa no quadrante sudeste
  (veículos reorganizados) e guarita no portão norte; a cerca vira muro de concreto no
  nível 2 e muro com arame farpado no 3. `FacilityView` aceita área por objeto
  (`foot_w`/`foot_d` no Tiled). Opção `--level id=N` para validação visual.
- **Fase 5 concluída** (sem a expansão rebelde, por decisão do responsável).

---

## 25. Fase 6 revista: jogabilidade primeiro (2026-11-16)

**Confirmado:** a prioridade é tornar o jogo jogável. A cidade procedural (ADR-038) fica
como arquitetura futura; nada de geração procedural, renderização nova ou migração de
saves agora, nem refatoração preventiva sem necessidade comprovada.

### Desacoplamento necessário agora: nenhum
A imagem fixa (`assets/world/world_map_iso.png`) só é usada em
`scenes/world_map/world_map_screen.gd` e em `tools/iso_art.py`. Regras, estado e saves
usam só IDs e o grafo (ADR-021); o estado das expedições, hordas e incursões guarda IDs
de locais e progresso, nunca posições de tela. Os pontos geométricos das regras
(`bounds.get_area()` em `infection_rules.gd`, `horde_rules.gd` e `expedition_queries.gd`;
distância em linha reta em `WorldQueries.route_hours` e nos `map_position`) funcionam com
o mapa atual e só mudam com o mapa novo.

### Agora — jogabilidade
| # | Item | Situação |
|---|---|---|
| J1 | Salvar e carregar no jogo (slots + automático) | `SaveService` existe (v1); falta o fluxo e a interface. Formato inalterado |
| J2 | Objetivo e fim de partida | **Condição de vitória em aberto** (decisão do responsável). Contexto narrativo em `docs/narrativa.md` |
| J3 | Balanceamento de 30–40 dias | Com `tools/sim_report.gd` |
| J4 | Fluxo de partida (tela inicial, nova/continuar, menu de pausa) | Hoje o jogo abre direto numa partida |
| J5 | Legibilidade para o primeiro jogo (dicas, ajuda) | A definir em teste de jogo; a narrativa prevê a etapa "Operação", em que o governo orienta o jogador |
| J6 | Correções do mapa atual vistas em teste de jogo | Só dentro da `WorldMapScreen` atual |

Ordem: J1 → J2 → J4 → J3 → J5; J6 quando surgir. Cada item tem proposta própria;
números sem origem no Go são propostos e aprovados.

### Regras de convivência (sem código)
1. Nenhuma regra, estado ou save usa coordenadas de tela ou pixels da imagem; a projeção
   fica em `WorldMapScreen.to_screen`.
2. Conteúdo novo se liga ao **tipo** de local, nunca ao ID ou à posição.
3. Regras novas consultam o mundo por `WorldDefinition`/`WorldQueries`, sem novos usos de
   `bounds`.
4. Os saves guardam só IDs e estado (formato v1).
5. Mudar a geometria do mapa (regiões, posições) é item do mapa novo.

### Gatilhos para antecipar itens do mapa novo
| Se… | …então só |
|---|---|
| o balanceamento exigir mudar forma ou tamanho de região | uma fonte única para a geometria (`iso_art.py` × `world.tres`) |
| muitas rotas ou locais deixarem o mapa lento | índices por ID e `AStar2D` |
| uma medição mostrar custo no redesenho por tick | sinal `world_changed` |
| uma região precisar de forma não retangular | `RegionDefinition.area()` nas 3 regras |

### Narrativa e o jogo atual
`docs/narrativa.md` (versão 1.0) registra a história inicial. Pontos que ainda **não
existem** no jogo e ficam para propostas futuras, sem decisão agora: água como recurso;
comunicação com o governo e sua interrupção; contato e relações com os rebeldes
(caminhos governo, aliança e independência); reputação do coronel; conflitos internos
na base.

---

## 26. Resultado do J1 (2026-11-16): salvar e carregar

Proposta aprovada em `docs/proposta-salvamento-j1.md` (S1–S5 conforme recomendado), ADR-039.

| Camada | Arquivos | O quê |
|---|---|---|
| Persistência | `save_service.gd` | `meta` opcional no envelope (ignorado ao carregar), gravação atômica (`.tmp` + renomear), `delete_slot`, pasta por instância (`dir`) e variável `AFTERMATH_SAVE_DIR` |
| | `save_catalog.gd` (novo) | 5 manuais, 3 automáticos em rodízio (o vazio ou o mais antigo), 1 rápido; lista com resumo, mais recente, corrompidos sem travar |
| Estado | `expedition_state.gd` | `report_seen` (apresentação; saves antigos = visto) |
| Sessão | `game_session.gd` | `save_game`, `load_game`, `autosave` (desligado por padrão; Main liga), sinais `saved`/`save_failed`; automático em `day_passed` (00:00) |
| Interface | `pause_menu`, `save_dialog`, `confirm_dialog`, `notice_label` (novos); `time_panel` (botão Menu); `report_dialog` (usa `report_seen`) | Menu de pausa (pausa e retoma), janela de saves (salvar / carregar / apagar, com confirmação), aviso "Partida salva" |
| Main | `main.gd`, `main.tscn`, `command_line_options.gd`, `project.godot` | Esc em camadas (confirmação → saves → menu → planejador → relatório → seleção → abre o menu); F5/F9; salvar ao fechar a janela e ao sair pelo menu; `--load`, `--save`, `--menu`, `--saves` |

- **Formato do save inalterado** (`SAVE_VERSION = 1`); saves de antes do J1 carregam e
  aparecem na lista pelo dia do estado.
- **Salvamento automático** só no jogo: desligado durante `--hours` e em capturas
  (`--screenshot`), para a validação não gravar nos saves do jogador. Os testes usam
  `user://test_saves` (`tools/run_tests.sh`).
- **HUD:** a barra de recursos ficou 50 px mais estreita (colunas de 108 px) e as abas
  foram para a esquerda, para caber o botão Menu.
- **Testes:** 309 (33 novos: catálogo, sessão, interface; o teste antigo "não reabre
  relatórios" virou dois: vistos não reabrem, não vistos reabrem).
- **Pendente conhecido (anterior ao J1):** na largura mínima da janela (1200 px), o
  painel de tempo sobrepõe as abas.

---

## 27. Resultado do J4 (2026-11-16): fluxo de partida

Proposta aprovada em `docs/proposta-fluxo-j4.md` (J4-1 a J4-4 conforme recomendado), ADR-040.

| Camada | Arquivos | O quê |
|---|---|---|
| Interface | `scenes/ui/title/title_screen.gd` e `.tscn` (novos) | Tela inicial por cima da base escurecida: AFTERMATH, lema, Continuar (save mais recente, com dia e data real), Nova partida, Carregar partida, Sair |
| | `pause_menu.gd` | Item Menu principal (salva no automático e volta à tela inicial) |
| | `defeat_dialog.gd` | Botões Carregar partida e Menu principal |
| | `save_dialog.gd` | `open(mode, warn)`: sem o aviso de progresso vindo da tela inicial ou da derrota |
| Main | `main.gd`, `main.tscn` | `show_title` e `random_seed`; tela inicial com o tempo parado, o HUD escondido e os atalhos bloqueados; fechar a janela na tela inicial não salva |
| Opções | `command_line_options.gd` | `--title`; `validation` (qualquer opção reconhecida menos `--title`) pula a tela inicial e usa a semente padrão |
| Testes | `Fixtures.main_scene()` | As 6 suítes da cena principal abrem sem a tela inicial e com a semente padrão |

- **Semente:** partida nova pelo jogo é aleatória; `--seed` (ou qualquer opção de
  validação) mantém a reprodutibilidade.
- **Testes:** 318 (9 novos em `test_title_screen.gd`).

---

## 28. J3a (2026-11-16): ferramenta e diagnóstico do balanceamento

Proposta aprovada em `docs/proposta-balanceamento-j3.md` (diagnóstico na seção 8 dela).

- `tools/balance/`: `BalanceStrategy` (base: decisões pela menor baixa estimada, obras
  pela menor nível, recrutamento, pesquisa, expedições com a sugestão do planejador) e as
  4 estratégias (`PassiveStrategy`, `BuilderStrategy`, `ExplorerStrategy`,
  `BalancedStrategy`); `BalanceRun` mede uma partida.
- `tools/balance_report.gd`: 4 estratégias × N sementes, tabela com mediana e faixa;
  `--set campo=valor` para comparar ajustes.
- **Bug corrigido:** recuar antes de a expedição sair do lugar levava o índice do trajeto
  a −1 (`ExpeditionRules._travel`).
- Nenhum número mudou. Testes: 325 (6 dos automáticos, 1 do recuo).

---

## 29. J3b (2026-11-16): balanceamento aplicado (configuração B)

Escolha do responsável entre as configurações A, B e C (`docs/proposta-balanceamento-j3.md`,
seção 9), ADR-041.

| Número | Antes | Agora | Origem |
|---|---|---|---|
| `horde_grace_days` | 3 | 10 | Go |
| `rebel_raid_from_day` | 10 | 14 | Go |
| `materials_per_equip` | 2,0 | 1,0 | Go |
| Horta, alimentos por nível | +3 | +5 | Fase 2b |
| Recrutamento, munição | 5 | 2 | Go |
| Posto, materiais / combustível | 6 / 8 | 8 / 6 | Fase 2b |
| `horde_cluster_peak` | 1,5 | 2,5 | Fase 5 |
| `rebel_raid_ratio` | 1,5 | 0,5 | Go |
| `rebel_raid_share` | 0,4 | 0,6 | Go |
| `rebel_recruit_per_day` | 1 | 2 | Go |

- **Resultado** (20 sementes): Parado cai no dia 33 [22–52] (meta 25–35); Equilibrado
  sobrevive aos 40 dias com perdas (49 mortos repostos; 3/20 caem depois do dia 36);
  1ª horda no dia 18 [13–48]; rebeldes a partir do dia 17, também contra base forte.
- **Automáticos ajustados** (só as ferramentas): Horta primeiro com saldo de comida
  negativo; Centro de pesquisa antes na lista do Equilibrado.
- **Testes** que fixavam os números antigos foram atualizados com a origem anotada. 325
  testes passam.
- **Para propostas próprias** (precisam de regra, não de número): construir é sempre
  seguro; expedições sem risco com as opções seguras; expedir rende menos que guardar
  soldados; pesquisa chega tarde.

---

## Apêndice — Auditoria do código Go (versão 1, ainda válida)

### Inventário de assets
- **Nenhum** sprite, tileset, mapa do Tiled, som ou fonte em arquivo (`*.png` é ignorado
  pelo git).
- A cidade é procedural e pintada na CPU (`render/bake.go`).
- O único asset de fato é `internal/render/territory.kage` (shader).
- As fontes vêm de `golang.org/x/image`.
- **Toda a arte de 32 px precisa ser produzida.**

### Dependências e configuração
- Go 1.27.1; `ebiten/v2 v2.10.6`; `golang.org/x/image v0.47.0`.
- Janela de 1280×720, redimensionável, mínimo de 1200×720.
- Filtro *nearest* para zoom ≥ 1 e linear para zoom < 1.
- No máximo 48 ticks por quadro.
- Flags de validação: `-seed -zoom -mode -select -facility -speed -hours -recruit
  -upgrade -build -pick -debug -shotframe -screenshot`.

### Problemas arquiteturais do Go (não repetir)
1. `lossAcc` mistura frações de baixas com a hora da última ruptura, usando chaves mágicas
   `-900-zi` (`combat.go:305-315`).
2. `addUnit` devolve um ponteiro invalidado pelo próximo `append` (`units.go:62-70`).
3. Referências por índice de slice: `Horde.Target` aponta para `State.Zones`.
4. A assimetria entre facções está espalhada pelas regras (`if f == s.Player`), e o saque
   não vai para ninguém (`warfare.go:138-147`).
5. `sim.State` é um objeto-deus com ~30 campos e caches.
6. As specs de instalação ficam em dois lugares (mapa em `balance.go` + `init()` em
   `facilities_ext.go`).
7. `Controller` é derivado mas armazenado, e depende de chamadas manuais a
   `refreshControl`.
8. O cenário supõe um bairro por tipo (`districtOfKind` entra em pânico).
9. `game.Game` concentra entrada, toasts, câmera, ordens e flags (516 linhas).
10. A UI depende do `render` (`render.Highlight`).
11. Textos de jogo dentro da simulação (impedem tradução; baixa prioridade).

### Fontes (avaliação do Tiled/Godot)
[YATI](https://github.com/Kiamo2/YATI) ·
[YATI na Asset Library](https://godotengine.org/asset-library/asset/1772) ·
[Exportador Godot 4 do Tiled](https://doc.mapeditor.org/fr/latest/_sources/manual/export-tscn.rst.txt) ·
[TileMap → TileMapLayer](https://gamefromscratch.com/godot-tilemap-replaced-with-tilelayers/) ·
[Godot 4.7](https://playingtux.com/en/articles/2026/06/godot-47-released/)
