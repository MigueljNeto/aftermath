# Proposta — Fase 5: mundo vivo

Situação: **aprovada em 2026-11-15** (ADR-037): números de escala derivados do Go e
calibrados por simulação; Q6 = a ruptura faz instalações perderem nível; Q9 = derrota
quando Quartel e Abrigo viram ruína juntos, ou sem soldados nem sobreviventes; ordem
5a → 5b → 5c → 5d. Fonte das regras: código Go no
commit `7247017` (`internal/sim/`). Todo número abaixo vem do Go (arquivo citado) ou está
marcado como **adaptação** ou **TBD**, para aprovação.

## O problema de escala

No Go, os infectados viviam numa grade de células de 4 × 4 ladrilhos sobre a cidade, e as
facções tinham zonas seguras desenhadas no mapa (a do governo ocupava 33% do bairro
militar; a dos rebeldes, 40% da periferia; `scenario.go`). No jogo novo, o mundo são **6
regiões inteiras** ligadas por vizinhança, e a base é um ponto fixo na Base Militar.

Por isso, as regras do Go são mantidas, e os números que dependiam da grade são
convertidos para a escala de região. Essas conversões ficam no `BalanceConfig`, com a
origem anotada, e são **calibradas por simulação**: antes de fechar cada entrega, rodo
partidas de 30 dias sem ações e com ações típicas (como no ADR-013 do Go) e mostro os
resultados para aprovação.

## Divisão em entregas

| Entrega | Conteúdo | Depende de |
|---|---|---|
| **5a — Infecção dinâmica** | infectados se espalham entre regiões vizinhas e são atraídos para as regiões com humanos; sobreviventes dispersos viram infectados; nível de infecção recalculado; **contágio na base** (medicamentos ou mortes) | — |
| **5b — Defesa, hordas e danos** | soldados na base abatem os infectados da fronteira; baixas; **ruptura** danifica instalações (Q6); **hordas** se formam nas regiões mais infestadas e marcham pelas rotas até a base; condição de **derrota** (Q9) | 5a |
| **5c — Rebeldes** | recrutam, expandem o controle para regiões vizinhas, **incursões** contra a base com saque (Q7: o saque vai para o estoque deles) | 5b |
| **5d — Pesquisa e fortificações** | Centro de pesquisa (4 projetos) e Fortificações como instalações novas, com arte isométrica; aba Pesquisa na Central | 5b (os projetos afetam contágio, hordas e combate) |

## 5a — Infecção dinâmica

| Regra | Go | No jogo novo |
|---|---|---|
| Tick | por hora (`dynamics.go`) | por hora, para as 6 regiões |
| Espalhamento | 2%/h de cada célula vai para as 4 vizinhas (`InfectedSpread`) | **adaptação:** fração por hora que vai para as regiões vizinhas. A célula tem 4 ladrilhos e a região ~44: o fluxo entre regiões na grade do Go equivale a ~2% × 4/44 ≈ **0,18%/h**. Calibrar. |
| Atração | 0,8%/h anda para a vizinha mais próxima dos humanos, até 14 ladrilhos (`InfectedAttraction`, `AttractionRange`) | **adaptação:** ~0,8% × 4/44 ≈ **0,07%/h** de cada região vizinha de uma região com humanos (Base Militar, Periferia Sul) vai para ela. Calibrar. |
| Sobreviventes infectados | 0,05%/h dos sobreviventes dos bairros sem controle (`SurvivorInfection`) | igual |
| Nível de infecção | infectados ÷ (ladrilhos × 4) (`MaxInfectedPerTile`) | igual (já é assim que os valores iniciais foram derivados) |
| Contágio na base | 0,00012 caso por infectado a até 8 ladrilhos da zona, por hora (`ContagionRate`, `ThreatRadius`); abrigo −8%/nível; 1,5 medicamento por caso; sem remédio, o sobrevivente morre e vira infectado | igual, com uma **adaptação:** "infectados perto da base" = uma fração dos infectados da Base Militar (a faixa de 8 ladrilhos em volta da zona do Go). Valor inicial derivado da geometria da zona do Go; calibrar. |
| Aviso | "Sem medicamentos: sobreviventes contaminados…" no máximo 1 por dia | igual |

Interface: o nível de infecção e os infectados das regiões passam a mudar no mapa e no
painel; a aba Recursos da Central mostra o contágio estimado por dia e o gasto de
medicamentos.

## 5b — Defesa, hordas e danos

| Regra | Go | No jogo novo |
|---|---|---|
| Defesa (por hora) | soldados na zona abatem min(ameaça, força × 1) (`combat.go`); 0,05 munição por abate; sem munição, eficácia × 0,3 | igual; "força" = soldados **na base** (os de expedição não defendem) |
| Ameaça da fronteira | infectados na faixa de 2 ladrilhos fora da zona (`FrontRange`) + hordas atacando | **adaptação:** fração dos infectados da Base Militar (a faixa de 2 ladrilhos) + hordas. Calibrar. |
| Baixas | (excedente − força) × 0,002 × (1 − 0,5 × treino) × (1 − 0,2 × fortificação) (`SoldierLossRate`, `FortLossCut`); atendimento salva 35% com 2 medicamentos | igual |
| Ruptura | quando o que sobra passa de força × (3 + fortificação); sem horda, mais 400 de margem (`BreachRatio`, `AmbientBreachMargin`); cada 150 infectados excedentes por hora tomam 1 ladrilho da zona (`BreachPerTile`) | a ruptura vira **dano à base** (Q6) — modelo a decidir |
| Hordas | uma vez por dia (06:00), a partir do dia 3, 15% de chance, na maior concentração ≥ 450 infectados numa área de 12 × 12 ladrilhos; leva 60% dela; 6 h reunindo; anda 1 ladrilho/h; some abaixo de 30 (`hordes.go`) | igual; "concentração de 12 × 12" = infectados da região × 144 ÷ ladrilhos da região (densidade média); a horda anda **pelas rotas** até a base a 1 ladrilho/h (o soldado anda 2,5: horas da rota × 2,5); aparece no mapa |
| Derrota | perder a zona (núcleo tomado) | **a decidir** (Q9) |

## 5c — Rebeldes

| Regra | Go (`rebels.go`, `warfare.go`) | No jogo novo |
|---|---|---|
| Recrutamento | +1 soldado por dia se a população do bairro passar de 100 | igual (sobreviventes da região controlada) |
| Expansão | a cada 48 h, 20 ladrilhos, se a ameaça em volta ≤ moderada e houver soldados ≥ max(20, ladrilhos ÷ 22) | **adaptação:** a cada 48 h, tomam **uma região vizinha** sem controle se a ameaça dela for ≤ moderada e tiverem soldados ≥ 20 × regiões controladas depois da expansão (TBD); a região tomada perde infectados |
| Incursão | a partir do dia 10, 1×/dia (12:00), se a força rebelde passar de 1,5 × a defesa do alvo; manda 40% (mín. 10); dura até 48 h; recua com metade das baixas | igual; a incursão anda pelas rotas até a base e aparece no mapa |
| Combate humano | 0,05 baixa por ponto de força por hora; defensor na própria zona sofre 60%; fortificação −15%/nível; munição 0,05 por soldado por hora | igual |
| Saque | quando o atacante passa de 1,5 × a defesa: 3%/h do estoque de alimentos e munição, até 15 por recurso por hora | igual; vai para o **estoque rebelde** (Q7) |

## 5d — Pesquisa e fortificações

Números do Go (`facilities_ext.go`), sem mudança:

| Instalação | Níveis | Custo (× nível) | Manutenção/nível/dia | Efeito |
|---|---|---|---|---|
| Centro de pesquisa | 3 | 50 materiais, 10 medicamentos | 1 alimento | 3 pontos/dia por nível; 0,5 medicamento por ponto; sem remédio, para |
| Fortificações | 3 | 70 materiais, 10 combustível | 1 material | baixas −20%/nível; resistência à ruptura +1/nível; dano de humanos −15%/nível |

Projetos (um de cada vez; trocar perde o progresso):

| Projeto | Pontos | Efeito |
|---|---|---|
| Vacina experimental | 30 | contágio −40% |
| Tratamento de campo | 30 | feridos salvos 35% → 55% |
| Munição de alto impacto | 40 | abates contra infectados +25% |
| Estudo das hordas | 40 | hordas se formam 40% menos |

Arte: Centro de pesquisa como instalação isométrica nova (área 5 × 3, níveis 0–3);
Fortificações como muros, torres e portões em volta da base, trocando a cerca conforme o
nível. O layout da base ganha a área do Centro de pesquisa no quadrante sudeste.

## Registro da calibração

- **5a sozinha (2026-11-15, semente 2026, 30 dias sem ações):** a Base Militar vai de
  1.252 para 4.275 infectados (0,16 → 0,55), os remédios acabam no dia 8 e os
  sobreviventes caem de 180 para 48 (119 com a Horta no nível 2). Falta o abate da
  fronteira pela defesa da base (5b), que no Go segurava esse acúmulo. Decisão: calibrar
  5a e 5b juntas; os números da 5a ficam provisórios até lá.
- **5a + 5b juntas (2026-11-15):** com a defesa, os soldados limpam a Base Militar e o
  contágio cai para ~0,2 caso/dia; o gargalo passa a ser a **munição** gasta contra o
  fluxo de infectados atraídos. Pela densidade média, nenhuma horda se formava; criado o
  `horde_cluster_peak` (pico de concentração; no Go, o ruído ia de 0,35× a 1,65× e o
  foco do surto chegava a 2,5×). Comparadas (Horta nível 2, sem recrutar, 30 dias):
  A = derivada + pico 1,5 (munição zera no dia 7, contágio volta a matar no dia 16);
  **B = atração e espalhamento pela metade + pico 1,5** (munição até o dia ~12, 4 hordas
  de 110–280, sem mortes por contágio); C = só a atração pela metade. **Aprovada a B:**
  `region_spread` 0,0009, `region_attraction` 0,00035, `horde_cluster_peak` 1,5. Em
  30 dias sem ações nenhuma configuração rompeu a defesa; o `damage_per_level` (319)
  fica para revisão quando houver pressão maior (rebeldes, 5c).
- **5c (2026-11-15):** decisões: **sem expansão** rebelde por enquanto; incursões **como no
  Go**. Simulação (Horta nível 2, sem recrutar, 30 dias): com a base normal, a primeira
  incursão sai no dia 16 (as hordas já tinham reduzido a guarnição), saqueia pouco e recua,
  sem ruptura; rebeldes vão de 40 a 66. Com a base esvaziada (8 ou 4 soldados no início),
  a guarnição morre até o dia ~10 e a base cai nos dias 14–16, por hordas e incursões:
  o `damage_per_level` de 319 dá 4–6 dias entre ficar sem soldados e perder a base.
  Mantido.

