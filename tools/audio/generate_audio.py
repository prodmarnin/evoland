#!/usr/bin/env python3
"""generate_audio.py — процедурная звуковая библиотека EVOLAND.

Генерирует WAV-файлы в assets/audio: короткие SFX, петли ветра/воды и
эмбиент-музыку. Детерминировано (фиксированные seed), без внешних сэмплов.

Использование:
  python3 generate_audio.py            # сгенерировать всё
  python3 generate_audio.py --list     # список звуков
"""

from __future__ import annotations

import argparse
import wave
from pathlib import Path

import numpy as np

SR = 44100
PROJECT = Path(__file__).resolve().parents[2]
OUT = PROJECT / "assets" / "audio"


# --- DSP-утилиты -----------------------------------------------------------
def t_axis(duration: float) -> np.ndarray:
    return np.arange(int(duration * SR)) / SR


def sine(freq: float, duration: float, phase: float = 0.0) -> np.ndarray:
    return np.sin(2.0 * np.pi * freq * t_axis(duration) + phase)


def sweep(f0: float, f1: float, duration: float) -> np.ndarray:
    n = int(duration * SR)
    freqs = np.linspace(f0, f1, n)
    phase = 2.0 * np.pi * np.cumsum(freqs) / SR
    return np.sin(phase)


def noise(duration: float, seed: int = 0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.uniform(-1.0, 1.0, int(duration * SR))


def smooth_noise(duration: float, cutoff: float, seed: int = 0) -> np.ndarray:
    x = noise(duration, seed)
    width = max(1, int(SR / max(cutoff, 20.0)))
    kernel = np.ones(width) / float(width)
    return np.convolve(x, kernel, mode="same")


def envelope(n: int, attack: float = 0.005, release: float = 0.15) -> np.ndarray:
    env = np.ones(n)
    a = min(n, max(1, int(attack * SR)))
    r = min(n, max(1, int(release * SR)))
    env[:a] = np.linspace(0.0, 1.0, a)
    env[-r:] *= np.linspace(1.0, 0.0, r)
    return env


def decay(duration: float, rate: float = 12.0) -> np.ndarray:
    n = int(duration * SR)
    return np.exp(-np.linspace(0.0, rate, n))


def normalize(x: np.ndarray, peak: float = 0.8) -> np.ndarray:
    m = float(np.max(np.abs(x)))
    if m < 1e-9:
        return x
    return x / m * peak


def seamless(x: np.ndarray, fade: float = 0.5) -> np.ndarray:
    """Кроссфейд хвоста в начало: петля без щелчка."""
    f = int(fade * SR)
    if f * 2 >= len(x):
        return x
    ramp = np.linspace(0.0, 1.0, f)
    head = x[:f].copy()
    tail = x[-f:].copy()
    x = x.copy()
    x[:f] = head * ramp + tail * (1.0 - ramp)
    return x[:-f]


def write_wav(name: str, x: np.ndarray, stereo: bool = False) -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    x = np.clip(normalize(x), -1.0, 1.0)
    data = (x * 32767.0).astype("<i2")
    if stereo:
        data = np.stack([data, data], axis=1).reshape(-1)
    path = OUT / name
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(2 if stereo else 1)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(data.tobytes())
    return path.stat().st_size


# --- SFX ------------------------------------------------------------------
def sfx_click() -> np.ndarray:
    d = 0.05
    return sine(880.0, d) * decay(d, 18.0)


def sfx_pickup() -> np.ndarray:
    a = sine(660.0, 0.10) * decay(0.10, 10.0)
    b = sine(990.0, 0.16) * decay(0.16, 9.0)
    out = np.zeros(int(0.24 * SR))
    out[: len(a)] += a
    out[int(0.08 * SR): int(0.08 * SR) + len(b)] += b
    return out


def sfx_coin() -> np.ndarray:
    d = 0.28
    x = sine(1320.0, d) + 0.5 * sine(1980.0, d) + 0.25 * sine(2640.0, d)
    return x * decay(d, 9.0)


def sfx_step(cutoff: float, seed: int) -> np.ndarray:
    d = 0.10
    x = smooth_noise(d, cutoff, seed)
    return x * envelope(len(x), 0.002, 0.08)


def sfx_swing() -> np.ndarray:
    d = 0.20
    x = smooth_noise(d, 2200.0, 7)
    t = np.linspace(0.0, np.pi, len(x))
    return x * np.sin(t) ** 2 * 0.9


def sfx_hit(low: float, seed: int, noise_amt: float = 0.45) -> np.ndarray:
    d = 0.18
    thud = sine(low, d) * decay(d, 14.0)
    grit = smooth_noise(d, 900.0, seed) * decay(d, 20.0) * noise_amt
    return thud + grit


def sfx_jump() -> np.ndarray:
    d = 0.16
    return sweep(320.0, 640.0, d) * envelope(len(t_axis(d)), 0.003, 0.10)


def sfx_land() -> np.ndarray:
    d = 0.14
    return (sine(105.0, d) * decay(d, 16.0)
            + smooth_noise(d, 500.0, 13) * decay(d, 22.0) * 0.4)


def sfx_growl() -> np.ndarray:
    d = 0.65
    t = t_axis(d)
    freq = 82.0 + 12.0 * np.sin(2.0 * np.pi * 6.0 * t)
    x = np.sin(2.0 * np.pi * np.cumsum(freq) / SR)
    x = np.tanh(x * 3.0) * (0.55 + 0.45 * np.sin(2.0 * np.pi * 2.5 * t))
    return x * envelope(len(x), 0.02, 0.25)


def sfx_talk() -> np.ndarray:
    d = 0.07
    x = np.sign(sine(440.0, d)) * 0.4 + sine(660.0, d) * 0.4
    return x * decay(d, 12.0)


def sfx_quest() -> np.ndarray:
    notes = [523.25, 659.25, 783.99, 1046.5]
    out = np.zeros(int(0.75 * SR))
    for i, freq in enumerate(notes):
        d = 0.30
        tone = sine(freq, d) * decay(d, 8.0) * 0.7
        start = int(float(i) * 0.12 * SR)
        end = min(len(out), start + len(tone))
        out[start:end] += tone[: end - start]
    return out


# --- Петли ----------------------------------------------------------------
def loop_wind() -> np.ndarray:
    d = 6.5
    t = t_axis(d)
    x = smooth_noise(d, 420.0, 11) * 0.55
    lfo = 0.55 + 0.45 * np.sin(2.0 * np.pi * 0.12 * t)
    return seamless(x * lfo, 0.8)


def loop_water() -> np.ndarray:
    d = 5.5
    t = t_axis(d)
    x = smooth_noise(d, 1100.0, 21) * 0.30
    bubble_freq = 170.0 + 45.0 * np.sin(2.0 * np.pi * 0.5 * t)
    bubble = np.sin(2.0 * np.pi * np.cumsum(bubble_freq) / SR) * 0.07
    bubble *= 0.5 + 0.5 * np.sin(2.0 * np.pi * 0.3 * t)
    return seamless(x + bubble, 0.6)


def music_world() -> np.ndarray:
    # Тёплый эмбиент: Am - F - C - G, пэды и редкие высокие ноты.
    chords = [
        [220.00, 261.63, 329.63],
        [174.61, 220.00, 261.63],
        [261.63, 329.63, 392.00],
        [196.00, 246.94, 293.66],
    ]
    total = 24.0
    out = np.zeros(int(total * SR))
    for index, chord in enumerate(chords):
        start = int(float(index) * 6.0 * SR)
        for freq in chord:
            d = 6.6
            tone = (sine(freq, d) * 0.16 + sine(freq * 2.0, d) * 0.04)
            tone *= envelope(len(tone), 1.4, 2.2)
            end = min(len(out), start + len(tone))
            out[start:end] += tone[: end - start]
    melody = [(3.0, 659.25), (9.5, 587.33), (15.0, 783.99), (21.0, 880.0)]
    for start_s, freq in melody:
        d = 2.4
        tone = sine(freq, d) * decay(d, 3.0) * 0.10
        start = int(start_s * SR)
        end = min(len(out), start + len(tone))
        out[start:end] += tone[: end - start]
    return seamless(out, 1.2)


SOUNDS = {
    "ui_click.wav": sfx_click,
    "pickup.wav": sfx_pickup,
    "coin.wav": sfx_coin,
    "step_grass.wav": lambda: sfx_step(700.0, 3),
    "step_stone.wav": lambda: sfx_step(1800.0, 5),
    "sword_swing.wav": sfx_swing,
    "hit_flesh.wav": lambda: sfx_hit(90.0, 9),
    "hit_wood.wav": lambda: sfx_hit(160.0, 15, 0.6),
    "jump.wav": sfx_jump,
    "land.wav": sfx_land,
    "growl.wav": sfx_growl,
    "talk.wav": sfx_talk,
    "quest_done.wav": sfx_quest,
    "wind_loop.wav": loop_wind,
    "water_loop.wav": loop_water,
    "music_world.wav": music_world,
}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--list", action="store_true", help="только список звуков")
    args = parser.parse_args()
    if args.list:
        for name in SOUNDS:
            print(name)
        return 0
    total = 0
    for name, build in SOUNDS.items():
        size = write_wav(name, build())
        total += size
        print(f"{name:20s} {size / 1024.0:8.1f} КиБ")
    print(f"Готово: {len(SOUNDS)} звуков, {total / 1024.0 / 1024.0:.2f} МиБ в {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
