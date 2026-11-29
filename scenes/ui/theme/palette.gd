class_name Palette
extends RefCounted
## Cores da interface, estilo "militar tático": verde-oliva
## escuro e cáqui, com âmbar de destaque. Toda cor de interface sai daqui.

## Fundo atrás das telas.
const BG_DEEP := Color("12160f")
## Painéis (opacos).
const PANEL := Color("1f2519")
## Superfícies elevadas: botões, campos, cabeçalhos de tabela.
const RAISED := Color("29311f")
const RAISED_HOVER := Color("343e27")
const BORDER := Color("4a5a3a")
const BORDER_DIM := Color("333d29")
## Bevel das molduras de metal (luz em cima e à esquerda, contorno escuro).
const EDGE_LIGHT := Color("56683f")
const EDGE_DARK := Color("0b0d09")
## Barra do topo.
const BAR := Color("1d2219")

const TEXT := Color("d8d4c0")
const TEXT_BRIGHT := Color("f2eed9")
const MUTED := Color("9a9a82")
const DISABLED := Color("6b6b5a")

## Destaque: seleção, aba ativa, títulos de seção, subtítulos.
const AMBER := Color("e0a030")
const AMBER_DIM := Color("7a5a1e")
## Texto escuro sobre âmbar.
const ON_AMBER := Color("1a1608")

const GOOD := Color("8fc46a")
const BAD := Color("e0583c")
const WARN := Color("e8c050")
## Elos dos heróis (ADR-060): Bronze, Prata, Ouro, Diamante, Lendário.
const HERO_TIERS: Array[Color] = [Color("c08050"), Color("c4c8cc"), Color("e8c050"), Color("7fd0e6"), Color("e8763a")]
