"""Personagens da base em pixel art chibi (habitantes, H1). Direção de arte: infográfico
"Habitantes de Aftermath" v1.1 (sprite 32 × 32, cabeça grande, três tons, contorno forte,
cores sóbrias, leitura clara da função). Luz vinda da esquerda, como em tools/iso_art.py.

Cada personagem é montado por camadas (pernas, tronco e roupa, braços, cabeça, cabelo,
rosto, chapéu, ferramenta) a partir de uma ficha em CAST, e vira uma folha de quadros
de FRAME × FRAME px:
  linhas  = animação × direção, na ordem de ROWS (se = de frente, descendo para a direita
            na tela; ne = de costas, subindo para a direita). sw e nw são o espelho
            horizontal de se e ne (flip_h no jogo).
  colunas = quadros da animação (FRAMES); o resto da linha fica vazio.
O pé fica no pixel FOOT (centro de baixo), que é o ponto do chão.

Gera:
  assets/characters/<id>.png   uma folha por personagem de CAST

Uso: python3 -I tools/char_art.py . [pasta para prévias]
Requer Pillow. Determinístico (sem aleatoriedade).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

FRAME = 32
FOOT = (16, 30)
ROWS = ["idle_se", "idle_ne", "walk_se", "walk_ne", "work_se", "work_ne"]
FRAMES = {"idle": 2, "walk": 6, "work": 4}

OUTLINE = (24, 20, 18)
EYE_WHITE = (230, 226, 216)

SKIN = {"light": (226, 178, 140), "tan": (196, 142, 100), "brown": (150, 100, 68), "dark": (104, 68, 46)}
HAIR = {"black": (38, 32, 30), "brown": (92, 60, 38), "auburn": (130, 62, 38), "gray": (150, 146, 138),
        "blond": (196, 160, 90)}
C = {"olive": (92, 98, 56), "olive_dk": (66, 72, 44), "khaki": (140, 124, 84), "white": (210, 206, 194),
     "navy": (54, 62, 84), "denim": (60, 86, 128), "blue": (70, 104, 150), "brown": (110, 76, 50),
     "red": (168, 52, 42), "cream": (196, 182, 146), "gray": (110, 108, 102), "mustard": (190, 146, 52),
     "rust": (150, 82, 46), "teal": (60, 104, 98), "boot": (52, 40, 32), "black": (42, 40, 38),
     "metal": (130, 134, 136), "wood": (118, 84, 52), "plaid": (140, 52, 40), "green": (78, 112, 64),
     "orange": (196, 112, 44), "paper": (222, 214, 190), "pot": (70, 70, 68),
     "coyote": (132, 114, 80), "camo_lt": (118, 120, 78), "camo_dk": (58, 62, 40), "glove": (46, 44, 40),
     "leather": (98, 66, 44), "rag": (150, 140, 120), "blood": (110, 24, 22), "armband": (176, 44, 36)}
SKIN["zombie"] = (128, 146, 112)

# Armas em pixel art, apontando para a direita (aim). Legenda: S coronha de polímero,
# t tubo, k metal, h alça/mira, H guarda-mão, f massa de mira, g empunhadura, M carregador,
# W madeira. A luz vem de cima: o pixel sem nada acima fica mais claro.
GUNS = {
    "m4": ["          hh      f   ",
           "SSS   kkkkkkkHHHHHkkkk",
           "SSSSttkkkkkkkHHHHH    ",
           "SSS    g MMk          ",
           "       g MM           ",
           "          M           "],
    "ak": ["                  f   ",
           "WWW  kkkkkkkkWWWWkkkkk",
           "WWWWWkkkkkkkkWWWW     ",
           "WW     g  MMk         ",
           "       g   MM         ",
           "            M         "],
}
GUN_COLORS = {"S": (44, 46, 44), "t": (54, 56, 58), "k": (64, 66, 68), "h": (40, 42, 44), "H": (72, 74, 62),
              "f": (88, 90, 92), "g": (38, 38, 38), "M": (56, 58, 52), "W": (128, 84, 46)}


def draw_gun(s, ox, oy, kind, slope=0, mirror=False):
    """Desenha a arma com a coronha em (ox, oy). slope=1 inclina 1 px para cima a cada 2
    (diagonal isométrica); mirror vira para a esquerda."""
    rows = GUNS[kind]
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch == " ":
                continue
            c = GUN_COLORS[ch]
            above = rows[y - 1][x] if y > 0 and x < len(rows[y - 1]) else " "
            if above == " ":
                c = tone(c, 1.45)
            elif y == len(rows) - 1 or x + 1 >= len(row) or row[x + 1] == " ":
                c = tone(c, 0.8)
            dx = -x if mirror else x
            s.px(ox + dx, oy + y - (x // 2 if slope else 0), c)


def tone(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c[:3])


# ------------------------------------------------------------------ elenco do MVP
# skin/hair: chaves de SKIN/HAIR. head: helmet, cap, bun, scarf, hood, short, bald, long,
# bandana. style: vest, coat, overall, apron, plaid, tee. gear: rifle, medkit, wrench,
# ladle, shovel, hoe, crate. Extras: beard, glasses, mask (lenço no rosto), arm (manga).
CAST = {
    "sergeant": dict(skin="brown", hair="black", head="helmet", hat=C["olive_dk"], top=C["olive"],
                     style="plate", vest=C["coyote"], legs=C["olive"], gear="rifle", gun="m4", camo=True,
                     gloves=True, knees=True, goggles=True, stubble=True),
    "medic": dict(skin="light", hair="auburn", head="bun", top=C["white"], style="coat", inner=C["teal"],
                  legs=C["navy"], gear="medkit"),
    "cook": dict(skin="dark", hair="black", head="scarf", hat=C["red"], top=C["brown"], style="apron",
                 apron=C["cream"], legs=C["gray"], gear="ladle"),
    "mechanic": dict(skin="tan", hair="brown", head="cap", hat=C["blue"], top=C["denim"], style="overall",
                     inner=C["gray"], legs=C["denim"], gear="wrench", beard=True),
    # turma de trabalho: quatro variantes (cada membro do grupo usa uma, de forma fixa)
    "worker_1": dict(skin="light", hair="gray", head="short", top=C["plaid"], style="plaid", legs=C["navy"],
                     gear="shovel", beard=True, glasses=True),
    "worker_2": dict(skin="tan", hair="black", head="long", top=C["mustard"], style="tee", legs=C["brown"],
                     gear="hoe"),
    "worker_3": dict(skin="dark", hair="black", head="bald", top=C["green"], style="tee", legs=C["khaki"],
                     gear="shovel"),
    "worker_4": dict(skin="brown", hair="brown", head="cap", hat=C["olive"], top=C["teal"], style="tee",
                     legs=C["navy"], gear="crate"),
    # inimigos (ataques à base)
    "zombie_1": dict(skin="zombie", hair="black", head="short", top=C["gray"], style="torn", legs=C["navy"],
                     gear="claws", undead=True),
    "zombie_2": dict(skin="zombie", hair="brown", head="long", top=C["mustard"], style="torn", legs=C["brown"],
                     gear="claws", undead=True),
    "zombie_3": dict(skin="zombie", hair="gray", head="bald", top=C["white"], style="torn", legs=C["gray"],
                     gear="claws", undead=True),
    "rebel": dict(skin="tan", hair="black", head="beanie", hat=C["black"], top=C["leather"], style="jacket",
                  legs=C["denim"], gear="rifle", gun="ak", mask=True, armband=True, gloves=True),
}


class Spr:
    """Quadro de pixels. box() pinta em três tons: coluna clara à esquerda, sombra à
    direita (duas colunas) e na última linha."""

    def __init__(self):
        self.img = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
        self.p = self.img.load()

    def px(self, x, y, c):
        if 0 <= x < FRAME and 0 <= y < FRAME:
            self.p[x, y] = (*c[:3], 255)

    def box(self, x0, y0, x1, y1, c, r=0, flat=False):
        hi, sh, deep = tone(c, 1.22), tone(c, 0.72), tone(c, 0.52)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if r and min(x - x0, x1 - x) + min(y - y0, y1 - y) < r:
                    continue  # canto arredondado
                col = c
                if not flat and x1 > x0:
                    if x == x0 or (x == x0 + 1 and y == y0 + 1):
                        col = hi
                    elif x == x1:
                        col = deep
                    elif x == x1 - 1 and x1 - x0 > 3:
                        col = sh
                    elif y == y1 and y1 > y0:
                        col = sh
                self.px(x, y, col)

    def line(self, pts, c):
        for (x, y) in pts:
            self.px(x, y, c)

    def outline(self):
        src = self.img.copy().load()
        for y in range(FRAME):
            for x in range(FRAME):
                if src[x, y][3]:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < FRAME and 0 <= ny < FRAME and src[nx, ny][3]:
                        self.p[x, y] = (*OUTLINE, 255)
                        break


# ------------------------------------------------------------------ poses
def pose(gear, anim, i):
    """bob: corpo desce; legs: (abertura, elevação) de cada perna; hands: (dx, dy) de cada
    mão (esquerda, direita); tool: estado da ferramenta; look: olhar (−1, 0, 1)."""
    p = dict(bob=0, legs=((0, 0), (0, 0)), hands=((0, 0), (0, 0)), tool="rest", look=0, phase=i)
    if anim == "idle":
        p["bob"] = i  # respira: o corpo desce um pixel no segundo quadro
        if gear == "rifle":
            p["tool"] = "carry"
        return p
    if gear == "claws":
        if anim == "idle":
            p["bob"] = i
            p["hands"] = ((1, -4 + i), (-1, -4 + i))
        elif anim == "walk":  # arrasta os pés, braços estendidos, corpo torto
            p["bob"] = [0, 1, 1, 0, 1, 1][i]
            lift = [(0, 0), (0, 1), (0, 2), (0, 0), (1, 0), (2, 0)][i]
            p["legs"] = ((0, lift[0]), (1, lift[1]))
            p["hands"] = ((1, -5 + [0, 1, 0, 1, 0, 1][i]), (-1, -5 + [1, 0, 1, 0, 1, 0][i]))
        else:  # ataque: golpeia com uma mão e depois a outra
            p["bob"] = [0, 1, 0, 1][i]
            p["hands"] = ((2, [-8, -2, -5, -5][i]), (-2, [-5, -5, -8, -2][i]))
            p["tool"] = "bite" if i % 2 else "rest"
        return p
    if anim == "walk":
        # contato (pernas abertas), descida (corpo baixo, pé de trás sobe), passagem
        # (pé de trás no alto, corpo sobe); depois o mesmo com a outra perna
        p["bob"] = [0, 1, -1, 0, 1, -1][i]
        spread = [1, 1, 0, 1, 1, 0][i]
        lift = [(0, 0), (0, 1), (0, 3), (0, 0), (1, 0), (3, 0)][i]
        p["legs"] = ((spread, lift[0]), (spread, lift[1]))
        sw = [2, 1, 0, -2, -1, 0][i]
        p["hands"] = ((0, sw), (0, -sw))
        p["tool"] = "carry" if gear in ("rifle", "crate") else "rest"
        return p
    # trabalho (4 quadros), por ferramenta
    if gear in ("shovel", "hoe"):  # ergue, desce, crava no chão, puxa
        p["bob"] = [0, 0, 1, 1][i]
        p["hands"] = ((0, [-4, -1, 2, 1][i]), (0, [-7, -3, 1, 0][i]))
        p["tool"] = ["up", "mid", "down", "down"][i]
    elif gear == "wrench":  # aperta: a chave gira
        p["hands"] = ((0, 0), ([0, 1, 1, 0][i], [-3, -4, -3, -2][i]))
        p["tool"] = ["v", "d", "h", "d"][i]
    elif gear == "rifle":  # vigia: olha para um lado e outro, ergue e mira
        p["look"] = [-1, 1, 0, 0][i]
        p["tool"] = ["carry", "carry", "aim", "aim"][i]
        p["hands"] = ((0, [0, 0, -3, -3][i]), (0, [0, 0, -3, -3][i]))
    elif gear == "ladle":  # mexe a panela em círculo
        p["hands"] = ((0, 0), ([0, 1, 0, -1][i], [-1, 0, 1, 0][i]))
        p["tool"] = "stir"
    elif gear == "medkit":  # anota na prancheta
        p["hands"] = ((1, -3), ([0, 1, 0, -1][i] - 1, -4 + [0, 0, 1, 0][i]))
        p["bob"] = [0, 0, 1, 1][i]
        p["tool"] = "write"
    elif gear == "crate":  # levanta e baixa a caixa
        p["bob"] = [1, 0, 0, 1][i]
        p["hands"] = ((0, [1, -2, -3, 0][i]),) * 2
        p["tool"] = "carry"
    return p


# ------------------------------------------------------------------ montagem
def figure(spec, facing, anim, i):
    s = Spr()
    back = facing == "ne"
    p = pose(spec["gear"], anim, i)
    b = p["bob"]
    skin, hair = SKIN[spec["skin"]], HAIR[spec["hair"]]

    legs_layer(s, spec, p)
    hands = arm_positions(p, b)
    if back:  # de costas, a ferramenta fica na frente do corpo (escondida por ele)
        gear_layer(s, spec, p, hands, back, b)
    torso_layer(s, spec, back, b, skin)
    if not (back and spec.get("undead")):
        arms_layer(s, spec, hands, b, skin)
    if back and spec["gear"] == "rifle" and p["tool"] != "aim":
        draw_gun(s, 21, 25 + b, spec.get("gun", "m4"), slope=1, mirror=True)  # bandoleira, às costas
    head_layer(s, spec, back, b, skin, hair, p["look"])
    if not back:
        gear_layer(s, spec, p, hands, back, b)
    s.outline()
    return s.img


def legs_layer(s, spec, p):
    legs = spec["legs"]
    b = p["bob"]
    for side, (spread, lift) in zip((-1, 1), p["legs"]):
        x0 = 11 - spread if side < 0 else 17 + spread
        top = 23 + max(b, 0)
        bottom = 27 - lift
        s.box(x0, top, x0 + 3, bottom, legs if side < 0 else tone(legs, 0.88))
        if spec.get("camo"):
            camo(s, x0, top, x0 + 3, bottom)
        if spec.get("knees") and bottom - top >= 3:
            s.box(x0, top + 1, x0 + 3, top + 2, C["black"], flat=True)
            s.px(x0, top + 1, tone(C["black"], 1.6))
        elif spec.get("undead"):
            s.px(x0 + 1, top + 2, tone(legs, 0.55)), s.px(x0 + 2, top + 3, C["blood"])  # rasgo
        else:
            s.px(x0 + 1, top + 2, tone(legs, 0.75))  # dobra do joelho
        bx0, bx1 = (x0 - 1, x0 + 3) if side < 0 else (x0, x0 + 4)
        s.box(bx0, bottom + 1, bx1, bottom + 3, C["boot"], r=1)
        s.px(bx0 + 1, bottom + 1, tone(C["boot"], 1.5))  # brilho do couro
        s.line([(x, bottom + 3) for x in range(bx0 + 1, bx1)], tone(C["boot"], 0.55))  # sola
        if spec.get("camo"):
            s.px(bx0 + 2, bottom + 1, tone(C["boot"], 1.25))  # cadarço


def camo(s, x0, y0, x1, y1):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if not s.p[x, y][3]:
                continue
            k = (x * 7 + y * 13) % 11
            if k < 2:
                s.px(x, y, C["camo_dk"])
            elif k == 5:
                s.px(x, y, C["camo_lt"])


def arm_positions(p, b):
    (ldx, ldy), (rdx, rdy) = p["hands"]
    return (8 + ldx, 23 + b + ldy), (23 + rdx, 23 + b + rdy)


def arms_layer(s, spec, hands, b, skin):
    sleeve = spec.get("arm", spec["top"])
    if spec["style"] == "overall":
        sleeve = spec["inner"]
    shoulder = 16 + b
    if spec.get("undead"):  # braços estendidos para a frente (para a direita, de 3/4)
        for k, (hx, hy) in enumerate(hands):
            if hands is None:
                break
            y = hy - 1 + k
            x0, x1 = (9, 17) if k == 0 else (16, 24)
            col = sleeve if k == 0 else tone(sleeve, 0.9)
            s.box(x0, y, x1, y + 2, col)
            s.px(x0 + 3, y + 1, skin)  # manga rasgada
            s.box(x1 + 1, y, x1 + 3, y + 2, skin if k == 0 else tone(skin, 0.86), flat=True)
            s.px(x1 + 3, y + 3, tone(skin, 0.7))  # dedos
        return
    for k, (hx, hy) in enumerate(hands):
        x0 = hx - 1
        y0, y1 = (shoulder, hy - 1) if hy - 1 >= shoulder else (hy + 2, shoulder + 1)
        s.box(x0, y0, x0 + 2, y1, sleeve if k == 0 else tone(sleeve, 0.9))
        if spec.get("camo"):
            camo(s, x0, y0, x0 + 2, y1)
        if spec.get("armband") and k == 0:
            s.line([(x0, shoulder + 2), (x0 + 1, shoulder + 2), (x0 + 2, shoulder + 2)], C["armband"])
        if spec.get("undead"):
            s.px(x0 + 1, (y0 + y1) // 2, skin)  # manga rasgada
        hand = C["glove"] if spec.get("gloves") else skin
        s.box(x0, hy, x0 + 2, hy + 1, hand if k == 0 else tone(hand, 0.86), flat=True)
        s.px(x0, hy, tone(hand, 1.25))


def torso_layer(s, spec, back, b, skin):
    top, style = spec["top"], spec["style"]
    t0 = 15 + b
    t1 = 23 + b
    s.box(10, t0, 21, t1, top, r=1)
    if spec.get("camo"):
        camo(s, 10, t0, 21, t1)
    if style == "plate":
        v = spec["vest"]
        s.box(10, t0 + 1, 21, t1 - 1, v, r=1)
        for y in range(t0 + 2, t1 - 1, 2):  # fitas MOLLE
            s.line([(x, y) for x in range(11, 21, 2)], tone(v, 0.72))
        if back:
            s.box(12, t0 + 2, 19, t0 + 6, tone(v, 0.82))  # bolsa de hidratação
            s.line([(12, t0 + 2), (14, t0 + 2)], tone(v, 1.25))
            s.box(18, t0 - 1, 19, t0 + 3, C["black"], flat=True)  # rádio
            s.line([(19, y) for y in range(t0 - 6, t0 - 1)], (30, 30, 30))  # antena
        else:
            for x in (11, 14, 17):  # três porta-carregadores
                s.box(x, t0 + 5, x + 2, t1 - 1, tone(v, 0.86))
                s.line([(x, t0 + 5), (x + 2, t0 + 5)], tone(v, 1.28))
            s.box(11, t0 + 1, 14, t0 + 3, tone(v, 0.9))  # bolsa administrativa
            s.px(12, t0 + 2, C["red"])  # tira de identificação
            s.px(19, t0 + 2, C["black"]), s.px(19, t0 + 3, tone(C["metal"], 1.2))  # lanterna
            s.line([(10, t0), (11, t0), (20, t0), (21, t0)], tone(v, 1.2))  # alças nos ombros
        belt(s, b, back)
        s.box(19, 23 + b, 21, 25 + b, C["black"], flat=True) if not back else None  # coldre
    elif style == "torn":
        for (x, y) in ((12, t0 + 3), (13, t0 + 4), (18, t0 + 5), (19, t0 + 6), (15, t1 - 1), (11, t1)):
            s.px(x, y + (0 if back else 0), tone(top, 0.45))  # rasgos
        s.px(16, t0 + 2, skin), s.px(17, t0 + 3, skin)
        if not back:
            for (x, y) in ((14, t0 + 5), (15, t0 + 5), (15, t0 + 6), (16, t0 + 7), (19, t0 + 1)):
                s.px(x, y, C["blood"])
            s.box(14, t0, 17, t0 + 1, skin, flat=True)
        belt(s, b, back, color=tone(top, 0.6))
    elif style == "jacket":
        if not back:
            s.box(15, t0, 16, t1, tone(top, 0.7), flat=True)  # zíper aberto
            s.line([(15, y) for y in range(t0, t0 + 4)], C["gray"])  # camiseta
            s.line([(11, t0), (12, t0 + 1), (20, t0), (19, t0 + 1)], tone(top, 1.3))  # gola
            s.box(11, t0 + 5, 13, t0 + 7, tone(top, 0.82), flat=True)  # bolso
            s.line([(x, t0 + 3 + (x - 10) // 3) for x in range(10, 21)], C["black"])  # bandoleira
        else:
            s.line([(x, t0 + 1 + (21 - x) // 3) for x in range(11, 22)], C["black"])
        belt(s, b, back)
    elif style == "vest":
        v = spec["vest"]
        if back:
            s.box(10, t0 + 1, 21, t1 - 1, v, r=1)
            s.box(12, t0 + 3, 19, t0 + 6, tone(v, 0.8))  # mochila de hidratação
            s.line([(12, t0 + 3), (13, t0 + 3)], tone(v, 1.25))
        else:
            s.box(10, t0 + 1, 14, t1 - 1, v)
            s.box(17, t0 + 1, 21, t1 - 1, v)
            for x in (11, 18):  # bolsos com aba
                s.box(x, t0 + 4, x + 2, t0 + 6, tone(v, 0.8), flat=True)
                s.line([(x, t0 + 4), (x + 1, t0 + 4)], tone(v, 1.3))
            s.box(15, t0 + 1, 16, t1 - 1, tone(top, 0.85), flat=True)
            s.px(13, t0 + 2, C["red"]) if spec.get("badge") else None
        belt(s, b, back)
    elif style == "coat":
        s.box(10, t0, 21, t1 + 3, top, r=1)  # jaleco até as coxas
        if not back:
            s.box(14, t0, 17, t0 + 6, spec["inner"], flat=True)  # gola em V
            s.line([(14, t0), (17, t0)], tone(top, 1.1))
            s.line([(15, y) for y in range(t0 + 7, t1 + 3)], tone(top, 0.7))
            s.box(18, t0 + 3, 20, t0 + 5, top, flat=True)  # bolso com cruz
            s.line([(19, t0 + 3), (18, t0 + 4), (19, t0 + 4), (20, t0 + 4), (19, t0 + 5)], C["red"])
            s.line([(11, t0 + 6), (12, t0 + 6)], (60, 60, 60))  # caneta
        else:
            s.line([(15, y) for y in range(t1 - 1, t1 + 4)], tone(top, 0.72))  # fenda
    elif style == "overall":
        s.box(10, t0, 21, t1, spec["inner"], r=1)  # camiseta por baixo
        s.box(11, t0 + 3, 20, t1 + 1, top)
        if not back:
            s.box(11, t0, 12, t0 + 3, top, flat=True)
            s.box(19, t0, 20, t0 + 3, top, flat=True)
            s.px(11, t0 + 3, C["metal"]), s.px(20, t0 + 3, C["metal"])
            s.box(14, t0 + 4, 17, t0 + 6, tone(top, 0.78), flat=True)  # bolso do peito
            s.px(17, t0 + 4, C["orange"])  # lápis no bolso
        else:
            s.line([(12, t0), (13, t0 + 1), (14, t0 + 2), (19, t0), (18, t0 + 1), (17, t0 + 2)], top)
    elif style == "apron":
        if not back:
            s.box(12, t0 + 2, 19, t1 + 3, spec["apron"])
            s.line([(12, y) for y in range(t0, t0 + 2)] + [(19, y) for y in range(t0, t0 + 2)], spec["apron"])
            s.box(14, t0 + 6, 17, t0 + 7, tone(spec["apron"], 0.8), flat=True)  # bolso
            s.px(16, t0 + 3, tone(C["red"], 0.8))  # mancha
        else:
            s.line([(14, t0 + 6), (15, t0 + 7), (16, t0 + 7), (17, t0 + 6)], spec["apron"])  # laço
        belt(s, b, back, color=tone(spec["apron"], 0.85))
    elif style == "plaid":
        for y in range(t0, t1):
            for x in range(10, 22):
                if (x // 2 + y // 2) % 2 == 0 and s.p[x, y][3]:
                    s.px(x, y, tone(top, 0.72 if x < 20 else 0.5))
        if not back:
            s.box(15, t0, 16, t0 + 2, skin, flat=True)  # gola aberta
        belt(s, b, back)
    else:  # tee
        if not back:
            s.box(14, t0, 17, t0 + 1, skin, flat=True)  # gola
            s.line([(14, t0 + 2), (15, t0 + 2), (16, t0 + 2), (17, t0 + 2)], tone(top, 0.8))
        belt(s, b, back)


def belt(s, b, back, color=None):
    y = 23 + b
    s.line([(x, y) for x in range(10, 22)], color or C["black"])
    if not back and color is None:
        s.px(15, y, C["metal"]), s.px(16, y, C["metal"])


def head_layer(s, spec, back, b, skin, hair, look):
    h0 = 3 + b
    s.box(9, h0 + 2, 22, h0 + 12, skin, r=2)
    s.px(8, h0 + 7, tone(skin, 0.9))  # orelha esquerda (lado da luz)
    s.px(23, h0 + 7, tone(skin, 0.68))
    if back:
        s.box(9, h0 + 1, 22, h0 + 10, hair, r=2)
        s.line([(11, h0 + 3), (12, h0 + 3), (13, h0 + 2)], tone(hair, 1.35))  # brilho
    else:
        hairstyle(s, spec["head"], h0, hair)
        face(s, spec, h0, skin, hair, look)
    hat_layer(s, spec, back, h0, skin, hair)


def hairstyle(s, head, h0, hair):
    if head == "bald":
        s.line([(9, h0 + 6), (9, h0 + 7), (22, h0 + 6), (22, h0 + 7)], hair)
        s.line([(12, h0 + 3), (13, h0 + 3)], (255, 255, 255))  # reflexo
        return
    s.box(9, h0 + 1, 22, h0 + 4, hair, r=2)
    s.box(9, h0 + 4, 10, h0 + 7, hair, flat=True)  # costeleta (mais cabelo do lado da luz)
    s.box(21, h0 + 4, 22, h0 + 5, tone(hair, 0.8), flat=True)
    s.line([(11, h0 + 2), (12, h0 + 2), (13, h0 + 1)], tone(hair, 1.35))
    if head == "long":
        s.box(8, h0 + 3, 10, h0 + 14, hair, flat=True)
        s.box(21, h0 + 3, 23, h0 + 13, tone(hair, 0.8), flat=True)


def face(s, spec, h0, skin, hair, look):
    if spec.get("undead"):
        for x in (12, 18):  # olhos vazios
            s.line([(x - 1, h0 + 6), (x + 2, h0 + 6)], tone(skin, 0.55))
            s.px(x, h0 + 7, (214, 206, 150)), s.px(x + 1, h0 + 7, (214, 206, 150)), s.px(x + 1, h0 + 8, tone(skin, 0.5))
        s.box(14, h0 + 10, 18, h0 + 12, (52, 20, 20), flat=True)  # boca aberta
        s.px(15, h0 + 10, EYE_WHITE), s.px(17, h0 + 10, EYE_WHITE)
        s.px(10, h0 + 9, tone(skin, 0.62)), s.px(20, h0 + 4, C["blood"]), s.px(21, h0 + 5, C["blood"])
        return
    brow = tone(hair, 0.7) if spec["head"] != "bald" else tone(skin, 0.6)
    ex = (12 + look, 18 + look)  # olhos um pouco para a direita: rosto de 3/4 (SE)
    for x in ex:
        s.line([(x, h0 + 6), (x + 1, h0 + 6)], brow)
        s.px(x, h0 + 7, EYE_WHITE), s.px(x + 1, h0 + 7, OUTLINE), s.px(x + 1, h0 + 8, OUTLINE)
        s.px(x, h0 + 8, tone(skin, 0.85))
    s.px(16 + look, h0 + 9, tone(skin, 0.7))  # nariz
    s.line([(15, h0 + 11), (16, h0 + 11), (17, h0 + 11)], tone(skin, 0.58))
    s.px(10, h0 + 9, tone(skin, 1.1))  # maçã do rosto
    s.line([(x, h0 + 12) for x in range(12, 20)], tone(skin, 0.8))  # sombra do queixo
    if spec.get("stubble"):
        for x in range(11, 21, 3):
            s.px(x, h0 + 12, tone(skin, 0.78))
    if spec.get("beard"):
        bc = tone(hair, 0.95)
        s.box(10, h0 + 9, 21, h0 + 13, bc, r=2)
        s.line([(13, h0 + 9), (14, h0 + 9), (17, h0 + 9), (18, h0 + 9)], bc)  # bigode
        s.line([(15, h0 + 11), (16, h0 + 11)], tone(skin, 0.5))
    if spec.get("glasses"):
        for x in (11, 17):
            s.box(x, h0 + 7, x + 3, h0 + 8, (64, 64, 62), flat=True)
            s.px(x + 1, h0 + 7, (176, 196, 206)), s.px(x + 2, h0 + 8, (116, 136, 146))
        s.line([(15, h0 + 7), (16, h0 + 7)], (64, 64, 62))


def hat_layer(s, spec, back, h0, skin, hair):
    head, hat = spec["head"], spec.get("hat")
    if head == "helmet":
        s.box(8, h0 - 1, 23, h0 + 4, hat, r=3)
        s.line([(x, h0 + 5) for x in range(7, 25)], tone(hat, 0.72))  # aba
        for x in range(10, 22, 3):  # rede da camuflagem
            s.px(x, h0 + 1, tone(hat, 0.62)), s.px(x + 1, h0 + 2, tone(hat, 1.25))
        if not back:  # jugular, do lado da sombra
            s.line([(21, y) for y in range(h0 + 6, h0 + 11)], tone(C["black"], 1.2))
    elif head == "cap":
        s.box(9, h0, 22, h0 + 4, hat, r=2)
        if back:
            s.line([(x, h0 + 4) for x in range(13, 19)], tone(hat, 0.6))  # fecho
        else:
            s.line([(x, h0 + 5) for x in range(13, 25)], tone(hat, 0.68))  # aba
            s.box(14, h0 + 1, 16, h0 + 2, tone(hat, 1.35), flat=True)  # emblema
    elif head == "bun":
        s.box(11, h0 - 3, 19, h0 + 1, hair, r=1)
        s.line([(13, h0 - 2), (14, h0 - 2)], tone(hair, 1.35))
        s.line([(x, h0 + 1) for x in range(13, 18)], tone(hair, 0.6))  # elástico
        if not back:
            s.box(9, h0 + 4, 10, h0 + 11, hair, flat=True)  # mecha solta
    elif head == "scarf":
        s.box(8, h0, 23, h0 + 5, hat, r=3)
        s.box(22, h0 + 5, 24, h0 + 9, tone(hat, 0.8), r=1)  # nó
        for x in range(10, 22, 3):  # estampa
            s.px(x, h0 + 2, tone(hat, 1.35)), s.px(x + 1, h0 + 3, tone(hat, 0.7))
    elif head == "beanie":
        s.box(9, h0 - 1, 22, h0 + 4, hat, r=3)
        s.line([(x, h0 + 3) for x in range(9, 23)], tone(hat, 1.4))  # barra dobrada
        s.line([(11, h0), (12, h0)], tone(hat, 1.6))
    if spec.get("goggles"):  # óculos de proteção sobre o capacete
        y = h0 + 2
        s.line([(x, y) for x in range(8, 24)], C["black"])
        if not back:
            s.box(11, y - 1, 14, y, (96, 132, 120), flat=True), s.box(17, y - 1, 20, y, (96, 132, 120), flat=True)
            s.px(11, y - 1, (180, 210, 200)), s.px(17, y - 1, (180, 210, 200))
    if spec.get("mask") and not back:  # lenço sobre o rosto
        s.box(10, h0 + 9, 21, h0 + 13, C["armband"], r=1)
        s.line([(11, h0 + 10), (13, h0 + 11), (16, h0 + 10), (19, h0 + 11)], tone(C["armband"], 0.7))


def gear_layer(s, spec, p, hands, back, b):
    gear, tool = spec["gear"], p["tool"]
    (lx, ly), (rx, ry) = hands
    if gear == "rifle":
        if back:
            return
        kind = spec.get("gun", "m4")
        if tool == "aim":  # coronha no ombro, cano para a frente
            draw_gun(s, 9, ry - 3, kind)
            if p["phase"] == 3:  # disparo
                y = ry - 2
                s.line([(31, y), (30, y - 1), (30, y + 1)], (255, 214, 120))
        else:  # junto ao peito, na diagonal
            draw_gun(s, 6, 25 + b, kind, slope=1)
    elif gear == "medkit":
        if tool == "write":  # prancheta na mão esquerda, caneta na direita
            s.box(lx + 1, ly - 3, lx + 6, ly + 2, C["wood"], flat=True)
            s.box(lx + 2, ly - 2, lx + 5, ly + 1, C["paper"], flat=True)
            s.line([(lx + 3, ly - 1), (lx + 4, ly - 1), (lx + 3, ly + 0)], (90, 90, 90))
            s.line([(rx, ry - 1), (rx - 1, ry - 2)], (60, 60, 160))
        else:  # maleta com cruz
            s.box(rx - 2, ry + 2, rx + 3, ry + 6, C["white"], r=1)
            s.line([(rx, ry + 3), (rx, ry + 5), (rx - 1, ry + 4), (rx + 1, ry + 4), (rx + 2, ry + 4)], C["red"])
            s.px(rx + 1, ry + 3, C["red"]), s.px(rx + 1, ry + 5, C["red"])
    elif gear == "wrench":
        shapes = {
            "rest": [(rx + 1, ry + 2 + k) for k in range(5)], "v": [(rx + 1, ry - 4 + k) for k in range(5)],
            "d": [(rx + 1 + k, ry - 1 - k) for k in range(5)], "h": [(rx + 1 + k, ry) for k in range(5)],
        }
        pts = shapes[tool if tool in shapes else "rest"]
        s.line(pts, C["metal"])
        ex, ey = pts[-1]
        s.line([(ex - 1, ey), (ex + 1, ey), (ex - 1, ey - 1) if tool != "rest" else (ex - 1, ey + 1)],
               tone(C["metal"], 1.2))
    elif gear == "ladle":
        if tool == "stir":
            py = 25 + b
            s.box(19, py, 28, py + 5, C["pot"], r=1)  # panela no chão à frente
            s.line([(x, py) for x in range(20, 28)], (140, 104, 58))  # sopa
            s.line([(rx + 1, ry - 3 + k) for k in range(5)], C["metal"])
            if p["phase"] % 2 == 0:
                s.line([(22, py - 3), (23, py - 4), (25, py - 2), (26, py - 3)], (210, 210, 206))  # vapor
        else:
            s.line([(rx + 1, ry - 5 + k) for k in range(6)], C["metal"])
            s.box(rx, ry - 7, rx + 2, ry - 6, C["metal"], flat=True)
    elif gear in ("shovel", "hoe"):
        blade = C["metal"]
        if tool == "up":  # cabo erguido sobre o ombro
            pts = [(rx + 1 - k // 3, ry - k) for k in range(10)]
            s.line(pts, C["wood"])
            tx, ty = pts[-1]
            s.box(tx - 2, ty - 3, tx + 1, ty, blade) if gear == "shovel" else s.box(tx - 3, ty, tx, ty + 1, blade)
        elif tool == "mid":
            pts = [(rx + 1 + k, ry - 2 + k // 2) for k in range(7)]
            s.line(pts, C["wood"])
            tx, ty = pts[-1]
            s.box(tx, ty - 1, tx + 3, ty + 2, blade) if gear == "shovel" else s.box(tx, ty, tx + 1, ty + 3, blade)
        elif tool == "down":  # cravada no chão à frente
            pts = [(rx + 1 + k // 2, ry + k) for k in range(7)]
            s.line(pts, C["wood"])
            tx, ty = pts[-1]
            s.box(tx - 1, ty, tx + 2, ty + 3, blade)
            s.line([(tx - 3, ty + 4), (tx + 4, ty + 4)], (90, 70, 50))  # terra
        else:  # em pé, ao lado
            s.line([(rx + 2, ry - 10 + k) for k in range(12)], C["wood"])
            s.box(rx + 1, ry + 2, rx + 3, ry + 5, blade) if gear == "shovel" else \
                s.box(rx + 1, ry - 11, rx + 4, ry - 10, blade)
    elif gear == "crate" and tool == "carry":
        y = min(ly, ry) - 4
        crate = (168, 128, 78)
        s.box(9, y, 22, y + 6, crate)
        s.line([(x, y + 3) for x in range(9, 23)], tone(crate, 0.62))  # tábuas
        s.line([(10 + k, y + 1 + k // 3) for k in range(12)], tone(crate, 0.78))  # travessa
        s.line([(10, y + 1), (11, y + 1)], tone(crate, 1.3))


# ------------------------------------------------------------------ folhas e prévias
def sheet(spec):
    out = Image.new("RGBA", (FRAME * max(FRAMES.values()), FRAME * len(ROWS)), (0, 0, 0, 0))
    for r, row in enumerate(ROWS):
        anim, facing = row.split("_")
        for i in range(FRAMES[anim]):
            out.paste(figure(spec, facing, anim, i), (i * FRAME, r * FRAME))
    return out


def preview_sheets(path, sheets, scale=4, bg=(30, 32, 28, 255)):
    names = list(sheets)
    cell_w = FRAME * max(FRAMES.values()) * scale + 70
    cell_h = FRAME * len(ROWS) * scale + 20
    cols = 4
    rows = (len(names) + cols - 1) // cols
    img = Image.new("RGBA", (cell_w * cols, cell_h * rows), bg)
    d = ImageDraw.Draw(img)
    for k, n in enumerate(names):
        x, y = (k % cols) * cell_w, (k // cols) * cell_h
        d.text((x + 4, y + 4), n, fill=(230, 220, 190, 255))
        for r, row in enumerate(ROWS):
            d.text((x + 4, y + 20 + r * FRAME * scale + FRAME * scale // 2), row, fill=(150, 150, 130, 255))
        sh = sheets[n]
        img.alpha_composite(sh.resize((sh.width * scale, sh.height * scale), Image.NEAREST), (x + 66, y + 16))
    img.save(path)


def main(root, preview_dir=None):
    out_dir = Path(root) / "assets" / "characters"
    out_dir.mkdir(parents=True, exist_ok=True)
    sheets = {}
    for cid, spec in CAST.items():
        sh = sheet(spec)
        sh.save(out_dir / f"{cid}.png")
        sheets[cid] = sh
    if preview_dir:
        Path(preview_dir).mkdir(parents=True, exist_ok=True)
        preview_sheets(Path(preview_dir) / "char_sheets_preview.png", sheets)
    return sheets


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
