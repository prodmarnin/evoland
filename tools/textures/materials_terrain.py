# materials_terrain.py — почва, камень, минералы и дерево.
#
# Все узоры строятся на торе (координаты по модулю n), поэтому текстуры
# бесшовные. Свет условно падает сверху-слева: блик ставится выше и левее,
# тень — ниже и правее.

from __future__ import annotations

import numpy as np

import palettes as P
from texlib import (
    BAYER4,
    Ramp,
    TexArt,
    fbm,
    line,
    merge,
    normalize,
    pnoise,
    put,
    quantize,
    rect,
    voronoi,
)


# ---------------------------------------------------------------------------
# Общие помощники
# ---------------------------------------------------------------------------

def _base(n: int, seed: int, ramp: Ramp, cells=(2, 4, 8), lo=0.15, hi=0.85,
          dither: float = 0.45, contrast: float = 1.0) -> np.ndarray:
    f = normalize(fbm(n, cells, seed))
    f = np.clip((f - 0.5) * contrast + 0.5, 0.0, 1.0)
    tone = quantize(lo + (hi - lo) * f, len(ramp), dither)
    return np.clip(tone, 1, len(ramp) - 2)


def _clod(tone: np.ndarray, rng, x: int, y: int, dark: int, light: int,
          w: int = 2, h: int = 2) -> None:
    for dy in range(h):
        for dx in range(w):
            put(tone, x + dx, y + dy, dark)
    put(tone, x, y - 1, light)


# ---------------------------------------------------------------------------
# Почва
# ---------------------------------------------------------------------------

def soil(n: int, seed: int, ramp: Ramp, *, clods: int = 12, pebbles: int = 4,
         roots: int = 0, sheen: int = 0, bands: int = 0) -> TexArt:
    rng = np.random.default_rng(seed)
    L = len(ramp)
    tone = _base(n, seed, ramp, cells=(2, 4, 8), lo=0.2, hi=0.75, dither=0.55)
    if bands:
        y = np.arange(n)[:, None]
        wob = (normalize(fbm(n, (4,), seed + 3)) - 0.5) * 3
        band = np.sin((y + wob) * 2 * np.pi * bands / n)
        tone = np.clip(tone + (band > 0.75).astype(int), 1, L - 2)
    for _ in range(clods):
        x, y = rng.integers(0, n, 2)
        _clod(tone, rng, int(x), int(y), 1, L - 1, int(rng.integers(2, 4)), int(rng.integers(1, 3)))
    for _ in range(pebbles):
        x, y = rng.integers(0, n, 2)
        put(tone, x, y, L - 2)
        put(tone, x + 1, y + 1, 1)
        put(tone, x, y + 1, 2)
    for _ in range(roots):
        x, y = rng.integers(0, n, 2)
        for i in range(int(rng.integers(3, 7))):
            put(tone, x + i, y + (i // 2), 0)
    for _ in range(sheen):
        x, y = rng.integers(0, n, 2)
        put(tone, x, y, L - 1)
        put(tone, x + 1, y, L - 2)
    return TexArt(tone, ramp)


def grass_top(n: int, seed: int, ramp: Ramp = P.GRASS) -> TexArt:
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = _base(n, seed, ramp, cells=(4, 8, 16), lo=0.15, hi=0.8, dither=0.5)
    # тёмные пятна-кустики
    for _ in range(5):
        x, y = rng.integers(0, n, 2)
        r = int(rng.integers(2, 4))
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r and rng.random() < 0.55:
                    put(tone, x + dx, y + dy, 1)
    # травинки
    for _ in range(n * 2):
        x, y = rng.integers(0, n, 2)
        h = int(rng.integers(1, 4))
        for i in range(h):
            put(tone, x, y - i, L - 1 if i == h - 1 else 2)
    # редкие блики
    for _ in range(n // 2):
        x, y = rng.integers(0, n, 2)
        put(tone, x, y, L - 1)
    return TexArt(tone, ramp)


def grass_side(n: int, seed: int) -> TexArt:
    ramp = merge(P.DIRT, P.GRASS)
    dL = len(P.DIRT)
    gL = len(P.GRASS)
    tone = soil(n, seed, P.DIRT, clods=10, pebbles=3).tone
    depth_row = normalize(pnoise(n, 8, seed + 17))[0]
    depth = 6 + np.rint(depth_row * 4).astype(int)  # 6..10 px
    for x in range(n):
        d = int(depth[x])
        for y in range(d):
            t = 2 + int((pnoise(n, 16, seed + y)[y, x]) * 3)
            if y >= d - 1:
                t = 1
            put(tone, x, y, dL + min(t, gL - 1))
        if (x * 7 + seed) % 6 == 0:
            put(tone, x, d, dL + 1)
    return TexArt(tone, ramp)


def dirt(n: int, seed: int) -> TexArt:
    return soil(n, seed, P.DIRT)


def coarse_dirt(n: int, seed: int) -> TexArt:
    return soil(n, seed, P.COARSE_DIRT, clods=8, pebbles=10, roots=1)


def mud(n: int, seed: int) -> TexArt:
    return soil(n, seed, P.MUD, clods=14, pebbles=1, sheen=2)


def wet_mud(n: int, seed: int) -> TexArt:
    return soil(n, seed, P.WET_MUD, clods=10, pebbles=0, sheen=8)


def clay(n: int, seed: int) -> TexArt:
    return soil(n, seed, P.CLAY, clods=4, pebbles=2, bands=3)


def gravel(n: int, seed: int) -> TexArt:
    ramp = P.GRAVEL
    L = len(ramp)
    idx, d1, d2 = voronoi(n, 26, seed)
    rng = np.random.default_rng(seed)
    cell_tone = rng.integers(1, L - 1, size=idx.max() + 2)
    tone = cell_tone[idx]
    tone = np.where(d2 - d1 < 1.2, 0, tone)          # тёмные швы между камешками
    tone = np.where(d1 < 1.0, L - 1, tone)            # блик в центре камешка
    tone = np.where((d2 - d1 < 2.0) & (d2 - d1 >= 1.2), np.maximum(tone - 1, 1), tone)
    return TexArt(tone.astype(np.int16), ramp)


def sand(n: int, seed: int) -> TexArt:
    ramp = P.SAND
    L = len(ramp)
    f = normalize(fbm(n, (8, 16), seed))
    tone = quantize(0.2 + 0.55 * f, L, dither=0.6)
    x = np.arange(n)[None, :]
    y = np.arange(n)[:, None]
    wob = (normalize(fbm(n, (4,), seed + 5)) - 0.5) * 6
    ripple = np.sin((x + wob + y * 0.5) * 2 * np.pi * 2 / n)
    tone = np.clip(tone + (ripple > 0.7).astype(int) - (ripple < -0.7).astype(int), 1, L - 2)
    rng = np.random.default_rng(seed + 1)
    for _ in range(n // 3):
        put(tone, *rng.integers(0, n, 2), L - 1)
    return TexArt(tone, ramp)


def red_sand(n: int, seed: int) -> TexArt:
    art = sand(n, seed)
    return TexArt(art.tone, P.RED_SAND)


def dry_soil(n: int, seed: int) -> TexArt:
    ramp = P.DRY_SOIL
    L = len(ramp)
    tone = _base(n, seed, ramp, cells=(4, 8), lo=0.25, hi=0.7, dither=0.5)
    idx, d1, d2 = voronoi(n, 10, seed + 3)
    tone = np.where(d2 - d1 < 1.1, 0, tone)  # трещины
    tone = np.where((d2 - d1 < 2.2) & (d2 - d1 >= 1.1), np.maximum(tone - 1, 1), tone)
    rng = np.random.default_rng(seed)
    for _ in range(4):
        put(tone, *rng.integers(0, n, 2), L - 1)
    return TexArt(tone, ramp)


def snow(n: int, seed: int) -> TexArt:
    ramp = P.SNOW
    L = len(ramp)
    f = normalize(fbm(n, (2, 4, 8), seed))
    tone = quantize(0.35 + 0.5 * f, L, dither=0.7)
    tone = np.clip(tone, 1, L - 2)
    rng = np.random.default_rng(seed)
    for _ in range(n // 2):
        put(tone, *rng.integers(0, n, 2), L - 1)
    return TexArt(tone, ramp)


def packed_snow(n: int, seed: int) -> TexArt:
    ramp = P.PACKED_SNOW
    L = len(ramp)
    f = normalize(fbm(n, (4, 8), seed))
    tone = quantize(0.3 + 0.5 * f, L, dither=0.4)
    tone = np.clip(tone, 1, L - 2)
    y = np.arange(n)[:, None]
    band = np.sin(y * 2 * np.pi * 3 / n)
    tone = np.clip(tone + (band > 0.8).astype(int), 1, L - 2)
    return TexArt(tone, ramp)


def ice(n: int, seed: int) -> TexArt:
    ramp = P.ICE
    L = len(ramp)
    tone = _base(n, seed, ramp, cells=(2, 4, 8), lo=0.3, hi=0.8, dither=0.6)
    rng = np.random.default_rng(seed)
    for _ in range(4):
        x, y = rng.integers(0, n, 2)
        dx, dy = int(rng.choice([-1, 1])), int(rng.choice([-1, 0, 1]))
        for _ in range(int(rng.integers(n // 2, n))):
            put(tone, x, y, 0)
            put(tone, x - 1, y - 1, L - 1)  # блик вдоль трещины
            x += dx
            y += dy
    return TexArt(tone, ramp)


def permafrost(n: int, seed: int) -> TexArt:
    ramp = merge(P.PERMAFROST, P.ICE)
    dL = len(P.PERMAFROST)
    tone = soil(n, seed, P.PERMAFROST, clods=8, pebbles=3).tone
    rng = np.random.default_rng(seed)
    for _ in range(5):
        x, y = rng.integers(0, n, 2)
        for _ in range(int(rng.integers(3, 9))):
            put(tone, x, y, dL + 3)
            put(tone, x + 1, y, dL + 1)
            x += int(rng.choice([-1, 0, 1]))
            y += int(rng.choice([0, 1]))
    return TexArt(tone, ramp)


def moss(n: int, seed: int) -> TexArt:
    ramp = merge(P.DIRT, P.MOSS)
    dL = len(P.DIRT)
    tone = soil(n, seed, P.DIRT, clods=6, pebbles=2).tone
    f = normalize(fbm(n, (4, 8), seed + 31))
    mask = f > 0.5
    mL = len(P.MOSS)
    mtones = quantize(f, mL, 0.4)
    tone = np.where(mask, dL + np.clip(mtones, 1, mL - 2), tone)
    # пушистая кромка
    edge = mask & ~np.roll(mask, 1, axis=0)
    tone = np.where(edge, dL, tone)
    return TexArt(tone, ramp)


# ---------------------------------------------------------------------------
# Камень
# ---------------------------------------------------------------------------

def rock(n: int, seed: int, ramp: Ramp, *, cracks: int = 3, facets: int = 4,
         speckles: int = 0, bands: int = 0, veins: int = 0,
         contrast: float = 1.0, dither: float = 0.4) -> TexArt:
    rng = np.random.default_rng(seed)
    L = len(ramp)
    f = normalize(fbm(n, (2, 4, 8), seed))
    f = np.clip((f - 0.5) * contrast + 0.5, 0, 1)
    tone = quantize(0.25 + 0.55 * f, L, dither=dither)
    tone = np.clip(tone, 1, L - 2)
    if bands:
        y = np.arange(n)[:, None]
        wob = (normalize(fbm(n, (4,), seed + 3)) - 0.5) * 2
        band = np.sin((y + wob) * 2 * np.pi * bands / n)
        tone = np.clip(tone + (band > 0.55).astype(int) - (band < -0.55).astype(int), 1, L - 2)
    for _ in range(cracks):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        dx, dy = (int(v) for v in rng.choice([-1, 0, 1], 2))
        for _ in range(int(rng.integers(n // 4, n // 2 + 2))):
            put(tone, x, y, 0)
            if rng.random() < 0.45:
                put(tone, x, y - 1, L - 1)
            if rng.random() < 0.5:
                dx = int(rng.choice([-1, 0, 1]))
            if rng.random() < 0.5:
                dy = int(rng.choice([-1, 0, 1]))
            x += dx
            y += dy
    for _ in range(facets):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        w, h = int(rng.integers(2, 5)), int(rng.integers(1, 3))
        for dy in range(h):
            for dx in range(w):
                if rng.random() < 0.7:
                    put(tone, x + dx, y + dy, L - 2)
    for _ in range(speckles):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, int(rng.choice([1, L - 1])))
    for _ in range(veins):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        for _ in range(int(rng.integers(4, 9))):
            put(tone, x, y, L - 1)
            put(tone, x + 1, y, L - 2)
            x += int(rng.choice([-1, 0, 1]))
            y += int(rng.choice([0, 1]))
    return TexArt(tone, ramp)


def stone(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.STONE, cracks=3, facets=4)


def granite(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.GRANITE, cracks=2, facets=3, speckles=12, contrast=1.1)


def diorite(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.DIORITE, cracks=1, facets=3, speckles=18, contrast=1.2)


def andesite(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.ANDESITE, cracks=2, facets=2, speckles=10, contrast=0.9)


def limestone(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.LIMESTONE, cracks=1, facets=2, bands=4, speckles=4)


def sandstone(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.SANDSTONE, cracks=0, facets=1, bands=5, speckles=2, dither=0.55)


def red_sandstone(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.RED_SANDSTONE, cracks=0, facets=1, bands=5, speckles=2, dither=0.55)


def slate(n: int, seed: int) -> TexArt:
    art = rock(n, seed, P.SLATE, cracks=1, facets=2)
    y = np.arange(n)[:, None]
    x = np.arange(n)[None, :]
    cleavage = np.sin((x + y * 2) * 2 * np.pi * 3 / n)
    tone = np.clip(art.tone + (cleavage > 0.8).astype(int), 0, len(P.SLATE) - 1)
    return TexArt(tone, P.SLATE)


def basalt(n: int, seed: int) -> TexArt:
    art = rock(n, seed, P.BASALT, cracks=2, facets=1, speckles=6, contrast=1.1)
    x = np.arange(n)[None, :]
    columns = np.sin(x * 2 * np.pi * 4 / n)
    tone = np.clip(art.tone + (columns > 0.85).astype(int) - (columns < -0.85).astype(int), 0, len(P.BASALT) - 1)
    return TexArt(tone, P.BASALT)


def marble(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.MARBLE, cracks=0, facets=1, veins=5, contrast=0.7, dither=0.5)


def obsidian(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.OBSIDIAN, cracks=1, facets=2, veins=4, contrast=1.2)


def volcanic_rock(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.VOLCANIC, cracks=3, facets=2, speckles=8, contrast=1.2)


def cracked_stone(n: int, seed: int) -> TexArt:
    return rock(n, seed, P.STONE, cracks=7, facets=2)


def mossy_stone(n: int, seed: int) -> TexArt:
    ramp = merge(P.STONE, P.MOSS)
    sL = len(P.STONE)
    art = rock(n, seed, P.STONE, cracks=2, facets=2)
    f = normalize(fbm(n, (4, 8), seed + 41))
    mask = f > 0.55
    mtones = quantize(f, len(P.MOSS), 0.4)
    tone = np.where(mask, sL + np.clip(mtones, 1, len(P.MOSS) - 2), art.tone)
    tone = np.where(mask & ~np.roll(mask, 1, axis=0), sL, tone)
    return TexArt(tone, ramp)


# ---------------------------------------------------------------------------
# Минералы: руды и самоцветы
# ---------------------------------------------------------------------------

def ore(n: int, seed: int, ore_ramp: Ramp, *, blobs: int = 3) -> TexArt:
    palette = merge(P.STONE, ore_ramp)
    off = len(P.STONE)
    oL = len(ore_ramp)
    base = rock(n, seed, P.STONE, cracks=1, facets=1)
    tone = base.tone.copy()
    rng = np.random.default_rng(seed + 99)
    for _ in range(blobs):
        cx, cy = (int(v) for v in rng.integers(0, n, 2))
        r = int(rng.integers(2, 4))
        for dy in range(-r - 1, r + 2):
            for dx in range(-r - 1, r + 2):
                d = dx * dx + dy * dy
                if d <= r * r and rng.random() < 0.85:
                    t = off + 2
                    if dx + dy > r - 1:
                        t = off  # тень снизу-справа
                    elif dx + dy < -r // 2:
                        t = off + oL - 1  # блик сверху-слева
                    put(tone, cx + dx, cy + dy, t)
    return TexArt(tone, palette)


def gem_block(n: int, seed: int, ramp: Ramp) -> TexArt:
    """Гранёный кристаллический блок: четыре крупных самоцвета в тёмной матрице."""
    L = len(ramp)
    tone = _base(n, seed, ramp, cells=(4, 8), lo=0.15, hi=0.45, dither=0.5)
    rng = np.random.default_rng(seed)
    cell = n // 2
    for gy in range(2):
        for gx in range(2):
            cx = gx * cell + cell // 2 + int(rng.integers(-2, 3))
            cy = gy * cell + cell // 2 + int(rng.integers(-2, 3))
            r = cell // 2 - int(rng.integers(2, 4))
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    d = abs(dx) + abs(dy)
                    if d > r:
                        continue
                    t = L - 2
                    s = (dx + dy) / max(1, r)
                    if s > 0.55:
                        t = 1          # теневая грань снизу-справа
                    elif s < -0.55:
                        t = L - 1      # светлая грань сверху-слева
                    if d == r:
                        t = 0          # контур кристалла
                    put(tone, cx + dx, cy + dy, t)
            # внутренняя грань
            for dy in range(-r // 2, r // 2 + 1):
                for dx in range(-r // 2, r // 2 + 1):
                    if abs(dx) + abs(dy) == r // 2 and dx + dy < 0:
                        put(tone, cx + dx, cy + dy, L - 1)
    return TexArt(tone, ramp)


# ---------------------------------------------------------------------------
# Дерево
# ---------------------------------------------------------------------------

def bark(n: int, seed: int, ramp: Ramp, *, ridges: float = 1.0, knots: int = 2) -> TexArt:
    L = len(ramp)
    rng = np.random.default_rng(seed)
    col = normalize(pnoise(n, max(2, int(n / 4 * ridges)), seed))[0]
    tone = np.tile(quantize(col, L, 0.3), (n, 1))
    tone = np.clip(tone, 1, L - 2)
    # вертикальные борозды
    for _ in range(int(n * 0.7)):
        x = int(rng.integers(0, n))
        y0 = int(rng.integers(0, n))
        h = int(rng.integers(n // 3, n))
        for i in range(h):
            put(tone, x, y0 + i, 1 if rng.random() < 0.7 else 0)
            put(tone, x + 1, y0 + i, L - 1 if rng.random() < 0.4 else L - 2)
    for _ in range(knots):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        r = int(rng.integers(1, 3))
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r:
                    put(tone, x + dx, y + dy, 0)
                elif dx * dx + dy * dy <= (r + 1) ** 2:
                    put(tone, x + dx, y + dy, L - 1)
    return TexArt(tone, ramp)


def log_side(n: int, seed: int, ramp: Ramp, *, grain: float = 1.0, knots: int = 1) -> TexArt:
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = _base(n, seed, ramp, cells=(2, 8), lo=0.25, hi=0.8, dither=0.35)
    # вертикальные волокна
    for x in range(n):
        shift = int(pnoise(n, 8, seed + x)[0, x] * 3)
        for y in range(n):
            if (y + shift) % 7 == 0:
                put(tone, x, y, max(1, int(tone[y, x]) - 1))
            elif (y + shift) % 11 == 0:
                put(tone, x, y, min(L - 2, int(tone[y, x]) + 1))
    for _ in range(knots):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        for dy in range(-2, 3):
            for dx in range(-1, 2):
                if abs(dx) + abs(dy) <= 2:
                    put(tone, x + dx, y + dy, 0 if abs(dx) + abs(dy) < 2 else L - 1)
    return TexArt(tone, ramp)


def log_top(n: int, seed: int, ramp: Ramp, *, rings: float = 3.0) -> TexArt:
    L = len(ramp)
    rng = np.random.default_rng(seed)
    cx, cy = n / 2 + rng.uniform(-2, 2), n / 2 + rng.uniform(-2, 2)
    ys, xs = np.mgrid[0:n, 0:n]
    dx = np.abs(xs - cx)
    dx = np.minimum(dx, n - dx)
    dy = np.abs(ys - cy)
    dy = np.minimum(dy, n - dy)
    d = np.sqrt(dx * dx + dy * dy)
    wob = (normalize(fbm(n, (4, 8), seed)) - 0.5) * 1.5
    ring = (np.sin((d + wob) * 2 * np.pi * rings / (n / 2)) * 0.5 + 0.5)
    tone = quantize(ring, L, dither=0.3)
    tone = np.clip(tone, 1, L - 2)
    # радиальные трещины
    for _ in range(4):
        ang = rng.uniform(0, 2 * np.pi)
        x0, y0 = int(cx), int(cy)
        for r in range(n // 2):
            put(tone, x0 + int(np.cos(ang) * r), y0 + int(np.sin(ang) * r), 0)
    return TexArt(tone, ramp)


def planks(n: int, seed: int, ramp: Ramp, *, boards: int = 4) -> TexArt:
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = _base(n, seed, ramp, cells=(4, 8), lo=0.3, hi=0.75, dither=0.3)
    h = n // boards
    for b in range(boards):
        y0 = b * h
        seam_x = int(rng.integers(0, n))
        for y in range(h):
            yy = y0 + y
            for x in range(n):
                if y == 0:
                    tone[yy, x] = 0  # шов между досками
                elif (x + seam_x) % n == 0:
                    tone[yy, x] = 0  # стык досок
                elif (x * 3 + y * 7 + b * 11) % 23 == 0:
                    tone[yy, x] = max(1, int(tone[yy, x]) - 1)  # волокно
                elif (x + y * 5) % 17 == 0:
                    tone[yy, x] = min(L - 2, int(tone[yy, x]) + 1)
        # гвозди
        if b % 2 == 0:
            put(tone, (seam_x + 2) % n, y0 + 2, 0)
            put(tone, (seam_x - 2) % n, y0 + 2, L - 1)
    return TexArt(tone, ramp)


def processed_wood(n: int, seed: int, ramp: Ramp) -> TexArt:
    """Строганая балка: длинные волокна и редкие сучки, бесшовно по обеим осям."""
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = _base(n, seed, ramp, cells=(4, 8), lo=0.35, hi=0.75, dither=0.25)
    for y in range(n):
        if y % 5 == 0:
            tone[y, :] = np.maximum(tone[y, :] - 1, 1)
        elif y % 7 == 0:
            tone[y, :] = np.minimum(tone[y, :] + 1, L - 2)
    for _ in range(2):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        for dy in range(-1, 2):
            for dx in range(-2, 3):
                if abs(dx) + abs(dy) <= 2:
                    put(tone, x + dx, y + dy, 0 if abs(dx) + abs(dy) < 2 else L - 1)
    return TexArt(tone, ramp)
