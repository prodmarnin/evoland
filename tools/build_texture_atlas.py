#!/usr/bin/env python3
"""Сборка атласа текстур блоков EVOLAND (детерминированно).

Читает manifest.json библиотеки EVOLAND_TEXTURES, выбирает текстуры для
блоков из data/blocks/core.json, упаковывает в единый PNG-атлас 64-пиксельных
тайлов (сетка 8 колонок) и пишет assets/textures/EVOLAND_ATLAS.json с UV-привязками.

Запуск: python3 tools/build_texture_atlas.py
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
TEX_ROOT = ROOT / "assets" / "textures" / "EVOLAND_TEXTURES"
MANIFEST = TEX_ROOT / "manifest.json"
BLOCKS = ROOT / "data" / "blocks" / "core.json"
OUT_PNG = ROOT / "assets" / "textures" / "EVOLAND_ATLAS.png"
OUT_JSON = ROOT / "assets" / "textures" / "EVOLAND_ATLAS.json"
TILE = 64
SOURCE_TILE = 32
COLUMNS = 8

# Блок -> (категория, имя текстуры) для top/side/bottom; берутся все варианты
# (до 3) из манифеста, отсортированные по пути.
BLOCK_SPEC: dict[str, dict[str, tuple[str, str]]] = {
    "stone": {"top": ("STONE", "stone"), "side": ("STONE", "stone"), "bottom": ("STONE", "stone")},
    "dirt": {"top": ("TERRAIN", "dirt"), "side": ("TERRAIN", "dirt"), "bottom": ("TERRAIN", "dirt")},
    "grass": {
        "top": ("TERRAIN", "grass_top"),
        "side": ("TERRAIN", "grass_side"),
        "bottom": ("TERRAIN", "dirt"),
    },
    "sand": {"top": ("TERRAIN", "sand"), "side": ("TERRAIN", "sand"), "bottom": ("TERRAIN", "sand")},
    "water": {
        "top": ("WATER", "ocean_water"),
        "side": ("WATER", "ocean_water"),
        "bottom": ("WATER", "ocean_water"),
    },
    "wood": {
        "top": ("WOOD", "oak_log_top"),
        "side": ("WOOD", "oak_log_side"),
        "bottom": ("WOOD", "oak_log_top"),
    },
    "leaves": {
        "top": ("VEGETATION", "oak_leaves"),
        "side": ("VEGETATION", "oak_leaves"),
        "bottom": ("VEGETATION", "oak_leaves"),
    },
    "coal_ore": {"top": ("MINERALS", "coal_ore"), "side": ("MINERALS", "coal_ore"), "bottom": ("MINERALS", "coal_ore")},
    "iron_ore": {"top": ("MINERALS", "iron_ore"), "side": ("MINERALS", "iron_ore"), "bottom": ("MINERALS", "iron_ore")},
    "clay": {"top": ("TERRAIN", "clay"), "side": ("TERRAIN", "clay"), "bottom": ("TERRAIN", "clay")},
    "snow": {"top": ("TERRAIN", "snow"), "side": ("TERRAIN", "snow"), "bottom": ("TERRAIN", "snow")},
    "bedrock": {"top": ("STONE", "obsidian"), "side": ("STONE", "obsidian"), "bottom": ("STONE", "obsidian")},
    "planks": {
        "top": ("WOOD", "oak_planks"),
        "side": ("WOOD", "oak_planks"),
        "bottom": ("WOOD", "oak_planks"),
    },
    "stone_bricks": {
        "top": ("ARCHITECTURE", "medieval_castle_brick"),
        "side": ("ARCHITECTURE", "medieval_castle_brick"),
        "bottom": ("ARCHITECTURE", "medieval_castle_brick"),
    },
}


def pick_variants(by_cat_name: dict[tuple[str, str], list[str]], category: str, name: str, limit: int = 3) -> list[str]:
    paths = by_cat_name.get((category, name), [])
    if not paths:
        raise SystemExit(f"ERROR: нет текстур {category}/{name} в манифесте")
    return paths[:limit]


def main() -> int:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    block_defs = json.loads(BLOCKS.read_text(encoding="utf-8"))["definitions"]
    block_ids = [d["id"] for d in block_defs if d.get("solid") or d.get("liquid")]
    missing_blocks = [b for b in block_ids if b not in BLOCK_SPEC and b != "air"]
    if missing_blocks:
        raise SystemExit(f"ERROR: нет привязки текстур для блоков: {missing_blocks}")

    by_cat_name: dict[tuple[str, str], list[str]] = {}
    for item in manifest["textures"]:
        by_cat_name.setdefault((item["category"], item["name"]), []).append(item["path"])
    for paths in by_cat_name.values():
        paths.sort()

    selected: set[str] = set()
    for block_id in block_ids:
        spec = BLOCK_SPEC.get(block_id)
        if spec is None:
            continue
        for face in ("top", "side", "bottom"):
            category, name = spec[face]
            selected.update(pick_variants(by_cat_name, category, name))

    tiles = sorted(selected)
    if len(tiles) > COLUMNS * COLUMNS:
        raise SystemExit(f"ERROR: тайлов {len(tiles)} больше сетки {COLUMNS}x{COLUMNS}")
    rows = (len(tiles) + COLUMNS - 1) // COLUMNS
    atlas_w = COLUMNS * TILE
    atlas_h = rows * TILE
    atlas = Image.new("RGBA", (atlas_w, atlas_h), (0, 0, 0, 0))

    tile_rects: dict[str, list[int]] = {}
    for index, key in enumerate(tiles):
        col = index % COLUMNS
        row = index // COLUMNS
        image = Image.open(TEX_ROOT / key).convert("RGBA")
        if image.size == (SOURCE_TILE, SOURCE_TILE):
            # 32-пиксельные текстуры приводим к единой сетке 64×64 (nearest 2×).
            image = image.resize((TILE, TILE), Image.Resampling.NEAREST)
        if image.size != (TILE, TILE):
            raise SystemExit(f"ERROR: {key}: размер {image.size}, ожидался {TILE}x{TILE} или {SOURCE_TILE}x{SOURCE_TILE}")
        atlas.paste(image, (col * TILE, row * TILE))
        tile_rects[key] = [col * TILE, row * TILE, TILE, TILE]

    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_PNG, format="PNG", optimize=False)

    blocks_out: dict[str, dict[str, list[str]]] = {}
    for block_id in sorted(BLOCK_SPEC):
        spec = BLOCK_SPEC[block_id]
        blocks_out[block_id] = {
            face: pick_variants(by_cat_name, *spec[face]) for face in ("top", "side", "bottom")
        }

    payload = {
        "version": 1,
        "texture": "res://assets/textures/EVOLAND_ATLAS.png",
        "atlas_size": [atlas_w, atlas_h],
        "tile_size": TILE,
        "tiles": tile_rects,
        "blocks": blocks_out,
    }
    OUT_JSON.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    digest = hashlib.sha256(OUT_PNG.read_bytes()).hexdigest()[:12]
    print(f"Atlas: {len(tiles)} тайлов, {atlas_w}x{atlas_h}, PNG sha256={digest}")
    print(f"Записано: {OUT_PNG.relative_to(ROOT)}, {OUT_JSON.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
