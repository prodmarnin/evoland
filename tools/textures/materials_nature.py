# materials_nature.py — растительность, вода и погодные эффекты.
#
# Растительность (трава, цветы, лианы) рисуется как спрайт с бинарной
# прозрачностью: alpha ∈ {0, 255}. Вода и погодные оверлеи используют
# полупрозрачность (записывается в QC как допустимый набор alpha).

from __future__ import annotations

import numpy as np

import palettes as P
from texlib import TexArt, fbm, merge, normalize, pnoise, put, quantize, stable_seed


# ---------------------------------------------------------------------------
# Растительность
# ---------------------------------------------------------------------------

def leaves(n: int, seed: int, ramp) -> TexArt:
    L = len(ramp)
    f = normalize(fbm(n, (4, 8), seed))
    mask = f > 0.42
    tone = quantize((f - 0.42) / 0.58, L, dither=0.35)
    alpha = np.where(mask, 255, 0).astype(np.uint8)
    # свет сверху-слева, тень снизу-справа
    from_top = mask & ~np.roll(mask, 1, axis=0)
    from_left = mask & ~np.roll(mask, 1, axis=1)
    under = mask & ~np.roll(mask, -1, axis=0)
    tone = np.where(from_top | from_left, np.minimum(tone + 1, L - 1), tone)
    tone = np.where(under, np.maximum(tone - 2, 0), tone)
    # прожилки
    rng = np.random.default_rng(seed)
    for _ in range(n):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        if mask[y, x]:
            put(tone, x, y, 1)
    return TexArt(tone, ramp, alpha)


def _blade(tone, alpha, x: int, y: int, h: int, lean: int, L: int, thick: int = 1) -> None:
    n = tone.shape[0]
    for i in range(h):
        xx = x + int(lean * i / max(1, h - 1))
        yy = y - i
        t = 1 + (i * (L - 2)) // max(1, h - 1)
        for dx in range(thick):
            if 0 <= yy < n:
                tone[yy % n, (xx + dx) % n] = min(t, L - 1)
                alpha[yy % n, (xx + dx) % n] = 255


def plant(n: int, seed: int, ramp, *, blades: int = 6, height=(12, 26), thick: int = 1,
          spread: int = 5, bush=False) -> TexArt:
    L = len(ramp)
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    cx = n // 2 + int(rng.integers(-spread, spread + 1))
    for _ in range(blades):
        x = cx + int(rng.integers(-spread, spread + 1))
        base = n - 1 - int(rng.integers(0, 2))
        h = int(rng.integers(height[0], height[1]))
        lean = int(rng.choice([-2, -1, 0, 1, 2]))
        _blade(tone, alpha, x, base, h, lean, L, thick)
    if bush:
        # лиственный кустик у основания
        for _ in range(n // 2):
            x, y = (int(v) for v in rng.integers(0, n, 2))
            if y > n * 0.45 and rng.random() < 0.7:
                tone[y, x] = 2 + int(rng.integers(0, 3))
                alpha[y, x] = 255
    return TexArt(tone, ramp, alpha, tile="none")


def tall_grass(n: int, seed: int) -> TexArt:
    return plant(n, seed, P.GRASS, blades=5, height=(14, 27), thick=1, spread=6)


def fern(n: int, seed: int) -> TexArt:
    L = len(P.GRASS)
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    for frond in range(3):
        x = n // 2 + int(rng.integers(-5, 6))
        y = n - 1 - int(rng.integers(0, 3))
        h = int(rng.integers(14, 24))
        lean = int(rng.choice([-2, -1, 1, 2]))
        for i in range(h):
            xx = x + int(lean * i / h)
            yy = y - i
            tone[yy % n, xx % n] = min(1 + (i * (L - 2)) // h, L - 1)
            alpha[yy % n, xx % n] = 255
            # перышки по сторонам от стебля
            if i % 2 == 0 and i > 2:
                w = max(1, (h - i) // 4)
                for d in range(1, w + 1):
                    for sx in (-d, d):
                        if rng.random() < 0.8:
                            tone[yy % n, (xx + sx) % n] = max(1, min(L - 1, 2 + (h - i) * (L - 2) // h))
                            alpha[yy % n, (xx + sx) % n] = 255
    return TexArt(tone, P.GRASS, alpha, tile="none")


def bush(n: int, seed: int) -> TexArt:
    return plant(n, seed, P.OAK_LEAVES, blades=1, height=(6, 10), spread=2, bush=True)


def flowers(n: int, seed: int, ramp, *, petals: int = 6) -> TexArt:
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    L = len(ramp)
    stem_x = n // 2 + int(rng.integers(-3, 4))
    stem_h = int(rng.integers(9, 14))
    base = n - 2
    for i in range(stem_h):
        x = stem_x + (i // 7)
        y = base - i
        tone[y, x] = 1
        alpha[y, x] = 255
        if i < stem_h // 2:
            tone[y, x + 1] = 2
            alpha[y, x + 1] = 255
        if i in (4, 8):  # листики
            d = -1 if i == 4 else 1
            for k in range(3):
                tone[y - k // 2, x + d * (1 + k)] = 2
                alpha[y - k // 2, x + d * (1 + k)] = 255
    cx, cy = stem_x + (stem_h // 7), base - stem_h
    # лепестки: два кольца вокруг центра
    for k in range(petals):
        ang = 2 * np.pi * k / petals + rng.uniform(-0.15, 0.15)
        for rr, t in ((2, L - 2), (3, L - 1)):
            px = int(round(cx + rr * np.cos(ang)))
            py = int(round(cy + rr * np.sin(ang)))
            tone[py % n, px % n] = t
            alpha[py % n, px % n] = 255
            tone[(py + 1) % n, px % n] = max(1, t - 2)
            alpha[(py + 1) % n, px % n] = 255
    for dy in range(2):
        for dx in range(2):
            tone[(cy + dy) % n, (cx + dx) % n] = 1
            alpha[(cy + dy) % n, (cx + dx) % n] = 255
    return TexArt(tone, ramp, alpha, tile="none")


def mushroom(n: int, seed: int, cap_ramp, *, spots: bool = False) -> TexArt:
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    L = len(cap_ramp)
    cx = n // 2 + int(rng.integers(-4, 5))
    base = n - 3
    stem_h = int(rng.integers(5, 9))
    for i in range(stem_h):
        for dx in (0, 1):
            tone[(base - i) % n, (cx + dx) % n] = 2
            alpha[(base - i) % n, (cx + dx) % n] = 255
    cap_y = base - stem_h
    rx, ry = int(rng.integers(4, 6)), int(rng.integers(2, 4))
    for dy in range(-ry, ry + 1):
        for dx in range(-rx, rx + 1):
            if (dx / rx) ** 2 + (dy / ry) ** 2 <= 1.0:
                t = L - 2 if dy < 0 else max(1, L - 4)
                tone[(cap_y + dy) % n, (cx + dx) % n] = t
                alpha[(cap_y + dy) % n, (cx + dx) % n] = 255
    if spots:
        for _ in range(4):
            dx, dy = int(rng.integers(-rx + 1, rx)), int(rng.integers(-ry, 0))
            if (dx / rx) ** 2 + (dy / ry) ** 2 <= 0.8:
                tone[(cap_y + dy) % n, (cx + dx) % n] = L - 1
    return TexArt(tone, cap_ramp, alpha, tile="none")


def cactus(n: int, seed: int) -> TexArt:
    ramp = P.CACTUS
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = np.zeros((n, n), int)
    for x in range(n):
        rib = (x % 8) / 8.0
        t = int(round(rib * (L - 2)))
        for y in range(n):
            wob = int(pnoise(n, 4, seed)[0, x] * 2)
            tone[y, x] = min(L - 1, 1 + t + (wob if (y + x) % 5 == 0 else 0))
    # иголки
    for _ in range(n):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, L - 1)
        if rng.random() < 0.5:
            put(tone, x + 1, y, L - 1)
    return TexArt(tone, ramp)


def reeds(n: int, seed: int) -> TexArt:
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    for _ in range(4):
        x = int(rng.integers(4, n - 4))
        h = int(rng.integers(16, n - 2))
        for i in range(h):
            y = n - 1 - i
            tone[y, x] = 2 if i % 7 else 1
            alpha[y, x] = 255
            if i % 9 == 4:
                tone[y, (x + 1) % n] = 3
                alpha[y, (x + 1) % n] = 255
        # метёлка
        for dy in range(-3, 1):
            tone[(n - 1 - h + dy) % n, x] = 4
            alpha[(n - 1 - h + dy) % n, x] = 255
    return TexArt(tone, P.GRASS, alpha, tile="none")


def vines(n: int, seed: int) -> TexArt:
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    L = len(P.VINE)
    for _ in range(5):
        x = int(rng.integers(0, n))
        y = 0
        h = int(rng.integers(n // 2, n))
        for i in range(h):
            tone[(y + i) % n, x] = 2
            alpha[(y + i) % n, x] = 255
            if rng.random() < 0.35:
                dx = int(rng.choice([-1, 1]))
                tone[(y + i) % n, (x + dx) % n] = 3
                alpha[(y + i) % n, (x + dx) % n] = 255
            if rng.random() < 0.25:
                tone[(y + i) % n, (x + 2) % n] = 1
                alpha[(y + i) % n, (x + 2) % n] = 255
            if rng.random() < 0.2:
                x = int((x + rng.choice([-1, 1])) % n)
    return TexArt(tone, P.VINE, alpha, tile="none")


def roots(n: int, seed: int) -> TexArt:
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    for _ in range(4):
        x = int(rng.integers(0, n))
        y = int(rng.integers(0, n // 2))
        for i in range(int(rng.integers(8, 18))):
            tone[y % n, x % n] = 1 + i % 3
            alpha[y % n, x % n] = 255
            if i % 4 == 0:
                tone[(y + 1) % n, x % n] = 3
                alpha[(y + 1) % n, x % n] = 255
            x += int(rng.choice([-1, 0, 1]))
            y += int(rng.choice([1, 1, 0]))
    return TexArt(tone, P.LEATHER, alpha, tile="none")


def aquatic_plant(n: int, seed: int, ramp, *, kind: str = "kelp") -> TexArt:
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    L = len(ramp)
    if kind == "kelp":
        for _ in range(3):
            x = int(rng.integers(4, n - 4))
            h = int(rng.integers(n // 3, n - 2))
            for i in range(h):
                y = n - 1 - i
                t = 1 + (i * (L - 2)) // h
                tone[y, x] = t
                alpha[y, x] = 255
                if i % 3 == 0:
                    tone[y, (x + 1) % n] = max(1, t - 1)
                    alpha[y, (x + 1) % n] = 255
    else:  # кувшинка / водная трава
        cx, cy = n // 2, n // 2
        for dy in range(-3, 4):
            for dx in range(-6, 7):
                if (dx / 6) ** 2 + (dy / 3) ** 2 <= 1.0:
                    tone[cy + dy, cx + dx] = 3
                    alpha[cy + dy, cx + dx] = 255
        tone[cy, cx] = 1
        alpha[cy, cx] = 255
    return TexArt(tone, ramp, alpha, tile="none")


# ---------------------------------------------------------------------------
# Вода и природные поверхности
# ---------------------------------------------------------------------------

def water(n: int, seed: int, ramp, *, alpha: int = 255, waves: int = 3, foam: int = 0) -> TexArt:
    L = len(ramp)
    f = normalize(fbm(n, (2, 4, 8), seed))
    tone = quantize(0.2 + 0.6 * f, L, dither=0.45)
    x = np.arange(n)[None, :]
    y = np.arange(n)[:, None]
    phase = pnoise(n, 4, seed + 1) * 2 * np.pi
    wave = np.sin(x * waves * 2 * np.pi / n + y * 2 * np.pi / n + phase)
    tone = np.clip(tone + (wave > 0.6).astype(int) - (wave < -0.6).astype(int), 0, L - 1)
    for _ in range(foam):
        rng = np.random.default_rng(seed + 7)
        x0, y0 = (int(v) for v in rng.integers(0, n, 2))
        for i in range(int(rng.integers(2, 5))):
            put(tone, x0 + i, y0, L - 1)
    a = np.full((n, n), alpha, np.uint8) if alpha < 255 else None
    return TexArt(tone, ramp, a)


def lava(n: int, seed: int) -> TexArt:
    L = len(P.LAVA)
    f = normalize(fbm(n, (2, 4), seed))
    tone = quantize(0.25 + 0.6 * f, L, dither=0.4)
    idx, d1, d2 = __import__("texlib").voronoi(n, 9, seed + 2)
    tone = np.where(d2 - d1 < 1.2, L - 1, tone)      # светящиеся трещины
    tone = np.where(d2 - d1 < 2.0, np.maximum(tone, L - 2), tone)
    tone = np.where(d2 - d1 > 5.0, np.maximum(tone - 2, 0), tone)
    return TexArt(tone, P.LAVA)


def foam_overlay(n: int, seed: int) -> TexArt:
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    for _ in range(n // 2):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        for i in range(int(rng.integers(1, 4))):
            tone[y, (x + i) % n] = int(rng.integers(2, len(P.FOAM)))
            alpha[y, (x + i) % n] = int(rng.integers(90, 190))
    return TexArt(tone, P.FOAM, alpha)


def bubbles_overlay(n: int, seed: int) -> TexArt:
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    L = len(P.FOAM)
    for _ in range(n // 3):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        r = int(rng.integers(1, 3))
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                d = dx * dx + dy * dy
                if d <= r * r and d >= (r - 0.6) ** 2:
                    put(tone, x + dx, y + dy, L - 1)
                    alpha[(y + dy) % n, (x + dx) % n] = 170
    return TexArt(tone, P.FOAM, alpha)


def underwater_ground(n: int, seed: int) -> TexArt:
    ramp = merge(P.SAND, P.MUDDY_WATER)
    sL = len(P.SAND)
    tone = quantize(0.3 + 0.5 * normalize(fbm(n, (4, 8), seed)), sL, 0.5)
    rng = np.random.default_rng(seed)
    for _ in range(n // 4):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, sL + 2)
        put(tone, x + 1, y + 1, sL + 1)
    tone = np.clip(tone, 1, sL - 2)
    return TexArt(tone, ramp)


def wet_stone(n: int, seed: int) -> TexArt:
    from materials_terrain import rock
    art = rock(n, seed, P.WET_STONE, cracks=2, facets=2)
    return art


def wet_dirt(n: int, seed: int) -> TexArt:
    from materials_terrain import soil
    return soil(n, seed, P.WET_DIRT, clods=8, sheen=6)


# ---------------------------------------------------------------------------
# Погодные оверлеи
# ---------------------------------------------------------------------------

def _overlay(n: int, seed: int, ramp, painter) -> TexArt:
    tone = np.zeros((n, n), int)
    alpha = np.zeros((n, n), np.uint8)
    rng = np.random.default_rng(seed)
    painter(tone, alpha, rng, ramp)
    return TexArt(tone, ramp, alpha)


def rain(n: int, seed: int) -> TexArt:
    def paint(tone, alpha, rng, ramp):
        L = len(ramp)
        for _ in range(n // 2):
            x, y = (int(v) for v in rng.integers(0, n, 2))
            ln = int(rng.integers(2, 5))
            for i in range(ln):
                put(tone, x + i // 3, y + i, L - 1 - (i % 2))
                alpha[(y + i) % n, (x + i // 3) % n] = int(rng.integers(80, 150))
    return _overlay(n, seed, P.RAIN, paint)


def snow_overlay(n: int, seed: int) -> TexArt:
    def paint(tone, alpha, rng, ramp):
        L = len(ramp)
        for _ in range(n):
            x, y = (int(v) for v in rng.integers(0, n, 2))
            put(tone, x, y, L - 1)
            alpha[y, x] = int(rng.integers(140, 220))
            if rng.random() < 0.4:
                put(tone, x + 1, y + 1, L - 2)
                alpha[(y + 1) % n, (x + 1) % n] = 120
    return _overlay(n, seed, P.SNOW, paint)


def hail(n: int, seed: int) -> TexArt:
    def paint(tone, alpha, rng, ramp):
        L = len(ramp)
        for _ in range(n // 3):
            x, y = (int(v) for v in rng.integers(0, n, 2))
            for dy in range(2):
                for dx in range(2):
                    put(tone, x + dx, y + dy, L - 1 if (dx + dy) == 0 else L - 3)
                    alpha[(y + dy) % n, (x + dx) % n] = 230
    return _overlay(n, seed, P.FOG, paint)


def dust(n: int, seed: int) -> TexArt:
    def paint(tone, alpha, rng, ramp):
        L = len(ramp)
        for _ in range(n * 2):
            x, y = (int(v) for v in rng.integers(0, n, 2))
            put(tone, x, y, int(rng.integers(1, L)))
            alpha[y, x] = int(rng.integers(50, 130))
    return _overlay(n, seed, P.DUST, paint)


def fog(n: int, seed: int) -> TexArt:
    f = normalize(fbm(n, (2, 4), seed))
    tone = quantize(f, len(P.FOG), 0.5)
    alpha = np.clip((f * 200 + 20), 0, 220).astype(np.uint8)
    return TexArt(tone, P.FOG, alpha)


def storm(n: int, seed: int) -> TexArt:
    f = normalize(fbm(n, (2, 4, 8), seed))
    tone = quantize(f, len(P.ASH), 0.5)
    alpha = np.clip(f * 255, 60, 240).astype(np.uint8)
    return TexArt(tone, P.ASH, alpha)


def ash(n: int, seed: int) -> TexArt:
    def paint(tone, alpha, rng, ramp):
        L = len(ramp)
        for _ in range(n):
            x, y = (int(v) for v in rng.integers(0, n, 2))
            put(tone, x, y, int(rng.integers(1, L)))
            alpha[y, x] = int(rng.integers(120, 210))
    return _overlay(n, seed, P.ASH, paint)


def drought(n: int, seed: int) -> TexArt:
    from materials_terrain import dry_soil
    return dry_soil(n, seed)
