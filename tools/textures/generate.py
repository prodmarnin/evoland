#!/usr/bin/env python3
"""generate.py — рендер библиотеки текстур EVOLAND, QC и манифест.

Использование:
  python3 generate.py                 # сгенерировать всё
  python3 generate.py --only TERRAIN  # только категория
  python3 generate.py --preview grass_top
  python3 generate.py --clean         # удалить прошлый результат перед рендером
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from catalog import CATALOG, Tex  # noqa: E402
from texlib import stable_seed  # noqa: E402


def _seed(category: str, name: str, variant: int) -> int:
    return stable_seed(category, name, variant)


PROJECT = HERE.parents[1]
OUT_ROOT = PROJECT / "assets" / "textures" / "EVOLAND_TEXTURES"

ASCII = " .:-=+*#%@"


def ascii_preview(tex: Tex, variant: int = 1) -> str:
    seed = _seed(tex.category, tex.name, variant)
    art = tex.build(tex.size, seed)
    L = len(art.palette)
    lines = [f"# {tex.category}/{tex.name} variant {variant:02d}  {tex.size}x{tex.size}  tones={L}"]
    for y in range(tex.size):
        row = ""
        for x in range(tex.size):
            if art.alpha is not None and art.alpha[y, x] == 0:
                row += " "
                continue
            t = int(art.tone[y, x])
            row += ASCII[min(len(ASCII) - 1, t * (len(ASCII) - 1) // max(1, L - 1))]
        lines.append(row)
    return "\n".join(lines)


def seam_score(tone: np.ndarray, axis: str) -> float:
    """Отношение разрыва на шве к самому сильному обычному переходу.

    Значение ≤ 1 значит, что шов не выделяется на фоне обычных перепадов
    тонов внутри текстуры; > 1.3 — уже видимый шов.
    """
    a = tone.astype(float)
    if axis == "x":
        edge = np.abs(a[:, 0] - a[:, -1]).mean()
        pairs = np.abs(a[:, 1:] - a[:, :-1]).mean(axis=0)
    else:
        edge = np.abs(a[0, :] - a[-1, :]).mean()
        pairs = np.abs(a[1:] - a[:-1]).mean(axis=1)
    return float(edge / (pairs.max() + 1e-6))


def check(tex: Tex, art, img: Image.Image, tile: str) -> dict:
    errors: list[str] = []
    if img.size != (tex.size, tex.size):
        errors.append(f"размер {img.size} != {tex.size}x{tex.size}")
    arr = np.asarray(img)
    if arr.ndim != 3 or arr.shape[2] != 4:
        errors.append("нет RGBA")
        return {"errors": errors}
    rgb = arr[..., :3].reshape(-1, 3)
    alpha = arr[..., 3]
    palette = {tuple(int(c) for c in col) for col in art.palette.colors}
    used = {tuple(int(v) for v in px) for px in np.unique(rgb, axis=0)}
    extra = used - palette
    if extra:
        errors.append(f"цвета вне палитры: {sorted(extra)[:3]}")
    alpha_values = sorted(int(v) for v in np.unique(alpha))
    if alpha_values[-1] == 0:
        errors.append("полностью прозрачная текстура")
    if art.alpha is None and alpha_values != [255]:
        errors.append(f"непрозрачная текстура имеет alpha={alpha_values[:5]}")
    unique_tones = len(np.unique(art.tone))
    mode = "opaque"
    if art.alpha is not None:
        mode = "binary" if set(alpha_values) <= {0, 255} else "blend"
    min_tones = 2 if mode == "blend" else 3
    if unique_tones < min_tones:
        errors.append(f"слишком однородно: {unique_tones} тонов")
    seams = {}
    if tile in ("xy", "x"):
        seams["x"] = round(seam_score(art.tone, "x"), 3)
        if seams["x"] > 1.3:
            errors.append(f"шов по X: {seams['x']}")
    if tile == "xy":
        seams["y"] = round(seam_score(art.tone, "y"), 3)
        if seams["y"] > 1.3:
            errors.append(f"шов по Y: {seams['y']}")
    if art.alpha is not None:
        mode = "binary" if set(alpha_values) <= {0, 255} else "blend"
    else:
        mode = "opaque"
    return {
        "errors": errors,
        "seams": seams,
        "alpha_mode": mode,
        "alpha_values": alpha_values[:12],
        "colors": len(used),
        "tones": unique_tones,
    }


def build_sheet(category: str, files: list[tuple[str, Path]], out: Path, cell: int = 96, cols: int = 8) -> None:
    rows = (len(files) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cell, rows * cell), (34, 34, 40, 255))
    for i, (_, path) in enumerate(files):
        im = Image.open(path).convert("RGBA")
        scale = max(1, (cell - 8) // im.width)
        im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        cx = (i % cols) * cell + (cell - im.width) // 2
        cy = (i // cols) * cell + (cell - im.height) // 2
        # шахматка под прозрачностью
        for yy in range(0, cell, 8):
            for xx in range(0, cell, 8):
                if ((xx // 8) + (yy // 8)) % 2 == 0:
                    sheet.paste((52, 52, 60, 255), ((i % cols) * cell + xx, (i // cols) * cell + yy,
                                                    (i % cols) * cell + xx + 8, (i // cols) * cell + yy + 8))
        sheet.alpha_composite(im, (cx, cy))
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)


def main() -> int:
    ap = argparse.ArgumentParser(description="Генератор текстур EVOLAND")
    ap.add_argument("--only", default=None, help="категория, например TERRAIN")
    ap.add_argument("--name", default=None, help="подстрока имени текстуры")
    ap.add_argument("--preview", default=None, help="ASCII-предпросмотр по подстроке имени")
    ap.add_argument("--variant", type=int, default=1)
    ap.add_argument("--clean", action="store_true", help="удалить прошлый результат")
    ap.add_argument("--no-sheets", action="store_true", help="не собирать контактные листы")
    args = ap.parse_args()

    if args.preview:
        matches = [t for t in CATALOG if args.preview in t.name]
        if not matches:
            print(f"нет текстуры по подстроке {args.preview!r}")
            return 1
        for tex in matches[:1]:
            print(ascii_preview(tex, args.variant))
        return 0

    entries = CATALOG
    if args.only:
        entries = [t for t in entries if t.category == args.only.upper()]
    if args.name:
        entries = [t for t in entries if args.name in t.name]
    if not entries:
        print("нет подходящих записей каталога")
        return 1

    if args.clean and OUT_ROOT.exists():
        shutil.rmtree(OUT_ROOT)
    OUT_ROOT.mkdir(parents=True, exist_ok=True)

    manifest = []
    failures = 0
    by_category: dict[str, list[tuple[str, Path]]] = {}
    for tex in entries:
        out_dir = OUT_ROOT / tex.category
        out_dir.mkdir(parents=True, exist_ok=True)
        for v in range(1, tex.variants + 1):
            seed = _seed(tex.category, tex.name, v)
            art = tex.build(tex.size, seed)
            img = art.image()
            tile = tex.tile or art.tile
            qc = check(tex, art, img, tile)
            path = out_dir / f"{tex.name}_{v:02d}.png"
            if qc["errors"]:
                failures += 1
                print(f"FAIL {path.relative_to(OUT_ROOT)}: {qc['errors']}")
            img.save(path)
            manifest.append({
                "path": str(path.relative_to(OUT_ROOT)),
                "category": tex.category,
                "name": tex.name,
                "variant": v,
                "size": tex.size,
                "seed": seed,
                "tile": tile,
                "palette": art.palette.hexes(),
                **{k: v for k, v in qc.items() if k != "errors"},
                "ok": not qc["errors"],
            })
            by_category.setdefault(tex.category, []).append((tex.name, path))

    manifest_path = OUT_ROOT / "manifest.json"
    manifest_path.write_text(json.dumps({
        "generator": "tools/textures/generate.py",
        "style": "EVOLAND stylized voxel pixel art",
        "count": len(manifest),
        "failures": failures,
        "textures": manifest,
    }, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")

    if not args.no_sheets:
        for category, files in sorted(by_category.items()):
            build_sheet(category, files, OUT_ROOT / "_preview" / f"{category}_sheet.png")

    total = len(manifest)
    print(f"Готово: {total} текстур, {failures} с ошибками QC, категорий: {len(by_category)}")
    print(f"Каталог: {OUT_ROOT}")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
