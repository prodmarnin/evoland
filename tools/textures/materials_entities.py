# materials_entities.py — материалы существ и персонажей.
#
# Это именно материалы поверхностей (мех, чешуя, перья, кожа, ткани),
# без 3D-моделей: каждая текстура квадратная и тайлится.

from __future__ import annotations

import numpy as np

import palettes as P
from texlib import TexArt, fbm, merge, normalize, pnoise, put, quantize, voronoi


def _tone_base(n: int, seed: int, ramp, lo=0.25, hi=0.8, dither=0.4) -> np.ndarray:
    L = len(ramp)
    f = normalize(fbm(n, (2, 4, 8), seed))
    tone = quantize(lo + (hi - lo) * f, L, dither)
    return np.clip(tone, 1, L - 2)


# ---------------------------------------------------------------------------
# Существа
# ---------------------------------------------------------------------------

def fur(n: int, seed: int, ramp) -> TexArt:
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = _tone_base(n, seed, ramp, 0.2, 0.7)
    for _ in range(n * 5):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        ln = int(rng.integers(2, 4))
        lean = int(rng.choice([-1, 0, 0, 1]))
        for i in range(ln):
            t = min(L - 1, int(tone[(y + i) % n, x]) + (1 if i == 0 else 0))
            put(tone, x + (i * lean) // 2, y + i, t)
        put(tone, x, (y - 1) % n, L - 1)  # светлый кончик
        put(tone, x + 1, (y + ln) % n, 1)  # тень под шерстью
    # тёмные подпалины
    for _ in range(3):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        r = int(rng.integers(2, 4))
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r and rng.random() < 0.5:
                    put(tone, x + dx, y + dy, 1)
    return TexArt(tone, ramp)


def feather(n: int, seed: int, ramp) -> TexArt:
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = _tone_base(n, seed, ramp, 0.35, 0.85)
    row = 6
    for y0 in range(0, n, row):
        for x0 in range(0, n, row):
            cx = x0 + (row // 2 if (y0 // row) % 2 else 0)
            cy = y0
            # опахало пера: овал с наклоном
            for dy in range(row):
                for dx in range(row):
                    if (dx - row / 2) ** 2 / (row * row / 4) + (dy - row / 2) ** 2 / (row * row / 3) <= 1:
                        put(tone, cx + dx, cy + dy, L - 3)
            # стержень
            for dy in range(row):
                put(tone, cx + row // 2, cy + dy, 1)
            put(tone, cx + row // 2, cy, L - 1)
            put(tone, cx + row // 2 - 1, cy + 1, L - 2)
    return TexArt(tone, ramp)


def beak(n: int, seed: int) -> TexArt:
    L = len(P.BEAK)
    tone = _tone_base(n, seed, P.BEAK, 0.3, 0.85, 0.5)
    y = np.arange(n)[:, None]
    ridge = np.sin(y * 2 * np.pi * 3 / n)
    tone = np.clip(tone + (ridge > 0.7).astype(int), 1, L - 2)
    return TexArt(tone, P.BEAK)


def talon(n: int, seed: int) -> TexArt:
    L = len(P.TALON)
    tone = _tone_base(n, seed, P.TALON, 0.2, 0.7, 0.5)
    for y in range(0, n, 5):
        for x in range(n):
            if (x + y) % 5 == 0:
                put(tone, x, y, L - 1)
    return TexArt(tone, P.TALON)


def scales(n: int, seed: int, ramp, *, size: int = 4) -> TexArt:
    L = len(ramp)
    tone = _tone_base(n, seed, ramp, 0.3, 0.75)
    for y0 in range(0, n, size):
        for x0 in range(0, n, size):
            off = size // 2 if (y0 // size) % 2 else 0
            for dy in range(size):
                for dx in range(size):
                    d = ((dx - size / 2) ** 2 + (dy - size / 2) ** 2) ** 0.5
                    if d <= size / 2:
                        t = L - 2 if dy < size // 2 else 1
                        put(tone, x0 + dx + off, y0 + dy, max(1, t - 1))
            put(tone, x0 + off, y0, L - 1)
    return TexArt(tone, ramp)


def snake_skin(n: int, seed: int) -> TexArt:
    art = scales(n, seed, P.SNAKE_SKIN, size=5)
    L = len(P.SNAKE_SKIN)
    x = np.arange(n)[None, :]
    y = np.arange(n)[:, None]
    band = np.sin((x * 3 + y * 2) * 2 * np.pi / n)
    tone = np.where(band > 0.65, 0, art.tone)
    tone = np.where(band < -0.75, L - 1, tone)
    return TexArt(tone, P.SNAKE_SKIN)


def turtle_shell(n: int, seed: int) -> TexArt:
    L = len(P.TURTLE_SHELL)
    idx, d1, d2 = voronoi(n, 9, seed)
    rng = np.random.default_rng(seed)
    cell = rng.integers(1, L - 1, size=idx.max() + 2)
    tone = cell[idx].astype(np.int16)
    tone = np.where(d2 - d1 < 1.3, 0, tone)                    # швы пластин
    tone = np.where((d2 - d1 >= 1.3) & (d2 - d1 < 2.6), np.maximum(tone - 1, 1), tone)
    tone = np.where(d1 < 1.3, L - 1, tone)                     # блик в центре пластины
    return TexArt(tone, P.TURTLE_SHELL)


def croc_skin(n: int, seed: int) -> TexArt:
    L = len(P.CROC_SKIN)
    idx, d1, d2 = voronoi(n, 20, seed)
    tone = (2 + idx % 3).astype(np.int16)
    tone = np.where(d2 - d1 < 1.0, 0, tone)
    tone = np.where((d2 - d1 < 2.0) & (d2 - d1 >= 1.0), np.maximum(tone - 1, 1), tone)
    tone = np.where(d1 < 1.0, L - 1, tone)
    return TexArt(tone, P.CROC_SKIN)


def fish_scales(n: int, seed: int) -> TexArt:
    art = scales(n, seed, P.FISH_SCALES, size=3)
    L = len(P.FISH_SCALES)
    g = normalize(fbm(n, (2,), seed + 5))
    tone = np.clip(art.tone + (g > 0.7).astype(int), 0, L - 1)
    return TexArt(tone, P.FISH_SCALES)


def amphibian_skin(n: int, seed: int) -> TexArt:
    L = len(P.AMPHIBIAN)
    tone = _tone_base(n, seed, P.AMPHIBIAN, 0.3, 0.8, 0.6)
    rng = np.random.default_rng(seed)
    for _ in range(6):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        r = int(rng.integers(2, 4))
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r and rng.random() < 0.6:
                    put(tone, x + dx, y + dy, 0)
    for _ in range(8):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, L - 1)  # влажный блик
        put(tone, x + 1, y + 1, L - 2)
    return TexArt(tone, P.AMPHIBIAN)


def aquatic_creature(n: int, seed: int) -> TexArt:
    ramp = merge(P.FISH_SCALES, P.AMPHIBIAN)
    tone = fish_scales(n, seed).tone
    f = normalize(fbm(n, (4, 8), seed + 9))
    tone = np.where(f > 0.65, len(P.FISH_SCALES) + 2, tone)
    return TexArt(tone, ramp)


def insect_exoskeleton(n: int, seed: int) -> TexArt:
    L = len(P.INSECT_CHITIN)
    tone = _tone_base(n, seed, P.INSECT_CHITIN, 0.25, 0.7)
    for y0 in range(0, n, 8):
        for x in range(n):
            put(tone, x, y0, 0)                      # сегментный шов
            put(tone, x, y0 + 1, L - 1)              # блик на кромке сегмента
            put(tone, x, y0 + 2, L - 2)
    rng = np.random.default_rng(seed)
    for _ in range(n // 2):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, L - 1)
    return TexArt(tone, P.INSECT_CHITIN)


def insect_wing(n: int, seed: int) -> TexArt:
    L = len(P.INSECT_WING)
    f = normalize(fbm(n, (4, 8), seed))
    tone = quantize(0.3 + 0.5 * f, L, 0.4)
    alpha = np.where(f > 0.35, 160, 0).astype(np.uint8)
    # жилки
    for k in range(5):
        ang = np.pi * k / 5
        x0, y0 = n // 2, n // 2
        for r in range(n // 2):
            x = int(x0 + np.cos(ang) * r)
            y = int(y0 + np.sin(ang) * r)
            if 0 <= x < n and 0 <= y < n and alpha[y, x]:
                tone[y, x] = L - 1
                alpha[y, x] = 200
    return TexArt(tone, P.INSECT_WING, alpha)


def carapace(n: int, seed: int) -> TexArt:
    L = len(P.CARAPACE)
    tone = _tone_base(n, seed, P.CARAPACE, 0.25, 0.75)
    x = np.arange(n)[None, :]
    y = np.arange(n)[:, None]
    dome = np.sin(x * np.pi / n) * np.sin(y * np.pi / n)
    tone = np.clip(tone + (dome > 0.75).astype(int), 1, L - 2)
    for x0 in range(0, n, 6):  # бороздки надкрылий
        for yy in range(n):
            put(tone, x0, yy, 0)
            put(tone, x0 + 1, yy, L - 1)
    return TexArt(tone, P.CARAPACE)


def mandibles(n: int, seed: int) -> TexArt:
    L = len(P.MANDIBLE)
    tone = _tone_base(n, seed, P.MANDIBLE, 0.2, 0.7, 0.6)
    for k in range(4):
        x = (k * 7 + 3) % n
        for y in range(n):
            put(tone, x, y, L - 1)
            put(tone, (x + 1) % n, y, 1)
    return TexArt(tone, P.MANDIBLE)


# ---------------------------------------------------------------------------
# Персонажи
# ---------------------------------------------------------------------------

def skin(n: int, seed: int, ramp) -> TexArt:
    L = len(ramp)
    tone = _tone_base(n, seed, ramp, 0.4, 0.75, 0.5)
    rng = np.random.default_rng(seed)
    for _ in range(n // 2):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, max(1, int(tone[y, x]) - 1))  # поры
    return TexArt(tone, ramp)


def hair(n: int, seed: int, ramp) -> TexArt:
    L = len(ramp)
    rng = np.random.default_rng(seed)
    tone = _tone_base(n, seed, ramp, 0.2, 0.7)
    for _ in range(n * 3):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        ln = int(rng.integers(3, 7))
        lean = int(rng.choice([-1, 0, 1]))
        for i in range(ln):
            put(tone, x + (i * lean) // 3, y + i, min(L - 1, int(tone[(y + i) % n, x]) + 1))
        put(tone, x, y, L - 1)
    return TexArt(tone, ramp)


def eye(n: int, seed: int, iris_ramp, *, white=P.EYE_WHITE) -> TexArt:
    ramp = merge(white, iris_ramp)
    wL = len(white)
    iL = len(iris_ramp)
    tone = np.zeros((n, n), int)
    cx, cy = n // 2, n // 2
    ry, rx = int(n * 0.3), int(n * 0.45)
    ys, xs = np.mgrid[0:n, 0:n]
    ellipse = ((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2
    sclera = ellipse <= 1.0
    iris_r = n * 0.2
    iris = (xs - cx) ** 2 + (ys - cy) ** 2 <= iris_r * iris_r
    pupil_r = n * 0.09
    pupil = (xs - cx) ** 2 + (ys - cy) ** 2 <= pupil_r * pupil_r
    tone = np.where(sclera, wL - 1, 0)
    tone = np.where(sclera & (ellipse > 0.8), wL - 3, tone)
    iris_t = quantize(((xs - cx) ** 2 + (ys - cy) ** 2) / (iris_r * iris_r), iL, 0.3)
    tone = np.where(iris, wL + np.clip(iris_t, 0, iL - 1), tone)
    tone = np.where(pupil, 0, tone)
    tone[cy - int(iris_r * 0.7), cx - int(iris_r * 0.4)] = wL + iL - 1  # блик
    alpha = np.where(sclera, 255, 0).astype(np.uint8)
    return TexArt(tone, ramp, alpha, tile="none")


def fabric(n: int, seed: int, ramp, *, weave: int = 2, fuzz: int = 0) -> TexArt:
    L = len(ramp)
    if weave <= 1:
        # гладкий шёлк: мягкая база и диагональный блеск
        tone = _tone_base(n, seed, ramp, 0.1, 0.95, 0.3)
        x = np.arange(n)[None, :]
        y = np.arange(n)[:, None]
        sheen = np.sin((x + y) * 2 * np.pi / 8) * np.sin((x - y) * 2 * np.pi / 16)
        tone = np.clip(tone + (sheen > 0.55).astype(int), 1, L - 2)
        tone = np.where((x % 6 == 0), np.maximum(tone - 1, 1), tone)
        tone = np.where((y % 6 == 0), np.minimum(tone + 1, L - 2), tone)
    else:
        tone = np.full((n, n), 2, int)
        for y in range(n):
            for x in range(n):
                if (x // weave + y // weave) % 2 == 0:
                    tone[y, x] = 3
                else:
                    tone[y, x] = 2
                if x % weave == 0 and y % weave == 0:
                    tone[y, x] = 1
                if x % weave == weave - 1:
                    tone[y, x] = min(L - 1, tone[y, x] + 1)
    rng = np.random.default_rng(seed)
    for _ in range(fuzz):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, int(rng.choice([1, L - 1])))
    return TexArt(np.clip(tone, 0, L - 1), ramp)


def leather(n: int, seed: int, ramp) -> TexArt:
    L = len(ramp)
    tone = _tone_base(n, seed, ramp, 0.3, 0.75, 0.5)
    rng = np.random.default_rng(seed)
    for _ in range(n // 2):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        put(tone, x, y, 0)
        put(tone, x + 1, y, L - 1)
    for _ in range(3):
        x, y = (int(v) for v in rng.integers(0, n, 2))
        for i in range(int(rng.integers(3, 8))):
            put(tone, x + i, y + i // 2, 1)
    return TexArt(tone, ramp)


def metal_armor(n: int, seed: int, ramp=P.METAL_STEEL) -> TexArt:
    L = len(ramp)
    tone = _tone_base(n, seed, ramp, 0.35, 0.8, 0.3)
    # клёпки и сегменты
    for gy in range(0, n, 10):
        for x in range(n):
            put(tone, x, gy, 1)
            put(tone, x, gy + 1, L - 1)
    rng = np.random.default_rng(seed)
    for gy in range(5, n, 10):
        for gx in range(5, n, 10):
            put(tone, gx, gy, L - 1)
            put(tone, gx + 1, gy + 1, 1)
    return TexArt(tone, ramp)


def cloth_armor(n: int, seed: int, ramp=P.PADDED_CLOTH) -> TexArt:
    L = len(ramp)
    tone = fabric(n, seed, ramp, weave=3).tone
    for y in range(0, n, 8):  # стежка
        for x in range(n):
            put(tone, x, y, 1)
            put(tone, x, y + 1, L - 2)
    for x in range(0, n, 8):
        for y in range(n):
            put(tone, x, y, 1)
    rng = np.random.default_rng(seed)
    for y in range(4, n, 8):
        for x in range(4, n, 8):
            put(tone, x, y, L - 1)  # стежок
    return TexArt(tone, ramp)
