"""Arte isométrica da base (pixel art 2:1, aprovada em 2026-11-15; ver docs, seção 23).

Mundo em unidades de pixel; tela = (x − y, (x + y) / 2 − z). Um ladrilho do mapa = 32 × 32
unidades = losango de 64 × 32 px (mapa isométrico do Tiled, tile 64 × 32).

Gera:
  assets/base/facilities/<id>_<nível>.png   instalações, níveis 0–5 (área de 5 × 3 ladrilhos)
  assets/base/tiles/base_terrain_iso.png    ladrilhos do chão (64 × 32), ordem = TERRAIN
  assets/base/facilities/<id>_<nível>_lights.png  luzes da noite (janelas, postes), mesmo
                                            tamanho e posição; só onde há luz
  assets/base/decor/lamp_lights.png         luz da cabeça do poste
  assets/base/decor/<item>.png              decoração; o pé da imagem (centro de baixo) é o
                                            canto sul da área do item (alinhamento "bottom")
  assets/world/world_map_iso.png            fundo isométrico do mapa global (1 ladrilho = 4
                                            unidades; canto norte do mundo em world_origin())
  assets/world/icons/<tipo>.png             ícones 20 × 20 dos tipos de local
Com --map, também reescreve maps/base/base.tmx e os .tsx (layout em BASE_LAYOUT). Sem a
opção, o mapa não é tocado: depois de gerado, ele é editado no Tiled.

Cada imagem de instalação tem IMG_W × IMG_H px, e o canto norte da área (mundo 0, 0, 0)
fica no pixel ORIGIN. A FacilityView usa os mesmos números.

Uso: python3 -I tools/iso_art.py . [pasta para prévias] [--map]
Requer Pillow. Determinístico (sementes fixas). Luz do alto, vinda da esquerda.
"""
import math
import random
import sys
from pathlib import Path

from PIL import Image

TILE = 32
FOOT_W, FOOT_D = 5 * TILE, 3 * TILE  # área da instalação: 5 ladrilhos em x, 3 em y
IMG_W, IMG_H = 288, 256
ORIGIN = (112, 120)  # pixel do canto norte da área

# ------------------------------------------------------------------ paleta (dia nublado)
C = {
    "outline": (20, 20, 18),
    "olive": (78, 88, 54), "olive_dk": (58, 66, 42), "khaki": (128, 116, 86), "concrete": (98, 94, 86),
    "brick": (112, 64, 50), "slate": (72, 74, 74), "steel": (90, 100, 94), "steel_roof": (104, 106, 100),
    "flat_roof": (110, 102, 82), "mud": (70, 58, 42), "soil": (64, 50, 36), "sand": (150, 132, 90),
    "metal": (98, 102, 104), "rust": (120, 66, 38), "wood": (104, 76, 50), "glass": (40, 52, 62),
    "glass_hi": (70, 86, 98), "canvas": (92, 98, 62), "paint": (176, 150, 60), "red": (160, 52, 40),
    "leaf": (70, 104, 52), "leaf_hi": (98, 132, 66), "tank": (86, 100, 98), "solar": (40, 56, 90),
    "rubble": (88, 84, 78), "rubble_dk": (62, 58, 54), "rubble_hi": (112, 106, 98), "char": (40, 36, 34),
    "cloth1": (150, 70, 56), "cloth2": (180, 170, 140), "cloth3": (70, 96, 130),
}
LIGHT = {"top": 1.0, "left": 0.8, "right": 0.58}
# Passada noturna: janelas com vidro e cabeças de poste viram luz. A máscara de luz
# (<nome>_lights.png) é a diferença entre a passada noturna e a diurna (mesma semente).
NIGHT = False
LIT = (255, 198, 112)
LIT_HI = (255, 236, 180)


def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c[:3])


class Iso:
    """Tela com z-buffer simples: o que está mais perto do observador (x + y maior) cobre."""

    def __init__(self, w, h, ox, oy):
        self.img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.px = self.img.load()
        self.w, self.h, self.ox, self.oy = w, h, ox, oy
        self.depth = [[-1e9] * h for _ in range(w)]

    def proj(self, x, y, z):
        return self.ox + (x - y), self.oy + (x + y) / 2 - z

    def put(self, sx, sy, c, d):
        sx, sy = int(round(sx)), int(round(sy))
        if not (0 <= sx < self.w and 0 <= sy < self.h) or d < self.depth[sx][sy]:
            return
        if len(c) == 4 and c[3] < 255:
            o = self.px[sx, sy]
            if o[3] == 0:
                self.px[sx, sy] = c
                return
            a = c[3] / 255
            self.px[sx, sy] = (int(o[0] * (1 - a) + c[0] * a), int(o[1] * (1 - a) + c[1] * a),
                               int(o[2] * (1 - a) + c[2] * a), 255)
        else:
            self.depth[sx][sy] = d
            self.px[sx, sy] = (*c[:3], 255)

    def face(self, o, u, v, nu, nv, shader, step=0.5, bias=0.0):
        """Pinta o + a·u + b·v (a ∈ [0, nu), b ∈ [0, nv)); shader(a, b) → cor, ou None (vazio)."""
        a = 0.0
        while a < nu:
            b = 0.0
            while b < nv:
                c = shader(a, b)
                if c is not None:
                    x = o[0] + u[0] * a + v[0] * b
                    y = o[1] + u[1] * a + v[1] * b
                    z = o[2] + u[2] * a + v[2] * b
                    sx, sy = self.proj(x, y, z)
                    self.put(sx, sy, c, x + y + z * 0.01 + bias)
                b += step
            a += step

    def dot(self, x, y, z, c, bias=50.0):
        sx, sy = self.proj(x, y, z)
        self.put(sx, sy, c, x + y + bias)

    def outline(self, color=C["outline"]):
        src = self.img.copy().load()
        for y in range(self.h):
            for x in range(self.w):
                if src[x, y][3] == 0:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < self.w and 0 <= ny < self.h and src[nx, ny][3] == 255:
                            self.px[x, y] = (*color, 255)
                            break


# ------------------------------------------------------------------ texturas (shaders)

def flat(c, k=1.0):
    col = shade(c, k)
    return lambda a, b: col


def corrugated(base, light, rng, rust=0.0, along_u=True):
    def f(a, b):
        k = int(a if along_u else b) % 4
        c = shade(base, light * (1.12 if k == 0 else (0.82 if k == 3 else 1.0)))
        if rust and rng.random() < rust * 0.08:
            return shade(C["rust"], light)
        return c
    return f


def concrete(base, light, rng, panel=24):
    def f(a, b):
        c = base
        if int(b) % 10 == 9 or int(a) % panel == panel - 1:
            c = shade(base, 0.82)
        elif rng.random() < 0.05:
            c = shade(base, 0.92)
        return shade(c, light)
    return f


def bricks(base, light, rng):
    def f(a, b):
        row = int(b) // 3
        off = 0 if row % 2 == 0 else 3
        if int(b) % 3 == 2 or (int(a) + off) % 6 == 5:
            return shade(base, light * 0.68)
        return shade(base, light * (1.08 if rng.random() < 0.08 else 1.0))
    return f


def metal_wall(base, light):
    def f(a, b):
        k = int(a) % 4
        return shade(base, light * (1.12 if k == 0 else (0.8 if k == 3 else 1.0)))
    return f


def weathered(fn, rng, height, amount=1.0):
    """Escorridos de umidade descendo do topo da parede e sujeira no pé."""
    streaks = {rng.randrange(0, 200): rng.randint(3, 12) for _ in range(int(34 * amount))}

    def f(a, b):
        c = fn(a, b)
        if c is None:
            return None
        ln = streaks.get(int(a))
        if ln and b > height - ln:
            return shade(c, 0.78)
        if b < 2:
            return shade(c, 0.7)
        return c
    return f


# ------------------------------------------------------------------ peças

def box(s, x, y, z, w, d, h, top, left, right, bias=0.0):
    """Caixa: w ao longo de x, d ao longo de y, h em z. Faces visíveis: topo, frente (y = y + d) e direita (x = x + w)."""
    if right:
        s.face((x + w, y, z), (0, 1, 0), (0, 0, 1), d, h, right, bias=bias)
    if left:
        s.face((x, y + d, z), (1, 0, 0), (0, 0, 1), w, h, left, bias=bias)
    if top:
        s.face((x, y, z + h), (1, 0, 0), (0, 1, 0), w, d, top, bias=bias)


def gable(s, x, y, z, w, d, rise, front, back, end, eave=3):
    """Telhado de duas águas com cumeeira ao longo de x."""
    half = d / 2 + eave
    slope = math.hypot(half, rise)
    vy, vz = half / slope, -rise / slope
    s.face((x - eave, y + d / 2, z + rise), (1, 0, 0), (0, -vy, vz), w + 2 * eave, slope, back)
    s.face((x - eave, y + d / 2, z + rise), (1, 0, 0), (0, vy, vz), w + 2 * eave, slope, front)

    def tri(a, b):
        if b > rise * (1 - abs(a - d / 2) / (d / 2)):
            return None
        return end(a, b)
    s.face((x + w, y, z), (0, 1, 0), (0, 0, 1), d, rise, tri)


def parapet_roof(s, x, y, z, w, d, base, rng):
    """Laje plana com mureta."""
    s.face((x, y, z), (1, 0, 0), (0, 1, 0), w, d,
           lambda a, b: shade(base, 0.92 if rng.random() < 0.06 else 1.0))
    for (ox, oy, ww, dd) in ((x, y, w, 2), (x, y, 2, d), (x, y + d - 2, w, 2), (x + w - 2, y, 2, d)):
        box(s, ox, oy, z, ww, dd, 3, flat(base, 1.15), flat(base, LIGHT["left"]), flat(base, LIGHT["right"]))


def front_window(s, x, y, z, w, h, style):
    """Janela na fachada da frente (plano y = y). style: boarded, glass, bars."""
    def f(a, b):
        if a < 1 or a > w - 1 or b < 1 or b > h - 1:
            return C["outline"]
        if style == "boarded":
            return C["outline"] if int(b) % 3 == 0 else shade(C["wood"], 0.95 if int(b) % 6 < 3 else 0.8)
        if style == "bars" and int(a) % 3 == 1:
            return shade(C["metal"], 0.6)
        if NIGHT:
            return LIT_HI if b > h * 0.55 else LIT
        return C["glass_hi"] if (a + (h - b)) < 4 else C["glass"]
    s.face((x, y + 0.6, z), (1, 0, 0), (0, 0, 1), w, h, f)
    s.face((x - 1, y + 0.8, z - 1), (1, 0, 0), (0, 0, 1), w + 2, 1, flat(C["metal"], 0.9))  # peitoril


def side_window(s, x, y, z, w, h, style):
    """Janela na fachada direita (plano x = x)."""
    def f(a, b):
        if a < 1 or a > w - 1 or b < 1 or b > h - 1:
            return C["outline"]
        if style == "boarded":
            return C["outline"] if int(b) % 3 == 0 else shade(C["wood"], 0.7)
        if NIGHT:
            return shade(LIT, 0.85)
        return shade(C["glass"], 0.85)
    s.face((x + 0.6, y, z), (0, 1, 0), (0, 0, 1), w, h, f)


def front_door(s, x, y, w, h, color):
    s.face((x, y + 0.6, 0), (1, 0, 0), (0, 0, 1), w, h,
           lambda a, b: C["outline"] if a < 1 or a > w - 1 or b > h - 1
           else shade(color, 0.7 if abs(a - w / 2) < 0.6 else 0.88))
    s.face((x - 2, y + 2, h), (1, 0, 0), (0, 1, 0), w + 4, 3, flat(C["metal"], 1.0))  # marquise


def roller_door(s, x, y, w, h, open_frac=0.0):
    cut = h * open_frac

    def f(a, b):
        if a < 1 or a > w - 1 or b > h - 1:
            return C["outline"]
        if b < 2 and int(a) % 6 < 3:
            return C["paint"]
        if b < cut:
            return C["char"]
        k = int(b) % 3
        return shade(C["metal"], 1.1 if k == 0 else (0.7 if k == 2 else 0.9))
    s.face((x, y + 0.6, 0), (1, 0, 0), (0, 0, 1), w, h, f)


def sandbags(s, x, y, n, rows=2, along="x"):
    for r in range(rows):
        for i in range(n - (r % 2)):
            off = i * 8 + (4 if r % 2 else 0)
            bx, by = (x + off, y) if along == "x" else (x, y + off)
            bw, bd = (8, 6) if along == "x" else (6, 8)
            box(s, bx, by, r * 4, bw, bd, 4,
                lambda a, b: shade(C["sand"], 1.1 if 1 < b < 4 else 0.92),
                lambda a, b: shade(C["sand"], LIGHT["left"] * (0.8 if a < 1 or a > 7 else 1)),
                lambda a, b: shade(C["sand"], LIGHT["right"]))


def barrel(s, x, y, color):
    def ring(light):
        return lambda a, b: shade(color, light * (0.7 if int(b) in (3, 8) else 1))
    box(s, x, y, 0, 7, 7, 11, flat(color, 1.12), ring(LIGHT["left"]), ring(LIGHT["right"]))


def crate(s, x, y, z=0, size=10):
    def side(light):
        return lambda a, b: shade(C["wood"], light * (0.7 if a < 1 or a > size - 1 or b < 1 or b > size - 1
                                                      or abs(a - b) < 0.7 else 1.0))
    box(s, x, y, z, size, size, size, flat(C["wood"], 1.15), side(LIGHT["left"]), side(LIGHT["right"]))


def lamp(s, x, y, h=34):
    box(s, x, y, 0, 2, 2, h, None, flat(C["metal"], 0.7), flat(C["metal"], 0.5))
    head = (LIT_HI, LIT) if NIGHT else ((200, 190, 150), (170, 160, 130))
    box(s, x - 3, y - 1, h, 7, 4, 2, flat(C["metal"], 1.1), flat(head[0]), flat(head[1]))


def antenna(s, x, y, z, h=30):
    box(s, x, y, z, 2, 2, h, None, flat(C["metal"], 0.95), flat(C["metal"], 0.6))
    for i in range(6, h, 8):
        box(s, x - 3, y, z + i, 8, 1, 1, None, flat(C["metal"], 0.9), None)
    s.dot(x + 1, y + 1, z + h + 1, C["red"], 1e5)


def flag(s, x, y):
    """Bandeira em dois tons de oliva com estrela âmbar (destaca do telhado)."""
    box(s, x, y, 0, 2, 2, 46, None, flat(C["metal"], 0.95), flat(C["metal"], 0.6))

    def cloth(a, b):
        if abs(a - 8) + abs(b - 5) < 2.5:
            return C["paint"]
        wave = 1.08 if (int(a) // 4) % 2 else 0.92
        return shade((112, 124, 74) if b >= 5 else (64, 74, 44), wave)
    s.face((x + 2, y + 1, 34), (1, 0, 0), (0, 0, 1), 16, 10, cloth, bias=5)


def camo_net(s, x, y, z, w, d, rng):
    s.face((x, y, z), (1, 0, 0), (0, 1, 0), w, d,
           lambda a, b: (*rng.choice(((66, 74, 44), (88, 82, 56), (50, 48, 36))), 235)
           if rng.random() < 0.62 else None, bias=20)


def solar(s, x, y, z, w, d, v=(0, 1, 0)):
    """Painéis solares a partir de (x, y, z), largura w em x e comprimento d na direção v."""
    s.face((x, y, z + 0.8), (1, 0, 0), v, w, d,
           lambda a, b: (150, 160, 170) if int(a) % 8 == 0 or int(b) % 4 == 0 else C["solar"], bias=30)


def front_slope(d, rise, eave=3):
    """Direção (descendo para a frente) da água da frente de um telhado de duas águas."""
    half = d / 2 + eave
    slope = math.hypot(half, rise)
    return (0, half / slope, -rise / slope)


def water_tank(s, x, y, z):
    for lx, ly in ((x, y), (x + 10, y), (x, y + 10), (x + 10, y + 10)):
        box(s, lx, ly, z, 2, 2, 12, None, flat(C["metal"], 0.7), flat(C["metal"], 0.5))
    def bands(light):
        return lambda a, b: shade(C["tank"], light * (0.75 if int(b) % 6 == 5 else 1))
    box(s, x - 1, y - 1, z + 12, 14, 14, 16, flat(C["tank"], 1.15), bands(LIGHT["left"]), bands(LIGHT["right"]))


def chimney(s, x, y, z, h=16):
    box(s, x, y, z, 6, 6, h, flat(C["char"], 1.0), bricks(C["brick"], LIGHT["left"], random.Random(1)),
        bricks(C["brick"], LIGHT["right"], random.Random(2)))


def rubble_pile(s, cx, cy, r, rng):
    for _ in range(int(r * r * 5)):
        ang, d = rng.random() * math.tau, rng.random() ** 0.6 * r
        x, y = cx + math.cos(ang) * d, cy + math.sin(ang) * d
        z = (1 - d / r) * r * 0.6
        c = rng.choice((C["rubble"], C["rubble_dk"], C["rubble_hi"], C["char"]))
        s.dot(x, y, z, c, 20)


def debris(s, x0, y0, x1, y1, rng, n):
    for _ in range(n):
        s.dot(rng.uniform(x0, x1), rng.uniform(y0, y1), 0,
              rng.choice((C["rubble"], C["rubble_dk"], C["rubble_hi"], C["char"])), 1)


def weeds(s, x0, y0, x1, y1, rng, n):
    for _ in range(n):
        x, y = rng.uniform(x0, x1), rng.uniform(y0, y1)
        for k in range(rng.randint(2, 4)):
            s.dot(x + rng.uniform(-1, 1), y, k, C["leaf"] if k < 2 else C["leaf_hi"], 3)


# ------------------------------------------------------------------ instalações

STYLE = {
    # paredes (função de textura, cor), telhado (tipo, cor)
    "barracks": ("concrete", C["khaki"], "gable", C["olive"]),
    "shelter": ("brick", C["brick"], "gable", C["slate"]),
    "workshop": ("metal", C["steel"], "gable", C["steel_roof"]),
    "logistics": ("concrete", (120, 112, 92), "flat", C["flat_roof"]),
    "research": ("concrete", (150, 148, 138), "flat", (118, 118, 112)),
}


def wall_shader(kind, color, light, rng):
    if kind == "brick":
        return bricks(color, light, rng)
    if kind == "metal":
        return metal_wall(color, light)
    return concrete(color, light, rng)


def building(s, x, y, w, d, h, fid, rng, rust, rise=18):
    kind, wall, roof_kind, roof = STYLE[fid]
    box(s, x, y, 0, w, d, h, None,
        weathered(wall_shader(kind, wall, LIGHT["left"], rng), rng, h),
        weathered(wall_shader(kind, wall, LIGHT["right"], rng), rng, h, 0.6))
    if roof_kind == "gable":
        gable(s, x, y, h, w, d, rise, corrugated(roof, LIGHT["left"] * 1.05, rng, rust),
              corrugated(roof, 1.0, rng, rust), wall_shader(kind, wall, LIGHT["right"], rng))
    else:
        parapet_roof(s, x, y, h, w, d, roof, rng)


def ruin(s, fid, rng):
    kind, wall, _, roof = STYLE[fid]
    x, y, w, d = 20, 20, 104, 56
    # piso interno sujo
    s.face((x, y, 0.2), (1, 0, 0), (0, 1, 0), w, d,
           lambda a, b: shade((84, 80, 74), 0.85 if rng.random() < 0.12 else 1.0))
    # paredes quebradas: colunas de altura irregular
    def broken(n, lo, hi):
        hgt, out = (lo + hi) / 2, []
        for _ in range(n):
            hgt = max(lo, min(hi, hgt + rng.choice((-3, -2, -1, 0, 1, 2, 3))))
            out.append(hgt)
        return out
    back = broken(w, 4, 24)
    for i, hh in enumerate(back):  # parede do fundo (y = y)
        box(s, x + i, y, 0, 1, 3, hh, flat(wall, 1.1), wall_shader(kind, wall, LIGHT["left"], rng), None)
    side = broken(d, 3, 20)
    for i, hh in enumerate(side):  # parede esquerda (x = x)
        box(s, x, y + i, 0, 3, 1, hh, flat(wall, 1.1), None, wall_shader(kind, wall, LIGHT["right"], rng))
    front = broken(w, 0, 12)
    for i, hh in enumerate(front):
        if 40 < i < 58 or hh <= 0:
            continue
        box(s, x + i, y + d - 3, 0, 1, 3, hh, flat(wall, 1.1), wall_shader(kind, wall, LIGHT["left"], rng), None)
    # chapas do telhado caídas, inclinadas
    for sx, sw in ((x + 10, 30), (x + 60, 34)):
        s.face((sx, y + 6, 18), (1, 0, 0), (0, 0.8, -0.6), sw, 22, corrugated(roof, 0.95, rng, 0.6), bias=10)
    rubble_pile(s, x + 30, y + 36, 11, rng)
    rubble_pile(s, x + 80, y + 30, 13, rng)
    rubble_pile(s, x + 52, y + d + 4, 8, rng)
    debris(s, 4, y + d - 6, FOOT_W - 4, FOOT_D - 2, rng, 120)
    weeds(s, 6, 6, FOOT_W - 6, FOOT_D - 4, rng, 30)
    barrel(s, x + w + 12, y + d - 6, C["rust"])


def facility(fid, level, rng):
    s = Iso(IMG_W, IMG_H, *ORIGIN)
    if level == 0:
        ruin(s, fid, rng)
        s.outline()
        return s.img
    rust = (0.9, 0.55, 0.3, 0.15, 0.08)[level - 1]
    w = (84, 92, 100, 106, 112)[level - 1]
    h = (24, 26, 28, 30, 30)[level - 1]
    d = 52
    x, y = 8, 22
    style = "boarded" if level == 1 else ("bars" if level < 4 else "glass")
    if level >= 2:  # anexo mais baixo atrás e à direita
        ax = x + w + 6
        box(s, ax, y + 6, 0, 30, 36, 20, None,
            weathered(metal_wall(shade(STYLE[fid][1], 0.95) if fid != "shelter" else C["steel"], LIGHT["left"]), rng, 20),
            metal_wall(C["steel"], LIGHT["right"]))
        gable(s, ax, y + 6, 20, 30, 36, 10, corrugated(C["olive_dk"] if fid == "barracks" else C["steel_roof"],
                                                       LIGHT["left"], rng, rust),
              corrugated(C["olive_dk"] if fid == "barracks" else C["steel_roof"], 1.0, rng, rust),
              metal_wall(C["steel"], LIGHT["right"]), eave=2)
    building(s, x, y, w, d, h, fid, rng, rust)
    fy = y + d  # plano da fachada da frente

    if fid == "barracks":
        front_door(s, x + w / 2 - 6, fy, 12, 18, C["olive_dk"])
        for wx in range(x + 8, x + w - 12, 18):
            if abs(wx - (x + w / 2 - 6)) > 12:
                front_window(s, wx, fy, 10, 10, 9, style)
                if level >= 3:
                    sandbags(s, wx - 2, fy + 2, 2, 1)
        s.face((x + 3, fy + 0.6, h - 8), (1, 0, 0), (0, 0, 1), 4, 4, flat(C["paint"]))  # marca da unidade
        for wy in (12, 32):
            side_window(s, x + w, y + wy, 10, 8, 8, style)
        if level >= 3:
            camo_net(s, x + 8, y + 4, h + 14, 40, 14, rng)
            antenna(s, x + w - 10, y + d / 2, h + 18)
        if level >= 2:
            flag(s, x + w + 40, y + d + 6)
    elif fid == "shelter":
        front_door(s, x + 10, fy, 11, 18, C["wood"])
        for wx in range(x + 28, x + w - 8, 14):
            front_window(s, wx, fy, 10, 8, 8, "glass" if level >= 2 else style)
        side_window(s, x + w, y + 20, 10, 8, 8, style)
        chimney(s, x + w - 22, y + d / 2 - 3, h + 8, 18)
        if level >= 2:  # varal com roupas
            ax = x + w + 6
            box(s, ax + 2, y + d + 10, 0, 1, 1, 22, None, flat(C["wood"], 0.8), None)
            box(s, ax + 28, y + d + 10, 0, 1, 1, 22, None, flat(C["wood"], 0.8), None)
            s.face((ax + 2, y + d + 10.5, 21), (1, 0, 0), (0, 0, 1), 26, 1, flat(C["metal"], 0.9), bias=4)
            for i, c in enumerate((C["cloth1"], C["cloth2"], C["cloth3"])):
                s.face((ax + 5 + i * 8, y + d + 10.6, 14), (1, 0, 0), (0, 0, 1), 5, 7, flat(c, LIGHT["left"]), bias=5)
        if level >= 3:
            water_tank(s, x + 14, y + 14, h + 10)
    elif fid == "workshop":
        roller_door(s, x + 8, fy, 34, h - 6, 0.35 if level >= 3 else 0.0)
        for wx in range(x + 52, x + w - 10, 16):
            front_window(s, wx, fy, 10, 10, 7, style)
        # placa com chave inglesa
        s.face((x + 54, fy + 0.7, h - 7), (1, 0, 0), (0, 0, 1), 22, 6,
               lambda a, b: C["outline"] if a < 1 or a > 21 or b < 1 or b > 5
               else (shade(C["metal"], 0.5) if 2 < b < 4 and 4 < a < 18 else (200, 186, 140)))
        barrel(s, x - 4, fy + 4, C["rust"])
        if level >= 2:
            for i in range(3):  # pneus empilhados
                box(s, x + 46, fy + 6, i * 3, 8, 8, 3, flat((36, 36, 38), 1.2), flat((36, 36, 38)), flat((30, 30, 32)))
        if level >= 3:
            antenna(s, x + w - 10, y + d / 2, h + 18)
    elif fid == "logistics":
        roller_door(s, x + 6, fy, 26, h - 6, 0.0)
        roller_door(s, x + 38, fy, 26, h - 6, 0.5 if level >= 2 else 0.0)
        for i, dx in enumerate((x + 16, x + 48)):
            s.face((dx, fy + 0.7, h - 4), (1, 0, 0), (0, 0, 1), 6, 3, flat(C["paint"]))
        for wx in range(x + 72, x + w - 8, 14):
            front_window(s, wx, fy, 10, 9, 7, style)
        crate(s, x - 2, fy + 6)
        if level >= 2:
            crate(s, x + 70, fy + 8)
            crate(s, x + 82, fy + 8, size=8)
            crate(s, x + 74, fy + 8, 10, 8)
        if level >= 3:
            camo_net(s, x + 6, y + 6, h + 4, 44, 30, rng)
            antenna(s, x + w - 10, y + 10, h + 2)

    elif fid == "research":
        front_door(s, x + 10, fy, 12, 18, (70, 86, 96))
        for wx in range(x + 30, x + w - 8, 12):
            front_window(s, wx, fy, 9, 8, 9, style)
        for wy in (10, 26):
            side_window(s, x + w, y + wy, 9, 8, 8, style)
        # placa de risco biológico
        s.face((x + 4, fy + 0.7, h - 9), (1, 0, 0), (0, 0, 1), 5, 5,
               lambda a, b: C["outline"] if abs(a - 2.5) + abs(b - 2.5) < 1.2 else C["paint"])
        box(s, x + 12, y + 10, h + 3, 9, 6, 4, flat(C["metal"], 1.1), flat(C["metal"], LIGHT["left"]),
            flat(C["metal"], LIGHT["right"]))  # ar-condicionado
        if level >= 2:
            crate(s, x + w - 4, fy + 6, size=8)
            barrel(s, x + w + 6, fy + 6, (70, 96, 110))
        if level >= 3:
            # antena parabólica na laje
            box(s, x + w - 24, y + 14, h + 3, 2, 2, 8, None, flat(C["metal"], 0.8), flat(C["metal"], 0.6))
            s.face((x + w - 34, y + 20, h + 6), (1, 0, 0), (0, -0.35, 0.94), 20, 18,
                   lambda a, b: (shade((200, 200, 192), 1.05 if math.hypot(a - 10, b - 9) < 5 else 0.88)
                                 if math.hypot(a - 10, b - 9) > 1.5 else C["outline"])
                   if math.hypot(a - 10, b - 9) < 9.5 else None, bias=25)
            antenna(s, x + 20, y + 12, h + 3, 26)

    if level >= 4 and fid not in ("logistics", "research"):
        v = front_slope(d, 18)
        solar(s, x + 50, y + d / 2 + v[1] * 3, h + 18 + v[2] * 3, 30, 14, v)
    if level >= 4 and fid == "logistics":
        solar(s, x + 56, y + 10, h, 30, 14)
    if level >= 5:
        sandbags(s, 0, FOOT_D - 10, 6, 3)
        sandbags(s, FOOT_W - 50, FOOT_D - 10, 6, 3)
        lamp(s, 2, FOOT_D - 20)
        lamp(s, FOOT_W - 6, FOOT_D - 20)
    if level == 1:
        debris(s, x - 6, fy + 2, x + w + 6, fy + 14, rng, 40)
        weeds(s, x - 6, fy + 2, x + w + 6, fy + 16, rng, 8)
    s.outline()
    return s.img


# ------------------------------------------------------------------ fortificações

# Guarita do portão norte: área de 3 × 1 ladrilhos (96 × 32) ao longo de x, na mesma
# tela das instalações (canto norte em ORIGIN). A cerca em volta da base troca de visual
# com o nível (wall_<n>_x/y), em BaseScreen.
GATE_W, GATE_D = 96, 32


def concrete_barrier(s, x, y, length, along="x", h=8):
    """Barreiras de concreto (tipo jersey) em fila."""
    for i in range(0, length, 12):
        bx, by = (x + i, y) if along == "x" else (x, y + i)
        bw, bd = (11, 6) if along == "x" else (6, 11)
        box(s, bx, by, 0, bw, bd, h, flat((150, 146, 136), 1.05),
            lambda a, b: shade((150, 146, 136), LIGHT["left"] * (0.85 if b < 2 else 1)),
            flat((150, 146, 136), LIGHT["right"]))


def wire_coil(s, x0, x1, y, z):
    for x in range(int(x0), int(x1)):
        for k in range(3):
            ang = (x * 1.3 + k * 2.1)
            s.dot(x, y + math.cos(ang) * 1.5, z + 1.5 + math.sin(ang) * 1.5, shade(C["metal"], 1.1), 8)


def tower(s, x, y, h, rng):
    for lx, ly in ((0, 0), (10, 0), (0, 10), (10, 10)):
        box(s, x + lx, y + ly, 0, 2, 2, h, None, flat(C["concrete"], 0.85), flat(C["concrete"], 0.65))
    box(s, x - 1, y - 1, h, 14, 14, 8, flat(C["concrete"], 1.05), concrete(C["concrete"], LIGHT["left"], rng, 8),
        concrete(C["concrete"], LIGHT["right"], rng, 8))
    s.face((x + 3, y + 13 + 0.6, h + 3), (1, 0, 0), (0, 0, 1), 7, 3, flat(C["char"]))  # seteira
    gable(s, x - 1, y - 1, h + 8, 14, 14, 5, corrugated(C["olive"], LIGHT["left"], rng, 0.1),
          corrugated(C["olive"], 1.0, rng, 0.1), flat(C["concrete"], LIGHT["right"]), eave=2)


def fortification(level, rng):
    s = Iso(IMG_W, IMG_H, *ORIGIN)
    mid = GATE_W / 2
    if level == 0:  # portão arrombado: postes quebrados, barreira caída, entulho
        for px in (8, GATE_W - 14):
            box(s, px, 10, 0, 6, 6, rng.randint(6, 12), flat(C["concrete"], 1.0), flat(C["concrete"], LIGHT["left"]),
                flat(C["concrete"], LIGHT["right"]))
        box(s, mid - 20, 18, 0, 34, 3, 2, flat(C["red"], 0.9), flat((200, 196, 186), LIGHT["left"]), None)
        debris(s, 4, 4, GATE_W - 4, GATE_D, rng, 70)
        rubble_pile(s, 20, 20, 6, rng)
        weeds(s, 2, 2, GATE_W, GATE_D, rng, 10)
    if level >= 1:  # sacos de areia nos lados e cancela
        sandbags(s, 0, 12, 4, 3 if level == 1 else 2)
        sandbags(s, GATE_W - 32, 12, 4, 3 if level == 1 else 2)
        box(s, 34, 13, 0, 3, 3, 9, None, flat(C["paint"], 0.9), flat(C["paint"], 0.7))
        box(s, 36, 14, 8, 28, 2, 2, flat((200, 196, 186), 1.1),
            lambda a, b: shade(C["red"] if (int(a) // 4) % 2 else (210, 206, 196), LIGHT["left"]), None)
    if level >= 2:  # barreiras de concreto e portão de chapa
        concrete_barrier(s, 0, 4, 34)
        concrete_barrier(s, GATE_W - 34, 4, 34)
        box(s, mid - 14, 6, 0, 2, 2, 16, None, flat(C["metal"], 0.8), flat(C["metal"], 0.6))
        box(s, mid + 12, 6, 0, 2, 2, 16, None, flat(C["metal"], 0.8), flat(C["metal"], 0.6))
        s.face((mid - 12, 6.5, 0), (1, 0, 0), (0, 0, 1), 24, 14,
               lambda a, b: shade(C["steel"], LIGHT["left"] * (1.1 if int(a) % 4 == 0 else 0.95)), bias=-2)
        tower(s, -6, 0, 20, rng)
    if level >= 3:  # segunda torre, arame farpado e holofotes
        tower(s, GATE_W - 8, 0, 20, rng)
        wire_coil(s, 0, 34, 6, 8)
        wire_coil(s, GATE_W - 34, GATE_W, 6, 8)
        lamp(s, mid - 18, 20, 30)
        lamp(s, mid + 16, 20, 30)
    s.outline()
    return s.img


def wall(s, length, along, level):
    """Trecho de muro (nível 2: concreto; 3: concreto com arame farpado)."""
    rng = random.Random(f"wall-{along}-{level}")
    def panel(light):
        return lambda a, b: shade((136, 132, 122), light * (0.82 if int(a) % 16 == 15 or b < 1.5 else
                                                           (0.92 if rng.random() < 0.05 else 1.0)))
    if along == "x":
        box(s, 0, 0, 0, length, 3, 16, flat((150, 146, 136), 1.0), panel(LIGHT["left"]), panel(LIGHT["right"]))
        if level >= 3:
            wire_coil(s, 0, length, 1.5, 16)
    else:
        box(s, 0, 0, 0, 3, length, 16, flat((150, 146, 136), 1.0), panel(LIGHT["left"]), panel(LIGHT["right"]))
        if level >= 3:
            for y in range(length):
                for k in range(3):
                    ang = y * 1.3 + k * 2.1
                    s.dot(1.5 + math.cos(ang) * 1.5, y, 17.5 + math.sin(ang) * 1.5, shade(C["metal"], 1.1), 8)


def wall_image(along, level):
    s = item_canvas(64, 3, 24) if along == "x" else item_canvas(3, 64, 24)
    wall(s, 64, along, level)
    s.outline()
    return s.img


# ------------------------------------------------------------------ horta

def raised_bed(s, x, y, w, d, planted, crop, rng):
    def side(light):
        return lambda a, b: shade(C["wood"], light * (0.75 if int(a) % 8 == 7 else 1))
    box(s, x, y, 0, w, d, 6, lambda a, b: shade(C["soil"], 0.8 if int(b) % 4 == 0 else 1), side(LIGHT["left"]),
        side(LIGHT["right"]))
    if not planted:
        weeds(s, x + 2, y + 2, x + w - 2, y + d - 2, rng, 3)
        return
    for py in range(int(y) + 3, int(y + d) - 2, 5):
        for px in range(int(x) + 3, int(x + w) - 2, 6):
            if crop == "leaf":
                for k in range(12):
                    ang = rng.random() * math.tau
                    s.dot(px + math.cos(ang) * 2, py + math.sin(ang) * 2, 6 + rng.random() * 3,
                          C["leaf_hi"] if k % 3 == 0 else C["leaf"], 8)
            elif crop == "tomato":
                for k in range(8):
                    s.dot(px, py, 6 + k, C["leaf"], 8)
                s.dot(px + 1, py, 11, C["red"], 9)
                s.dot(px - 1, py, 9, C["red"], 9)
            else:  # milho
                for k in range(12):
                    s.dot(px, py, 6 + k, C["leaf_hi"] if k > 8 else C["leaf"], 8)
                s.dot(px + 1, py, 14, C["paint"], 9)


def greenhouse(s, x, y, w, d, h):
    glass = lambda light: (lambda a, b: (*shade((150, 186, 190), light), 255) if int(a) % 8 and int(b) % 6
                           else shade(C["metal"], light * 1.1))
    box(s, x, y, 0, w, d, h, None, glass(LIGHT["left"]), glass(LIGHT["right"]))
    gable(s, x, y, h, w, d, 8, glass(1.05), glass(1.15), glass(LIGHT["right"]), eave=1)


def farm(level, rng):
    s = Iso(IMG_W, IMG_H, *ORIGIN)
    # terra lavrada
    s.face((0, 0, 0), (1, 0, 0), (0, 1, 0), FOOT_W, FOOT_D,
           lambda a, b: shade(C["mud"], 0.85 if int(b) % 6 < 2 else (1.08 if rng.random() < 0.05 else 1.0)))
    slots = [(8, 10), (58, 10), (108, 10), (8, 52), (58, 52)]
    crops = ["leaf", "tomato", "corn", "leaf", "tomato"]
    for i, (bx, by) in enumerate(slots):
        if level == 0 and i % 2 == 1:
            debris(s, bx, by, bx + 40, by + 26, rng, 30)
            continue
        if level >= 4 and i == 4:
            continue  # lugar da estufa
        raised_bed(s, bx, by, 40, 28, i < level, crops[i], rng)
    for x in range(0, FOOT_W, 10):  # cerca no fundo
        if level == 0 and 60 < x < 110:
            continue
        box(s, x, 0, 0, 2, 2, 12, flat(C["wood"], 1.1), flat(C["wood"], LIGHT["left"]), flat(C["wood"], LIGHT["right"]))
    s.face((0, 1, 8), (1, 0, 0), (0, 0, 1), FOOT_W if level else 60, 2, flat(C["wood"], 0.9))
    if level == 0:
        weeds(s, 4, 4, FOOT_W - 4, FOOT_D - 4, rng, 60)
    if level >= 2:
        crate(s, 110, 66)
    if level >= 3:
        water_tank(s, 140, 52, 0)
    if level >= 4:
        greenhouse(s, 58, 50, 44, 34, 18)
    if level >= 5:
        box(s, 120, 84, 0, 2, 2, 22, None, flat(C["wood"], 0.8), flat(C["wood"], 0.6))  # espantalho
        box(s, 114, 84, 14, 14, 2, 2, None, flat(C["wood"], 0.8), None)
        box(s, 117, 84, 10, 8, 3, 8, None, flat(C["cloth1"], LIGHT["left"]), flat(C["cloth1"], LIGHT["right"]))
        sandbags(s, 0, FOOT_D - 8, 7, 1)
    s.outline()
    return s.img


# ------------------------------------------------------------------ chão (ladrilhos 64 × 32)

# (id do ladrilho, kind para o jogo, gerador)
TERRAIN = ["grass", "grass2", "mud", "mud2", "concrete", "concrete2", "asphalt", "asphalt_line_x",
           "asphalt_line_y", "gravel"]
TERRAIN_KIND = {"grass": "grass", "grass2": "grass", "mud": "dirt", "mud2": "dirt", "concrete": "concrete",
                "concrete2": "concrete", "asphalt": "asphalt", "asphalt_line_x": "asphalt",
                "asphalt_line_y": "asphalt", "gravel": "dirt"}


def terrain_tile(name, rng):
    s = Iso(64, 32, 32, 0)
    base = {"grass": (80, 84, 52), "mud": C["mud"], "concrete": C["concrete"], "asphalt": (46, 45, 44),
            "gravel": (90, 84, 74)}[name.rstrip("2").replace("_line_x", "").replace("_line_y", "")]
    crack = [(rng.uniform(4, 20), rng.uniform(4, 20))] if rng.random() < 0.5 else []

    def f(a, b):
        n = rng.randint(-5, 5)
        c = tuple(max(0, min(255, v + n)) for v in base)
        if name.startswith("concrete"):
            if a < 0.6 or b < 0.6:
                return shade(base, 0.8)  # junta das placas
            for cx, cy in crack:
                if abs((a - cx) - (b - cy) * 0.6) < 0.5 and cx <= a <= cx + 10:
                    return shade(base, 0.72)
            if name == "concrete2" and ((a - 20) ** 2 + (b - 12) ** 2) < 30:
                return shade(c, 0.86)  # mancha de óleo
            if rng.random() < 0.03:
                return shade(base, 0.9)
        elif name.startswith("grass"):
            r = rng.random()
            if r < 0.10:
                return (60, 64, 40)
            if r < 0.14:
                return (100, 102, 62)
            if name == "grass2" and r < 0.22:
                return shade(C["mud"], 1.0)
        elif name.startswith("mud"):
            if name == "mud2" and abs(b - 12) < 1 or abs(b - 20) < 1:
                return shade(base, 0.78)  # marcas de pneu
            if rng.random() < 0.06:
                return shade(base, 0.75)
        elif name.startswith("asphalt"):
            if name == "asphalt_line_x" and 14.5 < b < 17 and int(a) % 16 < 9 and rng.random() > 0.15:
                return C["paint"]
            if name == "asphalt_line_y" and 14.5 < a < 17 and int(b) % 16 < 9 and rng.random() > 0.15:
                return C["paint"]
            if rng.random() < 0.02:
                return (34, 33, 32)
        elif name == "gravel" and rng.random() < 0.3:
            return shade(base, rng.choice((0.75, 1.15)))
        return c
    s.face((0, 0, 0), (1, 0, 0), (0, 1, 0), 32, 32, f, 0.5)
    return s.img


# ------------------------------------------------------------------ decoração

def item_canvas(fw, fd, height, margin=4):
    """Tela para um item de área fw × fd: o canto sul da área fica no pé (centro de baixo)."""
    w = 2 * max(fw, fd) + 2 * margin
    h = int((fw + fd) / 2 + height + margin)
    return Iso(w, h, w // 2 - (fw - fd), h - 1 - (fw + fd) / 2)


def it_tent(rng):
    s = item_canvas(34, 24, 22)
    gable(s, 2, 2, 0, 30, 20, 16, lambda a, b: shade(C["canvas"], LIGHT["left"] * (0.9 if int(a) % 9 == 0 else 1)),
          flat(C["canvas"], 1.0),
          lambda a, b: shade(C["canvas"], 0.45) if 3 < b < 13 and abs(a - 10) < 3 else shade(C["canvas"], LIGHT["right"]),
          eave=0)
    return s


def it_truck(rng):
    s = item_canvas(50, 18, 22)
    box(s, 0, 1, 4, 34, 16, 14, corrugated(C["canvas"], 1.0, rng, 0),
        lambda a, b: shade(C["canvas"], LIGHT["left"] * (0.85 if int(a) % 7 == 0 else 1)), flat(C["canvas"], LIGHT["right"]))
    box(s, 36, 2, 4, 12, 14, 12, flat(C["olive"], 1.05), flat(C["olive"], LIGHT["left"]),
        lambda a, b: C["glass"] if b > 6 and 2 < a < 12 else shade(C["olive"], LIGHT["right"]))
    box(s, 0, 1, 2, 48, 16, 2, None, flat((40, 40, 38)), flat((34, 34, 32)))
    for wx in (6, 26, 40):
        box(s, wx, 16, 0, 6, 2, 6, None, flat((30, 30, 30)), None)
    return s


def it_jeep(rng):
    s = item_canvas(26, 14, 16)
    box(s, 0, 1, 3, 26, 12, 6, flat(C["olive"], 1.1), flat(C["olive"], LIGHT["left"]), flat(C["olive"], LIGHT["right"]))
    box(s, 8, 2, 9, 4, 10, 5, None, flat(C["glass"], 1.0), None)
    for wx in (3, 18):
        box(s, wx, 12, 0, 5, 2, 5, None, flat((30, 30, 30)), None)
    return s


def it_wreck_car(rng):
    s = item_canvas(26, 14, 12)
    rusty = lambda light: (lambda a, b: shade(C["rust"] if rng.random() < 0.5 else (90, 60, 50), light))
    box(s, 0, 1, 1, 26, 12, 6, rusty(1.0), rusty(LIGHT["left"]), rusty(LIGHT["right"]))
    box(s, 7, 2, 7, 12, 10, 4, flat(C["char"]), flat(C["char"], 0.8), flat(C["char"], 0.6))
    return s


def it_watchtower(rng):
    s = item_canvas(18, 18, 56)
    for lx, ly in ((1, 1), (15, 1), (1, 15), (15, 15)):
        box(s, lx, ly, 0, 2, 2, 34, None, flat(C["wood"], 0.8), flat(C["wood"], 0.6))
    box(s, 0, 0, 34, 18, 18, 8, flat(C["wood"], 1.1),
        lambda a, b: shade(C["wood"], LIGHT["left"] * (0.7 if int(a) % 4 == 3 else 1)),
        lambda a, b: shade(C["wood"], LIGHT["right"] * (0.7 if int(a) % 4 == 3 else 1)))
    gable(s, 0, 0, 46, 18, 18, 7, corrugated(C["olive"], LIGHT["left"], rng, 0.2), corrugated(C["olive"], 1.0, rng, 0.2),
          flat(C["wood"], LIGHT["right"]), eave=2)
    return s


def it_crates(rng):
    s = item_canvas(22, 12, 22)
    crate(s, 0, 1)
    crate(s, 11, 1)
    crate(s, 5, 1, 10)
    return s


def it_barrels(rng):
    s = item_canvas(16, 16, 14)
    barrel(s, 0, 8, C["olive"])
    barrel(s, 8, 8, C["rust"])
    barrel(s, 4, 0, C["olive_dk"])
    return s


def it_generator(rng):
    s = item_canvas(20, 12, 16)
    box(s, 0, 0, 0, 20, 12, 10, flat(C["paint"], 0.9), flat(C["paint"], LIGHT["left"] * 0.85),
        flat(C["paint"], LIGHT["right"] * 0.85))
    box(s, 14, 4, 10, 2, 2, 5, None, flat(C["metal"], 0.7), flat(C["metal"], 0.5))
    return s


def foliage(s, cx, cy, cz, r, rng, color=(58, 76, 44)):
    for _ in range(int(r * r * 10)):
        u, v, w = rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)
        if u * u + v * v + w * w > 1:
            continue
        light = 0.62 + 0.42 * max(0, (-u - v + w) / 1.7)
        s.dot(cx + u * r, cy + v * r, cz + w * r * 0.8, shade(color, light * rng.uniform(0.85, 1.1)), 30 + u * r + v * r)


def it_tree(rng):
    s = item_canvas(12, 12, 46)
    box(s, 5, 5, 0, 3, 3, 18, None, flat(C["wood"], 0.8), flat(C["wood"], 0.6))
    foliage(s, 6.5, 6.5, 28, 11, rng)
    return s


def it_dead_tree(rng):
    s = item_canvas(12, 12, 40)
    box(s, 5, 5, 0, 2, 2, 26, None, flat(C["wood"], 0.7), flat(C["wood"], 0.5))
    for i, (dx, dy, z) in enumerate(((4, 0, 14), (-3, 2, 18), (2, -4, 22), (-2, -2, 26))):
        for k in range(8):
            s.dot(6 + dx * k / 6, 6 + dy * k / 6, z + k * 0.8, shade(C["wood"], 0.6), 30)
    return s


def it_bush(rng):
    s = item_canvas(12, 12, 12)
    foliage(s, 6, 6, 4, 6, rng, (64, 80, 46))
    return s


def it_lamp(rng):
    s = item_canvas(6, 6, 42)
    lamp(s, 2, 2, 36)
    return s


def it_barrier(rng):
    s = item_canvas(24, 6, 10)
    box(s, 0, 0, 0, 24, 6, 7, flat((150, 146, 136), 1.05),
        lambda a, b: shade(C["red"] if (int(a) // 4) % 2 and b > 3 else (150, 146, 136), LIGHT["left"]),
        flat((150, 146, 136), LIGHT["right"]))
    return s


def it_campfire(rng):
    s = item_canvas(12, 12, 10)
    for k in range(16):  # pedras em círculo
        ang = k / 16 * math.tau
        s.dot(6 + math.cos(ang) * 5, 6 + math.sin(ang) * 5, 0.5, C["rubble_hi"] if k % 2 else C["rubble"], 2)
    for k in range(6):
        box(s, 4 + (k % 3), 4 + k // 3, 0, 4, 1, 1, None, flat(C["wood"], 0.7), None)
    for k in range(30):  # chama
        s.dot(6 + rng.uniform(-2, 2), 6 + rng.uniform(-2, 2), 1 + rng.random() * 6,
              rng.choice(((255, 196, 90), (240, 130, 50), (255, 230, 150))), 40)
    return s


def it_tires(rng):
    s = item_canvas(12, 12, 12)
    for i in range(3):
        box(s, 2, 2, i * 3, 8, 8, 3, flat((36, 36, 38), 1.2), flat((36, 36, 38)), flat((30, 30, 32)))
    return s


def it_target(rng):
    s = item_canvas(10, 4, 26)
    box(s, 4, 1, 0, 2, 2, 12, None, flat(C["wood"], 0.8), flat(C["wood"], 0.6))
    s.face((0, 2.5, 12), (1, 0, 0), (0, 0, 1), 10, 10,
           lambda a, b: (C["red"] if int(math.hypot(a - 5, b - 5)) % 3 == 0 else (220, 210, 190))
           if math.hypot(a - 5, b - 5) < 5 else None, bias=4)
    return s


def it_sandbags_x(rng):
    s = item_canvas(32, 6, 16)
    sandbags(s, 0, 0, 4, 3)
    return s


def it_sandbags_y(rng):
    s = item_canvas(6, 32, 16)
    sandbags(s, 0, 0, 4, 3, along="y")
    return s


def it_gate(rng):
    """Portão do posto ocupado (ADR-066, nível 3): dois pilares de concreto, cancela listrada."""
    s = item_canvas(40, 8, 30)
    for px in (0, 32):
        box(s, px, 1, 0, 8, 6, 24, flat(C["concrete"], 1.05), concrete(C["concrete"], LIGHT["left"], rng, 8),
            concrete(C["concrete"], LIGHT["right"], rng, 8))
    box(s, 8, 3, 14, 24, 2, 3, flat(C["paint"], 1.0),
        lambda a, b: C["paint"] if (int(a) // 4) % 2 else shade((220, 220, 210), LIGHT["left"]),
        flat(C["paint"], LIGHT["right"]))
    return s


def it_post_flag(rng):
    """Mastro com a bandeira do posto ocupado."""
    s = item_canvas(18, 4, 50)
    flag(s, 0, 1)
    return s


def fence(s, length, along):
    for i in range(0, length + 1, 16):
        px, py = (i, 0) if along == "x" else (0, i)
        box(s, px, py, 0, 2, 2, 20, None, flat(C["metal"], 0.7), flat(C["metal"], 0.5))
    mesh = lambda a, b: shade(C["metal"], 0.85) if (int(a) + int(b)) % 4 == 0 or (int(a) - int(b)) % 4 == 0 else None
    if along == "x":
        s.face((0, 1, 4), (1, 0, 0), (0, 0, 1), length, 14, mesh, bias=-1)
        for i in range(0, length, 3):  # arame farpado no topo
            s.dot(i, 1, 20 + (i // 3) % 2, C["metal"], 5)
    else:
        s.face((1, 0, 4), (0, 1, 0), (0, 0, 1), length, 14, mesh, bias=-1)
        for i in range(0, length, 3):
            s.dot(1, i, 20 + (i // 3) % 2, C["metal"], 5)


def it_fence_x(rng):
    s = item_canvas(64, 2, 24)
    fence(s, 64, "x")
    return s


def it_fence_y(rng):
    s = item_canvas(2, 64, 24)
    fence(s, 64, "y")
    return s


def it_helipad(rng):
    s = item_canvas(64, 64, 2)
    def f(a, b):
        d = math.hypot(a - 32, b - 32)
        if d > 31:
            return None
        if 27 < d < 29.5:
            return C["paint"]
        hx, hy = abs(a - 32), abs(b - 32)
        if (8 < hx < 12 and hy < 13) or (hx < 10 and hy < 2):
            return (220, 214, 196)
        return shade((86, 84, 78), 0.95 if rng.random() < 0.08 else 1)
    s.face((0, 0, 0.3), (1, 0, 0), (0, 1, 0), 64, 64, f)
    return s


def it_oil_stain(rng):
    s = item_canvas(20, 14, 2)
    s.face((0, 0, 0.2), (1, 0, 0), (0, 1, 0), 20, 14,
           lambda a, b: (24, 24, 26, 150) if ((a - 10) / 10) ** 2 + ((b - 7) / 7) ** 2 < 1 - rng.random() * 0.3 else None)
    return s


DECOR = {
    # nome: (função, área fw, área fd, plano no chão?)
    "tent": (it_tent, 34, 24, False), "truck": (it_truck, 50, 18, False), "jeep": (it_jeep, 26, 14, False),
    "wreck_car": (it_wreck_car, 26, 14, False), "watchtower": (it_watchtower, 18, 18, False),
    "crates": (it_crates, 22, 12, False), "barrels": (it_barrels, 16, 16, False),
    "generator": (it_generator, 20, 12, False), "tree": (it_tree, 12, 12, False),
    "dead_tree": (it_dead_tree, 12, 12, False), "bush": (it_bush, 12, 12, False), "lamp": (it_lamp, 6, 6, False),
    "barrier": (it_barrier, 24, 6, False), "campfire": (it_campfire, 12, 12, False),
    "tires": (it_tires, 12, 12, False), "target": (it_target, 10, 4, False),
    "sandbags_x": (it_sandbags_x, 32, 6, False), "sandbags_y": (it_sandbags_y, 6, 32, False),
    "fence_x": (it_fence_x, 64, 2, False), "fence_y": (it_fence_y, 2, 64, False),
    "helipad": (it_helipad, 64, 64, True), "oil_stain": (it_oil_stain, 20, 14, True),
    "gate": (it_gate, 40, 8, False), "post_flag": (it_post_flag, 18, 4, False),
}


def decor_image(name):
    fn, _, _, _ = DECOR[name]
    s = fn(random.Random(name))
    s.outline()
    return s.img


# ------------------------------------------------------------------ mapa da base (Tiled)

MAP_N = 20  # 20 × 20 ladrilhos


def terrain_at(tx, ty, rng):
    if tx in (0, MAP_N - 1) or ty in (0, MAP_N - 1):
        return "grass2" if rng.random() < 0.3 else "grass"
    if ty in (9, 10, 11) or tx in (9, 10, 11):
        if ty == 10 and tx not in (9, 10, 11):
            return "asphalt_line_x"
        if tx == 10 and ty not in (9, 10, 11):
            return "asphalt_line_y"
        return "asphalt"
    if tx >= 12 and ty <= 8:  # acampamento e horta: terra
        return "mud2" if rng.random() < 0.25 else "mud"
    if tx >= 12 and ty >= 12 and (tx + ty) % 7 == 0:
        return "gravel"
    return "concrete2" if rng.random() < 0.12 else "concrete"


# Instalações: id → canto norte em ladrilhos (área 5 × 3).
FACILITY_TILES = {"barracks": (2, 1), "shelter": (2, 5), "farm": (13, 1), "workshop": (2, 13), "logistics": (2, 16),
                  "research": (13, 12)}
# Fortificações: a guarita no vão da cerca do portão norte (canto norte, em unidades do mundo).
GATE_POS = (288, 22)

# Decoração: (nome, x, y) em unidades do mundo = posição do pé (canto sul da área).
# Nada pode cobrir os pontos onde os moradores param (residents_layer.gd: portas, fogueira,
# fileiras da Horta, postos do portão e pátio).
BASE_LAYOUT = [
    # acampamento (quadrante nordeste)
    # barracas fora da roda da fogueira e da faixa de trabalho da Horta (as figuras ficam visíveis)
    ("tent", 404, 206), ("tent", 428, 176), ("tent", 452, 236), ("tent", 488, 278),
    ("campfire", 512, 224), ("crates", 590, 210), ("barrels", 590, 250), ("tree", 600, 160), ("bush", 420, 270),
    # pátio de veículos e heliponto (quadrante sudeste)
    ("truck", 486, 530), ("truck", 486, 562), ("jeep", 520, 505), ("generator", 592, 522), ("barrels", 600, 500),
    ("tires", 564, 488), ("tree", 590, 400), ("target", 560, 500),
    # entre as instalações
    ("crates", 214, 136), ("barrels", 208, 270), ("generator", 160, 276), ("wreck_car", 40, 580),
    ("tires", 60, 470), ("dead_tree", 56, 540), ("bush", 230, 450), ("crates", 360, 560), ("barrels", 232, 512),
    # postes ao longo das ruas
    ("lamp", 96, 300), ("lamp", 224, 300), ("lamp", 96, 380), ("lamp", 224, 380),
    ("lamp", 300, 96), ("lamp", 300, 224), ("lamp", 380, 96), ("lamp", 380, 224),
    ("lamp", 420, 300), ("lamp", 548, 380), ("lamp", 300, 460), ("lamp", 380, 548),
    # portões: barreiras, sacos de areia e torres
    ("barrier", 640 - 32, 330), ("watchtower", 606, 296), ("watchtower", 606, 380),
    ("sandbags_x", 120, 330), ("sandbags_y", 330, 120),
]
GROUND_DECOR = [("helipad", 590, 590), ("oil_stain", 330, 330), ("oil_stain", 500, 300), ("oil_stain", 300, 520)]


def fence_layout():
    """Cerca nas quatro bordas (ladrilho 1 e 19), com vãos nas ruas (ladrilhos 9–11)."""
    out = []
    lo, hi = 32, (MAP_N - 1) * 32
    for start in range(lo, hi, 64):
        gap = 9 * 32 <= start < 12 * 32 or 9 * 32 <= start + 64 <= 12 * 32
        if gap:
            continue
        out.append(("fence_x", start + 64, lo + 2))  # borda noroeste (y = 32)
        out.append(("fence_y", lo + 2, start + 64))  # borda sudoeste (x = 32)
        out.append(("fence_x", start + 64, hi + 2))  # borda sudeste
        out.append(("fence_y", hi + 2, start + 64))  # borda nordeste
    return out


def write_tilesets(root, decor_sizes):
    maps = root / "maps/base"
    maps.mkdir(parents=True, exist_ok=True)
    cols = 5
    rows = (len(TERRAIN) + cols - 1) // cols
    tiles = "\n".join(
        f' <tile id="{i}"><properties><property name="data_kind" value="{TERRAIN_KIND[n]}"/>'
        f'<property name="data_blocks" type="bool" value="false"/></properties></tile>'
        for i, n in enumerate(TERRAIN))
    (maps / "base_terrain_iso.tsx").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        f'<tileset version="1.10" tiledversion="1.12.2" name="base_terrain_iso" tilewidth="64" tileheight="32" '
        f'tilecount="{len(TERRAIN)}" columns="{cols}">\n'
        ' <grid orientation="isometric" width="64" height="32"/>\n'
        f' <image source="../../assets/base/tiles/base_terrain_iso.png" width="{cols * 64}" height="{rows * 32}"/>\n'
        f'{tiles}\n</tileset>\n')
    names = list(DECOR)
    items = "\n".join(
        f' <tile id="{i}" type="{n}">\n  <image source="../../assets/base/decor/{n}.png" '
        f'width="{decor_sizes[n][0]}" height="{decor_sizes[n][1]}"/>\n </tile>' for i, n in enumerate(names))
    mw = max(w for w, _ in decor_sizes.values())
    mh = max(h for _, h in decor_sizes.values())
    (maps / "base_decor_iso.tsx").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        f'<tileset version="1.10" tiledversion="1.12.2" name="base_decor_iso" tilewidth="{mw}" tileheight="{mh}" '
        f'tilecount="{len(names)}" columns="0" objectalignment="bottom">\n'
        ' <grid orientation="orthogonal" width="1" height="1"/>\n'
        f'{items}\n</tileset>\n')
    return names


def write_map(root, decor_sizes):
    names = write_tilesets(root, decor_sizes)
    rng = random.Random(2026)
    first_decor = len(TERRAIN) + 1
    rows = []
    for ty in range(MAP_N):
        rows.append(",".join(str(TERRAIN.index(terrain_at(tx, ty, rng)) + 1) for tx in range(MAP_N)))
    csv = ",\n".join(rows)
    oid = 1
    objs, ground_objs = [], []

    def obj(name, x, y):
        nonlocal oid
        w, h = decor_sizes[name]
        line = (f'  <object id="{oid}" name="{name}" gid="{first_decor + names.index(name)}" '
                f'x="{x}" y="{y}" width="{w}" height="{h}"/>')
        oid += 1
        return line

    for name, x, y in GROUND_DECOR:
        ground_objs.append(obj(name, x, y))
    fac = []
    for fid, (tx, ty) in FACILITY_TILES.items():
        fac.append(f'  <object id="{oid}" name="{fid}" type="instance" x="{tx * TILE}" y="{ty * TILE}" '
                   f'width="{FOOT_W}" height="{FOOT_D}"><properties><property name="facility_id" value="{fid}"/>'
                   f'<property name="res_path" type="file" value="../../scenes/base/facility_view.tscn"/>'
                   f'</properties></object>')
        oid += 1
    gx, gy = GATE_POS
    fac.append(f'  <object id="{oid}" name="fortification" type="instance" x="{gx}" y="{gy}" '
               f'width="{GATE_W}" height="{GATE_D}"><properties><property name="facility_id" value="fortification"/>'
               f'<property name="foot_w" type="int" value="{GATE_W}"/><property name="foot_d" type="int" value="{GATE_D}"/>'
               f'<property name="res_path" type="file" value="../../scenes/base/facility_view.tscn"/>'
               f'</properties></object>')
    oid += 1
    for name, x, y in BASE_LAYOUT + fence_layout():
        objs.append(obj(name, x, y))
    xml = ('<?xml version="1.0" encoding="UTF-8"?>\n'
           f'<map version="1.10" tiledversion="1.12.2" orientation="isometric" renderorder="right-down" '
           f'width="{MAP_N}" height="{MAP_N}" tilewidth="64" tileheight="32" infinite="0" nextlayerid="4" '
           f'nextobjectid="{oid}">\n'
           ' <tileset firstgid="1" source="base_terrain_iso.tsx"/>\n'
           f' <tileset firstgid="{first_decor}" source="base_decor_iso.tsx"/>\n'
           f' <layer id="1" name="ground" width="{MAP_N}" height="{MAP_N}">\n  <data encoding="csv">\n{csv}\n</data>\n </layer>\n'
           ' <objectgroup id="2" name="ground_decor">\n' + "\n".join(ground_objs) + '\n </objectgroup>\n'
           ' <objectgroup id="3" name="objects">\n' + "\n".join(fac + objs) + '\n </objectgroup>\n'
           '</map>\n')
    (root / "maps/base/base.tmx").write_text(xml)


# ------------------------------------------------------------------ mapa global

# Regiões (bounds de data/world/world.tres, em ladrilhos do mundo) e tipo de bairro.
WORLD_REGIONS = [
    ("industrial", (0, 0, 42, 47)), ("commercial", (45, 0, 40, 47)), ("residential", (88, 0, 40, 47)),
    ("military", (0, 50, 42, 46)), ("hospital", (45, 50, 40, 46)), ("outskirts", (88, 50, 40, 46)),
]
WORLD_SIZE = (128, 96)
WORLD_UNIT = 4  # 1 ladrilho do mundo = 4 unidades (tela: 8 × 4 px por ladrilho → K = 4)
WORLD_MARGIN = 8
WORLD_TOP = 48  # espaço acima para prédios altos


def world_origin():
    """Pixel do canto norte do mundo (0, 0) dentro da imagem do mapa global."""
    return (WORLD_SIZE[1] * WORLD_UNIT + WORLD_MARGIN, WORLD_TOP + WORLD_MARGIN)


def wbox(s, x, y, w, d, h, wall, roof, rng, roof_kind="flat", rise=4):
    """Prédio do mapa global (coordenadas em unidades do mundo)."""
    box(s, x, y, 0, w, d, h, None, lambda a, b: shade(wall, LIGHT["left"] * (0.8 if int(b) % 4 == 3 and h > 6 else 1)),
        lambda a, b: shade(wall, LIGHT["right"] * (0.8 if int(b) % 4 == 3 and h > 6 else 1)))
    if roof_kind == "gable":
        gable(s, x, y, h, w, d, rise, flat(roof, LIGHT["left"] * 1.05), flat(roof, 1.0), flat(wall, LIGHT["right"]), eave=1)
    else:
        s.face((x, y, h), (1, 0, 0), (0, 1, 0), w, d,
               lambda a, b: shade(roof, 0.85 if a < 1 or b < 1 or a > w - 1 or b > d - 1 else 1.0))


def rubble_block(s, x, y, w, d, rng):
    for _ in range(int(w * d * 0.8)):
        s.dot(x + rng.uniform(0, w), y + rng.uniform(0, d), rng.uniform(0, 3),
              rng.choice((C["rubble"], C["rubble_dk"], C["rubble_hi"], C["char"])), 2)


def wtree(s, x, y, rng, r=2.5):
    for _ in range(40):
        u, v, w = rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)
        if u * u + v * v + w * w > 1:
            continue
        s.dot(x + u * r, y + v * r, 3 + w * r, shade((58, 76, 44), 0.65 + 0.4 * max(0, -u - v + w) / 1.7), 10)


def district(s, kind, bx, by, bw, bd, rng):
    U = WORLD_UNIT
    x0, y0, x1, y1 = bx * U, by * U, (bx + bw) * U, (by + bd) * U
    ground = {"industrial": (82, 80, 74), "commercial": (88, 86, 80), "residential": (76, 82, 54),
              "military": (84, 86, 62), "hospital": (90, 90, 86), "outskirts": (82, 88, 54)}[kind]
    s.face((x0, y0, 0), (1, 0, 0), (0, 1, 0), x1 - x0, y1 - y0,
           lambda a, b: shade(ground, 0.9 if rng.random() < 0.08 else 1.0), 0.5)
    step = 8 * U  # quarteirão de 8 ladrilhos com rua de 2
    street = (52, 51, 50)
    for sx in range(x0, x1, step):
        s.face((sx, y0, 0.1), (1, 0, 0), (0, 1, 0), 2 * U, y1 - y0, lambda a, b: street, 0.5, bias=0.1)
    for sy in range(y0, y1, step):
        s.face((x0, sy, 0.1), (1, 0, 0), (0, 1, 0), x1 - x0, 2 * U, lambda a, b: street, 0.5, bias=0.1)
    for qx in range(x0 + 2 * U, x1 - 4, step):
        for qy in range(y0 + 2 * U, y1 - 4, step):
            qw, qd = min(6 * U, x1 - qx), min(6 * U, y1 - qy)
            if qw < 8 or qd < 8:
                continue
            ruined = rng.random() < 0.18
            if kind == "industrial":
                if ruined:
                    rubble_block(s, qx, qy, qw, qd, rng)
                    continue
                wbox(s, qx + 1, qy + 2, qw - 4, qd - 6, rng.randint(6, 12), (110, 104, 92), rng.choice(((96, 98, 96), (120, 74, 50), (88, 90, 84))), rng)
                if rng.random() < 0.6:
                    box(s, qx + qw - 4, qy + 2, 0, 2, 2, rng.randint(16, 26), flat((90, 70, 60), 1.1),
                        flat((110, 80, 66), LIGHT["left"]), flat((110, 80, 66), LIGHT["right"]))
                if rng.random() < 0.5:
                    wbox(s, qx + 2, qy + qd - 6, 5, 5, 6, (120, 124, 120), (140, 144, 140), rng)
            elif kind == "commercial":
                if ruined:
                    rubble_block(s, qx, qy, qw, qd, rng)
                    continue
                for (ox, oy, ww, dd) in ((0, 0, qw // 2 - 1, qd // 2 - 1), (qw // 2, 0, qw // 2 - 1, qd // 2 - 1),
                                         (0, qd // 2, qw - 1, qd // 2 - 1)):
                    if rng.random() < 0.85:
                        wbox(s, qx + ox, qy + oy, ww, dd, rng.randint(8, 28), rng.choice(((128, 122, 108), (110, 112, 112), (140, 130, 112))),
                             (92, 92, 90), rng)
            elif kind == "residential":
                for hx in range(qx, qx + qw - 7, 8):
                    for hy in range(qy, qy + qd - 7, 8):
                        r = rng.random()
                        if r < 0.12:
                            rubble_block(s, hx, hy, 7, 7, rng)
                        elif r < 0.25:
                            wtree(s, hx + 4, hy + 4, rng)
                        else:
                            roof = rng.choice(((120, 66, 52), (96, 70, 56), (82, 84, 84), (70, 60, 50)))
                            if rng.random() < 0.15:
                                roof = C["char"]
                            wbox(s, hx + 1, hy + 1, 6, 5, 4, (150, 138, 112), roof, rng, "gable", 3)
            elif kind == "military":
                if rng.random() < 0.3:
                    wbox(s, qx + 1, qy + 2, qw - 3, qd - 5, 9, C["olive"], C["olive_dk"], rng, "gable", 6)  # hangar
                else:
                    for i in range(3):
                        wbox(s, qx + 1, qy + 1 + i * 8, qw - 4, 5, 4, C["khaki"], C["olive"], rng, "gable", 3)
            elif kind == "hospital":
                if ruined:
                    rubble_block(s, qx, qy, qw, qd, rng)
                    continue
                if rng.random() < 0.35:  # estacionamento
                    s.face((qx, qy, 0.2), (1, 0, 0), (0, 1, 0), qw, qd,
                           lambda a, b: (220, 214, 196) if int(a) % 6 == 0 else (60, 60, 58), 0.5, bias=0.2)
                    continue
                h = rng.randint(10, 20)
                wbox(s, qx + 1, qy + 1, qw - 3, qd - 3, h, (176, 172, 160), (190, 186, 176), rng)
                cx, cy = qx + (qw - 3) / 2, qy + (qd - 3) / 2
                s.face((cx - 4, cy - 1, h + 0.2), (1, 0, 0), (0, 1, 0), 9, 3, flat(C["red"]), 0.5, bias=1)
                s.face((cx - 1, cy - 4, h + 0.2), (1, 0, 0), (0, 1, 0), 3, 9, flat(C["red"]), 0.5, bias=1)
            else:  # periferia: campos, casas soltas, árvores
                r = rng.random()
                if r < 0.45:
                    crop = rng.choice(((92, 100, 56), (110, 92, 60), (80, 92, 50)))
                    s.face((qx, qy, 0.2), (1, 0, 0), (0, 1, 0), qw, qd,
                           lambda a, b: shade(crop, 0.82 if int(b) % 3 == 0 else 1.0), 0.5, bias=0.2)
                elif r < 0.75:
                    wbox(s, qx + 4, qy + 4, 8, 6, 5, (150, 138, 112), (110, 70, 54), rng, "gable", 3)
                    for _ in range(3):
                        wtree(s, qx + rng.uniform(2, qw - 2), qy + rng.uniform(2, qd - 2), rng)
                else:
                    for _ in range(6):
                        wtree(s, qx + rng.uniform(2, qw - 2), qy + rng.uniform(2, qd - 2), rng, 3)
    # carros abandonados nas ruas
    for _ in range(int(bw * bd / 60)):
        sx = x0 + rng.randrange(0, max(1, (x1 - x0) // step)) * step + 2
        sy = rng.uniform(y0, y1 - 4)
        col = rng.choice(((120, 60, 46), (70, 80, 90), (90, 90, 80), C["char"]))
        box(s, sx, sy, 0, 3, 5, 2, flat(col, 1.1), flat(col, LIGHT["left"]), flat(col, LIGHT["right"]))


def world_map():
    W = (WORLD_SIZE[0] + WORLD_SIZE[1]) * WORLD_UNIT + 2 * WORLD_MARGIN
    H = (WORLD_SIZE[0] + WORLD_SIZE[1]) * WORLD_UNIT // 2 + WORLD_TOP + 2 * WORLD_MARGIN
    s = Iso(W, H, *world_origin())
    rng = random.Random(7)
    U = WORLD_UNIT
    s.face((0, 0, 0), (1, 0, 0), (0, 1, 0), WORLD_SIZE[0] * U, WORLD_SIZE[1] * U,
           lambda a, b: shade((48, 47, 46), 0.9 if rng.random() < 0.06 else 1.0), 0.5, bias=-1)  # avenidas
    for kind, (bx, by, bw, bd) in WORLD_REGIONS:
        district(s, kind, bx, by, bw, bd, rng)
    for gx in (42, 85):  # faixa das avenidas
        for y in range(0, WORLD_SIZE[1] * U, 10):
            s.face((gx * U + 5.5, y, 0.2), (1, 0, 0), (0, 1, 0), 1, 5, flat(C["paint"]), 0.5, bias=0.3)
    for x in range(0, WORLD_SIZE[0] * U, 10):
        s.face((x, 47 * U + 5.5, 0.2), (1, 0, 0), (0, 1, 0), 5, 1, flat(C["paint"]), 0.5, bias=0.3)
    s.outline()
    return s.img


def location_icon(type_id):
    """Ícone 20 × 20 do tipo de local (pixel art plana, fundo transparente)."""
    img = Image.new("RGBA", (20, 20), (0, 0, 0, 0))
    px = img.load()

    def r(x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px[x, y] = (*c, 255)
    dark, light = (24, 24, 22), (232, 226, 206)
    if type_id == "military_base":  # estrela
        pts = [(10, 2), (12, 8), (18, 8), (13, 12), (15, 18), (10, 14), (5, 18), (7, 12), (2, 8), (8, 8)]
        from PIL import ImageDraw
        ImageDraw.Draw(img).polygon(pts, fill=(*light, 255), outline=(*dark, 255))
    elif type_id == "fuel_station":  # bomba de combustível
        r(5, 4, 12, 17, light); r(6, 5, 11, 9, dark); r(13, 7, 15, 8, light); r(15, 8, 16, 14, light)
        r(4, 17, 13, 18, dark)
    elif type_id == "industrial_district":  # fábrica com chaminé
        r(3, 10, 17, 17, light); r(13, 3, 15, 10, light)
        for i in range(3):
            px[4 + i * 4, 9] = (*light, 255); px[5 + i * 4, 8] = (*light, 255)
        r(5, 13, 7, 15, dark); r(10, 13, 12, 15, dark)
    elif type_id == "supermarket":  # carrinho
        r(4, 6, 15, 12, light); r(2, 4, 5, 5, light); r(5, 8, 14, 8, dark); r(5, 10, 14, 10, dark)
        r(5, 15, 7, 17, light); r(12, 15, 14, 17, light)
    elif type_id == "abandoned_hospital":  # cruz
        r(8, 3, 11, 16, C["red"]); r(3, 8, 16, 11, C["red"])
    elif type_id == "research_facility":  # frasco
        r(8, 3, 11, 8, light); r(5, 9, 14, 16, light); r(6, 12, 13, 15, (150, 110, 200)); r(7, 2, 12, 3, light)
    elif type_id == "survivor_camp":  # barraca
        for y in range(5, 17):
            half = (y - 5) * 7 // 12
            r(10 - half, y, 10 + half, y, light)
        r(9, 11, 11, 16, dark)
    elif type_id == "rebel_stronghold":  # caveira simplificada
        r(5, 4, 14, 12, light); r(7, 12, 12, 15, light); r(7, 7, 8, 9, dark); r(11, 7, 12, 9, dark)
        r(9, 13, 10, 15, dark)
    else:  # desconhecido
        r(7, 4, 12, 5, light); r(12, 5, 13, 9, light); r(9, 9, 12, 10, light); r(9, 11, 10, 12, light); r(9, 15, 10, 16, light)
    # contorno escuro
    src = img.copy().load()
    for y in range(20):
        for x in range(20):
            if src[x, y][3] == 0 and any(0 <= x + dx < 20 and 0 <= y + dy < 20 and src[x + dx, y + dy][3] == 255
                                         and src[x + dx, y + dy][:3] != dark
                                         for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = (*dark, 255)
    return img


LOCATION_TYPES = ("military_base", "fuel_station", "industrial_district", "supermarket", "abandoned_hospital",
                  "research_facility", "survivor_camp", "rebel_stronghold", "unknown")


# ------------------------------------------------------------------ saída

FACILITIES = ("barracks", "shelter", "workshop", "logistics", "farm", "research", "fortification")
MAX_LEVEL = {"research": 3, "fortification": 3}


def lights_mask(render):
    """Imagem só com os pixels que mudam à noite (render() desenha com a NIGHT atual)."""
    global NIGHT
    NIGHT = False
    day = render()
    NIGHT = True
    night = render()
    NIGHT = False
    out = Image.new("RGBA", day.size, (0, 0, 0, 0))
    dp, np_, op = day.load(), night.load(), out.load()
    lit = 0
    for y in range(day.height):
        for x in range(day.width):
            if dp[x, y] != np_[x, y]:
                op[x, y] = np_[x, y]
                lit += 1
    return out if lit else None


def preview(path_out, images, cols, scale=2, bg=(30, 34, 28, 255)):
    w, h = images[0].size
    rows = (len(images) + cols - 1) // cols
    sheet = Image.new("RGBA", (w * cols, h * rows), bg)
    for i, im in enumerate(images):
        sheet.alpha_composite(im, ((i % cols) * w, (i // cols) * h))
    sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST).save(path_out)


def main(root, preview_dir=None, write_base_map=False):
    root = Path(root)
    fac_dir = root / "assets/base/facilities"
    tiles_dir = root / "assets/base/tiles"
    decor_dir = root / "assets/base/decor"
    for d in (fac_dir, tiles_dir, decor_dir):
        d.mkdir(parents=True, exist_ok=True)
    imgs = []
    for fid in FACILITIES:
        for level in range(MAX_LEVEL.get(fid, 5) + 1):
            rng = random.Random(f"{fid}-{level}")
            if fid == "farm":
                img = farm(level, rng)
            elif fid == "fortification":
                img = fortification(level, rng)
            else:
                img = facility(fid, level, rng)
            img.save(fac_dir / f"{fid}_{level}.png")
            imgs.append(img)
            lights_path = fac_dir / f"{fid}_{level}_lights.png"
            if fid == "fortification":
                mask = lights_mask(lambda: fortification(level, random.Random(f"{fid}-{level}")))
            elif fid == "farm":
                mask = None
            else:
                mask = lights_mask(lambda: facility(fid, level, random.Random(f"{fid}-{level}")))
            if mask is not None:
                mask.save(lights_path)
            elif lights_path.exists():
                lights_path.unlink()
    cols = 5
    sheet = Image.new("RGBA", (cols * 64, ((len(TERRAIN) + cols - 1) // cols) * 32))
    for i, name in enumerate(TERRAIN):
        sheet.alpha_composite(terrain_tile(name, random.Random(name)), ((i % cols) * 64, (i // cols) * 32))
    sheet.save(tiles_dir / "base_terrain_iso.png")
    decor_sizes = {}
    decor_imgs = []
    for name in DECOR:
        img = decor_image(name)
        img.save(decor_dir / f"{name}.png")
        if name == "lamp":
            lights_mask(lambda: decor_image(name)).save(decor_dir / "lamp_lights.png")
        decor_sizes[name] = img.size
        decor_imgs.append(img)
    for lvl in (2, 3):  # muros das fortificações (trocam a cerca em BaseScreen)
        for along in ("x", "y"):
            wall_image(along, lvl).save(decor_dir / f"wall{lvl}_{along}.png")
    world_dir = root / "assets/world"
    (world_dir / "icons").mkdir(parents=True, exist_ok=True)
    wimg = world_map()
    wimg.save(world_dir / "world_map_iso.png")
    for t in LOCATION_TYPES:
        location_icon(t).save(world_dir / "icons" / f"{t}.png")
    if write_base_map:
        write_map(root, decor_sizes)
    if preview_dir:
        preview(Path(preview_dir) / "iso_facilities_preview.png", imgs[:30], 6)
        preview(Path(preview_dir) / "iso_new_facilities_preview.png", imgs[30:], 4)
        x, dsheet = 0, Image.new("RGBA", (sum(i.width + 4 for i in decor_imgs), max(i.height for i in decor_imgs)),
                                 (30, 34, 28, 255))
        for im in decor_imgs:
            dsheet.alpha_composite(im, (x, dsheet.height - im.height))
            x += im.width + 4
        dsheet.resize((dsheet.width * 3, dsheet.height * 3), Image.NEAREST).save(Path(preview_dir) / "iso_decor_preview.png")
        wimg.save(Path(preview_dir) / "iso_world_map.png")
    print("arte isométrica gerada em", root)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    main(args[0], args[1] if len(args) > 1 else None, "--map" in sys.argv)
