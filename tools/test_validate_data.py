import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import validate_data as vd


def write_json(path: Path, payload) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")


class ValidateDataTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_valid_blocks_and_technology_dag(self):
        write_json(self.root / "blocks" / "core.json", {
            "kind": "block", "version": 1,
            "definitions": [{"id": "stone"}, {"id": "grass_block"}],
        })
        write_json(self.root / "politics" / "tech.json", {
            "kind": "technology", "version": 1,
            "definitions": [
                {"id": "agriculture", "cost": 30, "prerequisites": []},
                {"id": "masonry", "cost": 50, "prerequisites": ["agriculture"]},
            ],
        })
        report = vd.validate_directory(self.root)
        self.assertEqual(report["errors"], [])
        self.assertEqual(report["files"], 2)
        self.assertEqual(report["definitions"], 4)

    def test_duplicate_id_across_files(self):
        write_json(self.root / "blocks" / "a.json", {
            "kind": "block", "version": 1, "definitions": [{"id": "stone"}],
        })
        write_json(self.root / "blocks" / "b.json", {
            "kind": "block", "version": 1, "definitions": [{"id": "stone"}],
        })
        report = vd.validate_directory(self.root)
        self.assertTrue(any("дубликат" in e.lower() or "duplicate" in e.lower() for e in report["errors"]))

    def test_invalid_json_file(self):
        (self.root / "bad.json").write_text("{not json", encoding="utf-8")
        report = vd.validate_directory(self.root)
        self.assertTrue(report["errors"])

    def test_unknown_kind_and_bad_id(self):
        write_json(self.root / "x.json", {
            "kind": "magic", "version": 1, "definitions": [{"id": "Bad Id"}],
        })
        report = vd.validate_directory(self.root)
        self.assertTrue(any("kind" in e for e in report["errors"]))

    def test_bad_id_regex(self):
        write_json(self.root / "blocks" / "b.json", {
            "kind": "block", "version": 1, "definitions": [{"id": "Bad Id"}],
        })
        report = vd.validate_directory(self.root)
        self.assertTrue(any("id" in e for e in report["errors"]))

    def test_technology_missing_prereq_and_cycle(self):
        write_json(self.root / "politics" / "tech.json", {
            "kind": "technology", "version": 1,
            "definitions": [
                {"id": "a", "cost": 10, "prerequisites": ["b"]},
                {"id": "b", "cost": 10, "prerequisites": ["a"]},
                {"id": "c", "cost": 0, "prerequisites": ["missing"]},
            ],
        })
        report = vd.validate_directory(self.root)
        joined = "\n".join(report["errors"]).lower()
        self.assertIn("цикл", joined)
        self.assertIn("missing", joined)
        self.assertIn("cost", joined)

    def test_missing_directory_is_error(self):
        report = vd.validate_directory(self.root / "nope")
        self.assertTrue(report["errors"])

    def test_schemas_directory_skipped(self):
        write_json(self.root / "schemas" / "block.schema.json", {"$schema": "x"})
        report = vd.validate_directory(self.root)
        self.assertEqual(report["errors"], [])
        self.assertEqual(report["files"], 0)

    def test_recipe_kind_valid(self):
        write_json(self.root / "crafting" / "recipes.json", {
            "kind": "recipe", "version": 1,
            "definitions": [
                {"id": "planks", "inputs": [{"item": "wood", "count": 1}],
                 "outputs": [{"item": "planks", "count": 2}]},
            ],
        })
        report = vd.validate_directory(self.root)
        self.assertEqual(report["errors"], [])
        self.assertEqual(report["kinds"], {"recipe": 1})

    def test_recipe_invalid_counts(self):
        write_json(self.root / "crafting" / "recipes.json", {
            "kind": "recipe", "version": 1,
            "definitions": [
                {"id": "bad", "inputs": [{"item": "wood", "count": 0}],
                 "outputs": [{"item": "planks", "count": 1}]},
            ],
        })
        report = vd.validate_directory(self.root)
        self.assertTrue(any("recipe" in e for e in report["errors"]), report["errors"])


if __name__ == "__main__":
    unittest.main()
