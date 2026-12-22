# Тесты звуковой библиотеки EVOLAND: файлы на месте, не тишина, валидный WAV.

import wave
from pathlib import Path

import numpy as np
import unittest

ROOT = Path(__file__).resolve().parents[1] / "assets" / "audio"
EXPECTED = [
    "ui_click.wav", "pickup.wav", "coin.wav", "step_grass.wav", "step_stone.wav",
    "sword_swing.wav", "hit_flesh.wav", "hit_wood.wav", "jump.wav", "land.wav",
    "growl.wav", "talk.wav", "quest_done.wav", "wind_loop.wav", "water_loop.wav",
    "music_world.wav", "birds_loop.wav", "insects_loop.wav", "forest_loop.wav",
    "rain_loop.wav", "storm_loop.wav", "snow_wind_loop.wav", "stream_loop.wav",
    "fire_loop.wav", "forge_loop.wav", "crowd_loop.wav", "frogs_loop.wav",
    "thunder.wav", "hammer.wav", "saw.wav", "bell.wav", "wolf_howl.wav",
    "deer_call.wav", "owl_hoot.wav", "eagle_cry.wav",
]


class AudioAssetsTest(unittest.TestCase):
    def test_expected_files_exist(self) -> None:
        for name in EXPECTED:
            self.assertTrue((ROOT / name).is_file(), name)

    def test_wavs_are_valid_and_audible(self) -> None:
        for name in EXPECTED:
            path = ROOT / name
            with wave.open(str(path), "rb") as handle:
                frames = handle.getnframes()
                rate = handle.getframerate()
                channels = handle.getnchannels()
                raw = handle.readframes(frames)
            self.assertGreater(frames, 1000, name)
            self.assertEqual(rate, 44100, name)
            self.assertIn(channels, (1, 2), name)
            samples = np.frombuffer(raw, dtype="<i2").astype(np.float32)
            self.assertGreater(float(np.abs(samples).mean()), 40.0, name)

    def test_loops_are_long_enough(self) -> None:
        for name in ["wind_loop.wav", "water_loop.wav", "music_world.wav"]:
            with wave.open(str(ROOT / name), "rb") as handle:
                seconds = handle.getnframes() / float(handle.getframerate())
            self.assertGreater(seconds, 4.0, name)


if __name__ == "__main__":
    unittest.main()
