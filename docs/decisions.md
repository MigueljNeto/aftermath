# Decisões de arquitetura

Registro curto das decisões que moldam o projeto. Cada entrada diz o que foi
decidido, por quê e o que fica para depois.

## Situação das decisões (atualizada em 2026-11-09)

Em 2026-11-09 o projeto passou a ser migrado para **Godot 4 + GDScript** (ADR-017) e
mudou de conceito: de **cidade simulada** para **base fixa + mapa global de regiões +
expedições** (ADR-018). As ADRs 001–016 continuam abaixo **sem alteração**, como
histórico, e seguem descrevendo corretamente o código Go, que é preservado como
referência. A tabela diz o que cada uma significa para o projeto Godot.
Detalhes em `docs/migracao-godot.md`.

| ADR | Situação no projeto Godot | Por |
|---|---|---|
| 001 Go + Ebitengine | **Substituída** | ADR-017 |
| 002 Camadas em uma direção | **Substituída** (o princípio é mantido: regras sem apresentação) | ADR-019 |
| 003 Cidade procedural pré-renderizada | **Substituída** (não há mais mapa urbano) | ADR-018 |
| 004 Câmera | **Substituída** (`Camera2D`) | ADR-017 |
| 005 Validação visual automatizada | **Mantida**, adaptada (argumentos de linha de comando do Godot) | ADR-017 |
| 006 Bairros: estático em `world`, dinâmico em `sim` | **Substituída**: o princípio estático × dinâmico continua; bairros dão lugar a regiões | ADR-019, ADR-021 |
| 007 Modos de mapa e interface por ações | **Parcialmente mantida**: ações → comandos; modos de mapa passam ao mapa global | ADR-021, ADR-024 |
| 008 Economia, instalações e comandos | **Mantida e adaptada**; "layout medido = desenhado" substituído por nós `Control` | ADR-020, ADR-024 |
| 009 Tempo e simulação | **Mantida** (tick de 1 h, `Clock`, velocidades) | ADR-023 |
| 010 Território por tile e zonas orgânicas | **Substituída** (controle por região) | ADR-021 |
| 011 Infectados e soldados em pontos | **Substituída** (infecção por região; soldados individuais, proposta) | ADR-021, ADR-022 |
| 012 Seleção de unidades, grupos e zonas | **Substituída** (seleção por tela: instalação, região, local, expedição) | ADR-018 |
| 013 Mundo vivo | **Adaptada** (regras reaproveitadas no mundo, na defesa da base e nos encontros; pós-MVP) | ADR-021, ADR-022 |
| 014 Guerra entre facções | **Adaptada** (emboscadas em expedições, incursões à base; pós-MVP) | ADR-021, ADR-022 |
| 015 Contágio e atendimento médico | **Mantida** (base) e estendida (feridos em expedições) | ADR-020, ADR-022 |
| 016 Oficina, Pesquisa, Logística, Fortificações | **Mantida**; "construir" vira "restaurar" (pendente) | ADR-020 |

## ADR-001 — Go + Ebitengine v2.10, sem outras dependências

- **Decisão:** Go 1.27 e `github.com/hajimehoshi/ebiten/v2` v2.10.6 (última estável),
  mais `golang.org/x/image` apenas pela fonte Go embutida (texto com acentos).
  Nenhuma biblioteca de UI, ECS ou física.
- **Por quê:** o jogo é 2D, com mapa visto de cima e UI de painéis; o Ebitengine
  cobre janela, entrada, desenho e texto. Menos dependências, menos manutenção.
- **Consequência:** a UI será escrita à mão (painel, botão, rótulo, barra) e mantida mínima.

## ADR-002 — Camadas com dependência em uma só direção

```
cmd/aftermath → game → render, ui → sim → world
```

- `world` (geografia estática) e `sim` (regras, a partir da Fase 3/4) **não importam o Ebitengine**.
  Toda regra importante é testável com `go test`, sem janela.
- `render` pode importar `world`/`sim`, nunca o contrário.
- `game` é a cola: lê entrada, chama a simulação e desenha.
- A UI alterará o estado apenas por comandos validados pela simulação (Fase 3).

## ADR-003 — Cidade como grade de tiles procedural, pré-renderizada na CPU

- **Decisão:** a cidade é uma grade de 128×96 tiles de 16 px (mapa de 2048×1536 px),
  gerada de forma determinística a partir de uma semente. A imagem do mapa é
  desenhada uma única vez em um `image.RGBA` (pacote `render`, Go puro) e enviada
  à GPU como uma textura; a cada quadro só se aplica a transformação da câmera.
- **Por quê:** é a forma mais simples de ter visual de satélite (asfalto, faixas,
  calçadas, telhados com sombra, árvores) sem assets nem modelagem. Desenhar na CPU
  deixa o bake testável e determinístico.
- **Estrutura gerada:** anel de ruas na borda; 2 avenidas verticais e 1 horizontal
  que dividem a cidade em 3×2 regiões (os futuros bairros); ruas menores dentro de
  cada região, terminando nas avenidas; quadras com calçada e lotes por partição binária.
- **Além dos tiles,** o gerador guarda `Roads` (segmentos com orientação) e `Buildings`
  (retângulos com estilo), que o renderizador usa para faixas, cruzamentos e telhados.
- **Limites:** texturas de até 4096 px são seguras. Cidades maiores exigirão dividir
  o mapa em blocos (chunks).

## ADR-004 — Câmera

- Centro `(X, Y)` em coordenadas de mundo + `Zoom` entre 0,25× e 4×.
- O deslocamento de tela é arredondado para pixels inteiros (evita tremulação).
- Zoom ≥ 1: filtro *nearest* (nítido). Zoom < 1: filtro linear, que no Ebitengine
  usa mipmaps automaticamente ao reduzir (evita serrilhado).
- Mouse: ver ADR-007.

## ADR-005 — Validação visual automatizada

- `-screenshot arquivo.png` renderiza alguns quadros na janela real, salva a tela e
  encerra. Junto com `-zoom`, `-seed`, `-mode` e `-select`, permite conferir o visual sem interação.

## ADR-006 — Bairros: estático em `world`, dinâmico em `sim`

- **Decisão:** cada bairro é a região retangular entre avenidas (o anel externo
  pertence ao bairro vizinho; avenidas não pertencem a nenhum, e por isso funcionam
  como fronteira visual). Cada tile guarda seu `DistrictID`.
- `world.District` tem só o que não muda: nome, tipo, limites, vizinhos.
  `sim.DistrictState` tem o que muda: controlador, infecção, população, produção,
  instalações, guarnição. Os dois usam o mesmo índice.
- **Vizinhança** é calculada a partir dos tiles (olhando através das avenidas),
  não declarada à mão; muda sozinha se o traçado mudar.
- **O tipo do bairro** ajusta a geração (tamanho dos lotes, estilos de telhado,
  ruínas, praças) e define marcos: hospital central e quartel-general.
- **Cenário inicial** (`sim.NewScenario`): governo na Base Militar; rebeldes na
  Periferia; infectados no Hospitalar e no Centro; Industrial e Residencial neutros.
- **Para depois:** bairros retangulares bastam para 6 regiões. Formas irregulares ou
  vários setores por bairro exigirão desenhar a sobreposição a partir dos tiles.

## ADR-007 — Modos de mapa e interface por ações

- **Modos de mapa** (no espírito do HOI4): Território (cor da facção), Infecção
  (calor) e Satélite (sem sobreposição). No modo Território, linhas de frente
  tracejadas marcam as avenidas entre bairros de facções diferentes.
- **A interface não altera o estado:** `ui.Click` devolve uma `Action`, que o
  `game` aplica. Isso prepara o caminho para os comandos da simulação na Fase 3.
- **Mouse:** clique esquerdo seleciona; arrastar com qualquer botão move o mapa
  (o esquerdo só vira arrasto após 5 px, então um clique nunca move o mapa sem querer).
- Cliques e roda do mouse sobre a interface não passam para o mapa (`ui.Hit`).

## ADR-008 — Economia, instalações e comandos

- **Recursos:** `sim.Resources` é um vetor fixo de 5 valores (alimentos, materiais,
  combustível, medicamentos, munição) com aritmética simples (`Add`, `Sub`, `Scale`,
  `Covers`, `Missing`). Cada facção tem um estoque em `State.Stock`.
- **Saldo diário** = produção dos bairros controlados − manutenção das instalações −
  consumo (sobreviventes e soldados). `State.DailyBalance` calcula; a interface mostra
  o saldo na barra superior e o detalhamento na dica de cada recurso.
- **Instalações:** cada tipo tem uma `FacilitySpec` (descrição, nível máximo, custo-base,
  manutenção por nível, efeitos). O custo de L→L+1 é `BaseCost × L`, e a manutenção é
  `Upkeep × L`: melhorar tem uma consequência permanente no saldo.
  Quartel: capacidade de soldados e bônus de treinamento. Abrigo: capacidade de
  sobreviventes e proteção contra infecção. Oficina, pesquisa e logística ainda não têm spec.
- **Números** ficam todos em `sim/balance.go`. O posto inicial tem déficit de alimentos
  de propósito: cria pressão para expandir (o Residencial produz comida).
- **Comandos:** a UI cria um `sim.Command`; `State.Apply` chama `Validate` e só então
  aplica. A própria UI usa `Validate` para desabilitar o botão e mostrar o motivo,
  então regra e interface nunca divergem. Erros vêm em português, prontos para o jogador.
- **Layout medido = layout desenhado:** cada tela da UI é uma função que desenha quando
  recebe uma imagem e só mede quando recebe `nil`. O clique usa os mesmos retângulos
  do desenho, sem duplicar posições, e o layout é testável sem janela.
- **Fase 3 sem tempo:** melhorias eram instantâneas e o saldo só exibido; a Fase 4
  trocou isso por obras com duração e saldo aplicado (ver ADR-009).

## ADR-009 — Tempo e simulação

- **Tick de 1 hora de jogo.** `State.Tick` aplica, nesta ordem: economia (1/24 do saldo
  diário, limitado entre 0 e a capacidade do armazém), obras, recrutamento, treinamento,
  chegada de sobreviventes e fome. Tudo determinístico, sem aleatoriedade.
- **Relógio separado do Ebitengine:** `sim.Clock` converte segundos reais em ticks
  (velocidades: 2, 6 e 24 horas de jogo por segundo). O jogo começa pausado, como no HOI4;
  Espaço pausa e `+`/`-` mudam a velocidade (o zoom por teclado ficou em Q/E).
  O `game` limita a 48 ticks por quadro para não travar.
- **Melhorias são obras:** o custo é pago na hora e a obra leva `24h × nível`. Uma obra
  por instalação de cada vez.
- **Recrutamento:** lotes de 5, tirados da população civil na hora da ordem (não há como
  recrutar a mesma pessoa duas vezes), 24 h de formação, fila do tamanho do nível do
  quartel, respeitando a capacidade (guarnição + fila). Recrutas chegam sem treino e
  diluem a média da guarnição.
- **Treinamento:** média 0..1 da guarnição; sobe com o quartel e gasta munição
  (incluída no saldo diário). Sem munição, para, e um evento avisa.
- **Escassez tem consequência:** sem comida, a cada 24 h morrem 5% da população e da
  guarnição (no mínimo 1), e não chegam sobreviventes. Medicamentos e combustível ganham
  papel na Fase 5 (infecção e movimento de tropas).
- **Eventos:** a simulação registra `State.Events`; o `game` transforma os novos em
  mensagens (fila de até 4, 3 s cada).
- **Só o jogador tem economia por enquanto;** as outras facções ganham comportamento
  na Fase 5.

## ADR-010 — Território por tile e zonas seguras orgânicas

- **Três camadas separadas no `sim`:** controle territorial (`Territory`, um dono por
  tile), infestação e presença militar (Etapas 2–4). Infectados **não** são dono de
  território: o que não é zona segura fica sem controle (`Neutral`) e é terra infestada.
- **Bairros continuam** como divisões administrativas (nome, recursos, instalações).
  `DistrictState.Controller` virou um valor **derivado**: a facção humana com mais tiles
  no bairro, recalculado por `refreshControl` sempre que o território muda. Assim obras,
  recrutamento e comandos seguiram funcionando sem alteração.
- **Economia pela fração controlada:** `Yield` passou a ser o potencial do bairro
  inteiro; cada facção recebe `Yield × fração dos tiles`. Os potenciais da Base Militar
  foram triplicados para que a zona inicial (~33% do bairro) renda o mesmo que antes.
- **Crescimento orgânico:** `GrowZone` é um Dijkstra de 8 vizinhos a partir do núcleo
  (QG ou centro do bairro). O custo depende do tipo de tile (vias baratas, prédios caros)
  e de um ruído suave em duas escalas com contraste exponencial. Resultado: manchas
  irregulares que escorrem pelas ruas. Bolsões sem dono de até 24 tiles cercados pela
  zona são absorvidos, para não gerar anéis de fronteira.
- **Fronteiras na GPU:** `render.TerritoryLayer` monta um campo de controle (2 texels por
  tile, um canal por facção, dois desfoques de caixa) só quando `Territory.Version`
  muda. Um shader Kage interpola o campo, acha a curva de nível 0,5 e desenha
  preenchimento translúcido (mais forte junto à borda) e uma linha de largura constante
  em pixels de tela, usando o gradiente do campo para estimar a distância à fronteira.
  Custo por quadro: um quad.
- **Descartado:** contornos por *marching squares* + `StrokePath` (mais código na CPU a
  cada mudança e preenchimento suave mais difícil).

## ADR-011 — Infectados e soldados: simulação coletiva, apresentação em pontos

- **Infestação** (`sim.Infestation`): uma contagem de infectados por célula de 4×4 tiles
  (32×24 células). Não há infectados individuais. A distribuição inicial segue a
  infecção de cada bairro, varia com um ruído suave, é mais forte em volta do hospital,
  zero dentro das zonas seguras e rarefeita nos 4 tiles junto às fronteiras. O nível de
  infecção do bairro passou a ser derivado da contagem (`refreshInfection`).
- **Unidades militares** (`sim.Unit`): grupos com facção, tipo (guarnição, patrulha),
  estado, soldados, treino e posição em tiles. São a única fonte da verdade da presença
  militar: `DistrictState.Garrison/Training` saíram, e "soldados no bairro" é uma consulta
  (`State.Soldiers`, `State.GarrisonUnit`). Recrutas entram na guarnição (criada se não
  existir); treino e fome agem por unidade.
- **Pontos** (`render.Dots`): partículas visuais ligadas aos grupos da simulação.
  1 ponto = 1 infectado (~21 mil no início); 1 ponto = 1 soldado. `Sync` ajusta a
  quantidade quando os dados mudam; `Update` faz cada partícula vagar dentro da área do
  grupo (infectados: a célula expandida em 2 tiles, fora das zonas seguras, ruas sempre e
  parte dos prédios; soldados: um disco em volta da unidade, dentro do território da
  facção). Com o jogo pausado, os pontos congelam.
- **Desenho:** um único `DrawTriangles32` por quadro, com uma textura de disco de 16 px e
  cor por vértice; buffers reaproveitados; descarte do que está fora da tela.
  Nível de detalhe: pontos de 2,2 a 6 px conforme o zoom, semitransparentes de longe
  (sobrepostos, viram manchas), e abaixo de 0,35× só metade dos infectados, maiores.
  Soldados por cima, com halo escuro.
- **Medido:** atualizar e montar 25 mil pontos custa ~1,4 ms por quadro na CPU
  (`BenchmarkDotsFrame25k`); o jogo roda a 140 FPS / 60 TPS com ~21 mil pontos.
- **Trade-offs:** um ponto não é um infectado individual e sua posição exata é visual;
  clicar seleciona o grupo, e o combate será por grupo. Em troca, a simulação é barata,
  determinística e testável, e a quantidade de pontos sempre reflete os dados.
- **Modo Infecção:** os retângulos por bairro deram lugar a um mapa de calor da contagem
  real (uma textura 32×24 ampliada com filtro linear).

## ADR-012 — Seleção de unidades, grupos de infectados e zonas

- **`ui.Selection`** substituiu o "bairro selecionado": tipo (bairro, zona, unidade,
  infectados) mais o **bairro relacionado** (o da unidade, o do grupo, o do núcleo da
  zona). É nele que ficam as instalações, então a tela de instalação funciona a partir de
  qualquer seleção sem mudanças.
- **Prioridade do clique** (`ui.Pick`): unidade (dentro do raio da sua área, o mesmo raio
  usado para espalhar os pontos: `sim.UnitRadius`) → zona segura (tile de facção humana)
  → grupo de infectados (fora das zonas, com pelo menos 10 infectados em volta) → bairro.
  O painel de infectados tem "Ver bairro" para continuar consultando bairros infestados.
- **Consultas no `sim`** (`query.go`, puras): unidade sob o ponto, zona de um tile (com
  cache invalidado pela versão do território), unidades e população da zona, ameaça
  (infectados a até 8 tiles da fronteira: Baixa < 300 ≤ Moderada < 800 ≤ Alta < 1500 ≤
  Crítica; no início, o Posto Avançado está em Moderada e o Reduto Rebelde em Alta) e
  grupo de infectados (a célula clicada e as 8 vizinhas).
- **Painéis com altura do conteúdo:** cada corpo de painel é medido (com `dst` nil) e
  depois desenhado; o fundo e a área de clique (`Hit`) seguem a altura medida.
- **Destaque no mapa** (`render.Highlight`, sem o `render` saber o que foi selecionado):
  círculo pulsante na cor da facção para unidades e grupos; fronteira realçada no shader
  para zonas; contorno pontilhado para bairros. O hover usa o mesmo destaque, mais
  discreto, e a barra inferior descreve o que está sob o cursor.
- Uma seleção que deixa de existir (unidade destruída, zona perdida) é desfeita sozinha.

## ADR-013 — Fase 5: mundo vivo (infectados, hordas, combate, ordens)

Tudo roda no `Tick` de 1 hora, em `sim`, de forma determinística (aleatoriedade só por
um `rand.Rand` semeado no cenário). Números em `balance.go`.

- **Infectados** (`dynamics.go`): a cada hora, 2% de cada célula se espalha às vizinhas e
  0,8% anda para a vizinha mais próxima dos humanos (só a até 14 tiles), então os
  infectados se acumulam nas fronteiras. Movimento conserva o total. Sobreviventes
  dispersos em bairros sem controle viram infectados aos poucos.
- **Defesa das zonas** (`combat.go`): a ameaça é a soma dos infectados na faixa de 2 tiles
  fora da zona mais as hordas atacando. A força é Σ soldados × eficácia (0,4 + 0,6·treino;
  ×0,3 sem munição). Abates = min(ameaça, força); cada abate gasta munição do jogador.
  Baixas só pelo **excedente** além da força (os engajados estão sendo abatidos). Ruptura
  quando o restante passa de 3× a força (sem horda, precisa de +400): a zona perde tiles da
  borda (perto da horda, ou junto às células mais infestadas) e população na mesma
  proporção. Com ≤ 10 tiles, a zona cai; sem zonas, o jogador perde (o jogo pausa).
- **Hordas** (`hordes.go`): a partir do dia 3, no máximo uma por dia (15% de chance), na
  maior concentração 3×3 com ≥ 450 infectados. Toma 60% dessa área, reúne-se por 6 h,
  marcha a 1 tile/h até a zona mais próxima e ataca da fronteira (com folga para não
  oscilar). Abaixo de 30, dispersa de volta nas células.
- **Ordens** (`orders.go`): `DetachPatrol` (formar patrulha a partir de uma unidade) e
  `MoveUnit` (clique direito, como no HOI4; arrastar com o direito continua movendo o
  mapa). Movimento em linha reta a 2,5 tiles/h, gastando combustível (metade da velocidade
  sem combustível).
- **Combate em campo e expansão:** fora da própria zona, a unidade combate os infectados da
  **sua célula** (4×4 tiles). Parada numa célula limpa a até 5 tiles do próprio território,
  reivindica uma mancha orgânica (`GrowZone`) grande o bastante para encostar na zona
  (≈ π·(distância+1)²), limpando os infectados dela. Recarga de 12 h. O painel da unidade
  explica a situação (combatendo, consolidando, longe demais…).
- **Rebeldes** (`rebels.go`): recrutam 1 soldado/dia enquanto houver população e expandem o
  reduto a cada 48 h quando a ameaça está sob controle. Não têm estoque.
- **Gasto de combate no saldo:** munição e combustível gastos em combate/movimento saem do
  estoque na hora e ficam numa janela de 24 h (`Balance.Combat`), mostrada no saldo e na
  dica do recurso. O tick aplica só o saldo estrutural, sem descontar duas vezes.
- **Determinismo:** somas em ponto flutuante iteram em ordem fixa (nada de iterar `map` em
  regra de jogo); ordenações têm desempate por ID. Há teste que roda 10 dias duas vezes e
  compara tudo.
- **Balanceamento verificado** com 30 dias sem ações do jogador: a guarnição segura a
  pressão comum; hordas nos dias ~5 e ~13 amassam a zona e matam soldados; a comida acaba
  por volta do dia 23. Parado, o jogador declina devagar; é preciso agir.

## ADR-014 — Guerra entre facções

- **Hostilidade:** governo e rebeldes estão sempre em guerra (`sim.Hostile`). Diplomacia
  fica para depois.
- **Unidade contra unidade** (`warfare.go`): unidades hostis a menos de (raio A + raio B +
  1 tile) trocam baixas a cada hora: força do inimigo × 0,05. Danos calculados antes de
  aplicar (simultâneos) e em ordem de ID (reproduzível). Dentro da própria zona, a
  unidade sofre só 60% (fortificada). O jogador gasta 0,05 de munição por soldado por
  hora de combate.
- **Unidade contra zona:** uma unidade hostil junto à fronteira enfrenta todos os
  defensores da zona (que lutam fortificados). Se a força atacante passar de 1,5× a
  defesa, toma tiles da borda perto dela (`erode` com foco), na razão de 1 tile por 10 de
  força excedente por hora. Os tiles viram terra de ninguém; o atacante pode depois
  reivindicá-los com a conquista em campo que já existe. Rupturas rebeldes contra o
  jogador saqueiam 3% da comida e da munição por hora (teto de 15).
- **Ofensiva do jogador:** basta mover uma unidade para junto do território rebelde; o
  combate é automático.
- **Incursões rebeldes:** avaliadas diariamente ao meio-dia, a partir do dia 10. Partem
  com 40% dos soldados rebeldes (mínimo 10) quando esse grupo supera 1,5× a defesa da zona
  do governo; uma de cada vez. Marcham até a fronteira mais próxima, voltam a avançar se
  ela recuar, e recuam com metade das baixas ou após 48 h. Em casa, juntam-se à guarnição.
- **Teto rebelde:** expandir exige 1 soldado para cada 22 tiles do território maior.
- **Leitura no mapa:** unidades engajadas e hordas atacando ganham um anel laranja
  pulsante; o painel da zona mostra tropas hostis por perto; a unidade mostra "Em combate
  com …" ou "Recuando".
- **Verificado em 40 dias sem ações:** com a defesa inicial, os rebeldes não atacam; quando
  a guarnição do jogador enfraquece (fome, hordas), a primeira incursão vem por volta do
  dia 30, rompe a zona, saqueia, recua após 48 h e volta 4 dias depois.

## ADR-015 — Contágio, proteção do abrigo e atendimento médico

- **Problema:** a tela do Abrigo anunciava "proteção contra infecção", mas o número não era
  usado; e faltar medicamentos não tinha consequência.
- **Contágio** (`combat.go`, só para o jogador): a cada hora, os infectados na área de
  ameaça da zona (até 8 tiles da fronteira, mais hordas — o mesmo número do painel) geram
  casos à taxa de 0,00012 por infectado, reduzida pela proteção do abrigo (8% por nível).
  Foi ligado à área de ameaça, não à faixa de 2 tiles da fronteira, porque a guarnição
  mantém essa faixa limpa e o efeito quase nunca aparecia.
- **Tratamento:** cada caso gasta 1,5 de medicamentos. Sem medicamentos, o sobrevivente
  morre e vira infectado na célula da frente mais infestada; um aviso sai a cada 24 h.
- **Atendimento a feridos:** com medicamentos, 35% das baixas de soldados do jogador viram
  feridos recuperados, a 2 de medicamentos cada.
- **Na interface:** seção "Contágio" no Abrigo (casos por dia, proteção, aviso sem
  remédios), linha no painel da zona e o gasto no saldo ("Combate, movimento e atendimento").
- **Efeito medido** (30 dias sem ações): ~0,5–1,5 caso/dia; os medicamentos caem de 30 para
  ~3 até o dia 19. Expandir até o hospital (+20/dia) ou melhorar o abrigo passa a importar.
- Os rebeldes não têm contágio nem atendimento (sem estoque, abstraído).

## ADR-016 — Oficina, Centro de pesquisa, Centro logístico e Fortificações

- **Mesmo sistema das instalações:** as quatro têm `FacilitySpec` (custo, manutenção,
  efeitos por nível) e usam obras e a tela de instalação existentes. Diferente do Quartel e
  do Abrigo, começam inexistentes: o comando `BuildFacility` paga o custo-base e cria a
  instalação no nível 0 em obras (24 h); pronta, fica no nível 1 e pode ser melhorada.
  Os painéis de bairro e de zona ganharam a seção "Construir".
- **Oficina:** equipa 3 soldados por dia por nível (as unidades menos equipadas primeiro),
  gastando 2 de materiais cada; sem materiais, para. Equipamento (0..1 por unidade) entra
  na eficácia: × (0,85 + 0,35·equipamento). Tropas iniciais começam com 30%; recrutas
  chegam sem e diluem a média; patrulhas e fusões levam o equipamento junto.
- **Centro de pesquisa:** 3 pontos/dia por nível, gastando 0,5 de medicamentos por ponto.
  Um projeto por vez (trocar perde o progresso): Vacina experimental (contágio −40%),
  Tratamento de campo (feridos salvos 35% → 55%), Munição de alto impacto (abates contra
  infectados +25%, só o jogador), Estudo das hordas (chance de horda −40%).
- **Centro logístico:** armazém +400 por nível (o maior nível entre os bairros do
  jogador) e racionamento de 5% do consumo da população por nível.
- **Fortificações:** instalação do bairro do núcleo da zona. Por nível: −20% de baixas
  dos defensores contra infectados, +1 na razão de ruptura (3× → 4×…), −15% de dano
  sofrido contra humanos. Manutenção de 1 de material por nível.
- **Janela mínima de 720 px de altura:** o painel de bairro com a seção Construir ocupa
  quase toda a altura livre; um teste garante que todos os botões cabem em 1280×720. Se
  os painéis crescerem mais, o próximo passo é rolagem no painel.

## Pendências conhecidas

- **Sem diplomacia, por decisão de projeto:** governo e rebeldes estão sempre em guerra.
- **Trajetos:** unidades e hordas andam em linha reta, sem seguir as ruas (A* sobre os
  tiles é o próximo passo, se a leitura do mapa pedir).
- **Fome:** a saída agora existe (expandir a zona em direção ao Jardim Residencial, que
  produz comida), mas o balanceamento dessa rota ainda não foi jogado de ponta a ponta.
- Ao automatizar a janela com `xdotool`, não use a busca por nome sozinha: se houver
  outra instância do jogo aberta, os eventos vão para ela. Liste as janelas antes de
  abrir o jogo e use só a nova (`--pid` não funciona: o GLFW não define `_NET_WM_PID`).
  Espere ~2 s depois de ativar a janela e dê um clique neutro (na barra superior) antes
  dos cliques que importam: o primeiro clique numa janela recém-ativada às vezes se perde.

- A captura com `import` no XWayland às vezes devolve um quadro antigo da janela.
  Para validar o visual, prefira `-screenshot` (lê o quadro direto do jogo).

---

# Migração para Godot 4 (a partir de 2026-11-09)

As decisões abaixo valem para o projeto Godot (`godot/`). **Confirmada** = aprovada pelo
responsável pelo projeto; **Proposta** = aguarda aprovação. A análise completa, as
alternativas e as questões de design (Q1–Q14) estão em `docs/migracao-godot.md`.

**2026-11-09:** o responsável aprovou **Q2–Q14** conforme proposto. Os pontos "Pendente"
das ADRs abaixo que dependiam dessas questões estão marcados como aprovados. **Q1**
(origem da produção da base) continua pendente.

## ADR-017 — Godot 4 + GDScript (Confirmada)

- **Decisão:** o jogo passa a ser desenvolvido em Godot 4.x (estável atual: 4.7) com
  GDScript de **tipagem estática**, em pixel art top-down com tiles de referência de
  32×32. O projeto fica em `godot/`, no mesmo repositório.
- **Substitui:** ADR-001 (Go + Ebitengine) e ADR-004 (câmera própria → `Camera2D`).
- **Mantém:** ADR-005 (validação por linha de comando e captura de tela).
- **Consequência:** o código Go é preservado, sem alterações, como referência executável
  e especificação (126 testes) até a migração ser validada. Não será movido para
  `legacy-go/` sem uma decisão própria.

## ADR-018 — Novo conceito: base fixa, mapa global de regiões e expedições (Confirmada)

- **Decisão:** o jogador administra uma **base fixa** que evolui por melhorias, explora
  um **mapa estratégico de regiões** e envia **expedições automáticas** que apresentam
  acontecimentos com decisões. O controle tático direto fica para o futuro.
- **Substitui:** o conceito de cidade simulada (ADR-003, 006, 010, 011, 012).
- **Mantém:** as decisões narrativas (governo autoritário azul, rebeldes vermelhos em
  conflito e atrás de recursos, origem da infecção desconhecida) e a hostilidade
  permanente de ADR-014.
- **Consequência:** perdem finalidade o território por tile, o gerador de cidade (que
  pode servir a mapas táticos no futuro), o mapa pintado na CPU e o movimento livre de
  unidades. As demais regras são reaproveitadas (mapeamento em `migracao-godot.md`, §7).

## ADR-019 — Definição × Estado × Regras × Apresentação (Proposta)

- **Definições** (`Resource`, `.tres`): imutáveis durante a partida, editadas no
  inspetor, referenciadas por **ID estável**.
- **Estado** (`RefCounted`): tudo que muda e se salva; `to_dict()`/`from_dict()` em cada
  classe. Um `GameState` **fino** agrega estados por domínio (Base, World, Expedition,
  Research, Log, RNG), em vez de um objeto único como o `sim.State` do Go.
- **Regras** (`RefCounted`): por domínio, testáveis sem cena.
- **Apresentação** (`Node`): só lê o estado, ouve sinais e envia comandos. Nenhum
  elemento da simulação é `Node`.
- **Substitui:** ADR-002 na forma; o princípio (regras independentes da apresentação) se
  mantém.

## ADR-020 — Instalações evolutivas da base (Proposta)

- **Uma instalação = um `FacilityState`** (nível, obra, condição) + uma
  `FacilityDefinition` com uma lista de níveis (`FacilityLevel`: custo, manutenção,
  horas de obra, efeitos e visual). Uma melhoria **nunca** cria uma instalação nova.
- **Números iniciais do Go** (ADR-008/016): custo `BaseCost × L`, manutenção
  `Upkeep × L`, obra `24 h × L`; capacidades, proteção, oficina, logística e pesquisa como
  em `balance.go` e `facilities_ext.go`.
- **Visual:** `FacilityView` em um ponto fixo da base; textura **ou** cena por nível;
  obras, danificada e em ruínas como **sobreposições** reutilizáveis.
- **Aprovado (Q4, Q6), texto original abaixo:** instalações que no Go começavam inexistentes passam a nível 0 inoperante
  ("restaurar")? (Q4) O que causa danos? (Q6)

## ADR-021 — Mundo como dados: regiões, locais e rotas (Proposta)

- **Regiões, tipos de local, locais e rotas são definições** (`WorldDefinition`), não
  cenas. O mapa global desenha polígonos, linhas e ícones a partir delas.
- **Rotas como grafo** com distância e perigo por trecho; caminho por Dijkstra; posição
  da expedição = trecho + progresso.
- **Controle territorial e infecção por região**, substituindo o território por tile
  (ADR-010) e a infestação por célula (ADR-011). O modelo de espalhamento e atração de
  ADR-013 (conservação do total) passa ao grafo de regiões vizinhas; os números serão
  recalibrados.
- **Regiões dormentes** guardam `last_updated_hour` desde já, para permitir atualização
  sob demanda quando a escala exigir.
- **Facções:** controle + influência por região; regras rebeldes de ADR-013/014 adaptadas
  à escala de região (pós-MVP).

## ADR-022 — Expedições, acontecimentos e resolução de encontros (Proposta)

- **`ExpeditionState`** com fases (preparando, ida, no destino, volta, retornou,
  fracassou, perdida), integrantes, suprimentos, rota, progresso, **RNG próprio**, log,
  acontecimento pendente e relatório.
- **Acontecimentos dirigidos por dados:** `EventDefinition` → `EventOption` →
  `EventOutcome` → `Effect` (subclasses tipadas de `Resource`). Decisões ficam pendentes
  no estado da expedição e são resolvidas pelo comando `ChooseEventOption`.
- **Resolução atrás de uma interface:** `EncounterResolver.resolve(EncounterSpec) →
  EncounterResult`. Hoje há o `AutoResolver`, que usa as fórmulas do Go (eficácia por
  treino e equipamento, combate em campo, combate entre humanos, atendimento médico).
  No futuro, um `TacticalResolver` pode abrir uma cena tática e devolver o mesmo
  resultado.
- **Soldados individuais** (`SoldierState`), Q2 **aprovada**: necessários para registrar
  integrantes e perdas, gerenciar soldados e permitir o tático. **Civis continuam
  agregados; não se cria `Person`.**

## ADR-023 — Tempo (Proposta; mantém ADR-009)

- O tick continua sendo de 1 h de jogo, com o `Clock` do Go (pausa; 2, 6 e 24 h/s;
  começa pausado; teto de 48 ticks por quadro).
- **Cadência:** base e expedições a cada hora; mundo (infecção, facções, hordas) uma vez
  por dia.
- **Determinismo:** ordem fixa dentro do tick; RNG semeado por domínio e por expedição,
  com estado salvo.
- **Aprovado (Q3):** decisões pausam o tempo automaticamente.

## ADR-024 — Comunicação entre sistemas (Proposta; mantém ADR-007/008)

- **Interface → simulação:** só por comandos (`validate` → `apply`). A UI usa `validate`
  para desabilitar botões e explicar o motivo.
- **Dentro do tick:** chamadas diretas em ordem fixa (sem sinais, por determinismo).
- **Simulação → apresentação:** sinais (`hour_passed`, `decision_required`,
  `expedition_finished`…).
- **Sem autoload:** o `GameSession` vive em `Main`; as telas (Base, Mapa global, Central
  de operações) são filhas e recebem a sessão por injeção. A troca de tela não troca a
  cena raiz.

## ADR-025 — Persistência em JSON versionado (Proposta)

- `GameState.to_dict()` → JSON em `user://saves/`, com `save_version` e migrações passo a
  passo.
- **Descartados:** `ResourceSaver` para o estado (acopla o save a caminhos e classes;
  `.tres` pode embutir scripts) e `store_var` (opaco, difícil de migrar).
- **Testes obrigatórios:** ida e volta por classe de estado; "salvar no meio" (N + M horas
  seguidas = N horas, salvar, carregar, M horas).
- O contrato de serialização existe **desde a Fase 1**; slots e salvamento automático
  ficam para o polimento.

## ADR-026 — Fase 0: ambiente, testes e pipeline do Tiled (Confirmada: Q12 e Q14)

- **Ambiente:** Godot 4.7.2 e Tiled 1.12.2 (pacotes do Manjaro).
- **Testes: gdUnit4 6.2.3** (Q12), com a versão fixada em `godot/addons/gdUnit4`.
  `godot/tools/run_tests.sh` importa os recursos e roda os testes sem janela; o código de
  saída é diferente de zero em caso de falha.
- **Tipagem estática obrigatória:** `untyped_declaration` é erro; os acessos inseguros
  eram avisos e passaram a erro na Fase 1 (ADR-027); os addons ficam fora das
  verificações.
- **Layout da base: Tiled + YATI 2.2.9** (Q14, decidido por spike). O exportador `tscn`
  do próprio Tiled foi **descartado**: gera o nó `TileMap` (obsoleto) e perde a camada de
  objetos. O YATI gera `TileMapLayer`, converte propriedades de tile com prefixo `data_`
  em *custom data*, instancia cenas a partir de objetos de classe `instance` (`res_path`)
  e reimporta ao salvar o `.tmx`.
- **Convenções:**
  - os mapas ficam dentro de `godot/maps/base/`;
  - cada slot de instalação é um objeto `instance` com as propriedades `res_path`
    (`FacilityView`) e `facility_id`;
  - a simulação não lê o mapa da base.
- **Alternativa se o YATI deixar de ser mantido:** as cenas já importadas continuam
  válidas, e a base passa a ser editada no editor de `TileMapLayer` do Godot.
- Detalhes e tabela comparativa: `docs/migracao-godot.md`, seção 14.

## ADR-027 — Fase 1: fundação e convenções de código (Confirmada pela execução da Fase 1)

- **Entregue:** `ResourceType`/`ResourceBag`, `GameClock` (porte de `sim/clock.go`),
  `SimRng`, `BalanceConfig`, `GameState`, `Simulation` (tick de 1 h com os sinais
  `hour_passed`/`day_passed`), `SaveService`, `GameSession`, cena principal com o painel
  de tempo e `CommandLineOptions`. São 45 testes. Detalhes em `docs/migracao-godot.md`,
  seção 15.
- **Acessos inseguros a `Variant` são erro**, não aviso. Motivo: o runner de testes
  esconde a saída da importação, e ao promover os avisos apareceram 30+ conversões
  inseguras que passavam despercebidas.
  - Padrão obrigatório para dados vindos de JSON ou dicionários: conferir o tipo com
    `is` e atribuir a uma variável tipada (`var n: float = valor`). A conversão de `int`
    para `float` é aceita.
  - Um teste (`tests/content/test_scripts_compile.gd`) compila todo script de `src/` e
    `scenes/`, para que um script que nenhum teste carrega também seja verificado.
- **Serialização:** cada classe de estado tem `to_dict()`/`from_dict()`.
  - `from_dict` valida tudo e devolve `null` com `push_error` se os dados forem
    inválidos.
  - Números do JSON chegam como `float` e são convertidos explicitamente.
  - Inteiros de 64 bits (o estado do RNG) são salvos como **texto**.
  - O envelope do save é `{save_version, state}`; versões futuras são recusadas.
- **`GameClock` é estado da sessão**, não da partida: não é salvo. Uma partida carregada
  começa pausada, como uma partida nova (comportamento do Go, ADR-009).
- **Organização dos testes:**
  - `tests/unit/` espelha `src/`;
  - `tests/integration/` cobre cenas e sessão;
  - `tests/content/` faz verificações do projeto (scripts e, no futuro, as definições
    `.tres`).

## ADR-028 — Fase 2a: base, instalações evolutivas e floats exatos no save (Confirmada pela execução)

- **Efeitos de instalação são lineares:** `FacilityEffect` = `base + per_level × nível`,
  e vale zero no nível 0. Todos os efeitos do Go têm essa forma (capacidades, bônus de
  treino, proteção, oficina, armazém, racionamento), então nada precisou ser inventado.
  Os IDs de efeito que as regras consultam ficam em `FacilityEffect.KNOWN_STATS`, e um
  teste de conteúdo recusa IDs desconhecidos.
- **Uma instalação = um `FacilityState`** (ADR-020 aplicada). Restaurar é melhorar a
  partir do nível 0, com custo `BaseCost` e 24 h, como o `BuildFacility` do Go (Q4). Não
  existe um comando separado de construção.
- **O visual por nível vem da definição** (`level_textures`, índice = nível). A
  `FacilityView` mostra a imagem do nível e uma barra durante a obra. A arte é
  provisória, gerada por `godot/tools/placeholder_art.py`.
- **Soldados individuais (Q2):** treino e equipamento por soldado, com as taxas do Go. Na
  fome, a quantidade de mortos é a do Go, e quais morrem é sorteado com o RNG da partida.
- **Produção da base = 0 até a Q1.** O saldo e a interface mostram a linha de produção
  zerada.
- **Floats do estado são gravados com os bits exatos** (`StateIO.encode_float`, texto
  `"bits:<int64>"`). Isso complementa a ADR-025.
  - Motivo, medido no Godot 4.7: imprimir um double em texto e lê-lo de volta muda o
    valor em 34% dos casos com JSON (mesmo com `full_precision`) e em 49% com
    `var_to_str`. Isso quebrava o teste "salvar no meio".
  - Na leitura, números comuns também são aceitos.
  - O `SaveService` também grava com `full_precision`.
- **Interface:** painéis e vistas se marcam como "sujos" no sinal `changed` e se
  atualizam uma vez por quadro, porque na velocidade 3 há até 48 ticks por quadro. Os
  botões de comando usam `GameSession.check` (o `validate` do comando) para habilitar e
  explicar o motivo.
- **Mapa da base:** 40×23 tiles (1280×736 px), editado no Tiled. Cada instalação é um
  objeto `instance` com `facility_id` (ADR-026), e um teste garante que o mapa e o
  cenário têm as mesmas instalações.

## ADR-029 — Q1: origem da produção da base, opção (d) (Confirmada em 2026-11-09)

- **Contexto:** no Go, toda a produção vinha do território (`economy.go`: `Yield` do
  bairro × fração controlada). Com a base fixa (ADR-018), essa fonte deixou de existir, e
  a base só consumia.
- **Decisão (d), combinação:**
  1. **Produção do posto:** 4 alimentos, 6 materiais, 8 combustível, 2 medicamentos e
     10 munição por dia (`ScenarioDefinition.base_production`). É a produção inicial da
     base do jogador no Go, medida numa cópia do projeto e arredondada. O déficit de
     comida (≈ −6/dia) continua de propósito.
  2. **Instalações produtoras:** efeito `production_<recurso>` por nível. A primeira é a
     **Horta** (nova; números aprovados): +3 alimentos/dia por nível, nível máximo 5,
     restaurar = 40 materiais + 10 combustível, manutenção de 0,5 combustível/dia por
     nível.
  3. **Expedições** como fonte principal (Fase 4).
  4. **Regiões controladas** rendem depois (Q11, pós-MVP).
- **Verificado:** em 30 dias sem ações, a comida acaba no dia 19 (no Go, ~dia 23, com
  território e infecção). Com a Horta no nível 2, não há fome.
- **Consequência:** outros números de produção (novas instalações, regiões) não têm
  origem no Go e precisam ser aprovados antes de entrar nos dados.

## ADR-030 — Fase 3: mapa global como dados (Confirmada pela execução)

- **Conteúdo:** `docs/proposta-mundo-fase3.md` (aprovado em 2026-11-09). É a cidade do Go
  como mapa estratégico: 6 regiões (os bairros), 9 locais, 11 rotas e infecção,
  infectados, sobreviventes e facções do cenário do Go. Os recursos dos locais são
  10 dias do rendimento do bairro, e o conhecimento inicial é só a base.
- **A duração da rota é derivada, não guardada:** distância em linha reta entre os
  locais ÷ `BalanceConfig.travel_speed` (2,5 tiles/h, `UnitSpeed` do Go), arredondada.
  Um teste confere as 11 durações contra a tabela aprovada.
- **O perigo da rota** é o maior nível de infecção (limiares do Go) das regiões que ela
  toca.
- **Visibilidade:** uma rota aparece quando uma das pontas foi descoberta, e a outra
  ponta aparece como "?". O caminho para planejar usa só rotas visíveis.
- **Revelação:** explorar um local o descobre e marca a região e as vizinhas como
  avistadas; com todos os locais descobertos, a região fica explorada.
  `WorldState.version` muda a cada revelação.
- **O mapa é desenhado a partir dos dados** (`WorldMapScreen._draw`), sem uma cena por
  região. Os marcadores de local são provisórios (cor e letra na definição do tipo).
- **Telas:** Base e Mapa global são filhas de `Main` e trocam por visibilidade e câmera
  (abas ou Tab), sem trocar a cena raiz (ADR-024). Cada tela tem seu painel, que fecha
  na troca.
- **Sem dupla contagem:** a população da base fica no `BaseState`; a região Base Militar
  tem 0 sobreviventes dispersos.

## ADR-031 — Fase 4a: expedições e acontecimentos como dados (Confirmada pela execução)

- **Conteúdo:** `docs/proposta-expedicoes-fase4.md` (aprovada em 2026-11-09).
- **Regras do Go reaproveitadas:**
  - eficácia;
  - combate de campo por hora (desgaste na viagem × 0,5 aprovado);
  - munição por abate;
  - eficácia sem munição;
  - combate humano simultâneo com recuo ao perder metade;
  - atendimento (35%, 2 medicamentos);
  - combustível por soldado-hora e metade da velocidade sem combustível;
  - sustento, fome e grupo mínimo de 5.

  Os números ficam no `BalanceConfig`, com a origem anotada.
- **Acontecimentos são `.tres` tipados** (Q8): `EventDefinition` → `EventOption` →
  `EventEffect`. São 14 subclasses de efeito, cada uma com `apply(ctx)` e `describe()`.
  Uma opção pode exigir suprimentos e pode "decidir a coleta". Se não decidir, com o
  objetivo Recolher, há coleta padrão de 6 h.
- **Uma expedição tem RNG próprio**, semeado pelo RNG da partida no envio. Assim,
  sorteios (acontecimento por trecho, mortes, achados) não dependem da ordem das outras
  expedições, e o save é exato.
- **Soldados mudam de dono:** saem de `BaseState.soldiers` para `ExpeditionState.members`
  e voltam na entrega. Na volta, `members` é esvaziado e os integrantes ficam por ID no
  relatório. Nenhum objeto de estado pode estar em dois lugares, porque o save os
  separaria.
- **Decisões pausam:** uma expedição com acontecimento pendente não avança (as outras
  sim). `Simulation.decision_required` faz a `GameSession` pausar o relógio (Q3).
- **Regras sem dependência da interface:** a formatação de quantidades
  (`ResourceBag.describe`) saiu da UI (`Fmt.cost` delega para ela).
- **Achado de balanceamento**, sem mudança: combates integrais de acontecimento são
  letais para grupos pequenos e novos. A 4b deve mostrar as baixas estimadas por opção.

## ADR-032 — Fase 4b-1: interface das expedições e baixas estimadas (Confirmada pela execução)

- **Entrega dividida:** 4b-1 (MVP jogável: planejamento pelo mapa, diálogo de decisão,
  marcadores, relatório simples) e 4b-2 (Central de Operações). Ver
  `docs/migracao-godot.md`, seção 20.
- **Baixas estimadas por opção (`OptionEstimate`)** aplicam a opção numa cópia da
  partida (`GameState.from_dict(to_dict())`), com as regras reais; chance pelo valor
  esperado; esperas com o desgaste da viagem. Uma só fonte de verdade: a estimativa não
  duplica fórmulas de combate.
- **Q3 reforçada na sessão:** com decisão pendente, `GameSession` recusa despausar.
- **Diálogos montados em código** (`ModalFrame`): a cena `.tscn` só tem a raiz com o
  script; o conteúdo é dinâmico (opções, soldados).
- **Telas só leem estado e enviam comandos existentes** (`LaunchExpeditionCommand`,
  `ChooseEventOptionCommand`, `RecallExpeditionCommand`); os motivos de recusa vêm de
  `validate`.


## ADR-033 — Remoção do código Go e projeto Godot na raiz (Confirmada em 2026-11-15)

- **O código Go/Ebitengine foi removido** (`cmd/`, `internal/`, `go.mod`, `go.sum`),
  porque todo o conteúdo de referência já foi portado ou registrado nestes documentos.
  Ele continua no histórico do git, no commit `7247017`. As citações a `internal/sim/*.go`
  nos comentários e nos documentos se referem a esse commit. Isso substitui a previsão de
  mover o Go para `legacy-go/` na Fase 6.
- **O projeto Godot saiu de `godot/` e foi para a raiz do repositório** (`project.godot`,
  `src/`, `scenes/`, `tests/`, `tools/`, etc.), com `docs/` ao lado. Os caminhos `res://`
  não mudam. Os comandos passam a ser `godot --path .` e `tools/run_tests.sh`. As menções
  a `godot/` nos ADRs e seções anteriores descrevem a estrutura da época.

## ADR-034 — Fase 4b-2: Central de Operações como tela de leitura (Confirmada em 2026-11-15)

- **Terceira tela, não janela:** a Central ocupa a tela abaixo da barra superior, como
  Base e Mapa global (seção 6). O tempo não pausa; as decisões continuam no
  `DecisionDialog`, por cima de qualquer tela (Q3).
- **Só lê e reaproveita:** as abas usam consultas existentes (`BaseQueries`,
  `ExpeditionQueries`, `ExpeditionText`) e o `RecallExpeditionCommand`. Não há número de
  balanceamento novo. O texto de situação da expedição saiu do painel do mapa para
  `ExpeditionText.status_lines`, uma só fonte para as duas telas.
- **Atualização preguiçosa:** a cada mudança de estado a Central só marca que precisa
  refazer, e refaz a aba visível uma vez por quadro (até 48 horas de jogo por quadro na
  velocidade máxima).
- **Quantidades acumuladas em inteiros:** `ResourceBag.describe_whole` ("<1" abaixo de
  1, parte inteira acima, como o estoque) para recolhido, entregue e carga; `describe`
  continua exato para custos e efeitos.

## ADR-035 — Tema da interface "militar tático" como tema do projeto (Confirmada em 2026-11-15)

- **Estilo escolhido pelo responsável:** verde-oliva escuro e cáqui, destaque âmbar,
  cantos retos e títulos em maiúsculas. Todas as cores ficam em `Palette`
  (`scenes/ui/theme/palette.gd`); nenhuma cena define cor própria.
- **Tema montado em código** (`UiTheme.build()`) e salvo em `assets/ui/theme.tres` por
  `tools/build_theme.gd`, usado como `gui/theme/custom`. Motivo: o HUD fica num
  `CanvasLayer`, e controles ali não herdam o tema da janela, só o do projeto. O teste
  `test_ui_theme` acusa o `.tres` desatualizado.
- **Variações em vez de cores soltas:** `TitleLabel`, `SectionLabel`, `AccentLabel`,
  `MutedLabel`, `BadLabel`, `ModalPanel` e `PrimaryButton` (uma ação principal por
  painel ou janela).
- Primeira etapa da repaginação visual (interface; depois paleta e prédios da base,
  mapa global e ambiente).

## ADR-036 — Base em pixel art isométrica (Confirmada em 2026-11-15)

- **Escolha do responsável**, depois de testar quatro estilos: isométrico 2:1 com clima
  apocalíptico (paleta apagada, acabamento texturizado). Substitui o estilo B (3/4
  frontal) na base. A arte continua gerada por código (`tools/iso_art.py`, determinístico).
- **Tiled continua sendo o editor do layout** (ADR-026): `base.tmx` isométrico, ladrilho
  64 × 32 (1 ladrilho = 32 unidades do mundo; tela = (x − y, (x + y)/2 − z)). Instalações
  e decoração ficam na mesma camada de objetos, que o YATI ordena por profundidade.
  Itens planos (heliponto, manchas) ficam numa camada abaixo.
- **FacilityView:** o objeto do Tiled marca o canto norte da área (5 × 3 ladrilhos). No
  `_ready`, o nó vai para o canto sul, para a ordenação; o clique usa o contorno do prédio
  (área no chão estendida para cima) e a seleção é o losango da área. As constantes
  (`FOOT`, `IMAGE_ORIGIN`) batem com `iso_art.py`.
- Decoração: o pé da imagem (centro de baixo) é o canto sul da área do item (alinhamento
  `bottom` no `.tsx`).

## ADR-037 — Fase 5: mundo vivo por região, calibrado por simulação (Confirmada em 2026-11-15)

- **Proposta aprovada** em `docs/proposta-mundo-vivo-fase5.md`: regras do Go
  (`dynamics.go`, `combat.go`, `hordes.go`, `rebels.go`, `warfare.go`,
  `facilities_ext.go`) aplicadas às 6 regiões. Números que dependiam da grade de células
  do Go viram parâmetros de escala no `BalanceConfig` (origem anotada) e são **calibrados
  por simulação** (`tools/sim_report.gd`) antes de fechar cada entrega.
- **Q6:** a ruptura da defesa faz instalações perderem nível (até a ruína, restaurável).
- **Q9:** derrota quando Quartel e Abrigo estão em ruína ao mesmo tempo, ou quando não há
  soldados nem sobreviventes.
- **Ordem:** 5a infecção dinâmica → 5b defesa, hordas e danos → 5c rebeldes → 5d pesquisa
  e fortificações.
- **5a:** `InfectionRules` no tick horário, depois da base e antes das expedições.
  `RegionState.infected` passou a fracionário (saves antigos com inteiro continuam
  válidos); acumuladores de contágio em `BaseState` e de sobreviventes em `RegionState`.

## ADR-038 — Cidade procedural como mapa global futuro (Proposta, adiada em 2026-11-16)

- **Contexto:** o mapa global é um diagrama (6 regiões retangulares, 9 locais, 11 rotas
  em linha reta) sobre uma imagem fixa gerada por `tools/iso_art.py`. Não comporta bairros
  irregulares, ruas como dados, prédios com estado nem destruição.
- **Direção aprovada pelo responsável:** cidade de escala média; urbanismo híbrido (centro
  planejado, residenciais irregulares, industriais organizados); geração procedural uma
  única vez no início da campanha; expedições estratégicas; cidade persistente, com
  exploração, destruição e alterações.
- **Arquitetura:** `CityGenerator` (puro, determinístico, aritmética inteira, semente) →
  `CityDefinition` (fixa na campanha, salva inteira no save com a versão do gerador) →
  `WorldBuilder` → o mesmo `WorldDefinition` de hoje (regiões = conjuntos de células,
  locais = prédios notáveis com os IDs atuais como âncoras, rotas = caminhos pelas vias).
  `CityState` em `GameState` (prédios alterados, névoa por célula). `CityMapScreen` com
  `TileMapLayer`, prédios com y-sort, névoa e o desenho atual de rotas e marcadores.
  As regras de infecção, facções, hordas, recursos e expedições continuam sobre o
  `WorldDefinition`.
- **Etapas futuras:** C0 proposta e números → C1 preparar o modelo (área, comprimento de
  rota, índices, `world_changed`; `sim_report` idêntico) → C2 gerador → C3 `CityState` e
  save v2 (migração de v1) → C4 tela → C5 integração (ruas, névoa, destruição) → C6
  tornar padrão e remover a imagem fixa.
- **Adiada:** a prioridade é a jogabilidade (seção 25 de `docs/migracao-godot.md`).
  Nenhum item é antecipado sem necessidade comprovada (gatilhos na seção 25).

## ADR-039 — J1: slots de salvamento sem mudar o formato (Confirmada em 2026-11-16)

- **Proposta aprovada** em `docs/proposta-salvamento-j1.md`: 5 slots manuais, 3
  automáticos em rodízio (diário à 00:00 e ao fechar a janela), 1 rápido (F5/F9); menu
  de pausa no Esc e botão Menu no HUD.
- **Formato:** continua `SAVE_VERSION = 1`. O resumo para a lista vai numa chave
  opcional `meta`, ignorada ao carregar; `report_seen` é opcional na expedição (ausente =
  visto). Nenhuma migração.
- **Separação:** `SaveService` cuida do formato e da gravação atômica; `SaveCatalog`
  cuida dos slots; `GameSession` decide quando salvar; a interface só chama a sessão.
- **Salvamento automático** desligado por padrão na sessão (testes e ferramentas) e
  ligado por Main fora do modo de captura.
- **Regra para o balanceamento (J3):** não remover IDs de conteúdo (instalações, locais,
  acontecimentos, pistas); um save carrega com os números atuais dos `.tres`.

## ADR-040 — J4: tela inicial como camada da cena principal (Confirmada em 2026-11-16)

- **Proposta aprovada** em `docs/proposta-fluxo-j4.md`.
- **Camada, não cena:** a `Main` continua sendo a cena inicial, cria a sessão e mostra a
  `TitleScreen` por cima (base escurecida). Sem troca de cena nem estado global para
  passar a escolha; telas, HUD e testes continuam iguais.
- **Fluxo:** Continuar carrega `SaveCatalog.latest()`; Nova partida usa semente
  aleatória; o menu de pausa (Menu principal, com salvamento automático) e a janela de
  derrota (Carregar, Menu principal) voltam à tela inicial.
- **Validação:** qualquer opção de linha de comando reconhecida, menos `--title`, pula a
  tela inicial e usa a semente padrão (2026) sem `--seed`. Os testes usam
  `Fixtures.main_scene()`, que desliga a tela inicial e a semente aleatória.
- **Ordem de missão** na abertura fica para o J5, junto com a orientação do governo.

## ADR-041 — J3b: balanceamento pela configuração B (Confirmada em 2026-11-16)

- **Método:** jogadores automáticos (`tools/balance/`) em 20 sementes; o responsável
  escolheu entre três configurações medidas (`docs/proposta-balanceamento-j3.md`, seção 9).
- **Metas (J3, B1–B3):** o jogador parado cai nos dias 25–35; o equilibrado sobrevive
  aos 40 dias com perdas; começo mais calmo.
- **Mudanças:** carência das hordas 3 → 10 dias e incursões a partir do dia 14 (começo
  calmo); Oficina 2 → 1 material por equipamento, Horta +3 → +5, recrutamento 5 → 2 de
  munição e posto 6/8 → 8/6 de materiais/combustível (economia); hordas maiores (pico
  1,5 → 2,5) e rebeldes que atacam também base forte (proporção 1,5 → 0,5, fração 0,4 →
  0,6, recrutamento 1 → 2/dia) (pressão). Origem de cada número anotada no código.
- **Sem regras novas.** Os problemas que pedem regra (construir sempre seguro,
  expedições sem risco e de pouco retorno, pesquisa tardia) ficam para propostas próprias.
