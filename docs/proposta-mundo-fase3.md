# AFTERMATH — Proposta do mundo da Fase 3 (para aprovação)

Data: 2026-11-09 · Situação: **APROVADA em 2026-11-09**, com uma mudança: o
conhecimento inicial é **"só a base"** (seção 6). Ainda não foi implementada; vira dados
na Fase 3.

| Escolha (seção 7) | Decisão |
|---|---|
| 1. Mundo | **Cidade do Go** (6 regiões = 6 bairros) |
| 2. Recursos dos locais | **10 dias** do rendimento do bairro no Go |
| 3. Posições novas | aprovadas |
| 4. Conhecimento inicial | **Só a base** (diferente da proposta original; ver seção 6) |
| 5. Nomes novos | aprovados (provisórios; os IDs internos são estáveis) |

Princípio: reaproveitar a cidade que já existe no projeto Go, que tem nomes, geografia,
infecção, população, rendimento e facções definidos e testados. Cada linha diz de onde
vem o valor. Os poucos números **novos** estão marcados com 🆕 e listados na seção 7.

Fonte: cópia do projeto Go, cenário padrão (semente 2026), lida sem alterar o original.

---

## 1. Escala do mapa

O mapa global é a **cidade do Go vista de cima, como mapa estratégico**: 6 regiões (os
bairros do Go), sem ruas nem prédios.
- Coordenadas em **tiles do Go** (cidade de 128 × 96).
- Tempo de viagem = distância em linha reta ÷ **2,5 tiles/h**, a velocidade das unidades
  no Go (`UnitSpeed`, balance.go), arredondado para horas inteiras.

```
          x=0            42 45            85 88           128
     y=0  ┌───────────────┐ ┌───────────────┐ ┌───────────────┐
          │   DISTRITO    │ │    CENTRO     │ │    JARDIM     │
          │  INDUSTRIAL   │ │   COMERCIAL   │ │  RESIDENCIAL  │
          │   Moderada    │ │     Alta      │ │   Moderada    │
     y=47 └───────────────┘ └───────────────┘ └───────────────┘
     y=50 ┌───────────────┐ ┌───────────────┐ ┌───────────────┐
          │     BASE      │ │   COMPLEXO    │ │   PERIFERIA   │
          │    MILITAR    │ │  HOSPITALAR   │ │      SUL      │
          │ ★ Posto Avanç.│ │    Crítica    │ │ ✖ Reduto Reb. │
     y=96 └───────────────┘ └───────────────┘ └───────────────┘
```
As avenidas do Go (x≈42–45, x≈85–88, y≈47–50) separam as regiões.

---

## 2. Regiões (6, dentro da Q13)

| Região | Limites (tiles) | Infecção inicial (Go) | Nível | Infectados (Go) | Sobreviventes (Go) | Facção (Go) | Vizinhas (Go) |
|---|---|---|---|---|---|---|---|
| **Base Militar** | 0,50 · 42×46 | 0,16 | Moderada | 1.252 | 180 (população da base) | **Governo** | Industrial, Hospitalar |
| **Distrito Industrial** | 0,0 · 42×47 | 0,31 | Moderada | 2.433 | 260 | sem controle | Comercial, Militar |
| **Centro Comercial** | 45,0 · 40×47 | 0,68 | Alta | 5.108 | 120 | sem controle | Industrial, Residencial, Hospitalar |
| **Complexo Hospitalar** | 45,50 · 40×46 | 0,90 | Crítica | 6.604 | 60 | sem controle | Comercial, Militar, Periferia |
| **Jardim Residencial** | 88,0 · 40×47 | 0,39 | Moderada | 2.959 | 900 | sem controle | Comercial, Periferia |
| **Periferia Sul** | 88,50 · 40×46 | 0,19 | Moderada | 1.387 | 640 | **Rebeldes** (40 soldados: guarnição de 25 + patrulha de 15, treino 0,2) | Residencial, Hospitalar |

- **Nível:** os limiares do Go (`InfectionLevel`): Baixa < 0,15 ≤ Moderada < 0,4 ≤ Alta
  < 0,7 ≤ Crítica. Os valores são os **derivados** da contagem real de infectados no
  início da partida do Go.
- **Infectados e sobreviventes** ficam no estado da região. Na Fase 3 são só exibidos
  (ameaça fixa); na Fase 4 alimentam os encontros e a "descoberta de sobreviventes"; na
  Fase 5, a dinâmica de infecção.
- **Facções:** o governo controla a Base Militar e os rebeldes a Periferia Sul, como no
  cenário do Go. As outras regiões não têm controle (terra infestada, ADR-010).

---

## 3. Tipos de local (8)

Os 7 tipos da lista do conceito, mais o reduto rebelde (zona do Go):

| Tipo | Ícone (provisório) | Recursos típicos | Uso |
|---|---|---|---|
| Base militar | estrela | — | a base do jogador |
| Posto de combustível | bomba | combustível | recolher |
| Distrito industrial | engrenagem | materiais, combustível | recolher |
| Supermercado | carrinho | alimentos | recolher |
| Hospital abandonado | cruz | medicamentos | recolher; pistas sobre a infecção (Q10) |
| Instalação de pesquisa | frasco | medicamentos | recolher; pistas sobre a infecção (Q10) |
| Acampamento de sobreviventes | barraca | alimentos, sobreviventes | sobreviventes para a base |
| Reduto rebelde | punho | — | facção hostil; não é destino de coleta no MVP |

---

## 4. Locais (9, dentro da Q13)

| Local | Região | Tipo | Posição (tiles) | Origem da posição |
|---|---|---|---|---|
| **Posto Avançado** (base do jogador) | Base Militar | Base militar | 20,69 | QG do Go (nome da zona do Go) |
| Posto de combustível da avenida | Base Militar | Posto de combustível | 30,55 | 🆕 junto à avenida |
| Complexo fabril | Distrito Industrial | Distrito industrial | 21,23 | centro do bairro (Go) |
| Supermercado central | Centro Comercial | Supermercado | 65,23 | centro do bairro (Go) |
| **Hospital central** | Complexo Hospitalar | Hospital abandonado | 62,68 | marco "hospital central" do Go |
| Instalação de pesquisa | Complexo Hospitalar | Instalação de pesquisa | 72,80 | 🆕 ao lado do hospital |
| Supermercado do bairro | Jardim Residencial | Supermercado | 100,35 | 🆕 dentro do bairro |
| Acampamento de sobreviventes | Jardim Residencial | Acampamento | 108,23 | centro do bairro (Go) |
| **Reduto Rebelde** | Periferia Sul | Reduto rebelde | 108,73 | núcleo da zona rebelde (Go) |

### Recursos de cada local (estoque finito, que se esgota)
Regra proposta 🆕: **cada região guarda 10 dias do rendimento diário do bairro no Go**,
distribuídos entre os seus locais de coleta. A Base Militar já rende para o posto (Q1),
então só o posto de combustível tira dela, e só o combustível.

| Local | Alimentos | Materiais | Combustível | Medicamentos | Munição | Conta |
|---|---|---|---|---|---|---|
| Posto de combustível da avenida | — | — | 240 | — | — | combustível do Militar (24) × 10 |
| Complexo fabril | 20 | 200 | 140 | — | 40 | Industrial [2 20 14 0 4] × 10 |
| Supermercado central | 120 | 120 | 60 | 60 | 20 | Comercial [12 12 6 6 2] × 10 |
| Hospital central | 20 | 40 | 20 | 140 | — | Hospitalar [2 4 2 20 0] × 10, menos o da pesquisa |
| Instalação de pesquisa | — | — | — | 60 | — | parte dos medicamentos do Hospitalar |
| Supermercado do bairro | 120 | — | — | 20 | — | parte do Residencial [16 6 2 4 0] × 10 |
| Acampamento de sobreviventes | 40 | 60 | 20 | 20 | — | resto do Residencial |
| Reduto Rebelde | (140) | (100) | (40) | (20) | (40) | Periferia × 10 = **estoque inicial dos rebeldes** (Q7, pós-MVP) |

Comparação para dar escala: o armazém da base é de 500 por recurso, e o estoque inicial
é 120/150/60/30/80. A capacidade de carga de uma expedição (Fase 4) vai limitar quanto
volta por viagem.

---

## 5. Rotas (grafo; 11 trechos)

Só ligam locais de regiões vizinhas no Go (nada atravessa na diagonal) ou da mesma
região. As horas são distância ÷ 2,5 tiles/h. O **perigo** de um trecho é o maior nível
de infecção das regiões que ele toca (regra derivada, sem número novo).

| Trecho | Distância (tiles) | Horas | Perigo |
|---|---|---|---|
| Posto Avançado — Posto de combustível | 17,2 | 7 | Moderada |
| Posto Avançado — Complexo fabril | 46,0 | 18 | Moderada |
| Posto Avançado — Hospital central | 42,0 | 17 | Crítica |
| Posto de combustível — Complexo fabril | 33,2 | 13 | Moderada |
| Hospital central — Instalação de pesquisa | 15,6 | 6 | Crítica |
| Complexo fabril — Supermercado central | 44,0 | 18 | Alta |
| Hospital central — Supermercado central | 45,1 | 18 | Crítica |
| Supermercado central — Supermercado do bairro | 36,9 | 15 | Alta |
| Supermercado do bairro — Acampamento | 14,4 | 6 | Moderada |
| Acampamento — Reduto Rebelde | 50,0 | 20 | Moderada |
| Instalação de pesquisa — Reduto Rebelde | 36,7 | 15 | Crítica |

**Ida mais curta a partir do Posto Avançado (Dijkstra):**

| Destino | Horas | Caminho |
|---|---|---|
| Posto de combustível | 7 | direto |
| Hospital central | 17 | direto (rota crítica) |
| Complexo fabril | 18 | direto |
| Instalação de pesquisa | 23 | via Hospital |
| Supermercado central | 35 | via Hospital (36 via Fábrica, rota mais segura) |
| Supermercado do bairro | 50 | via Supermercado central |
| Acampamento | 56 | via Supermercado do bairro |
| Reduto Rebelde | 38 | via Hospital e Pesquisa |

Escala de tempo: na velocidade 3 (24 h de jogo por segundo), a ida até o hospital leva
menos de 1 segundo real; uma expedição longa (ida e volta ao acampamento, cerca de
5 dias) leva cerca de 5 segundos.

---

## 6. Conhecimento inicial (o que o jogador já vê): **aprovado "só a base"**

| Situação | Regiões e locais |
|---|---|
| **Explorada** (tudo visível) | Base Militar: Posto Avançado e Posto de combustível da avenida |
| **Desconhecida** | as outras 5 regiões e todos os seus locais, **inclusive o Reduto Rebelde** |

As rotas que saem dos locais conhecidos aparecem (até o primeiro local desconhecido), para
que o jogador tenha para onde mandar a primeira expedição.

*Proposta original (não escolhida):* regiões vizinhas avistadas e o Reduto visível.

- Explorar um local revela o local e as rotas que saem dele.
- Chegar numa região a torna avistada, e as vizinhas também.

(As regras de descoberta são implementadas na Fase 3; as expedições que as disparam,
na Fase 4.)

---

## 7. Números e escolhas novos (sem origem no Go): precisam de aprovação

1. **Usar a cidade do Go como mundo** (6 regiões = 6 bairros). Alternativa: um mundo
   maior, com várias cidades ou áreas rurais, que seria geografia nova, sem dados do Go.
2. **Recursos dos locais = 10 dias do rendimento do bairro no Go.** Alternativas: 5 ou
   20 dias.
3. **Três posições novas:** posto de combustível (30,55), instalação de pesquisa
   (72,80) e supermercado do bairro (100,35).
4. **Conhecimento inicial** (seção 6).
5. **Nomes novos:** "Posto de combustível da avenida", "Complexo fabril", "Supermercado
   central", "Instalação de pesquisa", "Supermercado do bairro", "Acampamento de
   sobreviventes". Os nomes de regiões, "Posto Avançado", "Hospital central" e "Reduto
   Rebelde" vêm do Go.

Todo o resto (regiões, infecção, infectados, sobreviventes, facções, vizinhança,
velocidade, perigo das rotas) vem do Go.

---

## 8. O que a Fase 3 entrega com isto

- **Dados:** `data/world/world.tres`, com regiões, tipos de local, locais e rotas.
- **Estado:** `WorldState` com `RegionState` (conhecimento, infectados, sobreviventes,
  controle) e `LocationState` (descoberto, recursos restantes), serializáveis.
- **Regras:** caminho mais curto (Dijkstra) e perigo de rota; revelação por exploração.
  Elas ficam prontas para as expedições da Fase 4.
- **Tela:** `WorldMapScreen` (regiões coloridas por controle, nível de infecção, rotas,
  ícones, áreas desconhecidas e painel da região ou do local) e a troca entre as telas
  Base e Mapa global.
- **Testes:** conteúdo (IDs, referências, grafo conexo), caminhos, revelação,
  serialização e as telas.
