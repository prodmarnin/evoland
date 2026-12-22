# texlib.py — мини-библиотека процедурного пиксель-арта для текстур EVOLAND.
#
# Принципы:
#  * всё рисуется на точном пиксельном гриде (32/64/128/256), без сглаживания;
#  * каждый материал использует только свою цветовую рампу (тень → свет),
#    поэтому палитра согласована по построению, а QC может это проверить;
#  * узоры генерируются на торе (координаты по модулю размера) — тайлинг
#    бесшовный без отдельной «починки швов»;
#  * детерминизм: сид = crc32(категория/имя/вариант), одинаковый результат
#    при каждом запуске.

from __future__ import annotations

import zlib
from typing import Iterable

import numpy as np
from PIL import Image

# Байер 4×4 для дизеринга при квантовании тонов.
BAYER4 = (np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) + 0.5) / 16.0


def hex_rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


def _minecraft_grade(rgb: tuple[int, int, int]) -> tuple[int, int, int]:
    """Minecraft-стиль: ярче, насыщеннее и теплее исходной рампы."""
    r, g, b = (float(c) for c in rgb)
    # Тёплый баланс: больше солнца в красном, меньше холода в синем.
    r *= 1.06
    g *= 1.00
    b *= 0.90
    # Насыщенность вокруг яркости.
    luma = 0.299 * r + 0.587 * g + 0.114 * b
    sat = 1.18
    r = luma + (r - luma) * sat
    g = luma + (g - luma) * sat
    b = luma + (b - luma) * sat
    # Общий подъём яркости.
    gain = 1.08
    return tuple(max(0, min(255, int(round(c * gain)))) for c in (r, g, b))


class Ramp:
    """Цветовая рампа материала от самой тёмной тени к самому светлому блику."""

    def __init__(self, *colors: str):
        if not colors:
            raise ValueError("Ramp: нужна хотя бы одна ступень")
        self.colors = [_minecraft_grade(hex_rgb(c)) for c in colors]

    def __len__(self) -> int:
        return len(self.colors)

    def rgba(self, tone: int) -> tuple[int, int, int, int]:
        r, g, b = self.colors[max(0, min(len(self) - 1, int(tone)))]
        return (r, g, b, 255)

    def table(self) -> np.ndarray:
        return np.array([self.rgba(i) for i in range(len(self))], dtype=np.uint8)

    def hexes(self) -> list[str]:
        return ["#%02x%02x%02x" % c for c in self.colors]


def merge(*ramps: Ramp) -> Ramp:
    """Склеивает несколько рамп в одну палитру (индексы сохраняются по порядку)."""
    merged = Ramp.__new__(Ramp)
    merged.colors = [c for r in ramps for c in r.colors]
    return merged


def stable_seed(*parts: object) -> int:
    return zlib.crc32("|".join(map(str, parts)).encode("utf-8"))


def smoothstep(t: np.ndarray) -> np.ndarray:
    return t * t * (3.0 - 2.0 * t)


def pnoise(n: int, cells: int, seed: int) -> np.ndarray:
    """Периодический value-noise на торе n×n: тайлится по обеим осям."""
    rng = np.random.default_rng(seed)
    cells = max(1, min(int(cells), n))
    lattice = rng.random((cells, cells))
    x = np.arange(n) * cells / n
    x0 = np.floor(x).astype(int)
    fx = smoothstep(x - x0)
    x0 %= cells
    x1 = (x0 + 1) % cells
    a = lattice[np.ix_(x0, x0)]
    b = lattice[np.ix_(x0, x1)]
    c = lattice[np.ix_(x1, x0)]
    d = lattice[np.ix_(x1, x1)]
    u = fx[None, :]
    v = fx[:, None]
    return a * (1 - u) * (1 - v) + b * u * (1 - v) + c * (1 - u) * v + d * u * v


def fbm(n: int, cells: Iterable[int] = (2, 4, 8), seed: int = 0, gain: float = 0.5) -> np.ndarray:
    """Фрактальный шум 0..1 из октав периодического value-noise."""
    total = np.zeros((n, n))
    amp = 1.0
    norm = 0.0
    for i, c in enumerate(cells):
        total += pnoise(n, c, seed + i * 7919) * amp
        norm += amp
        amp *= gain
    return total / norm


def normalize(field: np.ndarray) -> np.ndarray:
    lo, hi = float(field.min()), float(field.max())
    if hi - lo < 1e-9:
        return np.zeros_like(field)
    return (field - lo) / (hi - lo)


def quantize(field: np.ndarray, levels: int, dither: float = 0.0) -> np.ndarray:
    """Переводит поле 0..1 в индексы тонов 0..levels-1 с опциональным дизерингом."""
    t = field * (levels - 1)
    if dither and field.ndim == 2:
        n = field.shape[0]
        t = t + (BAYER4[np.arange(n)[:, None] % 4, np.arange(n)[None, :] % 4] - 0.5) * dither
    return np.clip(np.rint(t), 0, levels - 1).astype(np.int16)


def voronoi(n: int, count: int, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Взвешенная ячейка Вороного на торе: (id ячейки, d1, d2)."""
    rng = np.random.default_rng(seed)
    pts = rng.random((count, 2)) * n
    ys, xs = np.mgrid[0:n, 0:n]
    d1 = np.full((n, n), 1e9)
    d2 = np.full((n, n), 1e9)
    idx = np.zeros((n, n), dtype=int)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(xs - px)
        dx = np.minimum(dx, n - dx)
        dy = np.abs(ys - py)
        dy = np.minimum(dy, n - dy)
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < d1
        d2 = np.where(closer, d1, np.minimum(d2, d))
        d1 = np.where(closer, d, d1)
        idx = np.where(closer, i, idx)
    return idx, d1, d2


class Canvas:
    """Пиксельный холст с заворачиванием координат (для бесшовного тайлинга)."""

    def __init__(self, n: int):
        self.n = n
        self.tone = np.zeros((n, n), dtype=np.int16)
        self.alpha = np.full((n, n), 255, dtype=np.uint8)

    def px(self, x: int, y: int, tone: int) -> None:
        self.tone[int(y) % self.n, int(x) % self.n] = tone

    def get(self, x: int, y: int) -> int:
        return int(self.tone[int(y) % self.n, int(x) % self.n])

    def line(self, x0: int, y0: int, x1: int, y1: int, tone: int) -> None:
        dx = abs(x1 - x0)
        dy = -abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        err = dx + dy
        while True:
            self.px(x0, y0, tone)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy

    def disc(self, cx: int, cy: int, r: float, tone: int) -> None:
        n = self.n
        ys, xs = np.mgrid[-int(r) - 1:int(r) + 2, -int(r) - 1:int(r) + 2]
        mask = xs * xs + ys * ys <= r * r
        for yy, xx in zip(ys[mask], xs[mask]):
            self.px(cx + int(xx), cy + int(yy), tone)

    def fill_where(self, mask: np.ndarray, tone: int) -> None:
        self.tone[mask] = tone

    def render(self, ramp: Ramp) -> Image.Image:
        rgba = ramp.table()[np.clip(self.tone, 0, len(ramp) - 1)]
        rgba = rgba.copy()
        rgba[..., 3] = self.alpha
        return Image.fromarray(rgba, "RGBA")


def render_tones(tone: np.ndarray, ramp: Ramp, alpha: np.ndarray | None = None) -> Image.Image:
    rgba = ramp.table()[np.clip(tone, 0, len(ramp) - 1)].copy()
    if alpha is not None:
        rgba[..., 3] = alpha
    return Image.fromarray(rgba, "RGBA")


def overlay(base: np.ndarray, top: np.ndarray, mask: np.ndarray) -> np.ndarray:
    out = base.copy()
    out[mask] = top[mask]
    return out


class TexArt:
    """Готовая «раскладка» текстуры: тоны, палитра, альфа и режим тайлинга."""

    def __init__(self, tone: np.ndarray, palette: Ramp, alpha: np.ndarray | None = None, tile: str = "xy"):
        self.tone = tone
        self.palette = palette
        self.alpha = alpha
        self.tile = tile

    @property
    def size(self) -> int:
        return int(self.tone.shape[0])

    def image(self) -> Image.Image:
        return render_tones(self.tone, self.palette, self.alpha)


def put(a: np.ndarray, x: int, y: int, tone: int) -> None:
    n = a.shape[0]
    a[int(y) % n, int(x) % n] = tone


def rect(a: np.ndarray, x: int, y: int, w: int, h: int, tone: int) -> None:
    n = a.shape[0]
    for dy in range(int(h)):
        for dx in range(int(w)):
            a[(y + dy) % n, (x + dx) % n] = tone


def line(a: np.ndarray, x0: int, y0: int, x1: int, y1: int, tone: int) -> None:
    """Линия Брезенхема с заворачиванием координат."""
    dx = abs(x1 - x0)
    dy = -abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx + dy
    while True:
        put(a, x0, y0, tone)
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy
