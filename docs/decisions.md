# AFTERMATH — Decisões

Uma linha por decisão. O texto completo das ADRs antigas, do plano e das propostas está no
histórico do git (commit 4fcda80). As ADR-001 a 016 são da versão em Go (commit 7247017).

- ADR-017 — Godot 4 + GDScript (Confirmada)
- ADR-018 — Novo conceito: base fixa, mapa global de regiões e expedições (Confirmada)
- ADR-019 — Definição × Estado × Regras × Apresentação (Proposta)
- ADR-020 — Instalações evolutivas da base (Proposta)
- ADR-021 — Mundo como dados: regiões, locais e rotas (Proposta)
- ADR-022 — Expedições, acontecimentos e resolução de encontros (Proposta)
- ADR-023 — Tempo (Proposta; mantém ADR-009)
- ADR-024 — Comunicação entre sistemas (Proposta; mantém ADR-007/008)
- ADR-025 — Persistência em JSON versionado (Proposta)
- ADR-026 — Fase 0: ambiente, testes e pipeline do Tiled (Confirmada: Q12 e Q14)
- ADR-027 — Fase 1: fundação e convenções de código (Confirmada pela execução da Fase 1)
- ADR-028 — Fase 2a: base, instalações evolutivas e floats exatos no save (Confirmada pela execução)
- ADR-029 — Q1: origem da produção da base, opção (d)
- ADR-030 — Fase 3: mapa global como dados (Confirmada pela execução)
- ADR-031 — Fase 4a: expedições e acontecimentos como dados (Confirmada pela execução)
- ADR-032 — Fase 4b-1: interface das expedições e baixas estimadas (Confirmada pela execução)
- ADR-033 — Remoção do código Go e projeto Godot na raiz
- ADR-034 — Fase 4b-2: Central de Operações como tela de leitura
- ADR-035 — Tema da interface "militar tático" como tema do projeto
- ADR-036 — Base em pixel art isométrica
- ADR-037 — Fase 5: mundo vivo por região, calibrado por simulação
- ADR-038 — Cidade procedural como mapa global futuro (Proposta, adiada em 2026-11-16)
- ADR-039 — J1: slots de salvamento sem mudar o formato
- ADR-040 — J4: tela inicial como camada da cena principal
- ADR-041 — J3b: balanceamento pela configuração B
- ADR-042 — Ameaças visíveis: rebeldes inativos até o contato (avistar a região ou dia 30), 5 dias até a 1ª incursão e 8 de descanso; hordas só de regiões conhecidas, uma por vez, 4 dias se reunindo com contador, 6 dias de intervalo, desistem após 24 h; expedição "Combater horda" (2026-11-22)
- ADR-043 — Moradores (H1) só na apresentação: rotina pela hora do dia e pelo estado, caminhos pelas duas ruas, abrigo no ataque; nada salvo, sem efeito na economia; combate visível também só na apresentação (2026-11-22)
- ADR-044 — Ordem de desenho da base: a imagem de cada instalação entra no y-sort em fatias de 32 px, cada uma acima da linha da frente da área na sua coluna; portas só nas faces da frente (leste/sul); decoração do mapa não cobre os pontos onde os moradores param (2026-11-24)
- ADR-045 — Relógio mais lento que o Go: 0,2 / 0,6 / 2,4 h de jogo por segundo (dia de 120 s, 40 s e 10 s) (2026-11-24)
- ADR-046 — Hordas também atacam os rebeldes: alvo = o mais perto da origem pelas rotas (base ou região rebelde, só com rebeldes ativos; empate fica com a base); a luta usa as fórmulas da defesa da base com a eficácia rebelde; o excedente mata sobreviventes, que viram infectados (2026-11-24)
- ADR-047 — J2: vitória "Zona segura" = 4 de 6 regiões com infecção Baixa (sempre com a da base) por 7 dias seguidos; meta nos dados do mundo (cada cidade traz a sua); depois da vitória a partida continua (2026-11-24)
- ADR-048 — J5: introdução guiada por mensagens de rádio do Comando Central, 9 passos que avançam com a ação do jogador (destaque no alvo, pode pular), termina apresentando a meta Zona segura; só em nova partida; passo salvo como campo opcional (2026-11-24)
- ADR-049 — Cidade procedural (retoma o ADR-038): cidade inteira gerada pela semente da partida, com zoom detalhado; kit de peças desenhado antes em Python (`tools/city_art.py` → `assets/city/`: pisos 64×32 que se encaixam, ruas por máscara de vizinhos, prédios por estilo de região com ruínas, marcos por tipo de local, carros e objetos) e cidade montada no jogo em GDScript; `world.tres` fica como cidade fixa dos testes e dos saves antigos (2026-11-24)
- ADR-050 — Gerador da cidade (etapa 2): 128×96 pisos (escala do Go), 6 regiões com os tipos de hoje, quarteirões de 5–8 pisos e avenidas de 2 pisos a cada 3–4 quarteirões; regiões = superquarteirões entre avenidas, crescendo a partir de sementes espalhadas (contíguas, fronteiras nas avenidas); marcos viram sítios com entrada na rua; mistura de estilos por região; só dados em `src/world_gen/`, desenho em `CityView` (2026-11-24)
- ADR-051 — Mundo jogável da cidade (etapa 3): o mundo fixo é o molde (IDs, nomes, nível de infecção, facções e estoques); infectados e sobreviventes escalam pela área; locais nos sítios dos marcos (secundários perto do primeiro da região); rotas = árvore mínima + ligações curtas até o número do molde, com caminho pelas ruas e duração pela distância em linha reta; regras usam a área real da região e a pressão perto da base usa a densidade (referência: distrito militar do Go, 1932 tiles); o save guarda `city_seed` e a sessão regenera a cidade; ainda atrás de `--city N` até a nova tela do mapa (2026-11-24)
- ADR-052 — Mapa global da cidade (etapa 4): a WorldMapScreen ganha o modo cidade (CityView atrás das marcações, projeção de 64×32 por piso, marcações em tamanho constante na tela pelo inverso do zoom, regiões de formato livre com névoa/tinta por retângulos e bordas pelas divisas dos pisos, clique pelo piso, rotas e marcadores pelo caminho das ruas, foco ao selecionar de outra tela); "Nova partida" gera uma cidade de semente aleatória; mundo fixo segue nos testes, capturas sem --city e saves antigos (2026-11-24)
