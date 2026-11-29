"""Arte da interface (tema "metal tático"): ícones e molduras em pixel art.

Uso: python3 -I tools/ui_art.py RAIZ_DO_PROJETO
Grava assets/ui/icons/*.png (24 px, desenhados em 12 px e ampliados 2x) e
assets/ui/frames/*.png (texturas de 9 fatias usadas por scenes/ui/theme/ui_theme.gd).
Depois rode: godot --headless --path . --import
"""

import sys
from pathlib import Path

from PIL import Image

SCALE = 2

# Cores do tema; as mesmas de scenes/ui/theme/palette.gd.
PANEL = "1f2519"
RAISED = "29311f"
RAISED_HOVER = "343e27"
EDGE_DARK = "0b0d09"
EDGE_LIGHT = "56683f"
EDGE_SHADE = "12150f"
RIVET = "6f7a5a"
RIVET_SHINE = "a0a884"
AMBER = "e0a030"
AMBER_LIGHT = "f0c060"
AMBER_SHADE = "9a6a18"
AMBER_DIM = "7a5a1e"
BORDER_DIM = "333d29"
BAR = "1d2219"

ICONS = {
    "food": ["............", "..########..", ".#oooooooo#.", ".##########.", ".#rrrrrrrr#.", ".#rwwrrwwr#.", ".#rwwrrwwr#.", ".#rrrrrrrr#.", ".##########.", ".#oooooooo#.", "..########..", "............"],
    "materials": ["............", "............", ".bbbbbbbbbb.", ".BBBBBBBBBB.", ".bbbbbbbbbb.", "............", ".bbbbbbbbbb.", ".BBBBBBBBBB.", ".bbbbbbbbbb.", "............", "............", "............"],
    "fuel": ["....##......", "...#..#.....", "..########..", ".#rrrrrrrr#.", ".#rRrrrrRr#.", ".#rrRrrRrr#.", ".#rrrRRrrr#.", ".#rrRrrRrr#.", ".#rRrrrrRr#.", ".#rrrrrrrr#.", "..########..", "............"],
    "medicine": ["............", "....####....", "..########..", ".#wwwwwwww#.", ".#wwwrrwww#.", ".#wwwrrwww#.", ".#wrrrrrrw#.", ".#wrrrrrrw#.", ".#wwwrrwww#.", ".#wwwrrwww#.", "..########..", "............"],
    "ammo": ["............", "..y...y...y.", ".yyy.yyy.yyy", ".yyy.yyy.yyy", ".ooo.ooo.ooo", ".ooo.ooo.ooo", ".ooo.ooo.ooo", ".ooo.ooo.ooo", ".ooo.ooo.ooo", ".OOO.OOO.OOO", "............", "............"],
    "people": ["....wwww....", "...wwwwww...", "...wwwwww...", "....wwww....", "............", "..wwwwwwww..", ".wwwwwwwwww.", ".wwwwwwwwww.", ".wwwwwwwwww.", ".wwwwwwwwww.", "............", "............"],
    "soldier": ["............", "............", "...gggggg...", "..gGGGGGGg..", ".gGGGGGGGGg.", ".gGGGGGGGGg.", ".gggggggggg.", "gggggggggggg", "............", "............", "............", "............"],
    "objective": [".....y......", ".....y......", "....yyy.....", "yyyyyyyyyyy.", ".yyyyyyyyy..", "..yyyyyyy...", "..yyyyyyy...", ".yyy...yyy..", ".yy.....yy..", "............", "............", "............"],
    "skull": ["............", "...wwwwww...", "..wwwwwwww..", ".wwwwwwwwww.", ".w##ww##www.", ".w##ww##www.", ".wwwww#wwww.", "..wwwwwwww..", "...w.w.w....", "...wwwwww...", "............", "............"],
    "info": ["....aaaa....", "..aaaaaaaa..", ".aaaa##aaaa.", ".aaaaaaaaaa.", "aaaaa##aaaaa", "aaaaa##aaaaa", "aaaaa##aaaaa", "aaaaa##aaaaa", ".aaaa##aaaa.", ".aaaaaaaaaa.", "..aaaaaaaa..", "....aaaa...."],
    "clock": ["....wwww....", "..ww....ww..", ".w....w...w.", ".w....w...w.", "w.....w....w", "w.....wwww.w", "w..........w", ".w........w.", ".w........w.", "..ww....ww..", "....wwww....", "............"],
    "pause": ["............", "............", "..www..www..", "..www..www..", "..www..www..", "..www..www..", "..www..www..", "..www..www..", "..www..www..", "..www..www..", "............", "............"],
    "play": ["............", "............", "...w........", "...ww.......", "...www......", "...wwww.....", "...wwwww....", "...wwww.....", "...www......", "...ww.......", "...w........", "............"],
    "fast": ["............", "............", "............", ".w....w.....", ".ww...ww....", ".www..www...", ".wwww.wwww..", ".www..www...", ".ww...ww....", ".w....w.....", "............", "............"],
    "faster": ["............", "............", "............", "w...w...w...", "ww..ww..ww..", "www.www.www.", "wwwwwwwwwwww", "www.www.www.", "ww..ww..ww..", "w...w...w...", "............", "............"],
    "menu": ["............", "............", ".wwwwwwwwww.", ".wwwwwwwwww.", "............", ".wwwwwwwwww.", ".wwwwwwwwww.", "............", ".wwwwwwwwww.", ".wwwwwwwwww.", "............", "............"],
    "close": ["............", ".ww......ww.", ".www....www.", "..www..www..", "...wwwwww...", "....wwww....", "....wwww....", "...wwwwww...", "..www..www..", ".www....www.", ".ww......ww.", "............"],
    "build": ["............", ".oooo.......", ".ooooo......", ".oo.ooo.....", "......ooo...", ".......bbb..", "........bbb.", ".........bb.", "..........b.", "............", "............", "............"],
}
COLORS = {"#": "2a2a22", "o": "9a9aa0", "r": "c0402c", "R": "8a2a1c", "w": "dcd8c2", "b": "a8743c", "B": "7a5228", "y": "e0b040", "O": "8a7020", "g": "5a6a3a", "G": "7a8a4a", "a": AMBER}


def rgba(h, a=255):
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def icon(rows):
    im = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                im.putpixel((x, y), rgba(COLORS[ch]))
    return im.resize((12 * SCALE, 12 * SCALE), Image.NEAREST)


def bevel(size, fill, outer, light, shade, alpha=255):
    """Moldura de 1 px: borda externa, luz no topo e à esquerda, sombra embaixo e à direita."""
    w, h = size
    im = Image.new("RGBA", size, rgba(fill, alpha))
    for x in range(w):
        im.putpixel((x, 0), rgba(outer))
        im.putpixel((x, h - 1), rgba(outer))
    for y in range(h):
        im.putpixel((0, y), rgba(outer))
        im.putpixel((w - 1, y), rgba(outer))
    if light:
        for x in range(1, w - 1):
            im.putpixel((x, 1), rgba(light))
        for y in range(1, h - 1):
            im.putpixel((1, y), rgba(light))
    if shade:
        for x in range(2, w - 1):
            im.putpixel((x, h - 2), rgba(shade))
        for y in range(2, h - 1):
            im.putpixel((w - 2, y), rgba(shade))
    return im


def rivets(im):
    w, h = im.size
    for cx, cy in ((3, 3), (w - 5, 3), (3, h - 5), (w - 5, h - 5)):
        for dx in (0, 1):
            for dy in (0, 1):
                im.putpixel((cx + dx, cy + dy), rgba(RIVET))
        im.putpixel((cx, cy), rgba(RIVET_SHINE))
    return im


def frames():
    out = {}
    out["panel"] = rivets(bevel((18, 18), PANEL, EDGE_DARK, EDGE_LIGHT, EDGE_SHADE, 246))
    out["card"] = bevel((12, 12), PANEL, EDGE_DARK, EDGE_LIGHT, EDGE_SHADE, 236)
    out["modal"] = rivets(bevel((18, 18), PANEL, AMBER_DIM, EDGE_LIGHT, EDGE_SHADE))
    out["button"] = bevel((10, 10), RAISED, EDGE_DARK, EDGE_LIGHT, EDGE_SHADE)
    out["button_hover"] = bevel((10, 10), RAISED_HOVER, AMBER, EDGE_LIGHT, EDGE_SHADE)
    out["button_pressed"] = bevel((10, 10), AMBER_DIM, AMBER, EDGE_SHADE, AMBER_SHADE)
    out["button_disabled"] = bevel((10, 10), PANEL, BORDER_DIM, None, None)
    out["primary"] = bevel((10, 10), AMBER, EDGE_DARK, AMBER_LIGHT, AMBER_SHADE)
    out["primary_hover"] = bevel((10, 10), AMBER_LIGHT, EDGE_DARK, "f8d888", AMBER)
    out["primary_pressed"] = bevel((10, 10), AMBER_SHADE, EDGE_DARK, "6a4810", AMBER)
    bar = Image.new("RGBA", (8, 8), rgba(BAR, 242))
    for x in range(8):
        bar.putpixel((x, 6), rgba(EDGE_LIGHT))
        bar.putpixel((x, 7), rgba(EDGE_DARK))
    out["topbar"] = bar
    return out


def main(root):
    icons = Path(root) / "assets/ui/icons"
    icons.mkdir(parents=True, exist_ok=True)
    for name, rows in ICONS.items():
        assert len(rows) == 12 and all(len(r) == 12 for r in rows), name
        icon(rows).save(icons / f"{name}.png")
    out = Path(root) / "assets/ui/frames"
    out.mkdir(parents=True, exist_ok=True)
    for name, im in frames().items():
        im.save(out / f"{name}.png")
    print(f"ui_art: {len(ICONS)} ícones e {len(frames())} molduras em {root}/assets/ui")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
