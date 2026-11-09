# Decisões de arquitetura

Registro curto das decisões que moldam o projeto. Cada entrada diz o que foi
decidido, por quê e o que fica para depois.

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
