"""Gera a arte em pixel art da base: instalações em vista 3/4 (telhado + fachada)
por nível, tiles do terreno (32 px) e o fundo do mapa global.

Substitui a arte provisória mantendo nomes e tamanhos:
  assets/base/facilities/<id>_<nível>.png   192×128 (6×4 tiles)
  assets/base/tiles/base_terrain.png        tileset de 32 px (ordem dos tiles = ids do .tmx)
  assets/world/world_map.png                fundo do mapa global (1 px = 1/3 de tile do Go)

Uso: python3 -I godot/tools/pixel_art.py godot
Requer Pillow. Determinístico (sementes fixas). Luz vinda do alto à esquerda.
"""
import random
import sys
from pathlib import Path

from PIL import Image

T = 32
FOOT_W, FOOT_H = 6 * T, 4 * T

# ---------------------------------------------------------------- paleta
P = {
    "outline": (24, 22, 28),
    "shadow": (16, 18, 30, 96),
    "glass": (78, 116, 142), "glass_hi": (156, 196, 212), "glass_dk": (44, 66, 86),
    "warm": (246, 206, 120),
    "wood": (138, 96, 58), "wood_hi": (176, 130, 80), "wood_dk": (92, 62, 38),
    "metal": (120, 128, 138), "metal_hi": (170, 178, 186), "metal_dk": (72, 78, 88),
    "rust": (148, 82, 46), "rust_dk": (98, 52, 32),
    "sand": (186, 164, 112), "sand_hi": (214, 194, 142), "sand_dk": (130, 112, 74),
    "solar": (40, 60, 108), "solar_hi": (96, 136, 196),
    "red": (196, 58, 48), "yellow": (232, 190, 64), "green_leaf": (98, 156, 64),
    "green_hi": (150, 200, 92), "green_dk": (56, 100, 46), "soil": (88, 62, 42), "soil_dk": (64, 44, 30),
    "rubble": (128, 122, 114), "rubble_hi": (168, 162, 152), "rubble_dk": (82, 78, 74),
    "char": (46, 40, 38), "weed": (110, 132, 64), "weed_hi": (148, 168, 84),
    "tarp": (72, 104, 132), "tarp_dk": (50, 76, 100),
}


def mix(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c[:3])


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


class Canvas:
    def __init__(self, w, h, bg=(0, 0, 0, 0)):
        self.img = Image.new("RGBA", (w, h), bg)
        self.px_ = self.img.load()
        self.w, self.h = w, h

    def px(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            if len(c) == 4 and c[3] < 255:
                o = self.px_[x, y]
                a = c[3] / 255.0
                if o[3] == 0:
                    self.px_[x, y] = c
                else:
                    self.px_[x, y] = (int(o[0] * (1 - a) + c[0] * a), int(o[1] * (1 - a) + c[1] * a),
                                      int(o[2] * (1 - a) + c[2] * a), max(o[3], c[3]))
            else:
                self.px_[x, y] = tuple(c[:3]) + (255,)

    def get(self, x, y):
        return self.px_[x, y]

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.px(x, y, c)

    def hline(self, x0, x1, y, c):
        for x in range(x0, x1 + 1):
            self.px(x, y, c)

    def vline(self, x, y0, y1, c):
        for y in range(y0, y1 + 1):
            self.px(x, y, c)

    def frame(self, x0, y0, x1, y1, c):
        self.hline(x0, x1, y0, c)
        self.hline(x0, x1, y1, c)
        self.vline(x0, y0, y1, c)
        self.vline(x1, y0, y1, c)

    def ellipse(self, cx, cy, rx, ry, c):
        for y in range(int(cy - ry), int(cy + ry) + 1):
            for x in range(int(cx - rx), int(cx + rx) + 1):
                if ((x - cx) / max(rx, 0.5)) ** 2 + ((y - cy) / max(ry, 0.5)) ** 2 <= 1.0:
                    self.px(x, y, c)

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            self.px(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c)

    def outline_alpha(self, c=P["outline"]):
        """Contorno escuro de 1 px em volta de tudo que é opaco (estilo sprite)."""
        src = self.img.copy().load()
        for y in range(self.h):
            for x in range(self.w):
                if src[x, y][3] != 0:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < self.w and 0 <= ny < self.h and src[nx, ny][3] == 255:
                        self.px_[x, y] = c + (255,)
                        break


# ---------------------------------------------------------------- peças de prédio

def shadow_box(cv, x, ground, w, h_total):
    """Sombra projetada para a direita/baixo (luz do alto à esquerda)."""
    off = max(4, h_total // 4)
    for y in range(ground - h_total + off, ground + 4):
        for xx in range(x + 4, x + w + off):
            cv.px(xx, y, P["shadow"])


def wall_face(cv, x0, y0, x1, y1, mat, base, rng):
    hi, dk = mix(base, 1.15), mix(base, 0.78)
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            c = base
            if mat == "brick":
                row = (y - y0) // 4
                off = 0 if row % 2 == 0 else 4
                if (y - y0) % 4 == 3 or (x - x0 + off) % 8 == 7:
                    c = mix(base, 0.7)
                elif rng.random() < 0.08:
                    c = mix(base, 1.1)
            elif mat == "metal":
                k = (x - x0) % 4
                c = hi if k == 0 else (dk if k == 3 else base)
            elif mat == "concrete":
                if (y - y0) % 10 == 9 or (x - x0) % 24 == 23:
                    c = dk
                elif rng.random() < 0.06:
                    c = mix(base, 0.92)
            elif mat == "wood":
                c = dk if (x - x0) % 6 == 5 else (hi if (x - x0) % 6 == 0 else base)
            cv.px(x, y, c)
    # sujeira/umidade perto do chão e sombra sob o beiral
    for x in range(x0, x1 + 1):
        cv.px(x, y1, mix(base, 0.62))
        cv.px(x, y1 - 1, mix(base, 0.8))
        cv.px(x, y0, mix(base, 0.55))
        cv.px(x, y0 + 1, mix(base, 0.72))
    cv.vline(x0, y0, y1, mix(base, 1.12))
    cv.vline(x1, y0, y1, mix(base, 0.66))


def roof_corrugated(cv, x0, y0, x1, y1, base, rng, rust=0.0):
    """Telha ondulada em queda para a frente: nervuras verticais, mais clara no alto."""
    h = max(1, y1 - y0)
    for y in range(y0, y1 + 1):
        t = (y - y0) / h
        row_base = lerp(mix(base, 1.18), mix(base, 0.86), t)
        for x in range(x0, x1 + 1):
            k = (x - x0) % 4
            c = mix(row_base, 1.18) if k == 0 else (mix(row_base, 0.78) if k == 3 else row_base)
            cv.px(x, y, c)
    # ferrugem: manchas que escorrem pelas nervuras até o beiral
    for _ in range(int(rust * (x1 - x0) * 0.6)):
        sx = rng.randrange(x0 + 2, x1 - 1)
        sy = rng.randrange(y0 + h // 3, y1)
        for y in range(sy, y1):
            if rng.random() < 0.12:
                break
            for dx in (0, 1):
                k = (sx + dx - x0) % 4
                c = P["rust"] if k != 3 else P["rust_dk"]
                cv.px(sx + dx, y, (*c, 150))
    # cumeeira e beiral
    cv.hline(x0, x1, y0, mix(base, 1.35))
    cv.hline(x0, x1, y1, mix(base, 0.5))
    cv.hline(x0, x1, y1 - 1, mix(base, 0.7))
    cv.vline(x0, y0, y1, mix(base, 0.6))
    cv.vline(x1, y0, y1, mix(base, 0.55))


def roof_flat(cv, x0, y0, x1, y1, base, rng):
    """Laje com platibanda (mureta) e manchas."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            c = base if rng.random() > 0.05 else mix(base, 0.9)
            cv.px(x, y, c)
    for i in range(2):
        cv.frame(x0 + i, y0 + i, x1 - i, y1 - i, mix(base, 1.2 if i == 0 else 0.8))
    cv.hline(x0, x1, y1, mix(base, 0.6))


def window(cv, x, y, w=10, h=9, style="glass"):
    cv.rect(x - 1, y - 1, x + w, y + h, P["outline"])
    if style == "boarded":
        cv.rect(x, y, x + w - 1, y + h - 1, P["char"])
        for i in range(0, h, 3):
            cv.hline(x - 1, x + w, y + i, P["wood"])
            cv.hline(x - 1, x + w, y + i + 1, P["wood_dk"])
        return
    cv.rect(x, y, x + w - 1, y + h - 1, P["glass"])
    cv.hline(x, x + w - 1, y + h - 1, P["glass_dk"])
    for i in range(min(w, h) - 2):
        cv.px(x + 1 + i, y + h - 3 - i, P["glass_hi"]) if i < 4 else None
    if style == "lit":
        cv.rect(x + 1, y + h // 2, x + w - 2, y + h - 2, P["warm"])
    if style in ("bars", "lit"):
        for bx in range(x + 2, x + w, 3):
            cv.vline(bx, y, y + h - 1, P["metal_dk"])
    cv.hline(x - 1, x + w, y + h, P["metal_hi"])  # peitoril


def door(cv, x, ground, w=10, h=16, color=None):
    color = color or P["metal_dk"]
    cv.rect(x - 1, ground - h - 1, x + w, ground, P["outline"])
    cv.rect(x, ground - h, x + w - 1, ground - 1, color)
    cv.vline(x + w // 2, ground - h, ground - 1, mix(color, 0.7))
    cv.vline(x, ground - h, ground - 1, mix(color, 1.25))
    cv.px(x + w // 2 - 2, ground - h // 2, P["yellow"])
    cv.hline(x - 2, x + w + 1, ground - h - 2, P["metal_hi"])  # marquise


def roller_door(cv, x, ground, w=26, h=20, open_frac=0.0):
    cv.rect(x - 1, ground - h - 1, x + w, ground, P["outline"])
    top = ground - h
    cut = int(h * (1 - open_frac))
    for y in range(top, ground):
        for xx in range(x, x + w):
            if y - top < cut:
                k = (y - top) % 3
                c = P["metal_hi"] if k == 0 else (P["metal_dk"] if k == 2 else P["metal"])
            else:
                c = P["char"]
            cv.px(xx, y, c)
    for i in range(0, w, 6):  # listras de segurança
        cv.rect(x + i, ground - 2, x + i + 2, ground - 1, P["yellow"])


def crate(cv, x, ground, s=10, rng=None):
    top = s // 2
    cv.rect(x, ground - s - top, x + s - 1, ground - s - 1, P["wood_hi"])
    cv.rect(x, ground - s, x + s - 1, ground - 1, P["wood"])
    cv.frame(x, ground - s, x + s - 1, ground - 1, P["wood_dk"])
    cv.line(x, ground - s, x + s - 1, ground - 1, P["wood_dk"])
    cv.frame(x - 1, ground - s - top - 1, x + s, ground, P["outline"])


def barrel(cv, x, ground, color=None):
    color = color or (60, 104, 70)
    w, h = 8, 11
    cv.rect(x, ground - h, x + w - 1, ground - 1, color)
    cv.vline(x + 1, ground - h, ground - 1, mix(color, 1.3))
    cv.vline(x + w - 2, ground - h, ground - 1, mix(color, 0.7))
    cv.hline(x, x + w - 1, ground - h + 3, mix(color, 0.6))
    cv.hline(x, x + w - 1, ground - 4, mix(color, 0.6))
    cv.hline(x + 1, x + w - 2, ground - h - 1, mix(color, 1.45))
    cv.frame(x - 1, ground - h - 2, x + w, ground, P["outline"])


def sandbag_wall(cv, x0, x1, ground, rows=2):
    for r in range(rows):
        y = ground - 4 - r * 4
        off = 0 if r % 2 == 0 else 4
        for x in range(x0 - off, x1, 8):
            if x + 7 < x0 or x > x1:
                continue
            for yy in range(y, y + 5):
                for xx in range(max(x, x0), min(x + 8, x1 + 1)):
                    edge = xx in (x, x + 7) or yy in (y, y + 4)
                    corner = xx in (x, x + 7) and yy in (y, y + 4)
                    if corner:
                        continue
                    cv.px(xx, yy, P["sand_dk"] if edge else (P["sand_hi"] if yy == y + 1 else P["sand"]))


def solar_panels(cv, x, y, n):
    for i in range(n):
        px0 = x + i * 15
        cv.rect(px0 - 1, y - 1, px0 + 13, y + 9, P["outline"])
        for yy in range(y, y + 9):
            for xx in range(px0, px0 + 13):
                grid = (xx - px0) % 4 == 3 or (yy - y) % 3 == 2
                cv.px(xx, yy, P["metal_hi"] if grid else (P["solar_hi"] if yy - y < 2 else P["solar"]))
        cv.hline(px0, px0 + 12, y + 10, P["metal_dk"])


def water_tank(cv, cx, ground, h_legs=12):
    top = ground - h_legs
    for lx in (cx - 7, cx + 6):
        cv.vline(lx, top, ground, P["metal_dk"])
    cv.line(cx - 7, top + 2, cx + 6, ground - 2, P["metal_dk"])
    body = (70, 120, 160)
    cv.rect(cx - 9, top - 16, cx + 8, top, body)
    cv.vline(cx - 8, top - 16, top, mix(body, 1.3))
    cv.vline(cx + 7, top - 16, top, mix(body, 0.7))
    cv.ellipse(cx, top - 16, 9, 3, mix(body, 1.25))
    cv.hline(cx - 9, cx + 8, top - 6, mix(body, 0.75))
    cv.frame(cx - 10, top - 19, cx + 9, top + 1, P["outline"])


def antenna(cv, x, base_y, h=30):
    cv.vline(x, base_y - h, base_y, P["metal_hi"])
    cv.vline(x + 1, base_y - h, base_y, P["metal_dk"])
    for i in range(6, h, 7):
        cv.hline(x - 3, x + 4, base_y - h + i, P["metal_hi"])
    cv.px(x, base_y - h - 1, P["red"])
    cv.px(x + 1, base_y - h - 1, P["red"])


def flag(cv, x, ground, h=40, color=(64, 96, 60)):
    cv.vline(x, ground - h, ground, P["metal_hi"])
    cv.vline(x + 1, ground - h, ground, P["metal_dk"])
    for yy in range(10):
        for xx in range(16):
            wave = 1 if (xx // 4) % 2 == 0 else 0
            c = color if yy < 5 else mix(color, 0.8)
            cv.px(x + 2 + xx, ground - h + yy + wave, c)
    cv.px(x + 9, ground - h + 4, P["yellow"])
    cv.px(x + 10, ground - h + 5, P["yellow"])


def floodlight(cv, x, ground, h=26):
    cv.vline(x, ground - h, ground, P["metal_dk"])
    cv.rect(x - 3, ground - h - 3, x + 3, ground - h, P["metal"])
    cv.hline(x - 2, x + 2, ground - h, P["warm"])
    cv.frame(x - 4, ground - h - 4, x + 4, ground - h + 1, P["outline"])


def ac_unit(cv, x, y):
    cv.rect(x, y, x + 9, y + 6, P["metal_hi"])
    cv.frame(x, y, x + 9, y + 6, P["outline"])
    cv.ellipse(x + 4, y + 3, 2, 2, P["metal_dk"])


def satellite(cv, x, y):
    cv.ellipse(x, y, 5, 4, P["metal_hi"])
    cv.ellipse(x + 1, y + 1, 3, 2, P["metal"])
    cv.vline(x, y + 3, y + 7, P["metal_dk"])


def debris(cv, x0, y0, x1, y1, rng, n=40):
    for _ in range(n):
        x, y = rng.randint(x0, x1), rng.randint(y0, y1)
        s = rng.choice((1, 1, 2, 2, 3))
        c = rng.choice((P["rubble"], P["rubble_dk"], P["rubble_hi"], P["char"]))
        cv.rect(x, y, x + s - 1, y + max(1, s - 1) - 1, c)


def weeds(cv, x0, y0, x1, y1, rng, n=12):
    for _ in range(n):
        x, y = rng.randint(x0, x1), rng.randint(y0, y1)
        cv.vline(x, y - 2, y, P["weed"])
        cv.px(x - 1, y - 1, P["weed_hi"])
        cv.px(x + 1, y - 2, P["weed_hi"])


def building(cv, x, ground, w, wall_h, roof_d, wall_mat, wall_col, roof_col, rng, roof="corrugated", rust=0.0):
    """Caixa em 3/4: fachada (wall_h) + telhado (roof_d). Devolve o retângulo do telhado."""
    top = ground - wall_h - roof_d
    wall_face(cv, x, ground - wall_h, x + w - 1, ground - 1, wall_mat, wall_col, rng)
    if roof == "corrugated":
        roof_corrugated(cv, x - 2, top, x + w + 1, ground - wall_h, roof_col, rng, rust)
    else:
        roof_flat(cv, x - 1, top, x + w, ground - wall_h, roof_col, rng)
    cv.frame(x - 3, top - 1, x + w + 2, ground - wall_h + 1, P["outline"])
    cv.frame(x - 1, ground - wall_h, x + w, ground, P["outline"])
    return (x - 2, top, x + w + 1, ground - wall_h)


# ---------------------------------------------------------------- instalações

STYLE = {
    # wall material, wall color, roof color, roof type
    "barracks": ("concrete", (166, 158, 132), (88, 104, 64), "corrugated"),
    "shelter": ("brick", (150, 82, 62), (84, 86, 96), "corrugated"),
    "workshop": ("metal", (104, 124, 144), (130, 136, 142), "corrugated"),
    "logistics": ("concrete", (178, 172, 158), (150, 140, 112), "flat"),
}


def broken_profile(rng, n, lo, hi, start):
    h, out = start, []
    for _ in range(n):
        h = max(lo, min(hi, h + rng.choice((-2, -1, -1, 0, 0, 1, 1, 2))))
        out.append(h)
    return out


def ruin(cv, fid, rng):
    """Nível 0: o mesmo prédio destelhado e em escombros."""
    mat, wall_col, roof_col, _ = STYLE[fid]
    x, ground, w = 22, 108, 120
    wall_h, roof_d = 26, 40
    back = ground - wall_h - roof_d + 8  # pé da parede do fundo
    shadow_box(cv, x, ground, w, 30)
    # piso interno (laje rachada, suja)
    for y in range(back, ground - 6):
        for xx in range(x, x + w):
            c = (92, 90, 86) if rng.random() > 0.1 else (78, 76, 72)
            cv.px(xx, y, c)
    for _ in range(5):
        cx, cy = rng.randrange(x + 4, x + w - 20), rng.randrange(back + 4, ground - 12)
        for i in range(rng.randint(8, 18)):
            cv.px(cx + i, cy + (i // 3) * rng.choice((-1, 1)) // 1, (60, 58, 56))
    # parede do fundo, com topo quebrado
    tmp = Canvas(FOOT_W, FOOT_H)
    wall_face(tmp, x, back - 22, x + w - 1, back, mat, mix(wall_col, 0.85), rng)
    prof = broken_profile(rng, w, 4, 22, 16)
    for i, hh in enumerate(prof):
        xx = x + i
        for y in range(back - hh, back + 1):
            cv.px(xx, y, tmp.get(xx, y))
        cv.px(xx, back - hh, mix(wall_col, 1.2))
        cv.px(xx, back - hh - 1, P["outline"])
    # chapas do telhado caídas (inclinadas, apoiadas no fundo)
    for sx, sw, drop in ((x + 6, 40, 18), (x + 70, 34, 24)):
        for i in range(sw):
            for j in range(drop):
                k = (i % 4)
                c = mix(roof_col, 1.15) if k == 0 else (mix(roof_col, 0.75) if k == 3 else mix(roof_col, 0.95))
                if rng.random() < 0.15:
                    c = P["rust"]
                cv.px(sx + i + j // 3, back - 6 + j, c)
        cv.line(sx, back - 7, sx + sw - 1, back - 7, P["outline"])
        cv.line(sx + sw, back - 6, sx + sw + drop // 3, back - 6 + drop, P["outline"])
    # vigas queimadas
    cv.line(x + 50, back - 4, x + 66, ground - 14, P["char"])
    cv.line(x + 51, back - 4, x + 67, ground - 14, P["char"])
    cv.line(x + 100, back - 10, x + 112, ground - 18, P["char"])
    # montes de entulho
    for cx, cy, r in ((x + 30, ground - 14, 9), (x + 92, ground - 12, 11), (x + 60, back + 6, 7)):
        cv.ellipse(cx, cy, r, r * 0.55, P["rubble_dk"])
        cv.ellipse(cx - 1, cy - 1, r - 2, r * 0.45, P["rubble"])
        cv.ellipse(cx - 3, cy - 2, r * 0.4, r * 0.2, P["rubble_hi"])
        debris(cv, cx - r, cy - r // 2, cx + r, cy + r // 3, rng, r * 2)
    # parede da frente: restos baixos com vãos
    wall_face(tmp, x, ground - wall_h, x + w - 1, ground - 1, mat, wall_col, rng)
    prof = broken_profile(rng, w, 0, 16, 10)
    for i, hh in enumerate(prof):
        xx = x + i
        if 44 < i < 62:
            hh = min(hh, 2)
        if hh <= 0:
            continue
        for y in range(ground - hh, ground):
            cv.px(xx, y, tmp.get(xx, y))
        cv.px(xx, ground - hh, mix(wall_col, 1.2))
        cv.px(xx, ground - hh - 1, P["outline"])
    debris(cv, x - 6, ground - 2, x + w + 10, ground + 8, rng, 70)
    weeds(cv, x - 4, back, x + w + 8, ground + 10, rng, 22)
    barrel(cv, x + w + 14, ground + 6, P["rust"])


def facility_image(fid, level, rng):
    cv = Canvas(FOOT_W, FOOT_H)
    if level == 0:
        ruin(cv, fid, rng)
        return cv.img
    mat, wall_col, roof_col, roof_type = STYLE[fid]
    rust = max(0.0, 0.18 - level * 0.04)
    ground = 108
    # Proporções crescem com o nível.
    main_w = (96, 104, 112, 116, 120)[level - 1]
    wall_h = (24, 26, 28, 30, 30)[level - 1]
    roof_d = (34, 38, 40, 42, 44)[level - 1]
    mx = 14 if level >= 2 else 34
    ann = None
    if level >= 2:
        ann = (mx + main_w + 4, 40, 20, 26)  # x, w, wall_h, roof_d
    # sombras primeiro
    shadow_box(cv, mx, ground, main_w, wall_h + roof_d)
    if ann:
        shadow_box(cv, ann[0], ground, ann[1], ann[2] + ann[3])
    # anexo atrás/ao lado (mais baixo)
    if ann:
        ax, aw, awh, ard = ann
        a_mat = "metal" if fid != "shelter" else "brick"
        building(cv, ax, ground, aw, awh, ard, a_mat, mix(wall_col, 0.92), mix(roof_col, 0.92), rng, "corrugated", rust)
    roof = building(cv, mx, ground, main_w, wall_h, roof_d, mat, wall_col, roof_col, rng, roof_type, rust)
    rx0, ry0, rx1, ry1 = roof
    wall_top = ground - wall_h
    style = "boarded" if level == 1 else ("bars" if level < 4 else "lit")

    # --- fachada específica
    if fid == "barracks":
        door(cv, mx + main_w // 2 - 6, ground, 12, 17, (70, 84, 58))
        for i, wx in enumerate(range(mx + 8, mx + main_w - 10, 18)):
            if abs(wx - (mx + main_w // 2 - 6)) > 14:
                window(cv, wx, wall_top + 6, 10, 8, style)
    elif fid == "shelter":
        door(cv, mx + 10, ground, 11, 17, P["wood"])
        for wx in range(mx + 28, mx + main_w - 8, 14):
            window(cv, wx, wall_top + 7, 8, 8, "lit" if level >= 2 else style)
        # chaminé
        cv.rect(rx1 - 22, ry0 - 8, rx1 - 16, ry0 + 6, (120, 70, 56))
        cv.frame(rx1 - 23, ry0 - 9, rx1 - 15, ry0 + 6, P["outline"])
        if level >= 2:  # varal com roupas
            cy = ground - 26
            x0, x1 = (ann[0] + 2, ann[0] + ann[1] - 2) if ann else (mx + main_w + 4, 186)
            cv.hline(x0, x1, cy, P["metal_hi"])
            for i, c in enumerate(((196, 70, 60), (220, 210, 180), (70, 110, 170), (210, 180, 70))):
                xx = x0 + 3 + i * 9
                if xx + 5 < x1:
                    cv.rect(xx, cy + 1, xx + 5, cy + 7, c)
                    cv.frame(xx - 1, cy, xx + 6, cy + 8, P["outline"])
    elif fid == "workshop":
        roller_door(cv, mx + 10, ground, 34, wall_h - 6, 0.35 if level >= 3 else 0.0)
        for wx in range(mx + 54, mx + main_w - 10, 16):
            window(cv, wx, wall_top + 6, 10, 7, style)
        # placa de chave inglesa
        sx = mx + 58
        cv.rect(sx, ry1 - 10, sx + 20, ry1 - 3, (210, 196, 150))
        cv.frame(sx - 1, ry1 - 11, sx + 21, ry1 - 2, P["outline"])
        cv.hline(sx + 4, sx + 16, ry1 - 7, P["metal_dk"])
        cv.rect(sx + 2, ry1 - 9, sx + 4, ry1 - 5, P["metal_dk"])
        # tambores de óleo e pneus
        barrel(cv, mx - 10, ground + 2, P["rust"])
        if level >= 2:
            for i in range(3):
                cv.ellipse(mx + 50 + 0, ground + 6 - i * 3, 5, 2, (40, 40, 44))
                cv.ellipse(mx + 50, ground + 6 - i * 3, 2, 1, (90, 90, 96))
    elif fid == "logistics":
        roller_door(cv, mx + 8, ground, 26, wall_h - 6, 0.0)
        roller_door(cv, mx + 40, ground, 26, wall_h - 6, 0.5 if level >= 2 else 0.0)
        for wx in range(mx + 74, mx + main_w - 8, 14):
            window(cv, wx, wall_top + 6, 9, 7, style)
        # número de doca
        for i, dx in enumerate((mx + 18, mx + 50)):
            cv.rect(dx, wall_top + 2, dx + 5, wall_top + 5, P["yellow"])
        # paletes e caixas
        crate(cv, mx - 12, ground + 4, 9)
        if level >= 2:
            crate(cv, mx + 70, ground + 10, 10)
            crate(cv, mx + 82, ground + 10, 8)
            crate(cv, mx + 76, ground + 1, 8)

    # --- melhorias comuns por nível
    if level >= 2:
        ac_unit(cv, mx + main_w - 14, wall_top + 3) if fid != "workshop" else None
    if level >= 3:
        if fid == "shelter":
            water_tank(cv, rx0 + 24, ry0 + 10, 8)
        else:
            antenna(cv, rx1 - 8, ry0 + 6, 28)
            satellite(cv, rx0 + 30, ry0 + 6) if fid in ("barracks", "logistics") else None
    if level >= 4:
        n = 3 if fid != "barracks" else 2
        solar_panels(cv, rx0 + (40 if fid != "shelter" else 44), ry0 + 6 + (roof_d - 30) // 2, n)
        if ann:
            barrel(cv, ann[0] + ann[1] + 4 if ann[0] + ann[1] + 12 < FOOT_W else ann[0] + 4, ground + 8)
    if level >= 5:
        sandbag_wall(cv, 4, 54, ground + 18, 2)
        sandbag_wall(cv, 120, 188, ground + 18, 2)
        floodlight(cv, 6, ground + 6, 30)
        floodlight(cv, FOOT_W - 8, ground + 6, 30)
    if fid == "barracks" and level >= 2:
        flag(cv, ann[0] + ann[1] + 6 if ann and ann[0] + ann[1] + 24 < FOOT_W else mx + main_w + 6, ground, 44)
    return cv.img


# ---------------------------------------------------------------- horta

def bed(cv, x, ground, w, planted, rng, crop="leaf"):
    """Canteiro elevado em 3/4: tampo de terra (com plantas) + frente de tábuas."""
    top_d, front = 14, 7
    y0 = ground - front - top_d
    shadow = (x + 3, y0 + 4, x + w + 3, ground + 2)
    for y in range(shadow[1], shadow[3] + 1):
        for xx in range(shadow[0], shadow[2] + 1):
            cv.px(xx, y, P["shadow"])
    cv.rect(x, y0, x + w - 1, ground - front - 1, P["soil"])
    for yy in range(y0 + 2, ground - front - 1, 3):
        cv.hline(x + 2, x + w - 3, yy, P["soil_dk"])
    cv.frame(x, y0, x + w - 1, ground - front, P["wood_hi"])
    wall_face(cv, x, ground - front, x + w - 1, ground - 1, "wood", P["wood"], rng)
    cv.frame(x - 1, y0 - 1, x + w, ground, P["outline"])
    if planted:
        for yy in range(y0 + 3, ground - front - 1, 4):
            for xx in range(x + 4, x + w - 4, 6):
                if crop == "leaf":
                    cv.ellipse(xx, yy, 2.4, 2, P["green_leaf"])
                    cv.px(xx - 1, yy - 1, P["green_hi"])
                    cv.px(xx + 1, yy + 1, P["green_dk"])
                elif crop == "tomato":
                    cv.vline(xx, yy - 4, yy, P["green_dk"])
                    cv.px(xx - 1, yy - 3, P["green_leaf"])
                    cv.px(xx + 1, yy - 2, P["green_leaf"])
                    cv.px(xx + 1, yy - 4, P["red"])
                else:  # milho
                    cv.vline(xx, yy - 6, yy, P["green_leaf"])
                    cv.px(xx - 1, yy - 4, P["green_hi"])
                    cv.px(xx + 1, yy - 3, P["yellow"])
    else:
        for _ in range(4):
            xx, yy = rng.randint(x + 3, x + w - 4), rng.randint(y0 + 3, ground - front - 3)
            cv.vline(xx, yy - 2, yy, P["weed"])
            cv.px(xx + 1, yy - 2, P["weed_hi"])


def greenhouse(cv, x, ground, w, h, rng):
    shadow_box(cv, x, ground, w, h)
    roof_d = h // 2
    wall_h = h - roof_d
    top = ground - h
    for y in range(top, ground - wall_h):
        for xx in range(x, x + w):
            grid = (xx - x) % 8 == 0 or (y - top) % 6 == 0
            c = P["metal_hi"] if grid else lerp((190, 222, 226), (140, 186, 196), (y - top) / max(1, roof_d))
            cv.px(xx, y, c)
    for y in range(ground - wall_h, ground):
        for xx in range(x, x + w):
            grid = (xx - x) % 8 == 0 or y == ground - wall_h
            c = P["metal_hi"] if grid else (120, 168, 170)
            if not grid and (xx + y) % 5 == 0:
                c = P["green_leaf"]
            cv.px(xx, y, c)
    cv.frame(x - 1, top - 1, x + w, ground, P["outline"])
    cv.hline(x, x + w - 1, ground - wall_h, P["outline"])
    cv.line(x + 2, top + 2, x + 8, top + 8, (240, 250, 250))


def scarecrow(cv, x, ground):
    cv.vline(x, ground - 22, ground, P["wood_dk"])
    cv.hline(x - 7, x + 7, ground - 16, P["wood_dk"])
    cv.rect(x - 4, ground - 16, x + 4, ground - 8, (150, 70, 60))
    cv.ellipse(x, ground - 20, 3, 3, P["sand_hi"])
    cv.hline(x - 5, x + 5, ground - 23, P["wood"])
    cv.rect(x - 3, ground - 26, x + 3, ground - 23, P["wood"])


def farm_image(level, rng):
    cv = Canvas(FOOT_W, FOOT_H)
    # terreno: terra lavrada
    for y in range(4, FOOT_H - 6):
        for x in range(4, FOOT_W - 4):
            c = (104, 82, 56) if (y // 2) % 3 else (92, 72, 50)
            if rng.random() < 0.05:
                c = (122, 98, 66)
            cv.px(x, y, c)
    # canteiros: 3 atrás, 2 na frente; o nível planta um canteiro (como antes)
    slots = [(12, 50), (66, 50), (120, 50), (12, 100), (66, 100)]
    crops = ["leaf", "tomato", "corn", "leaf", "tomato"]
    for i, (bx, g) in enumerate(slots):
        if level == 0 and i % 2 == 1:
            # canteiro destruído: tábuas soltas
            cv.line(bx + 4, g - 6, bx + 30, g - 12, P["wood_dk"])
            cv.line(bx + 10, g - 2, bx + 40, g - 4, P["wood"])
            continue
        bed(cv, bx, g, 46, i < level, rng, crops[i])
    if level == 0:
        weeds(cv, 6, 10, FOOT_W - 8, FOOT_H - 10, rng, 50)
        debris(cv, 120, 70, 180, 110, rng, 30)
    # cerca de madeira no fundo
    for x in range(4, FOOT_W - 4):
        if level == 0 and 60 < x < 110:
            continue
        cv.px(x, 8, P["wood"])
        cv.px(x, 12, P["wood"])
        if x % 10 == 4:
            cv.vline(x, 4, 14, P["wood_dk"])
            cv.px(x, 3, P["outline"])
    if level >= 1:
        # ferramentas e regador
        cv.rect(150, 102, 156, 108, (70, 120, 90))
        cv.frame(149, 101, 157, 109, P["outline"])
        cv.line(157, 103, 161, 100, (70, 120, 90))
    if level >= 2:
        crate(cv, 172, 110, 9)
    if level >= 3:
        water_tank(cv, 176, 70, 10)
        cv.hline(130, 166, 72, P["metal_dk"])  # irrigação
    if level >= 4:
        greenhouse(cv, 126, 112, 36, 30, rng) if False else None
    if level >= 4:
        # estufa sobre o canteiro da direita/frente
        greenhouse(cv, 120, 108, 44, 28, rng)
    if level >= 5:
        scarecrow(cv, 176, 116)
        sandbag_wall(cv, 4, 60, 126, 1)
    return cv.img


# ---------------------------------------------------------------- terreno

TILES = ["grass", "dirt", "concrete", "asphalt", "asphalt_line", "sidewalk", "fence", "sandbags"]
TILE_KIND = {"grass": "grass", "dirt": "dirt", "concrete": "concrete", "asphalt": "asphalt",
             "asphalt_line": "asphalt", "sidewalk": "sidewalk", "fence": "fence", "sandbags": "sandbags"}
BLOCKS = {"fence", "sandbags"}


def noise_fill(cv, base, amp, rng, specks=()):
    for y in range(T):
        for x in range(T):
            n = rng.randint(-amp, amp)
            cv.px(x, y, tuple(max(0, min(255, v + n)) for v in base))
    for color, count in specks:
        for _ in range(count):
            cv.px(rng.randrange(T), rng.randrange(T), color)


def tile_image(name, rng):
    cv = Canvas(T, T)
    if name == "grass":
        noise_fill(cv, (78, 112, 60), 4, rng, (((66, 96, 52), 60),))
        for _ in range(22):
            x, y = rng.randrange(T), rng.randrange(2, T)
            cv.px(x, y, (104, 142, 72))
            cv.px(x, y - 1, (126, 160, 84))
        for _ in range(2):
            cv.px(rng.randrange(T), rng.randrange(T), (200, 190, 110))
    elif name == "dirt":
        noise_fill(cv, (116, 94, 66), 4, rng, (((96, 76, 54), 70), ((136, 112, 80), 30)))
        for _ in range(3):
            x, y = rng.randrange(1, T - 2), rng.randrange(1, T - 2)
            cv.px(x, y, (150, 140, 128))
            cv.px(x + 1, y + 1, (84, 70, 52))
    elif name == "concrete":
        noise_fill(cv, (132, 130, 122), 3, rng, (((120, 118, 110), 50), ((142, 140, 132), 30)))
        cv.hline(0, T - 1, T - 1, (122, 120, 113))
        cv.vline(T - 1, 0, T - 1, (122, 120, 113))
        if rng.random() < 1.0:  # rachadura leve
            x, y = rng.randrange(4, 20), rng.randrange(4, 20)
            for i in range(6):
                cv.px(x + i, y + (i // 2), (112, 110, 104))
    elif name in ("asphalt", "asphalt_line"):
        noise_fill(cv, (60, 61, 66), 3, rng, (((50, 51, 56), 60), ((74, 75, 80), 40)))
        if name == "asphalt_line":
            cv.rect(6, 15, 25, 16, (220, 188, 76))
            cv.hline(6, 25, 17, (150, 128, 60))
    elif name == "sidewalk":
        noise_fill(cv, (160, 156, 146), 2, rng, (((150, 146, 136), 30),))
        for i in (0, 16):
            cv.hline(0, T - 1, i, (128, 124, 116))
            cv.vline(i, 0, T - 1, (128, 124, 116))
            cv.hline(0, T - 1, i + 1, (176, 172, 162))
        cv.hline(0, T - 1, T - 1, (110, 106, 100))
    elif name == "fence":
        noise_fill(cv, (116, 94, 66), 4, rng, (((96, 76, 54), 40),))
        for i in range(-T, T, 6):
            for k in range(T):
                if 0 <= i + k < T:
                    cv.px(i + k, k, (156, 160, 166))
                if 0 <= i + T - k < T:
                    cv.px(i + T - k, k, (124, 128, 134))
        cv.rect(14, 0, 17, T - 1, (96, 98, 104))
        cv.vline(14, 0, T - 1, (150, 152, 158))
    elif name == "sandbags":
        noise_fill(cv, (116, 94, 66), 4, rng)
        sb = Canvas(T, T)
        for r in range(4):
            sandbag_wall(sb, 0, T - 1, T - r * 7 + 4 - 4, 1) if False else None
        for r in range(4):
            y = r * 8
            off = 0 if r % 2 == 0 else 8
            for x in range(-off, T, 16):
                for yy in range(y + 1, y + 8):
                    for xx in range(max(0, x + 1), min(T, x + 15)):
                        edge = xx in (x + 1, x + 14) or yy in (y + 1, y + 7)
                        c = P["sand_dk"] if edge else (P["sand_hi"] if yy <= y + 3 else P["sand"])
                        cv.px(xx, yy, c)
    return cv.img


# ---------------------------------------------------------------- mapa global

# Regiões em tiles do Go (WorldDefinition): id → (x, y, w, h, tipo de bairro).
WORLD_W, WORLD_H, WORLD_PX = 128, 96, 3  # 3 px por tile → 384×288


def world_map_image(regions, rng):
    W, H = WORLD_W * WORLD_PX, WORLD_H * WORLD_PX
    cv = Canvas(W, H, (52, 58, 50, 255))
    # chão base com variação
    for y in range(H):
        for x in range(W):
            if rng.random() < 0.08:
                cv.px(x, y, (60, 68, 56) if rng.random() < 0.5 else (46, 52, 46))
    # avenidas principais (entre as regiões, nos vãos de 3 tiles)
    road, road_line = (58, 58, 62), (150, 132, 70)
    for gx in (42, 85):
        cv.rect(gx * WORLD_PX, 0, gx * WORLD_PX + 3 * WORLD_PX - 1, H - 1, road)
        for y in range(0, H, 6):
            cv.vline(gx * WORLD_PX + 4, y, y + 2, road_line)
    gy = 47
    cv.rect(0, gy * WORLD_PX, W - 1, gy * WORLD_PX + 3 * WORLD_PX - 1, road)
    for x in range(0, W, 6):
        cv.hline(x, x + 2, gy * WORLD_PX + 4, road_line)
    for kind, (bx, by, bw, bh) in regions:
        district(cv, kind, bx * WORLD_PX, by * WORLD_PX, bw * WORLD_PX, bh * WORLD_PX, rng)
    return cv.img


def roof_block(cv, x, y, w, h, roof, wall, rng, detail=None):
    """Prédio visto do alto em 3/4 bem achatado: telhado + faixa de fachada de 2 px."""
    cv.rect(x + 2, y + 2, x + w + 1, y + h + 2, (20, 22, 26, 110))
    cv.rect(x, y, x + w - 1, y + h - 1, roof)
    cv.hline(x, x + w - 1, y, mix(roof, 1.25))
    cv.vline(x, y, y + h - 1, mix(roof, 1.15))
    cv.rect(x, y + h, x + w - 1, y + h + 1, wall)
    for wx in range(x + 1, x + w - 1, 3):
        cv.px(wx, y + h, mix(wall, 0.6))
    if detail == "vents":
        for _ in range(max(1, w * h // 60)):
            cv.px(rng.randrange(x + 1, x + w - 1), rng.randrange(y + 1, y + h - 1), mix(roof, 0.7))
    elif detail == "ac":
        cv.rect(x + 2, y + 2, x + 3, y + 3, (190, 190, 196))
    elif detail == "cross" and w > 8 and h > 8:
        cx, cy = x + w // 2, y + h // 2
        cv.rect(cx - 3, cy - 1, cx + 3, cy + 1, (220, 60, 56))
        cv.rect(cx - 1, cy - 3, cx + 1, cy + 3, (220, 60, 56))
    elif detail == "ridge":
        cv.hline(x, x + w - 1, y + h // 2, mix(roof, 0.75))


def street_grid(cv, x0, y0, w, h, step, color=(70, 70, 74)):
    for x in range(x0 + step, x0 + w - 2, step):
        cv.rect(x, y0, x + 1, y0 + h - 1, color)
    for y in range(y0 + step, y0 + h - 2, step):
        cv.rect(x0, y, x0 + w - 1, y + 1, color)


def blocks_in(x0, y0, w, h, step):
    for by in range(y0 + 2, y0 + h - 4, step):
        for bx in range(x0 + 2, x0 + w - 4, step):
            yield bx, by, min(step - 4, x0 + w - 2 - bx), min(step - 4, y0 + h - 2 - by)


def district(cv, kind, x0, y0, w, h, rng):
    if kind == "industrial":
        cv.rect(x0, y0, x0 + w - 1, y0 + h - 1, (84, 84, 80))
        street_grid(cv, x0, y0, w, h, 36)
        for bx, by, bw, bh in blocks_in(x0, y0, w, h, 36):
            if rng.random() < 0.85:
                rw, rh = bw - rng.randint(0, 6), bh - rng.randint(4, 10)
                roof_block(cv, bx, by, rw, rh, rng.choice(((112, 118, 124), (128, 110, 92), (96, 104, 110))),
                           (70, 72, 76), rng, "ridge")
                if rng.random() < 0.5:  # chaminé
                    cx = bx + rw - 4
                    cv.rect(cx, by - 6, cx + 2, by + 2, (140, 70, 56))
                    cv.px(cx + 1, by - 8, (120, 120, 120))
                    cv.px(cx + 2, by - 10, (100, 100, 104))
            else:
                for _ in range(6):  # tanques
                    tx, ty = rng.randrange(bx + 3, bx + bw - 3), rng.randrange(by + 3, by + bh - 3)
                    cv.ellipse(tx, ty, 3, 3, (170, 170, 164))
                    cv.px(tx - 1, ty - 1, (210, 210, 204))
    elif kind == "commercial":
        cv.rect(x0, y0, x0 + w - 1, y0 + h - 1, (96, 94, 92))
        street_grid(cv, x0, y0, w, h, 24)
        for bx, by, bw, bh in blocks_in(x0, y0, w, h, 24):
            for _ in range(2):
                rw, rh = rng.randint(bw // 2, bw), rng.randint(bh // 2, bh - 3)
                ox, oy = rng.randint(0, bw - rw), rng.randint(0, max(0, bh - rh - 3))
                roof_block(cv, bx + ox, by + oy, rw, rh,
                           rng.choice(((150, 146, 136), (118, 128, 140), (168, 150, 120), (136, 140, 142))),
                           (88, 108, 128), rng, "ac")
    elif kind == "residential":
        cv.rect(x0, y0, x0 + w - 1, y0 + h - 1, (74, 104, 60))
        street_grid(cv, x0, y0, w, h, 20, (92, 90, 86))
        for bx, by, bw, bh in blocks_in(x0, y0, w, h, 20):
            for hx in range(bx, bx + bw - 5, 8):
                for hy in (by, by + bh // 2 + 1):
                    if rng.random() < 0.85:
                        roof_block(cv, hx, hy, 6, 4, rng.choice(((164, 82, 60), (140, 70, 56), (120, 92, 70))),
                                   (200, 190, 170), rng, "ridge")
            for _ in range(3):
                cv.ellipse(rng.randrange(bx, bx + bw), rng.randrange(by, by + bh), 1.5, 1.5, (56, 92, 46))
    elif kind == "military":
        cv.rect(x0, y0, x0 + w - 1, y0 + h - 1, (88, 96, 66))
        cv.frame(x0 + 3, y0 + 3, x0 + w - 4, y0 + h - 4, (150, 150, 150))
        street_grid(cv, x0, y0, w, h, 32, (102, 98, 84))
        for bx, by, bw, bh in blocks_in(x0, y0, w, h, 32):
            for i in range(3):
                roof_block(cv, bx + 2, by + 2 + i * 8, bw - 6, 5, (92, 108, 66), (150, 144, 120), rng, "ridge")
        # heliponto
        cx, cy = x0 + w // 2, y0 + h - 18
        cv.ellipse(cx, cy, 7, 7, (110, 110, 110))
        cv.rect(cx - 2, cy - 4, cx - 1, cy + 4, (230, 230, 230))
        cv.rect(cx + 1, cy - 4, cx + 2, cy + 4, (230, 230, 230))
        cv.rect(cx - 1, cy, cx + 1, cy, (230, 230, 230))
    elif kind == "hospital":
        cv.rect(x0, y0, x0 + w - 1, y0 + h - 1, (94, 104, 94))
        street_grid(cv, x0, y0, w, h, 30)
        for i, (bx, by, bw, bh) in enumerate(blocks_in(x0, y0, w, h, 30)):
            roof_block(cv, bx + 1, by + 1, bw - 2, bh - 5, (196, 196, 190), (120, 150, 170), rng,
                       "cross" if i % 3 == 0 else "ac")
    elif kind == "outskirts":
        cv.rect(x0, y0, x0 + w - 1, y0 + h - 1, (96, 90, 64))
        for _ in range(w * h // 75):
            x, y = rng.randrange(x0 + 2, x0 + w - 6), rng.randrange(y0 + 2, y0 + h - 6)
            roof_block(cv, x, y, rng.randint(3, 5), rng.randint(2, 4),
                       rng.choice(((140, 120, 96), (110, 116, 120), (150, 90, 70), (90, 110, 130))),
                       (170, 160, 140), rng)
        for _ in range(4):  # trilhas de terra
            x, y = rng.randrange(x0, x0 + w), y0
            for _ in range(h):
                cv.px(x, y, (128, 112, 82))
                y += 1
                x += rng.choice((-1, 0, 0, 1))
                x = max(x0, min(x0 + w - 1, x))
    # decadência: crateras, carros abandonados, fumaça
    for _ in range(w * h // 2500):
        x, y = rng.randrange(x0 + 4, x0 + w - 4), rng.randrange(y0 + 4, y0 + h - 4)
        cv.rect(x, y, x + 1, y + 1, (40, 38, 36))
        cv.px(x + 2, y + 1, mix((40, 38, 36), 1.8))
    for _ in range(w * h // 1400):
        x, y = rng.randrange(x0 + 2, x0 + w - 6), rng.randrange(y0 + 2, y0 + h - 4)
        cv.rect(x, y, x + 3, y + 1, rng.choice(((150, 60, 50), (60, 90, 140), (180, 180, 170))))



# ---------------------------------------------------------------- decoração da base
# Cada item é um PNG próprio (coleção de imagens do Tiled, maps/base/base_decor.tsx);
# os itens são objetos da camada "decor" do base.tmx, só visuais.

def ground_shadow(cv, cx, cy, rx, ry):
    cv.ellipse(cx, cy, rx, ry, P["shadow"])


def wheel(cv, cx, cy, r=4):
    cv.ellipse(cx, cy, r, r, (30, 30, 34))
    cv.ellipse(cx, cy, r - 2, r - 2, (110, 110, 116))
    cv.px(cx, cy, (40, 40, 44))


def vehicle(cv, x, ground, body_w, body_col, cab_w, cargo, rng, wreck=False):
    """Veículo de lado em 3/4: teto (topo) + lateral, cabine à esquerda."""
    h_side, h_top = 12, 8
    ground_shadow(cv, x + body_w // 2 + 3, ground - 1, body_w // 2 + 3, 4)
    side_y0 = ground - 4 - h_side
    # carroceria
    if cargo == "canvas":
        cx0 = x + cab_w + 1
        cv.rect(cx0, side_y0 - 10, x + body_w - 1, side_y0 - 1, mix(body_col, 1.05))
        for xx in range(cx0, x + body_w, 6):
            cv.vline(xx, side_y0 - 10, side_y0 - 1, mix(body_col, 0.8))
        cv.hline(cx0, x + body_w - 1, side_y0 - 11, mix(body_col, 1.3))
        cv.rect(cx0, side_y0 - 18, x + body_w - 1, side_y0 - 11, mix(body_col, 1.2))
        for xx in range(cx0, x + body_w, 6):
            cv.vline(xx, side_y0 - 18, side_y0 - 11, mix(body_col, 1.0))
    cv.rect(x, side_y0, x + body_w - 1, ground - 5, body_col)
    cv.hline(x, x + body_w - 1, side_y0, mix(body_col, 1.3))
    cv.hline(x, x + body_w - 1, ground - 5, mix(body_col, 0.6))
    # cabine
    cv.rect(x + 2, side_y0 - h_top, x + cab_w - 2, side_y0 - 1, mix(body_col, 1.15))
    cv.rect(x + 3, side_y0 - h_top + 2, x + cab_w - 4, side_y0 - 2,
            P["char"] if wreck else P["glass"])
    if not wreck:
        cv.px(x + 4, side_y0 - h_top + 3, P["glass_hi"])
    cv.rect(x - 1, side_y0 + 3, x, side_y0 + 6, P["warm"] if not wreck else P["char"])  # farol
    if wreck:
        for _ in range(body_w):
            cv.px(rng.randrange(x, x + body_w), rng.randrange(side_y0 - h_top, ground - 4), P["rust"])
    wheel(cv, x + 7, ground - 4)
    wheel(cv, x + body_w - 8, ground - 4)
    if body_w > 50:
        wheel(cv, x + body_w - 18, ground - 4)


def item_truck(rng):
    cv = Canvas(76, 44)
    vehicle(cv, 2, 42, 68, (84, 98, 62), 18, "canvas", rng)
    cv.outline_alpha()
    return cv.img


def item_jeep(rng):
    cv = Canvas(48, 30)
    vehicle(cv, 2, 28, 40, (92, 104, 66), 18, None, rng)
    # estepe e antena
    cv.vline(36, 6, 16, P["metal_dk"])
    cv.outline_alpha()
    return cv.img


def item_wreck_car(rng):
    cv = Canvas(44, 28)
    vehicle(cv, 2, 26, 36, (150, 60, 50), 22, None, rng, wreck=True)
    cv.outline_alpha()
    return cv.img


def item_tent(rng):
    cv = Canvas(60, 44)
    canvas, dk, hi = (104, 112, 70), (74, 80, 50), (132, 140, 90)
    ground_shadow(cv, 32, 40, 28, 4)
    # telhado em duas águas visto de frente: lado esquerdo claro, direito escuro
    x0, x1, top, base = 4, 55, 6, 40
    mid = (x0 + x1) // 2
    for y in range(top, base):
        t = (y - top) / (base - top)
        half = int(4 + t * ((x1 - x0) // 2 - 4))
        for x in range(mid - half, mid + half + 1):
            c = hi if x < mid else dk
            if (x - mid) % 7 == 0:
                c = mix(c, 0.85)
            cv.px(x, y, c)
    cv.hline(mid - 4, mid + 4, top, mix(hi, 1.2))
    # entrada aberta
    for y in range(24, base):
        w = (y - 24) // 2
        for x in range(mid - w, mid + w + 1):
            cv.px(x, y, (40, 36, 30))
    cv.line(mid - 8, 24, mid - 14, base - 1, mix(hi, 1.15))
    cv.vline(mid, top - 3, top, P["wood_dk"])
    cv.line(x0, base - 1, x0 - 3, base + 2, P["wood_dk"])
    cv.line(x1, base - 1, x1 + 3, base + 2, P["wood_dk"])
    cv.outline_alpha()
    return cv.img


def item_watchtower(rng):
    cv = Canvas(40, 76)
    ground_shadow(cv, 22, 72, 16, 4)
    # pernas e travessas
    for lx in (8, 30):
        cv.vline(lx, 30, 72, P["wood_dk"])
        cv.vline(lx + 1, 30, 72, P["wood"])
    cv.line(9, 38, 30, 56, P["wood_dk"])
    cv.line(30, 38, 9, 56, P["wood_dk"])
    cv.hline(8, 31, 56, P["wood"])
    # escada
    cv.vline(18, 34, 72, P["wood_hi"])
    cv.vline(22, 34, 72, P["wood_hi"])
    for y in range(36, 72, 4):
        cv.hline(18, 22, y, P["wood_hi"])
    # plataforma com sacos de areia
    cv.rect(4, 24, 35, 31, P["wood"])
    cv.hline(4, 35, 24, P["wood_hi"])
    sandbag_wall(cv, 4, 35, 31, 1)
    # postes e telhado
    cv.vline(6, 10, 24, P["wood_dk"])
    cv.vline(33, 10, 24, P["wood_dk"])
    roof_corrugated(cv, 2, 4, 37, 12, (96, 104, 70), rng, 0.05)
    # holofote
    cv.rect(26, 16, 30, 19, P["metal"])
    cv.px(27, 19, P["warm"])
    cv.outline_alpha()
    return cv.img


def item_crates(rng):
    cv = Canvas(30, 28)
    ground_shadow(cv, 16, 25, 13, 3)
    crate(cv, 3, 26, 11)
    crate(cv, 16, 26, 10)
    crate(cv, 9, 15, 9)
    return cv.img


def item_barrels(rng):
    cv = Canvas(32, 22)
    ground_shadow(cv, 17, 19, 14, 3)
    barrel(cv, 3, 17, (60, 104, 70))
    barrel(cv, 13, 20, P["rust"])
    barrel(cv, 22, 17, (60, 80, 120))
    return cv.img


def item_generator(rng):
    cv = Canvas(32, 26)
    ground_shadow(cv, 17, 23, 14, 3)
    cv.rect(3, 6, 28, 12, (190, 160, 60))
    cv.hline(3, 28, 6, (220, 196, 96))
    cv.rect(3, 13, 28, 22, (160, 130, 46))
    for x in range(3, 29, 6):
        cv.rect(x, 20, x + 2, 22, P["outline"])
    cv.rect(8, 15, 16, 19, P["metal_dk"])
    for y in range(15, 20, 2):
        cv.hline(8, 16, y, P["metal"])
    cv.px(22, 16, P["red"])
    cv.px(24, 16, (90, 200, 90))
    cv.rect(23, 1, 25, 6, P["metal_dk"])  # escapamento
    cv.outline_alpha()
    return cv.img


def item_tree(rng):
    cv = Canvas(40, 48)
    ground_shadow(cv, 22, 44, 14, 4)
    cv.rect(18, 30, 21, 44, P["wood_dk"])
    cv.vline(19, 30, 44, P["wood"])
    blobs = [(20, 20, 13, 11), (12, 24, 8, 7), (28, 24, 8, 7), (20, 12, 9, 8)]
    for bx, by, rx, ry in blobs:
        cv.ellipse(bx, by, rx, ry, P["green_dk"])
    for bx, by, rx, ry in blobs:
        cv.ellipse(bx - 1, by - 1, rx - 2, ry - 2, P["green_leaf"])
    for bx, by, rx, ry in blobs:
        cv.ellipse(bx - 3, by - 3, rx * 0.45, ry * 0.4, P["green_hi"])
    for _ in range(40):
        x, y = rng.randrange(8, 32), rng.randrange(4, 30)
        if cv.get(x, y)[3]:
            cv.px(x, y, P["green_dk"])
    cv.outline_alpha()
    return cv.img


def item_dead_tree(rng):
    cv = Canvas(30, 44)
    ground_shadow(cv, 16, 41, 9, 3)
    cv.rect(13, 16, 15, 41, P["wood_dk"])
    cv.vline(13, 16, 41, P["wood"])
    for (a, b, c, d) in ((14, 24, 5, 12), (14, 20, 24, 8), (14, 16, 10, 4), (20, 12, 26, 6), (8, 16, 4, 10)):
        cv.line(a, b, c, d, P["wood_dk"])
    cv.outline_alpha()
    return cv.img


def item_bush(rng):
    cv = Canvas(22, 16)
    ground_shadow(cv, 12, 13, 9, 3)
    for bx, by, r in ((7, 9, 5), (14, 9, 5), (11, 6, 5)):
        cv.ellipse(bx, by, r, r * 0.8, P["green_dk"])
        cv.ellipse(bx - 1, by - 1, r - 2, (r - 2) * 0.8, P["green_leaf"])
    cv.px(9, 5, P["green_hi"])
    cv.px(14, 7, P["green_hi"])
    cv.outline_alpha()
    return cv.img


def item_lamp(rng):
    cv = Canvas(18, 52)
    ground_shadow(cv, 7, 49, 4, 2)
    cv.vline(6, 8, 49, P["metal_dk"])
    cv.vline(7, 8, 49, P["metal"])
    cv.hline(6, 13, 8, P["metal"])
    cv.rect(10, 9, 15, 11, P["metal_dk"])
    cv.hline(11, 14, 12, P["warm"])
    cv.rect(4, 46, 9, 49, P["metal_dk"])
    cv.outline_alpha()
    return cv.img


def item_barrier(rng):
    cv = Canvas(34, 18)
    ground_shadow(cv, 18, 15, 15, 3)
    cv.rect(2, 4, 31, 7, (186, 182, 170))
    cv.rect(1, 8, 32, 15, (160, 156, 146))
    cv.hline(1, 32, 8, (196, 192, 180))
    for x in range(1, 33, 8):
        cv.rect(x, 10, x + 3, 13, P["red"])
    cv.outline_alpha()
    return cv.img


def item_campfire(rng):
    cv = Canvas(20, 18)
    cv.ellipse(10, 13, 8, 3, (60, 56, 50))
    for x in range(3, 18, 3):
        cv.ellipse(x, 14 - (x % 2), 1.5, 1.2, P["rubble"])
    cv.line(4, 14, 15, 11, P["wood_dk"])
    cv.line(4, 11, 15, 14, P["wood"])
    cv.ellipse(10, 9, 3, 4, (232, 110, 40))
    cv.ellipse(10, 10, 1.5, 2, P["yellow"])
    cv.px(10, 3, (120, 120, 120))
    cv.px(11, 1, (100, 100, 104))
    return cv.img


def item_tires(rng):
    cv = Canvas(22, 20)
    ground_shadow(cv, 11, 17, 9, 3)
    for i in range(3):
        cv.ellipse(10, 15 - i * 4, 8, 3, (34, 34, 38))
        cv.ellipse(10, 15 - i * 4, 4, 1.4, (70, 70, 76))
    cv.outline_alpha()
    return cv.img


def item_target(rng):
    cv = Canvas(18, 30)
    ground_shadow(cv, 9, 27, 6, 2)
    cv.vline(8, 14, 27, P["wood_dk"])
    cv.ellipse(8, 9, 7, 7, (230, 224, 206))
    cv.ellipse(8, 9, 5, 5, P["red"])
    cv.ellipse(8, 9, 3, 3, (230, 224, 206))
    cv.ellipse(8, 9, 1, 1, P["red"])
    cv.outline_alpha()
    return cv.img


def item_helipad(rng):
    cv = Canvas(96, 96)
    cv.ellipse(48, 48, 46, 46, (96, 98, 96))
    cv.ellipse(48, 48, 43, 43, (122, 124, 120))
    for a in range(0, 360, 20):
        import math
        x = 48 + 44 * math.cos(math.radians(a))
        y = 48 + 44 * math.sin(math.radians(a))
        cv.rect(int(x) - 1, int(y) - 1, int(x), int(y), P["yellow"])
    cv.ellipse(48, 48, 30, 30, (230, 226, 214))
    cv.ellipse(48, 48, 27, 27, (122, 124, 120))
    cv.rect(36, 34, 41, 62, (230, 226, 214))
    cv.rect(55, 34, 60, 62, (230, 226, 214))
    cv.rect(41, 46, 55, 50, (230, 226, 214))
    for _ in range(80):
        x, y = rng.randrange(8, 88), rng.randrange(8, 88)
        if cv.get(x, y)[3]:
            cv.px(x, y, (112, 114, 110))
    return cv.img


def item_oil_stain(rng):
    cv = Canvas(26, 14)
    cv.ellipse(12, 7, 10, 4, (30, 30, 36, 110))
    cv.ellipse(16, 8, 6, 3, (24, 24, 30, 120))
    cv.px(9, 6, (90, 80, 120, 160))
    return cv.img


DECOR = [
    ("truck", item_truck), ("jeep", item_jeep), ("wreck_car", item_wreck_car), ("tent", item_tent),
    ("watchtower", item_watchtower), ("crates", item_crates), ("barrels", item_barrels),
    ("generator", item_generator), ("tree", item_tree), ("dead_tree", item_dead_tree), ("bush", item_bush),
    ("lamp", item_lamp), ("barrier", item_barrier), ("campfire", item_campfire), ("tires", item_tires),
    ("target", item_target), ("helipad", item_helipad), ("oil_stain", item_oil_stain),
]


def write_decor(root):
    """PNGs em assets/base/decor/ e a coleção de imagens maps/base/base_decor.tsx (id = ordem)."""
    out = root / "assets/base/decor"
    out.mkdir(parents=True, exist_ok=True)
    tiles, max_w, max_h, imgs = [], 0, 0, []
    for i, (name, fn) in enumerate(DECOR):
        img = fn(random.Random(f"decor-{name}"))
        img.save(out / f"{name}.png")
        imgs.append(img)
        max_w, max_h = max(max_w, img.width), max(max_h, img.height)
        tiles.append(f' <tile id="{i}" type="{name}">\n'
                     f'  <image source="../../assets/base/decor/{name}.png" width="{img.width}" height="{img.height}"/>\n'
                     f' </tile>')
    (root / "maps/base/base_decor.tsx").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        f'<tileset version="1.10" tiledversion="1.12.2" name="base_decor" tilewidth="{max_w}" '
        f'tileheight="{max_h}" tilecount="{len(DECOR)}" columns="0">\n'
        ' <grid orientation="orthogonal" width="1" height="1"/>\n'
        + "\n".join(tiles) + "\n</tileset>\n", encoding="utf-8")
    return imgs


# ---------------------------------------------------------------- main

REGION_KINDS = [  # bounds de data/world/world.tres
    ("industrial", (0, 0, 42, 47)),
    ("commercial", (45, 0, 40, 47)),
    ("residential", (88, 0, 40, 47)),
    ("military", (0, 50, 42, 46)),
    ("hospital", (45, 50, 40, 46)),
    ("outskirts", (88, 50, 40, 46)),
]


def preview(path_out, images, cols, scale=2, bg=(132, 130, 122, 255)):
    w, h = images[0].size
    rows = (len(images) + cols - 1) // cols
    sheet = Image.new("RGBA", (w * cols, h * rows), bg)
    for i, im in enumerate(images):
        sheet.alpha_composite(im, ((i % cols) * w, (i // cols) * h))
    sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST).save(path_out)


def main(root, preview_dir=None):
    root = Path(root)
    tiles_dir = root / "assets/base/tiles"
    fac_dir = root / "assets/base/facilities"
    world_dir = root / "assets/world"
    for d in (tiles_dir, fac_dir, world_dir):
        d.mkdir(parents=True, exist_ok=True)
    rng = random.Random(2026)
    sheet = Image.new("RGBA", (T * 4, T * 2))
    for i, name in enumerate(TILES):
        sheet.paste(tile_image(name, rng), ((i % 4) * T, (i // 4) * T))
    sheet.save(tiles_dir / "base_terrain.png")
    all_imgs = []
    for fid in ("barracks", "shelter", "workshop", "logistics", "farm"):
        for level in range(6):
            r = random.Random(f"{fid}-{level}")
            img = farm_image(level, r) if fid == "farm" else facility_image(fid, level, r)
            img.save(fac_dir / f"{fid}_{level}.png")
            all_imgs.append(img)
    world_map_image(REGION_KINDS, random.Random(7)).save(world_dir / "world_map.png")
    decor_imgs = write_decor(root)
    if preview_dir:
        preview(Path(preview_dir) / "facilities_preview.png", all_imgs, 6)
        sheet = Image.new("RGBA", (sum(i.width + 4 for i in decor_imgs), max(i.height for i in decor_imgs)),
                          (132, 130, 122, 255))
        x = 0
        for im in decor_imgs:
            sheet.alpha_composite(im, (x, sheet.height - im.height))
            x += im.width + 4
        sheet.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST).save(Path(preview_dir) / "decor_preview.png")
    print("arte gerada em", root)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
