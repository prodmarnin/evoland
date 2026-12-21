# Тесты генератора текстур EVOLAND.
#
# Запускаются общим gate: python3 -m unittest discover -s tools -p 'test_*.py'.
# Полная генерация в тесты не входит (787 текстур) — проверяется каталог и
# выборочный QC представителей каждой семьи.

import sys
import unittest
from pathlib import Path

TEX_DIR = Path(__file__).resolve().parent / "textures"
sys.path.insert(0, str(TEX_DIR))

import catalog  # noqa: E402
import generate  # noqa: E402
from texlib import stable_seed  # noqa: E402

ALLOWED_CATEGORIES = {
    "TERRAIN", "STONE", "MINERALS", "WOOD", "VEGETATION", "BIOMES", "WATER",
    "CREATURES", "CHARACTERS", "ARCHITECTURE", "ITEMS", "EQUIPMENT",
}
ALLOWED_SIZES = {32, 64, 128, 256}
SAMPLE = ("grass_top", "stone", "diamond", "oak_planks", "rain", "wolf_fur",
          "medieval_castle_brick")


class TextureCatalogTest(unittest.TestCase):
    def test_categories_from_brief(self):
        self.assertEqual({t.category for t in catalog.CATALOG} - ALLOWED_CATEGORIES, set())

    def test_names_unique_per_category(self):
        seen = set()
        for tex in catalog.CATALOG:
            key = (tex.category, tex.name)
            self.assertNotIn(key, seen, f"дубль {key}")
            seen.add(key)

    def test_sizes_allowed(self):
        for tex in catalog.CATALOG:
            self.assertIn(tex.size, ALLOWED_SIZES, f"{tex.category}/{tex.name}")

    def test_representative_textures_pass_qc(self):
        entries = [t for t in catalog.CATALOG if t.name in SAMPLE]
        self.assertEqual(len(entries), len(SAMPLE))
        for tex in entries:
            seed = stable_seed(tex.category, tex.name, 1)
            art = tex.build(tex.size, seed)
            qc = generate.check(tex, art, art.image(), tex.tile or art.tile)
            self.assertEqual(qc["errors"], [], f"{tex.category}/{tex.name}: {qc['errors']}")

    def test_generation_is_deterministic(self):
        tex = next(t for t in catalog.CATALOG if t.name == "grass_top")
        seed = stable_seed(tex.category, tex.name, 1)
        first = tex.build(tex.size, seed).tone
        second = tex.build(tex.size, seed).tone
        self.assertTrue((first == second).all())


if __name__ == "__main__":
    unittest.main()
