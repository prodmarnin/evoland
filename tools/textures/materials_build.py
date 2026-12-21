# materials_build.py — архитектурные материалы и материалы предметов/снаряжения.
#
# Архитектура идёт по эпохам (от примитивной до футуристической), предметы и
# снаряжение задаются материалами поверхностей: металл, ткань, кожа, камень,
# дерево, еда, механизмы.

from __future__ import annotations

import numpy as np

import palettes as P
from texlib import TexArt, fbm, line, merge, normalize, pnoise, put, quantize, voronoi


def _base(n: int, seed: int, ramp, lo=0.3, hi=0.8, dither=0.4) -> np.ndarray:
    L = len(ramp)
    f = normalize(fbm(n, (4, 8, 16), seed))
    tone = quantize(lo + (hi - lo) * f, L, dither)
    return np.clip(tone, 1, L - 2)


# ---------------------------------------------------------------------------
# Архитектура
# ---------------------------------------------------------------------------

def brick(n: int, seed: int, ramp, *, rows: int = 8, bw: int = 16, mortar: int = 0) -> TexArt:
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = _base(n, seed, ramp, 0.35, 0.75)
    rh = max(1, n // rows)
    while n % rh:
        rh -= 1
    bw = max(2, bw)
    while n % bw:
        bw -= 1
    for y in range(n):
        row = y // rh
        off = (row % 2) * (bw // 2)
        for x in range(n):
            if y % rh == 0 or (x + off) % bw == 0:
                tone[y, x] = mortar
            elif y % rh == 1:
                tone[y, x] = min(L - 1, tone[y, x] + 1)  # светлая кромка кирпича
            elif y % rh == rh - 1:
                tone[y, x] = max(1, tone[y, x] - 1)      # тень под кирпичом
    # случайные выщерблены
    for _ in range(n // 2):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, max(1, int(tone[y, x]) - 1))
    return TexArt(tone, ramp)


def ashlar(n: int, seed: int, ramp, *, block: int = 12) -> TexArt:
    """Кладка из тёсаных блоков с разными оттенками."""
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = _base(n, seed, ramp, 0.35, 0.75)
    shades = rng.integers(-1, 2, size=(n // block + 2, n // block + 2))
    for y in range(n):
        for x in range(n):
            by, bx = y // block, x // block
            tone[y, x] = np.clip(tone[y, x] + shades[by, bx], 1, L - 2)
            if y % block == 0 or x % block == 0:
                tone[y, x] = 0
            elif y % block == 1 or x % block == 1:
                tone[y, x] = L - 1
            elif y % block == block - 1 or x % block == block - 1:
                tone[y, x] = max(1, tone[y, x] - 1)
    return TexArt(tone, ramp)


def roof_tiles(n: int, seed: int, ramp) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.35, 0.7)
    size = n // 4
    for y0 in range(0, n, size):
        for x0 in range(0, n, size):
            for dy in range(size):
                for dx in range(size):
                    if abs(dx - size / 2) + abs(dy - size / 2) <= size * 0.55:
                        t = L - 2 if dy < size // 2 else 1
                        put(tone, x0 + dx, y0 + dy, t)
            for dx in range(size):
                put(tone, x0 + dx, y0, 0)
    return TexArt(tone, ramp)


def timber_frame(n: int, seed: int, timber=P.TIMBER_DARK, plaster=P.CONCRETE) -> TexArt:
    ramp = merge(plaster, timber)
    pL = len(plaster)
    tone = _base(n, seed, plaster, 0.35, 0.8)
    beam = n // 8
    for y in range(n):
        for x in range(n):
            on_beam = (x % (n // 2) < beam) or (y % (n // 2) < beam)
            diagonal = ((x + y) % (n // 2) < beam // 2) and (y > n // 4)
            if on_beam or diagonal:
                tone[y, x] = pL + 2
            elif (x % (n // 2) == beam) or (y % (n // 2) == beam):
                tone[y, x] = pL  # тень от балки
    return TexArt(tone, ramp)


def cobble_wall(n: int, seed: int, ramp) -> TexArt:
    L = len(ramp)
    idx, d1, d2 = voronoi(n, 18, seed)
    tone = (1 + idx % (L - 2)).astype(np.int16)
    tone = np.where(d2 - d1 < 1.6, 0, tone)
    tone = np.where((d2 - d1 < 3.0) & (d2 - d1 >= 1.6), np.maximum(tone - 1, 1), tone)
    tone = np.where(d1 < 1.2, L - 1, tone)
    return TexArt(tone, ramp)


def concrete(n: int, seed: int, ramp=P.CONCRETE) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.4, 0.8, 0.5)
    rng = np.random.default_rng(seed)
    for _ in range(n // 3):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, 1)
    for _ in range(3):  # разводы
        x, y = (int(v) for v in rng.integers(0, n, 2))
        for i in range(int(rng.integers(4, 10))):
            put(tone, x + i, y, max(1, int(tone[y, (x + i) % n]) - 1))
    return TexArt(tone, ramp)


def glass(n: int, seed: int, ramp=P.GLASS, *, alpha: int = 150) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.35, 0.8, 0.3)
    a = np.full((n, n), alpha, np.uint8)
    # блики-полосы
    for k in range(2):
        x0 = int((k * 13 + 3) % n)
        for i in range(n):
            put(tone, x0 + i, i, L - 1)
            a[i, (x0 + i) % n] = min(255, alpha + 70)
            put(tone, x0 + i + 1, i, L - 2)
    # рама по краю (после бликов, чтобы кромка была ровной)
    for x in range(n):
        tone[0, x] = 0
        tone[-1, x] = 0
        tone[x, 0] = 0
        tone[x, -1] = 0
        a[0, x] = 255
        a[-1, x] = 255
        a[x, 0] = 255
        a[x, -1] = 255
    return TexArt(tone, ramp, a)


def asphalt(n: int, seed: int, ramp=P.ASPHALT) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.2, 0.7, 0.6)
    rng = np.random.default_rng(seed)
    for _ in range(n):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, int(rng.choice([1, L - 1])))
    return TexArt(tone, ramp)


def steel_panel(n: int, seed: int, ramp=P.STEEL_PANEL, *, rivets: bool = True) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.4, 0.8, 0.3)
    for y in range(0, n, n // 2):
        for x in range(n):
            put(tone, x, y, 0)
            put(tone, x, y + 1, L - 1)
    for x in range(0, n, n // 2):
        for y in range(n):
            put(tone, x, y, 0)
            put(tone, x + 1, y, L - 1)
    if rivets:
        for y in range(3, n, n // 2):
            for x in range(3, n, n // 4):
                put(tone, x, y, L - 1)
                put(tone, x + 1, y + 1, 1)
    return TexArt(tone, ramp)


def ceramic(n: int, seed: int, ramp=P.CERAMIC_TILE) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.4, 0.8, 0.4)
    tile = n // 4
    for y in range(n):
        for x in range(n):
            if y % tile == 0 or x % tile == 0:
                tone[y, x] = 0
            elif y % tile == 1 or x % tile == 1:
                tone[y, x] = L - 1
            elif y % tile == tile - 1 or x % tile == tile - 1:
                tone[y, x] = max(1, tone[y, x] - 1)
    return TexArt(tone, ramp)


def composite(n: int, seed: int, ramp=P.COMPOSITE) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.3, 0.7, 0.3)
    # плетение углеродного волокна
    for y in range(n):
        for x in range(n):
            if (x // 2 + y // 2) % 2 == 0:
                tone[y, x] = min(L - 1, tone[y, x] + 1)
            if x % 4 == 0 or y % 4 == 0:
                tone[y, x] = max(1, tone[y, x] - 1)
    return TexArt(tone, ramp)


def future_glass(n: int, seed: int, ramp=P.FUTURE_GLASS) -> TexArt:
    art = glass(n, seed, ramp, alpha=170)
    L = len(ramp)
    tone = art.tone
    for y in range(n):
        for x in range(n):
            if x % 8 == 4:
                tone[y, x] = L - 1
    return TexArt(tone, ramp, art.alpha)


def energy_surface(n: int, seed: int, ramp=P.ENERGY) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.25, 0.6, 0.3)
    # светящаяся схема
    rng = np.random.default_rng(seed)
    for _ in range(6):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        for _ in range(int(rng.integers(6, 16))):
            put(tone, x, y, L - 1)
            if rng.random() < 0.5:
                x += int(rng.choice([-1, 1]))
            else:
                y += int(rng.choice([-1, 1]))
    for y in range(n):
        for x in range(n):
            if x % 8 == 0 and (x + y) % 16 < 8:
                put(tone, x, y, L - 2)
    return TexArt(tone, ramp)


# ---------------------------------------------------------------------------
# Предметы и снаряжение: материалы поверхностей
# ---------------------------------------------------------------------------

def knapped_stone(n: int, seed: int, ramp=P.FLINT) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.25, 0.8, 0.3)
    rng = np.random.default_rng(seed)
    # сколы
    for _ in range(8):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        ang = rng.uniform(0, np.pi)
        ln = int(rng.integers(4, 9))
        for i in range(ln):
            put(tone, x + int(np.cos(ang) * i), y + int(np.sin(ang) * i), L - 1)
            put(tone, x + int(np.cos(ang) * i), y + int(np.sin(ang) * i) + 1, 1)
    return TexArt(tone, ramp)


def cast_metal(n: int, seed: int, ramp, patina=None) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.3, 0.8, 0.3)
    rng = np.random.default_rng(seed)
    for _ in range(n // 3):  # литейные раковины
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, 1)
        put(tone, x + 1, y, L - 1)
    if patina is not None:
        pL = len(patina)
        f = normalize(fbm(n, (4, 8), seed + 21))
        mask = f > 0.65
        pt = quantize(f, pL, 0.4)
        palette = merge(ramp, patina)
        tone = np.where(mask, L + np.clip(pt, 1, pL - 2), tone)
        return TexArt(tone, palette)
    return TexArt(tone, ramp)


def forged_metal(n: int, seed: int, ramp=P.METAL_IRON) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.3, 0.85, 0.3)
    x = np.arange(n)[None, :]
    y = np.arange(n)[:, None]
    sheen = np.sin((x + y) * np.pi / 8)
    tone = np.clip(tone + (sheen > 0.85).astype(int), 1, L - 2)
    return TexArt(tone, ramp)


def polished_metal(n: int, seed: int, ramp=P.METAL_STEEL) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.05, 0.95, 0.3)
    y = np.arange(n)[:, None]
    band = np.sin(y * 2 * np.pi * 2 / n)
    tone = np.clip(tone + (band > 0.7).astype(int), 0, L - 1)
    tone = np.clip(tone + (band < -0.7).astype(int) * -1, 0, L - 1)
    return TexArt(tone, ramp)


def scale_armor(n: int, seed: int, ramp=P.METAL_BRONZE) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.3, 0.75)
    size = 6
    for y0 in range(0, n, size):
        for x0 in range(0, n, size):
            off = size // 2 if (y0 // size) % 2 else 0
            for dy in range(size):
                for dx in range(size):
                    if dy < size - 1:
                        t = L - 2 if dy == 0 else (1 if dy == size - 2 else 3)
                        put(tone, x0 + dx + off, y0 + dy, t)
            for dx in range(size):
                put(tone, x0 + dx + off, y0 + size - 1, 0)
    return TexArt(tone, ramp)


def food_bread(n: int, seed: int) -> TexArt:
    L = len(P.BREAD)
    tone = _base(n, seed, P.BREAD, 0.35, 0.8, 0.5)
    rng = np.random.default_rng(seed)
    for _ in range(n // 2):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, L - 1)
    return TexArt(tone, P.BREAD)


def food_meat(n: int, seed: int) -> TexArt:
    L = len(P.MEAT)
    tone = _base(n, seed, P.MEAT, 0.3, 0.75, 0.5)
    for y in range(n):
        for x in range(n):
            if (x * 2 + y) % 11 == 0:
                tone[y, x] = L - 1  # прожилки жира
    return TexArt(tone, P.MEAT)


def machinery(n: int, seed: int, ramp=P.BRASS) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.35, 0.8, 0.3)
    # шестерёнки
    for gy in (n // 4, 3 * n // 4):
        for gx in (n // 4, 3 * n // 4):
            r = n // 8
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    d = (dx * dx + dy * dy) ** 0.5
                    if d <= r:
                        put(tone, gx + dx, gy + dy, L - 2 if d > r - 2 else 2)
                    if r <= d <= r + 1 and (dx + dy) % 2 == 0:
                        put(tone, gx + dx, gy + dy, L - 1)
    return TexArt(tone, ramp)


def painted_metal(n: int, seed: int, ramp=P.PAINT_RED) -> TexArt:
    L = len(ramp)
    tone = _base(n, seed, ramp, 0.4, 0.8, 0.3)
    rng = np.random.default_rng(seed)
    for _ in range(4):  # царапины до металла
        x, y = (int(v) for v in rng.integers(0, n, 2))
        for i in range(int(rng.integers(3, 8))):
            put(tone, x + i, y, L - 1)
            put(tone, x + i, y + 1, 0)
    return TexArt(tone, ramp)


def camo_fabric(n: int, seed: int) -> TexArt:
    L = len(P.CAMO)
    tone = _base(n, seed, P.CAMO, 0.3, 0.75, 0.3)
    f = normalize(fbm(n, (4,), seed + 4))
    tone = np.where(f > 0.55, np.minimum(tone + 1, L - 1), tone)
    tone = np.where(f < 0.3, np.maximum(tone - 2, 0), tone)
    return TexArt(tone, P.CAMO)
