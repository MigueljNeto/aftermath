# AFTERMATH — Proposta das expedições da Fase 4 (para aprovação)

Data: 2026-11-09 · Situação: **APROVADA em 2026-11-09** (seção 9). Ainda não foi
implementada.

| Escolha (seção 9) | Decisão |
|---|---|
| 1. Desgaste na viagem | **B: regras do Go com as perdas da viagem × 0,5.** Os combates de acontecimentos são integrais. |
| 2–4. Carga, coleta e margem | **10 por soldado** (suprimentos não ocupam carga), **6 h** de coleta, **50%** de margem |
| 5–6. Acontecimentos | **os 16 aprovados como estão**, com chance de 10/20/30/40% por trecho e sempre um ao chegar |
| 7. Pistas | **os 3 textos aprovados** |
| 8. Grupo (máximo e expedições simultâneas) | não foi perguntado em separado; segue a proposta (todos os disponíveis, sem limite de expedições) e pode ser revisto |

Com a Fase 4 o MVP fica completo: **preparar uma expedição na base → enviá-la por uma
rota → acontecimentos com decisões → resultado (recursos, perdas, descobertas) → de volta
à base**.

Princípio: regras e números do Go sempre que existirem (marcados **Go**). Os números
novos estão marcados com 🆕 e reunidos na seção 9.

---

## 1. O que vem do Go (sem número novo)

| Regra | Valor no Go | Uso na expedição |
|---|---|---|
| Eficácia do soldado | (0,4 + 0,6·treino) × (0,85 + 0,35·equipamento); ×0,3 sem munição | força do grupo |
| Combate em campo, por hora | abates = min(infectados, força × 1,0); perdas = excedente × 0,004 × (1 − 0,5·treino), em que excedente = infectados − abates − força; sem combate com 3 infectados ou menos | desgaste na viagem (seção 4) e encontros |
| Munição por abate | 0,05 | gasta dos suprimentos levados |
| Combate entre humanos | dano = força inimiga × 0,05 por hora, simultâneo | emboscada rebelde |
| Recuo rebelde | recuam ao perder metade | fim da emboscada |
| Grupo rebelde mínimo | 10 soldados, treino 0,2, equipamento 0,3 | emboscada |
| Atendimento a feridos | 35% das baixas salvas, 2 medicamentos cada (55% com a pesquisa Tratamento de campo, pós-MVP) | usa os medicamentos levados |
| Velocidade | 2,5 tiles/h; metade sem combustível | já está nas rotas (Fase 3) |
| Combustível em movimento | 0,01 por soldado por hora | gasta dos suprimentos levados |
| Sustento | 0,15 alimento e 0,05 munição por soldado por dia | gasta dos suprimentos levados |
| Fome | a cada 24 h sem comida morre 5% (mínimo 1) | expedição sem alimentos |
| Patrulha mínima | 5 soldados (`MinPatrol`) | tamanho mínimo do grupo |
| Abates reduzem a infestação | sim | infectados da região diminuem |

---

## 2. Ciclo de uma expedição

1. **Planejar** (Central de Operações ou "Enviar expedição" no painel de um local do mapa):
   - **destino:** qualquer local no mapa, inclusive um "?" alcançável por rotas
     conhecidas;
   - **objetivo:** *Explorar* (descobrir o destino e o caminho) ou *Recolher recursos*
     (explorar e trazer recursos de volta);
   - **soldados:** escolhidos individualmente; há um atalho "os N mais preparados";
   - **suprimentos:** alimentos, munição, combustível e medicamentos tirados do estoque
     da base, com sugestão automática (seção 5).
2. **Ida** pelo caminho mais curto **conhecido**. Todo local por onde passa é descoberto
   (regras da Fase 3).
3. **No destino:** um acontecimento do tipo do local (seção 6). Com o objetivo
   *Recolher*, uma coleta padrão de 🆕 **6 h**, a menos que o acontecimento já decida a
   coleta.
4. **Volta** pelo mesmo caminho.
5. **Retorno:** os soldados voltam à base, a carga e os suprimentos que sobraram entram
   no estoque (até o limite do armazém), sobreviventes entram na população (até o limite
   do abrigo) e um **relatório** completo fica na Central.

**Fases:** preparando → ida → no destino → volta → retornou; ou perdida, quando todos
morrem. *Recuar* encurta para a volta a partir do ponto atual. Enquanto um acontecimento
espera decisão, a expedição e o tempo **pausam** (Q3).

Soldados em expedição não treinam (no Go o treino só acontece no quartel) e não consomem
o estoque da base; consomem o que levaram.

---

## 3. Grupo

| Item | Proposta | Origem |
|---|---|---|
| Mínimo | **5 soldados** | Go (`MinPatrol`) |
| Máximo | todos os soldados disponíveis na base | 🆕 (sem ataques à base no MVP, não há guarnição mínima) |
| Expedições ao mesmo tempo | sem limite, se houver soldados | 🆕 |

---

## 4. Desgaste na viagem: a escolha mais importante

No Go, uma unidade fora da zona segura **combate a cada hora** os infectados da célula
de 4×4 tiles onde está. Portado diretamente, a expedição sofre um desgaste contínuo que
depende da **densidade de infectados da região** (infectados ÷ células da região):

| Região | Densidade (infectados por célula) |
|---|---|
| Base Militar | 10,4 |
| Periferia Sul | 12,1 |
| Distrito Industrial | 19,7 |
| Jardim Residencial | 25,2 |
| Centro Comercial | 43,5 |
| Complexo Hospitalar | 57,4 |

Num trecho, a primeira metade é contada na região de origem e a segunda na de destino.

**Estimativa com as regras do Go**, ida e volta, com o objetivo *Recolher* (6 h no
local), sem acontecimentos:

| Viagem | Horas | 6 soldados novos (treino 0,3, equip. 0,3) | 12 soldados novos | 6 treinados e equipados (1,0/1,0) |
|---|---|---|---|---|
| Posto de combustível | 20 | 0,3 perdidos (0,2 com atendimento) | 0 | 0 |
| Complexo fabril | 42 | 1,3 (0,8) | 0,5 (0,3) | 0,3 (0,2) |
| Hospital central | 40 | 4,2 (2,7) | 3,5 (2,2) | 2,0 (1,3) |
| Supermercado central (pela Fábrica) | 78 | 4,8 (3,1) | 3,2 (2,1) | 1,8 (1,2) |
| Acampamento | 120 | 8,0 (5,2): **grupo dizimado** | 5,5 (3,6) | 3,0 (2,0) |

Munição de combate numa ida ao Hospital: cerca de 7 (6 soldados novos) a 14 (treinados).

**Decisão: B** (aprovada). Estimativa com B, já com o atendimento médico: Hospital
1,4 (6 novos) e 0,7 (6 treinados); Acampamento 2,6 e 1,0; Complexo fabril 0,4 e 0,1;
Posto de combustível 0,1 e 0.

**Alternativas avaliadas:**
- **A. Regras do Go como estão.** Treino, equipamento (oficina) e tamanho do grupo
  decidem tudo, e as regiões Alta e Crítica são para tropas preparadas. É coerente com o
  Go, mas o começo fica duro: só o posto de combustível e a fábrica são seguros.
- **B. Go com o desgaste pela metade** 🆕 (multiplicador 0,5 nas perdas da viagem; os
  combates de acontecimentos continuam integrais). O Hospital com 6 soldados novos custa
  cerca de 1,4 soldado, e o Acampamento deixa de ser fatal.
- **C. Sem desgaste contínuo.** Só os acontecimentos causam combate. É mais previsível,
  mas joga fora a regra do Go e faz a densidade das regiões quase não importar.

---

## 5. Suprimentos e carga

| Item | Proposta | Origem |
|---|---|---|
| Consumo | sustento, combustível e munição de combate do Go (seção 1) | Go |
| Sugestão automática | estimativa da ida e volta + 🆕 **50% de margem** | 🆕 |
| Sem alimentos | fome do Go (5% a cada 24 h, mínimo 1) + acontecimento S1 | Go |
| Sem munição | eficácia × 0,3 + acontecimento S2 | Go |
| Sem combustível | metade da velocidade | Go |
| Capacidade de carga | 🆕 **10 unidades de recurso por soldado**, somando todos os recursos; os suprimentos **não** ocupam carga | 🆕 |
| Coleta | até a capacidade, proporcional ao que o local tem; o local se esgota | 🆕 regra; o estoque é da Fase 3 |

Escala: 6 soldados trazem até 60 por viagem. A base produz 4–10 de cada recurso por dia e
o armazém guarda 500.

---

## 6. Acontecimentos (16)

**Quando acontecem** 🆕:
- **Ao iniciar cada trecho de viagem**, há uma chance de um acontecimento de viagem,
  conforme o perigo do trecho: Baixa **10%**, Moderada **20%**, Alta **30%**, Crítica
  **40%**. No máximo um por trecho.
- **Ao chegar ao destino:** sempre um acontecimento do tipo do local, se houver.
- **Situacionais:** disparam quando a condição ocorre (comida acabou etc.).

O sorteio usa o RNG da própria expedição, então é determinístico e salvável.

**Tamanhos de combate** 🆕: um "combate 1×" enfrenta tantos infectados quanto a densidade
de uma célula da região (seção 4); 2× e 3× multiplicam. O combate é resolvido hora a hora
pela regra de campo do Go até restarem 3 ou menos.

### Viagem (6)
| # | Acontecimento | Condição | Opções → efeitos |
|---|---|---|---|
| V1 | **Grupo de infectados à frente** | qualquer trecho | **Enfrentar:** combate 3× · **Contornar:** +4 h de viagem |
| V2 | **Emboscada rebelde** | trechos que tocam a Periferia Sul ou regiões vizinhas dela | **Lutar:** 10 rebeldes (Go), até um lado perder metade (Go) · **Entregar suprimentos:** perde 50% dos suprimentos levados · **Recuar:** volta à base sem cumprir o objetivo |
| V3 | **Veículo abandonado** | qualquer trecho | **Revistar (+2 h):** +10 a 20 de combustível na carga; 30% de chance de combate 1× · **Seguir** |
| V4 | **Sobrevivente na estrada** | qualquer trecho | **Levar junto:** +1 sobrevivente na base no retorno (come como um soldado) · **Dar comida:** −5 alimentos dos suprimentos · **Seguir** |
| V5 | **Sinal de rádio** | qualquer trecho | **Seguir o sinal (+4 h):** revela um local desconhecido de uma região vizinha · **Ignorar** |
| V6 | **Rua bloqueada** | qualquer trecho | **Remover os escombros:** +6 h · **Forçar passagem:** combate 1× (o barulho atrai infectados) |

### Chegada ao destino (7, um por tipo de local)
| # | Tipo | Acontecimento | Opções → efeitos |
|---|---|---|---|
| L1 | Hospital abandonado | **O hospital central** (o exemplo do conceito) | **Investigar o hospital:** coleta completa (+6 h), 1 pista (Q10), combate 2× · **Recolher só os medicamentos visíveis:** 25% dos medicamentos do local, +1 h, sem combate · **Evitar o local e continuar a missão** |
| L2 | Instalação de pesquisa | **Laboratório trancado** | **Arrombar:** coleta completa, 1 pista, combate 1× · **Copiar os registros da recepção (+2 h):** 50% de chance de pista · **Deixar** |
| L3 | Supermercado | **Depósito nos fundos** | **Abrir o depósito:** coleta completa, combate 1× · **Só as prateleiras:** metade da coleta, sem combate |
| L4 | Posto de combustível | **Tanques subterrâneos** | **Bombear à mão (+6 h):** coleta completa · **Só os galões à vista:** metade da coleta |
| L5 | Distrito industrial | **Galpão com maquinário** | **Desmontar peças (+6 h):** coleta completa, combate 1× · **Pegar o que está solto:** metade da coleta |
| L6 | Acampamento | **Sobreviventes desconfiados** | **Oferecer comida (−10 alimentos dos suprimentos):** 5 a 10 sobreviventes vêm para a base · **Pedir voluntários:** 3 viram soldados (treino 0, equipamento 0) · **Seguir caminho** |
| L7 | Reduto rebelde | **Sentinelas rebeldes** | **Observar de longe (+4 h):** registra quantos soldados os rebeldes têm · **Recuar** |

Com o objetivo *Explorar*, as opções de coleta não trazem recursos; o resto (combate,
pistas, sobreviventes) vale igual.

### Situacionais (3)
| # | Acontecimento | Condição | Opções → efeitos |
|---|---|---|---|
| S1 | **A comida acabou** | alimentos levados chegam a 0 | **Voltar agora** · **Continuar** (fome do Go) |
| S2 | **A munição acabou** | munição levada chega a 0 | **Voltar agora** · **Continuar** (eficácia × 0,3) |
| S3 | **Metade do grupo perdida** | perdas chegam a 50% de quem saiu | **Recuar** · **Continuar** |

---

## 7. Pistas sobre a infecção (Q10) 🆕

Ficam registradas num arquivo de descobertas na Central e **nunca revelam a origem**
(decisão narrativa: origem desconhecida). Três textos propostos:
1. "Amostras de sangue com um código de lote que não consta em nenhum registro."
2. "Um prontuário menciona um 'primeiro caso' — as páginas seguintes foram arrancadas."
3. "Relatórios de diferentes bairros descrevem os mesmos sintomas no mesmo dia."

---

## 8. Central de Operações (terceira tela)

Abas:
- **Expedições:** em andamento, com a fase, a posição e o tempo restante, e o botão
  "Recuar"; e as concluídas.
- **Soldados:** cada soldado com treino, equipamento e situação (na base, em
  expedição).
- **Relatórios:** um por expedição, com integrantes (vivos e mortos), suprimentos
  levados e gastos, carga trazida, descobertas, decisões tomadas e perdas.
- **Acontecimentos:** o registro completo da partida.
- **Descobertas:** as pistas (seção 7).

O planejamento (seção 2) abre como janela a partir da Central ou do mapa. A pesquisa fica
fora do MVP, como já decidido.

---

## 9. Escolhas e números novos (precisam de aprovação)

1. **Modelo de desgaste na viagem:** A (Go puro), B (Go pela metade) ou C (só
   acontecimentos).
2. **Carga:** 10 por soldado; suprimentos não ocupam carga.
3. **Coleta padrão:** 6 h no local.
4. **Margem da sugestão de suprimentos:** 50%.
5. **Chance de acontecimento por trecho:** 10, 20, 30 ou 40% conforme o perigo; e
   sempre um ao chegar.
6. **Os 16 acontecimentos** e os números dentro deles (horas extras de +1/+2/+4/+6 h;
   combate 1×/2×/3×; coleta 25%/50%; combustível de 10 a 20; 5 a 10 sobreviventes;
   3 voluntários; perder 50% dos suprimentos; chances de 30% e 50%).
7. **Textos das pistas** (seção 7).
8. **Grupo:** máximo = todos os disponíveis; várias expedições ao mesmo tempo.

Todo o resto (eficácia, combate, feridos, consumo, fome, velocidade, grupo mínimo,
emboscada rebelde) vem do Go.
