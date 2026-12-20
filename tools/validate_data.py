#!/usr/bin/env python3
"""Валидатор JSON-определений контента EVOLAND.

Формат файла в data/ (кроме data/schemas/):
  {"kind": "block"|"biome"|"species_template"|"technology"|"building"|"resource",
   "version": 1,
   "definitions": [{"id": "...", ...}, ...]}

Проверяет: валидный JSON, допустимый kind, версию, уникальность id в пределах
kind, шаблон id, положительную стоимость и ссылочную целостность/ацикличность
дерева технологий. Код возврата 1 при ошибках.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import tempfile
from collections import defaultdict, deque
from pathlib import Path

ALLOWED_KINDS = {"block", "biome", "species_template", "technology", "building", "resource", "recipe"}
ID_RE = re.compile(r"^[a-z0-9]+(?:[_-][a-z0-9]+)*$")


def _is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def validate_directory(root: Path) -> dict:
    errors: list[str] = []
    warnings: list[str] = []
    files = 0
    definitions_count = 0
    kinds_count: dict[str, int] = defaultdict(int)

    if not root.exists() or not root.is_dir():
        return {
            "files": 0, "definitions": 0, "kinds": {},
            "errors": [f"каталог данных не найден: {root}"], "warnings": [],
        }

    seen_ids: dict[str, set[str]] = defaultdict(set)
    tech_prereqs: dict[str, list[str]] = {}
    tech_where: dict[str, str] = {}

    for path in sorted(root.rglob("*.json")):
        rel = path.relative_to(root)
        if "schemas" in rel.parts:
            continue
        files += 1
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            errors.append(f"{rel}: некорректный JSON: {exc}")
            continue
        if not isinstance(payload, dict):
            errors.append(f"{rel}: корень файла должен быть объектом")
            continue
        kind = payload.get("kind")
        if kind not in ALLOWED_KINDS:
            errors.append(f"{rel}: недопустимый kind={kind!r} (ожидается один из {sorted(ALLOWED_KINDS)})")
            continue
        version = payload.get("version")
        if not isinstance(version, int) or isinstance(version, bool) or version < 1:
            errors.append(f"{rel}: version должен быть целым >= 1")
        definitions = payload.get("definitions")
        if not isinstance(definitions, list):
            errors.append(f"{rel}: definitions должен быть списком")
            continue
        for index, item in enumerate(definitions):
            if not isinstance(item, dict):
                errors.append(f"{rel}: definitions[{index}] должен быть объектом")
                continue
            item_id = item.get("id")
            if not isinstance(item_id, str) or not ID_RE.match(item_id):
                errors.append(f"{rel}: definitions[{index}]: некорректный id={item_id!r} (нужен lowercase/snake/kebab)")
                continue
            if item_id in seen_ids[kind]:
                errors.append(f"{rel}: дубликат id '{item_id}' для kind='{kind}'")
                continue
            seen_ids[kind].add(item_id)
            kinds_count[kind] += 1
            definitions_count += 1
            if kind == "technology":
                cost = item.get("cost")
                if not _is_number(cost) or cost <= 0:
                    errors.append(f"{rel}: технология '{item_id}': cost должен быть числом > 0")
                prereqs = item.get("prerequisites", [])
                if not isinstance(prereqs, list) or any(not isinstance(p, str) for p in prereqs):
                    errors.append(f"{rel}: технология '{item_id}': prerequisites должен быть списком строк")
                    prereqs = []
                if len(prereqs) != len(set(prereqs)):
                    warnings.append(f"{rel}: технология '{item_id}': повторяющиеся prerequisites")
                tech_prereqs[item_id] = list(dict.fromkeys(prereqs))
                tech_where[item_id] = f"{rel}: технология '{item_id}'"
            if kind == "recipe":
                for side in ("inputs", "outputs"):
                    entries = item.get(side)
                    if not isinstance(entries, list) or not entries:
                        errors.append(f"{rel}: recipe '{item_id}': {side} должен быть непустым списком")
                        continue
                    for entry_index, entry in enumerate(entries):
                        if not isinstance(entry, dict):
                            errors.append(f"{rel}: recipe '{item_id}': {side}[{entry_index}] не объект")
                            continue
                        if not isinstance(entry.get("item"), str) or not entry.get("item", "").strip():
                            errors.append(f"{rel}: recipe '{item_id}': {side}[{entry_index}].item пуст")
                        count = entry.get("count")
                        if not _is_number(count) or int(count) <= 0 or count != int(count):
                            errors.append(f"{rel}: recipe '{item_id}': {side}[{entry_index}].count должен быть целым > 0")

    # Ссылочная целостность и циклы в технологиях.
    for tid, prereqs in sorted(tech_prereqs.items()):
        for pre in prereqs:
            if pre not in tech_prereqs:
                errors.append(f"{tech_where[tid]}: отсутствует prerequisite '{pre}'")

    if tech_prereqs:
        indegree = {tid: 0 for tid in tech_prereqs}
        children: dict[str, list[str]] = defaultdict(list)
        for tid, prereqs in tech_prereqs.items():
            for pre in prereqs:
                if pre in tech_prereqs:
                    indegree[tid] += 1
                    children[pre].append(tid)
        queue = deque(sorted(tid for tid, deg in indegree.items() if deg == 0))
        visited: list[str] = []
        while queue:
            cur = queue.popleft()
            visited.append(cur)
            for child in sorted(children[cur]):
                indegree[child] -= 1
                if indegree[child] == 0:
                    queue.append(child)
        cyclic = sorted(set(tech_prereqs) - set(visited))
        if cyclic:
            errors.append("цикл в дереве технологий: " + ", ".join(cyclic))

    return {
        "files": files,
        "definitions": definitions_count,
        "kinds": dict(sorted(kinds_count.items())),
        "errors": errors,
        "warnings": warnings,
    }


def run_selftest() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / "blocks").mkdir()
        (root / "politics").mkdir()
        (root / "blocks" / "core.json").write_text(json.dumps({
            "kind": "block", "version": 1,
            "definitions": [{"id": "stone"}, {"id": "grass_block"}],
        }), encoding="utf-8")
        (root / "politics" / "tech.json").write_text(json.dumps({
            "kind": "technology", "version": 1,
            "definitions": [
                {"id": "agriculture", "cost": 30, "prerequisites": []},
                {"id": "masonry", "cost": 50, "prerequisites": ["agriculture"]},
            ],
        }), encoding="utf-8")
        good = validate_directory(root)
        assert good["errors"] == [], good["errors"]
        assert good["definitions"] == 4, good

        (root / "blocks" / "dup.json").write_text(json.dumps({
            "kind": "block", "version": 1, "definitions": [{"id": "stone"}],
        }), encoding="utf-8")
        dup = validate_directory(root)
        assert any("дубликат" in e for e in dup["errors"]), dup["errors"]
        (root / "blocks" / "dup.json").unlink()

        (root / "politics" / "cycle.json").write_text(json.dumps({
            "kind": "technology", "version": 1,
            "definitions": [
                {"id": "a", "cost": 10, "prerequisites": ["b"]},
                {"id": "b", "cost": 10, "prerequisites": ["a"]},
                {"id": "c", "cost": 0, "prerequisites": ["missing"]},
            ],
        }), encoding="utf-8")
        bad = validate_directory(root)
        joined = "\n".join(bad["errors"]).lower()
        assert "цикл" in joined and "missing" in joined and "cost" in joined, bad["errors"]

        (root / "bad.json").write_text("{", encoding="utf-8")
        assert validate_directory(root)["errors"], "битый JSON должен ловиться"
    print("SELFTEST OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Валидатор JSON-данных EVOLAND")
    parser.add_argument("--data", type=Path, default=Path("data"), help="каталог данных (по умолчанию data)")
    parser.add_argument("--json", action="store_true", help="вывод в JSON")
    parser.add_argument("--selftest", action="store_true")
    args = parser.parse_args(argv)
    if args.selftest:
        return run_selftest()

    report = validate_directory(args.data)
    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        print(f"EVOLAND data validation: файлов {report['files']}, определений {report['definitions']}")
        if report["kinds"]:
            print("Виды:", ", ".join(f"{k}={v}" for k, v in report["kinds"].items()))
        for warning in report["warnings"]:
            print(f"WARN  {warning}")
        for error in report["errors"]:
            print(f"ERROR {error}")
        if not report["errors"]:
            print("OK")
    return 1 if report["errors"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
