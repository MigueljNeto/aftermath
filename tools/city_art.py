#!/usr/bin/env python3
"""Kit de peças da cidade procedural (mapa global, etapa 1).

Gera as peças que o gerador da cidade (GDScript) monta em tempo de jogo:
  - pisos isométricos 64 x 32 (grama, terra, calçada, estacionamento, entulho, plantação)
    com variações que encaixam entre si: o ruído é periódico no piso e os pontos da
    borda são iguais em todas as variações (só o miolo muda);
  - rua de um piso de largura, uma peça por combinação de vizinhos (máscara de 4 bits):
    meio-fio onde o vizinho não é rua, faixa central nas retas e curvas, faixa de
    pedestres dentro dos cruzamentos.

Uso: python3 -I tools/city_art.py . [pasta para prévias]
Saída: assets/city/ground.png (atlas) e assets/city/kit.json (índice das peças).
"""
import json
import math
import os
import random
import sys

from PIL import Image

TW, TH = 64, 32          # piso na tela
UNIT = 32                # unidades do mundo por piso (como em iso_art.py)

P = {
    "grass": (86, 92, 52), "grass_dry": (118, 108, 64), "grass_dk": (58, 64, 38), "blade": (132, 130, 74),
    "dirt": (104, 82, 58), "dirt_dk": (78, 60, 44), "pebble": (128, 120, 108), "pebble_dk": (74, 68, 62),
    "walk": (128, 124, 116), "joint": (86, 82, 76), "stain": (100, 96, 86),
    "asph": (52, 52, 54), "asph_hi": (66, 66, 68), "crack": (32, 32, 34), "dash": (176, 146, 58),
    "curb": (150, 146, 136), "curb_dk": (92, 88, 82), "paint": (172, 168, 156),
    "rubble": (88, 84, 78), "rubble_dk": (62, 58, 54), "rubble_hi": (112, 106, 98), "char": (40, 36, 34),
    "crop": (96, 100, 54), "furrow": (70, 58, 42),
}
BAYER = ((0, 2), (3, 1))
# vizinhos: bit → (dx, dy) em pisos do mundo
SIDES = ((1, (-1, 0)), (2, (1, 0)), (4, (0, -1)), (8, (0, 1)))


# ------------------------------------------------------------------ utilidades

def h(*a):
    x = 0x811C9DC5
    for v in a:
        x = ((x ^ (int(v) & 0xFFFFFFFF)) * 0x01000193) & 0xFFFFFFFF
    x ^= x >> 15
    x = (x * 0x2C1B3C6D) & 0xFFFFFFFF
    x ^= x >> 12
    return x / 0xFFFFFFFF


def sh(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c[:3])


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def pnoise(gx, gy, s, seed):
    """Ruído de valor periódico no piso (gx, gy em 0..UNIT; s divide UNIT). Os pontos da
    grade na borda do piso não dependem da variação: variações diferentes se encaixam."""
    n = UNIT // s

    def lat(i, j):
        i, j = i % n, j % n
        if i == 0 or j == 0:
            return h(i, j, s, 99)
        return h(i, j, s, seed)
    xi, yi = math.floor(gx / s), math.floor(gy / s)
    fx, fy = gx / s - xi, gy / s - yi
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b, c, d = lat(xi, yi), lat(xi + 1, yi), lat(xi, yi + 1), lat(xi + 1, yi + 1)
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def ramp(cols, t, sx, sy):
    """Quantiza t em len(cols) tons com pontilhado 2 x 2 na grade da tela."""
    d = (BAYER[sy % 2][sx % 2] + 0.5) / 4 - 0.5
    return cols[max(0, min(len(cols) - 1, int(t * len(cols) + d)))]


def _blob(u, v, cx, cy, r):
    return math.hypot(u - cx, v - cy) < r


# ------------------------------------------------------------------ pisos

def shade_grass(u, v, sx, sy, seed):
    gx, gy = u * UNIT, v * UNIT
    n = pnoise(gx, gy, 8, seed) * 0.65 + pnoise(gx, gy, 4, seed + 1) * 0.35
    dry = pnoise(gx, gy, 16, seed + 2)
    greens = [P["grass_dk"], mix(P["grass_dk"], P["grass"], 0.5), P["grass"], mix(P["grass"], P["grass_dry"], 0.5)]
    drys = [mix(P["grass_dk"], P["grass_dry"], 0.4), mix(P["grass"], P["grass_dry"], 0.6), P["grass_dry"], sh(P["grass_dry"], 1.1)]
    c = ramp(drys if dry > 0.58 else greens, n, sx, sy)
    if pnoise(gx, gy, 8, seed + 3) > 0.74:
        c = ramp([P["dirt_dk"], mix(P["dirt_dk"], P["dirt"], 0.5)], pnoise(gx, gy, 2, seed), sx, sy)
    for i in range(3):  # tufos longe da borda
        cx, cy = 0.2 + 0.6 * h(seed, i, 1), 0.2 + 0.6 * h(seed, i, 2)
        du, dv = (u - cx) * UNIT, (v - cy) * UNIT
        px, py = du - dv, (du + dv) / 2
        if -1 <= py <= 0 and abs(px) <= 2.5:
            return sh(P["grass_dk"], 0.8)
        for bx, top in ((-2, -3), (0, -4), (2, -3)):
            lean = 0 if bx == 0 else (0.25 if bx > 0 else -0.25)
            if abs(px - bx - py * lean) < 0.6 and top <= py < -1:
                return P["blade"] if py < top + 2 else sh(P["blade"], 0.8)
    return c


def shade_dirt(u, v, sx, sy, seed, rubble=False):
    gx, gy = u * UNIT, v * UNIT
    n = pnoise(gx, gy, 8, seed) * 0.5 + pnoise(gx, gy, 2, seed + 1) * 0.5
    c = ramp([P["dirt_dk"], mix(P["dirt_dk"], P["dirt"], 0.5), P["dirt"], sh(P["dirt"], 1.08)], n, sx, sy)
    stones = 9 if rubble else 4
    for i in range(stones):
        cx, cy = 0.12 + 0.76 * h(seed, i, 3), 0.12 + 0.76 * h(seed, i, 4)
        r = 0.035 + h(seed, i, 5) * (0.07 if rubble else 0.05)
        d = math.hypot(u - cx, v - cy)
        if d < r:
            col = (P["rubble_hi"], P["rubble"], P["char"])[i % 3] if rubble else P["pebble"]
            return col if (u - cx) + (v - cy) < 0 else sh(col, 0.65)
        if d < r + 0.03 and (u - cx) + (v - cy) > 0:
            return sh(c, 0.75)
    if rubble and h(int(gx * 2), int(gy * 2), seed) > 0.9:
        return (P["rubble"], P["rubble_dk"], P["rubble_hi"])[int(h(int(gx), int(gy), 7) * 3)]
    return c


def shade_walk(u, v, sx, sy, seed):
    gx, gy = u * UNIT, v * UNIT
    pu, pv = (u * 2) % 1, (v * 2) % 1
    if pu < 0.05 or pv < 0.05:
        return P["joint"]
    c = ramp([sh(P["walk"], 0.9), P["walk"], sh(P["walk"], 1.06)], pnoise(gx, gy, 4, seed), sx, sy)
    if pu < 0.1 or pv < 0.1:
        c = sh(c, 1.08)
    if pnoise(gx, gy, 8, seed + 5) > 0.72:
        c = mix(c, P["stain"], 0.6)
    if h(seed, 7) > 0.4:  # rachadura
        a = h(seed, 8) * math.pi
        cu, cv = 0.25 + 0.5 * h(seed, 9), 0.25 + 0.5 * h(seed, 10)
        if abs((u - cu) * math.sin(a) - (v - cv) * math.cos(a)) < 0.012 and \
                abs((u - cu) * math.cos(a) + (v - cv) * math.sin(a)) < 0.18:
            return P["joint"]
    return c


def asphalt(u, v, sx, sy, seed):
    gx, gy = u * UNIT, v * UNIT
    n = pnoise(gx, gy, 4, seed) * 0.6 + pnoise(gx, gy, 16, seed + 1) * 0.4
    c = ramp([sh(P["asph"], 0.9), P["asph"], mix(P["asph"], P["asph_hi"], 0.5), P["asph_hi"]], n, sx, sy)
    for i in range(2):  # rachaduras
        if h(seed, i, 12) > 0.45:
            a = h(seed, i, 13) * math.pi
            cu, cv = 0.2 + 0.6 * h(seed, i, 14), 0.2 + 0.6 * h(seed, i, 15)
            wob = math.sin((u + v) * 25 + i) * 0.015
            if abs((u - cu) * math.sin(a) - (v - cv) * math.cos(a) + wob) < 0.014 and \
                    abs((u - cu) * math.cos(a) + (v - cv) * math.sin(a)) < 0.28:
                return P["crack"]
    return c


def shade_lot(u, v, sx, sy, seed):
    """Estacionamento: asfalto com vagas pintadas ao longo de x."""
    c = asphalt(u, v, sx, sy, seed)
    if (abs(v - 0.06) < 0.025 or abs(v - 0.94) < 0.025) and h(int(u * 40), seed) > 0.2:
        return P["paint"]
    if (u * 3) % 1 < 0.06 and (v < 0.35 or v > 0.65) and h(int(v * 40), seed) > 0.25:
        return P["paint"]
    return c


def shade_field(u, v, sx, sy, seed):
    """Plantação abandonada: sulcos ao longo de x com mato."""
    gx, gy = u * UNIT, v * UNIT
    if (v * 8) % 1 < 0.35:
        return ramp([sh(P["furrow"], 0.85), P["furrow"]], pnoise(gx, gy, 4, seed), sx, sy)
    c = ramp([sh(P["crop"], 0.8), P["crop"], mix(P["crop"], P["grass_dry"], 0.6)], pnoise(gx, gy, 4, seed + 1), sx, sy)
    return c


SW = 0.2  # largura da calçada embutida na peça de rua (fração do piso)


def walk_strip(u, v, sx, sy, seed):
    """Calçada estreita: placas de 1/4 de piso."""
    gx, gy = u * UNIT, v * UNIT
    if (u * 4) % 1 < 0.08 or (v * 4) % 1 < 0.08:
        return P["joint"]
    c = ramp([sh(P["walk"], 0.9), P["walk"], sh(P["walk"], 1.06)], pnoise(gx, gy, 4, seed), sx, sy)
    return mix(c, P["stain"], 0.5) if pnoise(gx, gy, 8, seed + 5) > 0.74 else c


def shade_road(u, v, sx, sy, seed, mask):
    """Rua de um piso com calçada embutida: nos lados sem rua há calçada, meio-fio e
    sarjeta; nos cantos entre dois lados com rua, um canto de calçada (a cidade é uma
    grade: na diagonal de um cruzamento sempre há quarteirão)."""
    dist = {}
    for bit, (dx, dy) in SIDES:
        dist[bit] = (u if dx < 0 else 1 - u) if dx else (v if dy < 0 else 1 - v)
    closed = [dist[b] for b, _ in SIDES if not mask & b]
    # cantos: pares de lados (x, y) ambos com rua
    for bx in (1, 2):
        for by in (4, 8):
            if mask & bx and mask & by:
                closed.append(max(dist[bx], dist[by]))
    d = min(closed) if closed else 9.0
    if d < SW:
        return walk_strip(u, v, sx, sy, seed)
    if d < SW + 0.035:
        return sh(P["curb"], 1.12)
    if d < SW + 0.06:
        return P["curb_dk"]
    c = asphalt(u, v, sx, sy, seed)
    if d < SW + 0.1:
        return sh(c, 0.78)
    deg = bin(mask).count("1")
    if deg >= 3:
        for bit, (dx, dy) in SIDES:  # faixa de pedestres na entrada de cada rua
            if not mask & bit:
                continue
            along = v if dx else u
            if SW + 0.03 < dist[bit] < SW + 0.17 and SW + 0.08 < along < 1 - SW - 0.08 and (along * 9) % 1 < 0.5 \
                    and h(int(u * 50), int(v * 50), seed) > 0.12:
                return P["paint"]
        return c
    for bit, (dx, dy) in SIDES:  # faixa central até cada lado com rua
        if not mask & bit:
            continue
        along = dist[bit]
        if dx and abs(v - 0.5) < 0.03 and along <= 0.53 and (along * 4) % 1 < 0.55:
            return P["dash"] if h(int(u * 60), int(v * 60), seed) > 0.2 else c
        if dy and abs(u - 0.5) < 0.03 and along <= 0.53 and (along * 4) % 1 < 0.55:
            return P["dash"] if h(int(u * 60), int(v * 60), seed) > 0.2 else c
    return c


def shade_avenue(u, v, sx, sy, seed, axis, median, outer_open, crossing):
    """Meia avenida (2 pisos por avenida, canteiro no meio). axis: 'x' ou 'y' (direção
    da avenida); median: -1/+1 (lado do canteiro no eixo perpendicular); outer_open: uma
    rua chega pelo lado de fora (sem calçada); crossing: a rua atravessa (canteiro aberto)."""
    perp, along = (v, u) if axis == "x" else (u, v)
    to_median = (1 - perp) if median > 0 else perp
    to_outer = perp if median > 0 else (1 - perp)
    if not outer_open:
        if to_outer < SW:
            return walk_strip(u, v, sx, sy, seed)
        if to_outer < SW + 0.035:
            return sh(P["curb"], 1.12)
        if to_outer < SW + 0.06:
            return P["curb_dk"]
    if not crossing:
        if to_median < 0.06:
            return shade_grass(u, v, sx, sy, seed + 3) if h(int(along * 12), seed) > 0.2 else P["dirt_dk"]
        if to_median < 0.09:
            return sh(P["curb"], 1.05)
        if to_median < 0.11:
            return P["curb_dk"]
    c = asphalt(u, v, sx, sy, seed)
    if not outer_open and to_outer < SW + 0.1:
        return sh(c, 0.78)
    lane = (SW + 0.1 + (1 - 0.11)) / 2 if not outer_open else 0.5
    if abs(to_outer - lane) < 0.022 and (along * 4) % 1 < 0.5 and h(int(u * 60), int(v * 60), seed) > 0.2:
        return P["paint"]
    if crossing:  # faixa de pedestres atravessando a avenida, junto das bordas da rua
        if (along < 0.16 or along > 0.84) and (to_outer * 9) % 1 < 0.5 and h(int(u * 50), int(v * 50), seed) > 0.12:
            return P["paint"]
    return c


def shade_avenue_cross(u, v, sx, sy, seed, qx, qy):
    """Um dos 4 pisos do cruzamento de duas avenidas (qx, qy = canto no bloco 2 x 2)."""
    du = u if qx == 0 else 1 - u     # distância ao lado de fora em x
    dv = v if qy == 0 else 1 - v
    if du < SW and dv < SW:
        return walk_strip(u, v, sx, sy, seed)
    if du < SW + 0.035 and dv < SW + 0.035:
        return sh(P["curb"], 1.12)
    c = asphalt(u, v, sx, sy, seed)
    if (SW + 0.03 < du < SW + 0.17 and dv > SW + 0.06 and (v * 9) % 1 < 0.5) or \
            (SW + 0.03 < dv < SW + 0.17 and du > SW + 0.06 and (u * 9) % 1 < 0.5):
        if h(int(u * 50), int(v * 50), seed) > 0.12:
            return P["paint"]
    return c


GROUND_SHADERS = {
    "grass": shade_grass, "dirt": shade_dirt, "walk": shade_walk, "lot": shade_lot, "field": shade_field,
    "rubble": lambda u, v, sx, sy, seed: shade_dirt(u, v, sx, sy, seed, rubble=True),
}
VARIANTS = {"grass": 4, "dirt": 3, "walk": 3, "lot": 2, "field": 2, "rubble": 3}


def render_tile(fn):
    """Piso 64 x 32: fn(u, v, sx, sy) → cor, para cada pixel dentro do losango."""
    img = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
    px = img.load()
    for sy in range(TH):
        for sx in range(TW):
            X, Y = (sx + 0.5 - TW / 2) / (TW / 2), (sy + 0.5) / (TH / 2)
            u, v = (Y + X) / 2, (Y - X) / 2
            if 0 <= u < 1 and 0 <= v < 1:
                px[sx, sy] = (*fn(u, v, sx, sy), 255)
    return img


def ground_tiles():
    """{nome: imagem}: <tipo>_<n> e road_<máscara 0..15>."""
    out = {}
    for kind, n in VARIANTS.items():
        for i in range(n):
            seed = 1000 + i * 17 + len(kind)
            out["%s_%d" % (kind, i)] = render_tile(lambda u, v, sx, sy, f=GROUND_SHADERS[kind], s=seed: f(u, v, sx, sy, s))
    for mask in range(16):
        out["road_%d" % mask] = render_tile(lambda u, v, sx, sy, m=mask: shade_road(u, v, sx, sy, 500 + m, m))
    for axis in ("x", "y"):
        for median in (-1, 1):
            for outer in (0, 1):
                for cross in (0, 1):
                    name = "ave_%s_%s_%d_%d" % (axis, "p" if median > 0 else "n", outer, cross)
                    out[name] = render_tile(lambda u, v, sx, sy, a=axis, m=median, o=outer, c=cross:
                                            shade_avenue(u, v, sx, sy, 700 + m + 3 * o + 7 * c, a, m, o, c))
    for qx in (0, 1):
        for qy in (0, 1):
            out["avex_%d%d" % (qx, qy)] = render_tile(lambda u, v, sx, sy, a=qx, b=qy: shade_avenue_cross(u, v, sx, sy, 800, a, b))
    return out


def atlas(tiles, cols=8):
    names = list(tiles)
    rows = (len(names) + cols - 1) // cols
    img = Image.new("RGBA", (cols * TW, rows * TH), (0, 0, 0, 0))
    index = {}
    for i, name in enumerate(names):
        x, y = (i % cols), (i // cols)
        img.alpha_composite(tiles[name], (x * TW, y * TH))
        index[name] = [x, y]
    return img, index


# ------------------------------------------------------------------ prédios e objetos (peças de iso_art.py)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import iso_art as A  # noqa: E402
from iso_art import C, LIGHT, box, flat, shade  # noqa: E402

FLOOR = 14  # altura de um andar (unidades do mundo)
WALLS = {
    "residential": [(150, 138, 112), (132, 120, 100), (120, 112, 104), (156, 146, 128)],
    "commercial": [(124, 118, 106), (110, 112, 112), (140, 130, 112), (98, 104, 110)],
    "industrial": [(110, 104, 92), (96, 100, 96), (118, 110, 96)],
    "hospital": [(176, 172, 160), (168, 166, 158)],
    "military": [C["khaki"], (112, 112, 86)],
    "outskirts": [(132, 112, 84), (120, 104, 80), (110, 96, 78)],
}
ROOFS = [(120, 66, 52), (96, 70, 56), (82, 84, 84), (70, 60, 50), (104, 106, 100)]


def canvas(fw, fd, height):
    """Tela de uma peça de fw x fd pisos: o canto sul da área fica no centro de baixo."""
    return A.item_canvas(fw * UNIT, fd * UNIT, height, margin=6)


def walls(kind, color, rng, h):
    def make(light, amount):
        if kind == "brick":
            fn = A.bricks(color, light, rng)
        elif kind == "metal":
            fn = A.metal_wall(color, light)
        else:
            fn = A.concrete(color, light, rng, 18)
        return A.weathered(fn, rng, h, amount)
    return make(LIGHT["left"], 1.3), make(LIGHT["right"], 0.9)


def window(s, x, y, z, side, style, w=7, hh=9):
    """Janela na fachada da frente (side 'front', plano y) ou direita ('right', plano x)."""
    if style == "dark":
        o, u = ((x, y + 0.6, z), (1, 0, 0)) if side == "front" else ((x + 0.6, y, z), (0, 1, 0))
        s.face(o, u, (0, 0, 1), w, hh, lambda a, b: C["outline"] if a < 1 or a > w - 1 or b < 1 or b > hh - 1 else C["char"])
    elif side == "front":
        A.front_window(s, x, y, z, w, hh, style)
    else:
        A.side_window(s, x, y, z, w, hh, "boarded" if style == "boarded" else "glass")


def facade_windows(s, x, y, w, d, floors, rng, styles=("glass", "glass", "boarded", "bars", "dark"), skip_door=True):
    for f in range(floors):
        z = 5 + f * FLOOR
        for wx in range(int(x) + 5, int(x + w) - 8, 12):
            if skip_door and f == 0 and abs(wx + 3 - (x + w / 2)) < 9:
                continue
            window(s, wx, y + d, z, "front", rng.choice(styles))
        for wy in range(int(y) + 5, int(y + d) - 8, 12):
            window(s, x + w, wy, z, "right", rng.choice(styles))


def block_building(s, x, y, w, d, floors, wall, rng, kind="concrete", roof=(96, 92, 84), door=True, tank=False):
    h = floors * FLOOR + 2
    left, right = walls(kind, wall, rng, h)
    box(s, x, y, 0, w, d, h, None, left, right)
    A.parapet_roof(s, x, y, h, w, d, roof, rng)
    facade_windows(s, x, y, w, d, floors, rng)
    if door:
        A.front_door(s, x + w / 2 - 6, y + d, 12, 12, C["steel"])
    if tank:
        A.water_tank(s, x + w - 20, y + 6, h)
    return h


def house(s, x, y, w, d, wall, roof, rng, burnt=False):
    h = 20
    kind = "brick" if wall == C["brick"] else "concrete"
    left, right = walls(kind, wall, rng, h)
    box(s, x, y, 0, w, d, h, None, left, right)
    rc = C["char"] if burnt else roof
    A.gable(s, x, y, h, w, d, 14, A.corrugated(rc, LIGHT["left"] * 1.05, rng, 0.2),
            A.corrugated(rc, 1.0, rng, 0.2), (A.bricks if kind == "brick" else A.concrete)(wall, LIGHT["right"], rng))
    window(s, x + 6, y + d, 6, "front", rng.choice(("boarded", "glass", "dark")))
    A.front_door(s, x + w - 14, y + d, 9, 13, C["wood"])
    window(s, x + w, y + d / 2 - 3, 6, "right", rng.choice(("boarded", "glass")))


def ruin(s, x, y, w, d, wall, rng, hmax=40):
    """Prédio desabado: piso falhado, paredes quebradas, lajes caídas, escombros e vergalhões."""
    s.face((x, y, 0.2), (1, 0, 0), (0, 1, 0), w, d,
           lambda a, b: shade((78, 72, 64), 0.85 if rng.random() < 0.2 else 1.0)
           if h(int(a / 4), int(b / 4), 5) > 0.35 else None, bias=-5)

    def broken(n, lo, hi):
        hh, out = (lo + hi) / 2, []
        for _ in range(n):
            hh = max(lo, min(hi, hh + rng.choice((-4, -2, -1, 0, 1, 2, 4))))
            out.append(hh)
        return out
    for i, hh in enumerate(broken(int(w), 4, hmax)):
        box(s, x + i, y, 0, 1, 3, hh, flat(wall, 1.1), A.concrete(wall, LIGHT["left"], rng, 18), None)
    for i, hh in enumerate(broken(int(d), 3, hmax * 0.75)):
        box(s, x, y + i, 0, 3, 1, hh, flat(wall, 1.1), None, A.concrete(wall, LIGHT["right"], rng, 18))
    for i, hh in enumerate(broken(int(w), 0, hmax * 0.3)):
        if w * 0.3 < i < w * 0.6 or hh <= 1:
            continue
        box(s, x + i, y + d - 3, 0, 1, 3, hh, flat(wall, 1.1), A.concrete(wall, LIGHT["left"], rng, 18), None)

    def slab(o, u, v, nu, nv):
        edge = [rng.uniform(0.6, 1.0) * nv for _ in range(int(nu) + 1)]
        s.face(o, u, v, nu, nv, lambda a, b: None if b > edge[int(a)] else
               (C["outline"] if a < 1 or b < 1 or b > edge[int(a)] - 1 else shade((104, 100, 92), 0.95 if int(a) % 8 else 0.8)),
               bias=10)
    slab((x + w * 0.15, y + 6, min(26, hmax * 0.6)), (1, 0, 0.1), (0, 0.8, -0.55), w * 0.3, d * 0.4)
    for _ in range(3):
        A.rubble_pile(s, x + rng.uniform(0.25, 0.8) * w, y + rng.uniform(0.3, 0.8) * d, min(w, d) * rng.uniform(0.12, 0.2), rng)
    for _ in range(int(w * d / 400)):
        bx, by, ang = rng.uniform(x + 8, x + w - 8), rng.uniform(y + 8, y + d - 8), rng.uniform(-1, 1)
        for t in range(10):
            s.dot(bx + t * 0.4 * math.cos(ang), by + t * 0.4 * math.sin(ang), 5 + t, shade(C["rust"], 0.8), 40)
    A.debris(s, x - 4, y + d - 10, x + w + 4, y + d + 6, rng, int(w * 2))


def cylinder(s, cx, cy, z, r, hh, color, bands=True, sides=12):
    """Tanque: prisma de 12 lados com faixas e tampa."""
    for i in range(sides):
        a0, a1 = i / sides * math.tau, (i + 1) / sides * math.tau
        nx, ny = math.cos((a0 + a1) / 2), math.sin((a0 + a1) / 2)
        if nx + ny <= 0:
            continue  # lado de trás
        p0 = (cx + r * math.cos(a0), cy + r * math.sin(a0))
        dx, dy = r * (math.cos(a1) - math.cos(a0)), r * (math.sin(a1) - math.sin(a0))
        ln = math.hypot(dx, dy)
        light = 0.55 + 0.45 * max(0.0, ny * 0.85 + nx * 0.35)
        s.face((p0[0], p0[1], z), (dx / ln, dy / ln, 0), (0, 0, 1), ln + 0.5, hh,
               lambda a, b, l=light: shade(color, l * (0.75 if bands and int(b) % 8 == 7 else 1.0)))
    s.face((cx - r, cy - r, z + hh), (1, 0, 0), (0, 1, 0), 2 * r, 2 * r,
           lambda a, b: (shade(color, 1.1 if (a - r) + (b - r) < 0 else 0.98)
                         if math.hypot(a - r, b - r) < r * 0.97 else None))


def roof_cross(s, cx, cy, z):
    s.face((cx - 6, cy - 2, z + 0.3), (1, 0, 0), (0, 1, 0), 12, 4, flat(C["red"]), bias=1)
    s.face((cx - 2, cy - 6, z + 0.3), (1, 0, 0), (0, 1, 0), 4, 12, flat(C["red"]), bias=1)


def sign(s, x, y, z, w, color, text_color=(220, 210, 170)):
    """Letreiro na fachada da frente: faixa colorida com 'letras' em blocos."""
    s.face((x, y + 1.2, z), (1, 0, 0), (0, 0, 1), w, 6,
           lambda a, b: C["outline"] if a < 1 or a > w - 1 or b < 0.6 or b > 5.4 else
           (text_color if 2 <= b < 4 and int(a) % 4 != 3 and 3 < a < w - 3 and h(int(a / 4), 3) > 0.25 else color),
           bias=2)


def hangar(s, x, y, w, d, color, rng):
    r = d / 2
    for i in range(int(d)):
        t = (i + 0.5 - r) / r
        hh = max(2, r * math.sqrt(max(0, 1 - t * t)) * 0.9)
        box(s, x, y + i, 0, w, 1, hh, A.corrugated(color, 1.05 - 0.25 * t, rng, 0.15),
            A.corrugated(color, LIGHT["left"], rng, 0.15) if i == int(d) - 1 else None,
            lambda a, b, hh=hh: shade(color, LIGHT["right"] * 0.9) if b < hh - 1 else shade(color, 0.6))
    A.roller_door(s, x + w * 0.3, y + d - 0.5, w * 0.4, min(16, r * 0.8), 0.2)


# ---- peças por estilo: cada função devolve a tela (fw, fd em pisos)

def p_house(rng, fw=1, fd=1, ruined=False, burnt=False, v=0):
    s = canvas(fw, fd, 44)
    W, D = fw * UNIT, fd * UNIT
    wall = rng.choice(WALLS["residential"] + [C["brick"]])
    if ruined:
        ruin(s, 3, 3, W - 6, D - 6, wall, rng, 22)
    else:
        house(s, 4, 5, W - 9, D - 10, wall, rng.choice(ROOFS), rng, burnt)
        if rng.random() < 0.5:
            A.weeds(s, 0, D - 4, W, D, rng, 6)
    return s


def p_apartment(rng, fw=2, fd=2, floors=3, ruined=False, v=0):
    s = canvas(fw, fd, floors * FLOOR + 40)
    W, D = fw * UNIT, fd * UNIT
    wall = rng.choice(WALLS["residential"] + WALLS["commercial"])
    if ruined:
        ruin(s, 4, 4, W - 8, D - 8, wall, rng, floors * 10)
    else:
        block_building(s, 5, 5, W - 10, D - 12, floors, wall, rng, tank=rng.random() < 0.6)
    return s


def p_tower(rng, fw=2, fd=2, floors=6, ruined=False, v=0):
    s = canvas(fw, fd, floors * FLOOR + 50)
    W, D = fw * UNIT, fd * UNIT
    wall = WALLS["commercial"][v % 4]
    if ruined:
        ruin(s, 4, 4, W - 8, D - 8, wall, rng, 60)
        return s
    hgt = block_building(s, 6, 6, W - 12, D - 14, floors, wall, rng, roof=(92, 94, 96))
    A.antenna(s, 14, 14, hgt, 26)
    if rng.random() < 0.5:  # marcas de incêndio
        z0 = rng.randint(2, floors - 1) * FLOOR
        s.face((W * 0.3, D - 7.3, z0), (1, 0, 0), (0, 0, 1), 16, 22, lambda a, b: C["char"] if h(int(a), int(b), z0) < 0.55 - b / 50 else None)
    return s


def p_shops(rng, fw=2, fd=1, ruined=False, v=0):
    s = canvas(fw, fd, 40)
    W, D = fw * UNIT, fd * UNIT
    wall = rng.choice(WALLS["commercial"])
    if ruined:
        ruin(s, 3, 3, W - 6, D - 6, wall, rng, 20)
        return s
    hh = 22
    left, right = walls("concrete", wall, rng, hh)
    box(s, 4, 4, 0, W - 8, D - 9, hh, None, left, right)
    A.parapet_roof(s, 4, 4, hh, W - 8, D - 9, (96, 92, 84), rng)
    for i, x in enumerate(range(8, W - 18, 20)):
        A.roller_door(s, x, D - 5, 14, 12, rng.choice((0.0, 0.3, 0.7)))
        sign(s, x - 1, D - 6, 14, 16, rng.choice(((120, 52, 44), (60, 80, 110), (90, 110, 60))))
    return s


def p_warehouse(rng, fw=3, fd=2, ruined=False, v=0):
    s = canvas(fw, fd, 50)
    W, D = fw * UNIT, fd * UNIT
    wall = WALLS["industrial"][v % 3]
    if ruined:
        ruin(s, 4, 4, W - 8, D - 8, wall, rng, 26)
        return s
    hh = 24
    left, right = walls("metal", wall, rng, hh)
    box(s, 5, 5, 0, W - 10, D - 12, hh, None, left, right)
    roof = ((96, 98, 96), (120, 74, 50), (74, 84, 70))[v % 3]
    A.gable(s, 5, 5, hh, W - 10, D - 12, 10, A.corrugated(roof, LIGHT["left"] * 1.05, rng, 0.5),
            A.corrugated(roof, 1.0, rng, 0.5), A.metal_wall(wall, LIGHT["right"]))
    A.roller_door(s, 14, D - 7, 22, 16, rng.choice((0.0, 0.5)))
    A.roller_door(s, 44, D - 7, 22, 16, rng.choice((0.0, 0.8)))
    for _ in range(rng.randint(1, 3)):
        A.barrel(s, rng.uniform(W - 24, W - 10), rng.uniform(D - 4, D - 1), rng.choice((C["rust"], C["olive"])))
    return s


def p_factory(rng, fw=2, fd=2, ruined=False, v=0):
    s = canvas(fw, fd, 90)
    W, D = fw * UNIT, fd * UNIT
    wall = rng.choice(WALLS["industrial"])
    if ruined:
        ruin(s, 4, 4, W - 8, D - 8, wall, rng, 34)
        A.chimney(s, 14, 12, 0, 40)
        return s
    hh = 30
    left, right = walls("brick" if rng.random() < 0.5 else "concrete", C["brick"] if rng.random() < 0.5 else wall, rng, hh)
    box(s, 5, 14, 0, W - 10, D - 21, hh, None, left, right)
    A.parapet_roof(s, 5, 14, hh, W - 10, D - 21, (88, 86, 80), rng)
    for x in range(10, W - 12, 12):  # janelas altas de fábrica
        window(s, x, D - 7, 10, "front", rng.choice(("glass", "dark", "dark")), 8, 14)
    A.chimney(s, 10, 6, 0, 64)
    A.chimney(s, 22, 6, 0, 52)
    return s


def p_tanks(rng, fw=1, fd=1, ruined=False, v=0):
    s = canvas(fw, fd, 50)
    col = rng.choice(((140, 140, 132), (120, 124, 118), (150, 120, 90)))
    cylinder(s, 12, 12, 0, 8, 30, col)
    if not ruined:
        cylinder(s, 22, 23, 0, 6, 22, col)
    else:
        A.rubble_pile(s, 22, 22, 6, rng)
    return s


def p_hospital_block(rng, fw=2, fd=2, ruined=False, v=0):
    s = canvas(fw, fd, 80)
    W, D = fw * UNIT, fd * UNIT
    wall = rng.choice(WALLS["hospital"])
    if ruined:
        ruin(s, 4, 4, W - 8, D - 8, wall, rng, 40)
        return s
    hgt = block_building(s, 5, 5, W - 10, D - 12, 4, wall, rng, roof=(190, 186, 176))
    roof_cross(s, W / 2, (D - 7) / 2 + 2, hgt)
    s.face((W / 2 - 9, D - 7 + 1.2, 18), (1, 0, 0), (0, 0, 1), 18, 6,
           lambda a, b: C["red"] if abs(a - 9) < 1.5 or abs(b - 3) < 1.2 and abs(a - 9) < 4 else (200, 196, 186), bias=2)
    return s


def p_clinic(rng, fw=2, fd=1, ruined=False, v=0):
    s = canvas(fw, fd, 50)
    W, D = fw * UNIT, fd * UNIT
    wall = rng.choice(WALLS["hospital"])
    if ruined:
        ruin(s, 3, 3, W - 6, D - 6, wall, rng, 24)
        return s
    hgt = block_building(s, 4, 4, W - 8, D - 9, 2, wall, rng, roof=(180, 176, 166))
    roof_cross(s, W / 2, (D - 5) / 2 + 2, hgt)
    return s


def p_barracks(rng, fw=2, fd=1, ruined=False, v=0):
    s = canvas(fw, fd, 40)
    W, D = fw * UNIT, fd * UNIT
    if ruined:
        ruin(s, 3, 3, W - 6, D - 6, C["khaki"], rng, 18)
        return s
    hh = 14
    left, right = walls("concrete", C["khaki"], rng, hh)
    box(s, 4, 6, 0, W - 8, D - 12, hh, None, left, right)
    A.gable(s, 4, 6, hh, W - 8, D - 12, 8, A.corrugated(C["olive"], LIGHT["left"] * 1.05, rng, 0.1),
            A.corrugated(C["olive"], 1.0, rng, 0.1), A.concrete(C["khaki"], LIGHT["right"], rng))
    for x in range(10, W - 12, 12):
        window(s, x, D - 6, 4, "front", "glass", 6, 6)
    A.sandbags(s, 6, D - 4, 3)
    return s


def p_hangar(rng, fw=2, fd=2, ruined=False, v=0):
    s = canvas(fw, fd, 50)
    W, D = fw * UNIT, fd * UNIT
    if ruined:
        ruin(s, 4, 4, W - 8, D - 8, C["olive_dk"], rng, 22)
        return s
    hangar(s, 5, 6, W - 10, D - 12, C["olive"], rng)
    return s


def p_bunker(rng, fw=1, fd=1, ruined=False, v=0):
    s = canvas(fw, fd, 30)
    box(s, 5, 6, 0, 22, 18, 10, flat((110, 108, 96), 1.0), A.concrete((110, 108, 96), LIGHT["left"], rng, 18),
        A.concrete((110, 108, 96), LIGHT["right"], rng, 18))
    s.face((10, 24.6, 4), (1, 0, 0), (0, 0, 1), 12, 3, lambda a, b: C["outline"])
    A.sandbags(s, 2, 26, 4)
    if ruined:
        A.rubble_pile(s, 16, 14, 8, rng)
    return s


def p_farmhouse(rng, fw=1, fd=1, ruined=False, v=0):
    s = canvas(fw, fd, 44)
    wall = rng.choice(WALLS["outskirts"])
    if ruined:
        ruin(s, 3, 3, 26, 26, wall, rng, 18)
    else:
        house(s, 4, 5, 23, 22, wall, rng.choice(ROOFS), rng)
    return s


def p_shack(rng, fw=1, fd=1, ruined=False, v=0):
    s = canvas(fw, fd, 34)
    cols = [(110, 104, 92), C["rust"], (96, 100, 96), (120, 74, 50)]

    def patch(light):
        return lambda a, b: shade(cols[int(h(int(a / 6), int(b / 6), 3) * 4)], light * (1.12 if int(a) % 4 == 0 else 1))
    box(s, 6, 8, 0, 20, 16, 12, None, patch(LIGHT["left"]), patch(LIGHT["right"]))
    s.face((5, 7, 13), (1, 0, 0), (0, 1, -0.15), 22, 19, patch(1.05))
    if ruined:
        A.rubble_pile(s, 16, 16, 6, rng)
    return s


def p_tents(rng, fw=1, fd=1, ruined=False, v=0):
    s = canvas(fw, fd, 30)
    cloth = (C["canvas"], C["cloth3"], (110, 100, 70))[v % 3]
    A.gable(s, 4, 7, 0, 24, 17, 13, lambda a, b: shade(cloth, LIGHT["left"] * (0.9 if int(a) % 8 == 0 else 1)),
            flat(cloth, 1.0),
            lambda a, b: shade(cloth, 0.4) if 2 < b < 10 and abs(a - 8.5) < 3 else shade(cloth, LIGHT["right"]), eave=0)
    if ruined:
        A.debris(s, 2, 2, 30, 30, rng, 40)
    return s


# ---- marcos (um por tipo de local do jogo)

def m_military_base(rng):
    """Posto avançado do jogador: barracões, tendas, sacos de areia e bandeira (3 x 3)."""
    s = canvas(3, 3, 70)
    for i, y in enumerate((8, 34)):
        left, right = walls("concrete", C["khaki"], rng, 14)
        box(s, 8, y, 0, 52, 18, 14, None, left, right)
        A.gable(s, 8, y, 14, 52, 18, 9, A.corrugated(C["olive"], LIGHT["left"] * 1.05, rng, 0.1),
                A.corrugated(C["olive"], 1.0, rng, 0.1), A.concrete(C["khaki"], LIGHT["right"], rng))
    A.camo_net(s, 64, 10, 14, 24, 24, rng)
    for (x, y) in ((66, 12), (68, 30)):
        box(s, x, y, 0, 2, 2, 14, None, flat(C["wood"], 0.7), flat(C["wood"], 0.5))
    for x, y in ((12, 64), (40, 70)):
        A.gable(s, x, y, 0, 20, 14, 11, flat(C["canvas"], LIGHT["left"]), flat(C["canvas"], 1.0), flat(C["canvas"], LIGHT["right"]), eave=0)
    A.sandbags(s, 62, 80, 3)
    A.sandbags(s, 80, 60, 3, along="y")
    A.flag(s, 76, 46)
    return s


def m_fuel_station(rng):
    s = canvas(2, 2, 50)
    # loja de conveniência
    left, right = walls("concrete", (150, 146, 136), rng, 16)
    box(s, 6, 6, 0, 26, 18, 16, None, left, right)
    A.parapet_roof(s, 6, 6, 16, 26, 18, (110, 50, 40), rng)
    window(s, 10, 24, 4, "front", "dark", 10, 8)
    # cobertura das bombas
    for (x, y) in ((40, 30), (56, 30), (40, 48), (56, 48)):
        box(s, x, y, 0, 2, 2, 20, None, flat((170, 166, 156), 0.8), flat((170, 166, 156), 0.6))
    box(s, 36, 26, 20, 26, 26, 3, flat((190, 186, 176), 1.0), lambda a, b: C["red"] if b > 1 else (150, 40, 32),
        lambda a, b: (150, 40, 32))
    for (x, y) in ((46, 37), (46, 50)):
        box(s, x, y, 0, 4, 3, 8, flat(C["red"], 1.1), flat((200, 196, 186), LIGHT["left"]), flat((200, 196, 186), LIGHT["right"]))
    return s


def m_industrial_district(rng):
    s = canvas(3, 3, 100)
    left, right = walls("brick", C["brick"], rng, 32)
    box(s, 8, 24, 0, 70, 40, 32, None, left, right)
    A.gable(s, 8, 24, 32, 70, 40, 12, A.corrugated((96, 98, 96), LIGHT["left"] * 1.05, rng, 0.5),
            A.corrugated((96, 98, 96), 1.0, rng, 0.5), A.bricks(C["brick"], LIGHT["right"], rng))
    for x in range(14, 72, 12):
        window(s, x, 64, 12, "front", rng.choice(("glass", "dark")), 8, 14)
    A.chimney(s, 12, 8, 0, 74)
    A.chimney(s, 26, 8, 0, 62)
    cylinder(s, 84, 16, 0, 7, 30, (140, 140, 132))
    cylinder(s, 84, 34, 0, 7, 30, (140, 140, 132))
    return s


def m_supermarket(rng):
    s = canvas(3, 2, 50)
    W, D = 96, 64
    left, right = walls("concrete", (150, 146, 136), rng, 24)
    box(s, 6, 6, 0, W - 12, D - 26, 24, None, left, right)
    A.parapet_roof(s, 6, 6, 24, W - 12, D - 26, (100, 98, 92), rng)
    sign(s, 20, D - 20, 16, 50, (150, 50, 40))
    for x in range(12, W - 20, 10):
        window(s, x, D - 20, 3, "front", rng.choice(("glass", "dark", "dark")), 8, 10)
    s.face((8, D - 18, 0.3), (1, 0, 0), (0, 1, 0), W - 16, 14,
           lambda a, b: P["paint"] if int(a) % 10 == 0 else sh(P["asph"], 1.0), bias=-3)
    for _ in range(3):  # carrinhos tombados
        A.crate(s, rng.uniform(12, W - 20), rng.uniform(D - 16, D - 8), 0, 4)
    return s


def m_abandoned_hospital(rng):
    s = canvas(3, 3, 110)
    hgt = block_building(s, 8, 8, 60, 44, 6, (178, 174, 162), rng, roof=(190, 186, 176))
    roof_cross(s, 38, 30, hgt)
    h2 = block_building(s, 70, 30, 20, 50, 3, (170, 166, 156), rng, roof=(186, 182, 172), door=False)
    roof_cross(s, 80, 55, h2)
    s.face((24, 52 + 1.2, 18), (1, 0, 0), (0, 0, 1), 28, 7,
           lambda a, b: C["red"] if (abs(a - 14) < 1.6 or abs(b - 3.5) < 1.2) and abs(a - 14) < 4 else (204, 200, 190), bias=2)
    s.face((10, 62, 0.4), (1, 0, 0), (0, 1, 0), 56, 26, lambda a, b: P["paint"] if int(a) % 9 == 0 else sh(P["asph"], 1.0), bias=-3)
    return s


def m_research_facility(rng):
    s = canvas(2, 2, 70)
    hgt = block_building(s, 6, 20, 40, 28, 2, (160, 160, 156), rng, roof=(120, 124, 126))
    # domo
    for zz in range(14):
        r = 12 * math.sqrt(max(0, 1 - (zz / 14) ** 2))
        for i in range(int(r * 6) + 1):
            ang = i / (r * 6 + 1) * math.tau
            nx, ny = math.cos(ang), math.sin(ang)
            s.dot(24 + nx * r, 30 + ny * r, hgt + zz, shade((176, 178, 176), 0.6 + 0.4 * max(0, nx * 0.5 + ny * 0.8)), 0)
    A.antenna(s, 52, 12, 0, 54)
    A.solar(s, 48, 30, 0, 12, 14)
    return s


def m_survivor_camp(rng):
    s = canvas(2, 2, 40)
    for (x, y) in ((6, 6), (30, 8), (8, 32)):
        A.gable(s, x, y, 0, 18, 12, 10, lambda a, b: shade(rng.choice((C["canvas"], C["cloth3"], C["cloth2"])), LIGHT["left"]),
                flat(C["canvas"], 1.0), flat(C["canvas"], LIGHT["right"]), eave=0)
    for k in range(16):  # fogueira
        ang = k / 16 * math.tau
        s.dot(40 + math.cos(ang) * 4, 40 + math.sin(ang) * 4, 0.5, C["rubble_hi"] if k % 2 else C["rubble"], 2)
    for k in range(20):
        s.dot(40 + rng.uniform(-2, 2), 40 + rng.uniform(-2, 2), 1 + rng.random() * 5,
              rng.choice(((255, 196, 90), (240, 130, 50))), 40)
    for x in range(2, 62, 4):  # cerca de estacas
        box(s, x, 60, 0, 1, 1, 8, None, flat(C["wood"], 0.8), flat(C["wood"], 0.6))
    for y in range(2, 62, 4):
        box(s, 60, y, 0, 1, 1, 8, None, flat(C["wood"], 0.8), flat(C["wood"], 0.6))
    return s


def m_rebel_stronghold(rng):
    """Fortaleza rebelde: muro de sucata, barricada, torre e bandeira vermelha (3 x 3)."""
    s = canvas(3, 3, 90)
    block_building(s, 26, 20, 46, 40, 3, (120, 112, 100), rng, roof=(90, 86, 80))
    cols = [(110, 104, 92), C["rust"], (96, 100, 96), (120, 74, 50), C["char"]]

    def scrap(light):
        return lambda a, b: shade(cols[int(h(int(a / 5), int(b / 4), 11) * 5)], light)
    box(s, 4, 84, 0, 88, 3, 14, flat((90, 86, 80), 1.1), scrap(LIGHT["left"]), None)
    box(s, 89, 4, 0, 3, 80, 14, flat((90, 86, 80), 1.1), None, scrap(LIGHT["right"]))
    A.wire_coil(s, 6, 86, 82, 14)
    box(s, 8, 64, 0, 3, 3, 30, None, flat(C["wood"], 0.8), flat(C["wood"], 0.6))
    box(s, 18, 64, 0, 3, 3, 30, None, flat(C["wood"], 0.8), flat(C["wood"], 0.6))
    box(s, 6, 62, 30, 16, 8, 3, flat(C["wood"], 1.1), flat(C["wood"], LIGHT["left"]), flat(C["wood"], LIGHT["right"]))
    box(s, 78, 10, 0, 2, 2, 50, None, flat(C["metal"], 0.95), flat(C["metal"], 0.6))
    s.face((80, 11, 36), (1, 0, 0), (0, 0, 1), 16, 10,
           lambda a, b: shade((150, 36, 30), 1.08 if (int(a) // 4) % 2 else 0.92) if not (abs(a - 8) < 2 and abs(b - 5) < 2)
           else (30, 28, 26), bias=5)
    return s


LANDMARKS = {
    "military_base": (m_military_base, (3, 3)), "fuel_station": (m_fuel_station, (2, 2)),
    "industrial_district": (m_industrial_district, (3, 3)), "supermarket": (m_supermarket, (3, 2)),
    "abandoned_hospital": (m_abandoned_hospital, (3, 3)), "research_facility": (m_research_facility, (2, 2)),
    "survivor_camp": (m_survivor_camp, (2, 2)), "rebel_stronghold": (m_rebel_stronghold, (3, 3)),
}

# estilo → [(nome, função, (fw, fd), argumentos)]; cada peça sai em N variações e em ruína
STYLES = {
    "residential": [("house", p_house, (1, 1), {}), ("house_long", p_house, (2, 1), {"fw": 2}),
                    ("apartment", p_apartment, (2, 2), {})],
    "commercial": [("tower", p_tower, (2, 2), {}), ("tower_tall", p_tower, (2, 2), {"floors": 10}),
                   ("office", p_apartment, (2, 2), {"floors": 4}),
                   ("shops", p_shops, (2, 1), {})],
    "industrial": [("warehouse", p_warehouse, (3, 2), {}), ("factory", p_factory, (2, 2), {}),
                   ("tanks", p_tanks, (1, 1), {})],
    "hospital": [("hospital_block", p_hospital_block, (2, 2), {}), ("clinic", p_clinic, (2, 1), {})],
    "military": [("barracks", p_barracks, (2, 1), {}), ("hangar", p_hangar, (2, 2), {}), ("bunker", p_bunker, (1, 1), {})],
    "outskirts": [("farmhouse", p_farmhouse, (1, 1), {}), ("shack", p_shack, (1, 1), {}), ("tents", p_tents, (1, 1), {})],
}
PIECE_VARIANTS = 3


# ---- objetos soltos

CAR_COLORS = [(120, 52, 44), (70, 86, 104), (150, 140, 110), (60, 74, 58), (140, 138, 132), (96, 70, 46)]
CAR_MODELS = {  # comprimento, largura, altura do chassi, cabine (frações), altura da cabine
    "sedan": (30, 14, 7, (0.30, 0.68), 5), "hatch": (24, 13, 7, (0.22, 0.78), 6),
    "pickup": (32, 14, 8, (0.50, 0.75), 6), "van": (32, 15, 8, (0.10, 0.80), 11),
}
GLASS, GLASS_HI, TIRE, RIM = (34, 44, 52), (78, 96, 108), (24, 24, 26), (96, 98, 100)
HEAD, TAIL, BUMPER = (214, 206, 170), (150, 40, 34), (82, 84, 86)


def _car_paint(color, cond, rng, light):
    seed = rng.random() * 1000

    def f(a, b):
        n = pnoise((a * 3 + seed) % UNIT, (b * 3) % UNIT, 4, int(seed))
        if cond == "burnt":
            c = shade(C["rust"], 0.75) if n > 0.66 else ((74, 70, 66) if n < 0.32 else C["char"])
            return shade(c, light)
        c = color
        if cond == "rust" and n > 0.64:
            c = shade(C["rust"], 0.9 if n < 0.78 else 0.7)
        return shade(c, light)
    return f


CAR_SCALE = 0.55  # carros na escala dos prédios: rua de um piso (32) com calçadas → pista de ~16


def car(s, x, y, along, facing, model, cond, color, rng, k=CAR_SCALE):
    """Carro abandonado: along 'x'/'y' (comprimento), facing +1/-1 (frente), cond ok/rust/burnt."""
    L, W, hb, (c0, c1), hc = CAR_MODELS[model]
    L, W, hb, hc = L * k, W * k, hb * k, hc * k
    burnt = cond == "burnt"
    front_visible = facing > 0

    def place(l, t, z, ll, ww, hh, top, side, end):
        if facing < 0:
            l = L - l - ll
        if along == "x":
            box(s, x + l, y + t, z, ll, ww, hh, top, side, end)
        else:
            box(s, x + t, y + l, z, ww, ll, hh, top, end, side)

    def end_face(light):
        base = _car_paint(color, cond, rng, light)

        def f(a, b):
            if b < 1:
                return shade(BUMPER, light * (0.7 if burnt else 1))
            if 1 <= b < 2.5 and (a < 1.5 or a > W - 1.5) and not burnt:
                return HEAD if front_visible else TAIL
            return base(a, b)
        return f

    def side_face(light):
        base = _car_paint(color, cond, rng, light)
        return lambda a, b: shade(color if not burnt else C["char"], light * 0.55) if b < 0.6 else base(a, b)

    for wl in (1.5 * k / 0.55, L - 5 * k):
        for wt in (-0.5, W - 0.5):
            col = RIM if burnt else TIRE
            place(wl, wt, 0, 3.5 * k / 0.55, 1, (3 if not burnt else 2) * k / 0.55, flat(col, 1.0), flat(col, 0.8), flat(col, 0.6))
    cl0, cl1 = L * c0, L * c1
    place(0, 0, 1, L, W, hb - 1, _car_paint(color, cond, rng, 1.08), side_face(LIGHT["left"]), end_face(LIGHT["right"]))

    def cab_side(light):
        body = _car_paint(color, cond, rng, light)
        ln = cl1 - cl0
        return lambda a, b: ((C["char"] if burnt else (GLASS_HI if a < ln / 2 else GLASS))
                             if 0.5 <= b < hc - 0.5 and 0.5 <= a < ln - 0.5 else body(a, b))

    def cab_end(light):
        body = _car_paint(color, cond, rng, light)
        return lambda a, b: ((C["char"] if burnt else GLASS) if 0.5 <= b < hc - 0.5 and 0.5 <= a < W - 1.5 else body(a, b))
    place(cl0, 0.5, hb, cl1 - cl0, W - 1, hc, _car_paint(color, cond, rng, 1.15), cab_side(LIGHT["left"]), cab_end(LIGHT["right"]))


def p_car(rng, along, facing, model, cond):
    s = canvas(1, 1, 24)
    L, W = CAR_MODELS[model][0] * CAR_SCALE, CAR_MODELS[model][1] * CAR_SCALE
    x, y = ((UNIT - L) / 2, (UNIT - W) / 2) if along == "x" else ((UNIT - W) / 2, (UNIT - L) / 2)
    car(s, x, y, along, facing, model, cond, rng.choice(CAR_COLORS), rng)
    return s


def p_rubble(rng):
    s = canvas(1, 1, 20)
    for _ in range(rng.randint(1, 3)):
        A.rubble_pile(s, rng.uniform(9, 23), rng.uniform(9, 23), rng.uniform(5, 9), rng)
    A.debris(s, 2, 2, 30, 30, rng, 60)
    return s


def p_barrier(rng, along):
    s = canvas(1, 1, 16)
    if along == "x":
        A.concrete_barrier(s, 4, 13, 24, "x", 9)
    else:
        A.concrete_barrier(s, 13, 4, 24, "y", 9)
    return s


def p_lamp(rng):
    s = canvas(1, 1, 50)
    A.lamp(s, 15, 15, 36)
    return s


def p_tree(rng, dead=False):
    s = canvas(1, 1, 56)
    if dead:
        box(s, 15, 15, 0, 3, 3, 28, None, flat(C["wood"], 0.7), flat(C["wood"], 0.5))
        for dx, dy, z in ((5, 0, 16), (-4, 2, 20), (2, -5, 24), (-3, -3, 28)):
            for t in range(10):
                s.dot(16 + dx * t / 7, 16 + dy * t / 7, z + t * 0.9, shade(C["wood"], 0.6), 30)
    else:
        box(s, 15, 15, 0, 3, 3, 18, None, flat(C["wood"], 0.8), flat(C["wood"], 0.6))
        A.foliage(s, 16.5, 16.5, 28, 10, rng, rng.choice(((58, 76, 44), (76, 80, 46), (66, 70, 40))))
    return s


def p_bush(rng):
    s = canvas(1, 1, 16)
    A.foliage(s, 16, 16, 4, 6, rng, (70, 78, 44))
    return s


def seed_of(*parts):
    """Semente estável (o hash() do Python muda a cada execução)."""
    return int(h(*[ord(c) for c in "/".join(str(p) for p in parts)]) * 1e9)


def sprites():
    """{nome: (tela Iso, info)}: info = estilo, área em pisos, ruína."""
    out = {}
    for style, pieces in STYLES.items():
        for name, fn, (fw, fd), kw in pieces:
            for v in range(PIECE_VARIANTS):
                rng = random.Random(seed_of(style, name, v))
                out["%s_%s_%d" % (style, name, v)] = (fn(rng, v=v, **kw), {"style": style, "foot": [fw, fd], "ruined": False})
            rng = random.Random(seed_of(style, name, "ruin"))
            out["%s_%s_ruin" % (style, name)] = (fn(rng, ruined=True, **kw), {"style": style, "foot": [fw, fd], "ruined": True})
    for type_id, (fn, foot) in LANDMARKS.items():
        out["landmark_" + type_id] = (fn(random.Random(len(type_id))), {"landmark": type_id, "foot": list(foot)})
    rng = random.Random(11)
    for along in ("x", "y"):
        for facing in (1, -1):
            for model in CAR_MODELS:
                for cond in ("ok", "rust", "burnt"):
                    if (cond == "ok") and model in ("van",) and facing < 0:
                        continue
                    out["car_%s_%s_%s_%s" % (model, cond, along, "f" if facing > 0 else "b")] = (
                        p_car(rng, along, facing, model, cond), {"prop": "car", "foot": [1, 1], "along": along})
    for i in range(4):
        out["rubble_%d" % i] = (p_rubble(random.Random(30 + i)), {"prop": "rubble", "foot": [1, 1]})
    out["barrier_x"] = (p_barrier(rng, "x"), {"prop": "barrier", "foot": [1, 1]})
    out["barrier_y"] = (p_barrier(rng, "y"), {"prop": "barrier", "foot": [1, 1]})
    out["lamp"] = (p_lamp(rng), {"prop": "lamp", "foot": [1, 1]})
    for i in range(2):
        out["tree_%d" % i] = (p_tree(random.Random(40 + i)), {"prop": "tree", "foot": [1, 1]})
        out["dead_tree_%d" % i] = (p_tree(random.Random(50 + i), dead=True), {"prop": "dead_tree", "foot": [1, 1]})
    out["bush"] = (p_bush(rng), {"prop": "bush", "foot": [1, 1]})
    return out


def finish(s):
    """Contorno, recorte do vazio e âncora (pixel do canto sul da área)."""
    s.outline()
    img = s.img
    bbox = img.getbbox() or (0, 0, 1, 1)
    anchor_x, anchor_y = img.width // 2, img.height - 1
    img = img.crop((0, bbox[1], img.width, img.height))
    return img, [anchor_x, anchor_y - bbox[1]]


# ------------------------------------------------------------------ prévia: montagem só com peças

def assemble(grid, tiles, rng):
    """grid[y][x] = tipo ('road' escolhe a peça pela máscara). Cola as peças como o jogo fará."""
    hgt, wid = len(grid), len(grid[0])
    W, H = (wid + hgt) * TW // 2, (wid + hgt) * TH // 2
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ox = hgt * TW // 2
    for y in range(hgt):
        for x in range(wid):
            k = grid[y][x]
            if k == "road":
                mask = 0
                for bit, (dx, dy) in SIDES:
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < wid and 0 <= ny < hgt and grid[ny][nx] == "road":
                        mask |= bit
                name = "road_%d" % mask
            else:
                name = "%s_%d" % (k, rng.randrange(VARIANTS[k]))
            sx, sy = ox + (x - y) * TW // 2 - TW // 2, (x + y) * TH // 2
            img.alpha_composite(tiles[name], (sx, sy))
    return img


def sample_grid():
    n = 16
    g = [["grass"] * n for _ in range(n)]
    for i in range(n):
        for j in range(n):
            if i in (0, 8) or j in (0, 9):
                g[j][i] = "road"
            elif i in (1, 7, 9, 15) or j in (1, 8, 10, 15):
                g[j][i] = "walk"
    for j in range(2, 8):
        for i in range(2, 7):
            g[j][i] = "dirt" if (i + j) % 5 else "rubble"
    for j in range(11, 15):
        for i in range(2, 7):
            g[j][i] = "lot"
    for j in range(2, 8):
        for i in range(10, 15):
            g[j][i] = "field"
    g[12][12] = "road"  # rua sem saída / isolada para ver as pontas
    g[12][13] = "road"
    return g


def contact_sheet(images, cols, scale=2, bg=(30, 32, 30, 255), pad=8):
    cw = max(i.width for i in images) + pad
    ch = max(i.height for i in images) + pad
    rows = (len(images) + cols - 1) // cols
    out = Image.new("RGBA", (cols * cw + pad, rows * ch + pad), bg)
    for i, im in enumerate(images):
        out.alpha_composite(im, (pad + (i % cols) * cw + (cw - pad - im.width) // 2, pad + (i // cols) * ch + (ch - pad - im.height)))
    return out.resize((out.width * scale, out.height * scale), Image.NEAREST)


def city_sample(tiles, images, kit, rng, n=40):
    """Pedaço de cidade montado só com peças: quarteirões de tamanhos variados, preenchidos
    lote a lote; centro comercial alto, bairros em volta e periferia na borda."""
    def cuts():
        out, p = [0], 0
        while p < n - 4:
            p += rng.randint(5, 8)
            out.append(min(p, n - 1))
        return out
    xs, ys = cuts(), cuts()
    g = [["grass"] * n for _ in range(n)]
    for y in range(n):
        for x in range(n):
            if x in xs or y in ys:
                g[y][x] = "road"
    c = n / 2

    def style_at(x, y):
        d = math.hypot(x - c, y - c)
        if d < 7:
            return "commercial"
        if d > 17:
            return "outskirts"
        ang = math.atan2(y - c, x - c)
        return ("industrial", "residential", "hospital", "residential", "military", "residential")[int((ang + math.pi) / math.tau * 6) % 6]
    by_style = {}
    for name, info in kit["sprites"].items():
        if info.get("style"):
            by_style.setdefault(info["style"], []).append(name)
    places = []   # (x, y, nome) com x, y = canto norte da área em pisos (pode ser fracionário)
    landmark_done = False
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            x0, x1, y0, y1 = xs[i] + 1, xs[i + 1], ys[j] + 1, ys[j + 1]
            if x1 - x0 < 2 or y1 - y0 < 2:
                continue
            style = style_at((x0 + x1) / 2, (y0 + y1) / 2)
            occupied = set()
            if not landmark_done and style == "hospital" and x1 - x0 >= 3 and y1 - y0 >= 3:
                places.append((x0, y0, "landmark_abandoned_hospital"))
                occupied |= {(x0 + a, y0 + b) for a in range(3) for b in range(3)}
                landmark_done = True
            names = sorted(by_style[style], key=lambda nm: -kit["sprites"][nm]["foot"][0] * kit["sprites"][nm]["foot"][1])
            for y in range(y0, y1):
                for x in range(x0, x1):
                    if (x, y) in occupied:
                        continue
                    if style == "outskirts" and rng.random() < 0.55:
                        g[y][x] = "field" if (x // 3 + y // 3) % 2 else "grass"
                        continue
                    if rng.random() < (0.12 if style in ("commercial", "industrial") else 0.22):
                        continue  # quintal / pátio
                    opts = names[:]
                    rng.shuffle(opts)
                    opts.sort(key=lambda nm: -kit["sprites"][nm]["foot"][0] * kit["sprites"][nm]["foot"][1] * rng.random())
                    for nm in opts:
                        if nm.endswith("_ruin") and rng.random() > 0.25:
                            continue
                        fw, fd = kit["sprites"][nm]["foot"]
                        cells = {(x + a, y + b) for a in range(fw) for b in range(fd)}
                        if x + fw > x1 or y + fd > y1 or cells & occupied:
                            continue
                        occupied |= cells
                        places.append((x, y, nm))
                        for (cx, cy) in cells:
                            g[cy][cx] = "rubble" if nm.endswith("_ruin") else ("lot" if style == "commercial" else "dirt")
                        break
            for y in range(y0, y1):
                for x in range(x0, x1):
                    if (x, y) not in occupied and g[y][x] == "grass":
                        g[y][x] = {"commercial": "lot", "industrial": rng.choice(("dirt", "lot", "rubble")),
                                   "military": "dirt"}.get(style, rng.choice(("grass", "grass", "dirt")))
                        if g[y][x] in ("grass", "dirt") and rng.random() < 0.3:
                            places.append((x, y, rng.choice(("tree_0", "tree_1", "dead_tree_0", "bush", "rubble_1"))))
    # objetos de rua em posição livre: postes e árvores na calçada, carros junto ao meio-fio
    cars = [nm for nm in kit["sprites"] if nm.startswith("car_")]
    for y in range(n):
        for x in range(n):
            if g[y][x] != "road":
                continue
            vertical = x in xs and y not in ys    # rua ao longo de y
            horizontal = y in ys and x not in xs  # rua ao longo de x
            if not (vertical or horizontal):
                continue
            side = rng.choice((-1, 1))
            if rng.random() < 0.28:
                lane = 0.5 + side * 0.13
                along = "y" if vertical else "x"
                opts = [cn for cn in cars if "_%s_" % along in cn]
                px, py = (x + lane, y + rng.uniform(0.3, 0.7)) if vertical else (x + rng.uniform(0.3, 0.7), y + lane)
                places.append((px - 0.5, py - 0.5, rng.choice(opts)))
            if (x + y) % 3 == 0:
                walk = 0.5 + side * (0.5 - SW / 2)
                px, py = (x + walk, y + 0.5) if vertical else (x + 0.5, y + walk)
                prop = "lamp" if (x + y) % 6 == 0 else ("tree_%d" % rng.randrange(2) if rng.random() < 0.5 else None)
                if prop:
                    places.append((px - 0.5, py - 0.5, prop))
    ground = assemble(g, tiles, rng)
    top = 200
    base = Image.new("RGBA", (ground.width, ground.height + top), (0, 0, 0, 0))
    base.alpha_composite(ground, (0, top))
    ox = n * TW // 2
    for (x, y, name) in sorted(places, key=lambda p: (p[0] + p[1] + sum(kit["sprites"][p[2]]["foot"]), p[0])):
        fw, fd = kit["sprites"][name]["foot"]
        sx, sy = x + fw, y + fd
        px, py = int(ox + (sx - sy) * TW / 2), int((sx + sy) * TH / 2 + top)
        ax, ay = kit["sprites"][name]["anchor"]
        if px - ax >= 0 and py - ay >= 0:
            base.alpha_composite(images[name], (px - ax, py - ay))
    return base


def main(root, preview_dir=None):
    out_dir = os.path.join(root, "assets", "city")
    sprite_dir = os.path.join(out_dir, "sprites")
    os.makedirs(sprite_dir, exist_ok=True)
    tiles = ground_tiles()
    img, index = atlas(tiles)
    img.save(os.path.join(out_dir, "ground.png"))
    kit = {"tile_size": [TW, TH], "ground": {"atlas": "ground.png", "tiles": index, "variants": VARIANTS},
           "sprites": {}}
    finished = {}
    for name, (canv, info) in sprites().items():
        im, anchor = finish(canv)
        im.save(os.path.join(sprite_dir, name + ".png"))
        kit["sprites"][name] = dict(info, anchor=anchor, size=[im.width, im.height])
        finished[name] = im
    with open(os.path.join(out_dir, "kit.json"), "w") as f:
        json.dump(kit, f, indent=1, sort_keys=True)
    if preview_dir:
        os.makedirs(preview_dir, exist_ok=True)
        img.resize((img.width * 3, img.height * 3), Image.NEAREST).save(os.path.join(preview_dir, "ground_atlas.png"))
        sample = assemble(sample_grid(), tiles, random.Random(3))
        sample.resize((sample.width * 2, sample.height * 2), Image.NEAREST).save(os.path.join(preview_dir, "ground_sample.png"))
        city = city_sample(tiles, finished, kit, random.Random(5))
        city.save(os.path.join(preview_dir, "city_sample_1x.png"))
        city.resize((city.width * 2, city.height * 2), Image.NEAREST).save(os.path.join(preview_dir, "city_sample.png"))
        for style in list(STYLES) + ["landmark", "car", "prop"]:
            if style == "landmark":
                names = [n for n in finished if n.startswith("landmark_")]
            elif style == "car":
                names = [n for n in finished if n.startswith("car_") and "_x_" in n]
            elif style == "prop":
                names = [n for n in finished if kit["sprites"][n].get("prop") and not n.startswith("car_")]
            else:
                names = [n for n in finished if n.startswith(style + "_")]
            contact_sheet([finished[n] for n in names], 6 if style != "car" else 8).save(
                os.path.join(preview_dir, "sheet_%s.png" % style))
    print("kit da cidade gerado em", out_dir)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    main(args[0], args[1] if len(args) > 1 else None)
