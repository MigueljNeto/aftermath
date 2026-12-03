"""Converte uma folha de personagem feita fora (imagem grande, 6 × 6 quadros nesta ordem de
linhas: idle_se, idle_ne, walk_se, walk_ne, work_se, work_ne com 2/2/6/6/4/4
quadros) para o padrão do jogo em 64 px (ADR-061): folha 384 × 384, fundo transparente,
paleta reduzida, contorno de 1 px e cada quadro alinhado pelos pés no ponto (32, 60).

O fundo pode ser transparência de verdade ou uma cor clara/xadrez desenhado: a área clara
ligada à borda de cada quadro vira transparente.

Uso: python3 -I tools/sprite_import.py ORIGEM.png ID [--preview ARQ.png] [--colors N]
Gera assets/characters/<ID>.png (rode `godot --headless --path . --import` depois).
Requer Pillow, numpy e scipy.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

FRAME = 64
FOOT = (32, 60)
FIGURE_H = 54  # altura da figura: dos pés ao topo da cabeça
USED = [2, 2, 6, 6, 4, 4]
OUTLINE = (24, 20, 18)
FEET_BAND = 0.22  # parte de baixo da figura usada para achar o centro dos pés


def foreground(rgba):
    rgb = rgba[..., :3].astype(int)
    if rgba[..., 3].min() < 128:
        return rgba[..., 3] >= 128
    mx, mn = rgb.max(2), rgb.min(2)
    light = (mn > 190) & (mx - mn < 24)
    lab, _ = ndimage.label(light)
    h, w = light.shape
    bg = np.zeros_like(light)
    for r in range(6):
        for c in range(6):
            y0, y1, x0, x1 = r * h // 6, (r + 1) * h // 6, c * w // 6, (c + 1) * w // 6
            sub = lab[y0:y1, x0:x1]
            ids = set(np.unique(np.concatenate([sub[0], sub[-1], sub[:, 0], sub[:, -1]]))) - {0}
            bg[y0:y1, x0:x1] |= np.isin(sub, list(ids))
    return ndimage.binary_opening(~bg, iterations=2)


def convert(src, colors):
    rgba = np.asarray(Image.open(src).convert("RGBA")).copy()
    fg = foreground(rgba)
    rgba[..., 3] = np.where(fg, 255, 0)
    h, w = fg.shape
    cw, ch = w / 6, h / 6

    cells = {}
    for r, n in enumerate(USED):
        for c in range(n):
            x0, y0 = int(c * cw), int(r * ch)
            ys, xs = np.nonzero(fg[y0:int(y0 + ch), x0:int(x0 + cw)])
            if len(ys) == 0:
                raise SystemExit(f"quadro vazio: linha {r + 1}, coluna {c + 1}")
            low = ys > ys.max() - (ys.max() - ys.min()) * FEET_BAND
            cells[(r, c)] = (x0, y0, ys.min(), ys.max(), xs[low].mean())
    s = FIGURE_H / (np.median([v[3] for v in cells.values()]) - np.median([v[2] for v in cells.values()]))
    foot_y = np.median([v[3] for v in cells.values()])

    frames = {}
    for (r, c), (x0, y0, _, _, feet_x) in cells.items():
        cell = Image.fromarray(rgba[y0:int(y0 + ch), x0:int(x0 + cw)], "RGBA")
        left, top = feet_x - (FOOT[0] - 0.5) / s, foot_y - FOOT[1] / s
        big = cell.transform((FRAME * 8, FRAME * 8), Image.EXTENT,
                             (left, top, left + FRAME / s, top + FRAME / s), Image.BILINEAR)
        a = np.asarray(big.resize((FRAME, FRAME), Image.BOX)).astype(float)
        alpha = a[..., 3:4]
        col = np.where(alpha > 0, a[..., :3] * 255 / np.maximum(alpha, 1), 0)
        frames[(r, c)] = (np.clip(col, 0, 255).astype(np.uint8), a[..., 3] > 110)

    allpx = np.concatenate([f[0][f[1]] for f in frames.values()])
    pal = Image.fromarray(allpx.reshape(1, -1, 3), "RGB").quantize(colors, method=Image.MEDIANCUT,
                                                                   dither=Image.NONE)
    sheet = Image.new("RGBA", (FRAME * 6, FRAME * 6), (0, 0, 0, 0))
    cross = [[0, 1, 0], [1, 1, 1], [0, 1, 0]]
    for (r, c), (col, mask) in frames.items():
        q = np.asarray(Image.fromarray(col, "RGB").quantize(palette=pal, dither=Image.NONE).convert("RGB"))
        out = np.zeros((FRAME, FRAME, 4), np.uint8)
        out[mask, :3], out[mask, 3] = q[mask], 255
        ring = ndimage.binary_dilation(mask, structure=cross) & ~mask
        out[ring, :3], out[ring, 3] = OUTLINE, 255
        sheet.paste(Image.fromarray(out, "RGBA"), (c * FRAME, r * FRAME))
    return sheet


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("id")
    ap.add_argument("--preview")
    ap.add_argument("--colors", type=int, default=40)
    a = ap.parse_args()
    sheet = convert(a.src, a.colors)
    dst = Path(__file__).resolve().parent.parent / "assets" / "characters" / f"{a.id}.png"
    sheet.save(dst)
    print(dst)
    if a.preview:
        bg = Image.new("RGBA", sheet.size, (52, 56, 48, 255))
        bg.alpha_composite(sheet)
        bg.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST).save(a.preview)


if __name__ == "__main__":
    main()
