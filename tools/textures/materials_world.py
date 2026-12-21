# materials_world.py — биомные текстурные комплекты.
#
# Для каждого биома создаётся четыре текстуры: почва, камень, поверхность
# (верхний слой) и растительный акцент. Все они используют общие рамки
# палитры EVOLAND, поэтому 15 комплектов остаются визуально одной игрой.

from __future__ import annotations

import numpy as np

import palettes as P
from texlib import TexArt, fbm, merge, normalize, put, quantize, voronoi
from materials_terrain import grass_top, rock, sand, soil, snow
from materials_nature import plant

# Спецификации комплектов: рампы почвы/камня/поверхности/акцента и характер.
BIOME_KITS = {
    "temperate_forest": dict(soil=P.DIRT, stone=P.STONE, surface=P.GRASS, accent=P.OAK_LEAVES,
                             style="turf", clods=12, pebbles=4, cracks=2, bands=0, moss=0.5),
    "taiga": dict(soil=P.DIRT, stone=P.ANDESITE, surface=P.SPRUCE_LEAVES, accent=P.SPRUCE_LEAVES,
                  style="turf", clods=8, pebbles=3, cracks=2, bands=2, moss=0.7),
    "tundra": dict(soil=P.COARSE_DIRT, stone=P.DIORITE, surface=P.MOSS, accent=P.WILLOW_LEAVES,
                   style="turf", clods=5, pebbles=6, cracks=3, bands=1, moss=0.8),
    "arctic": dict(soil=P.PERMAFROST, stone=P.SLATE, surface=P.SNOW, accent=P.ICE,
                   style="snow", clods=4, pebbles=2, cracks=2, bands=0, moss=0.0),
    "desert": dict(soil=P.SAND, stone=P.SANDSTONE, surface=P.SAND, accent=P.DRY_SOIL,
                   style="sand", clods=2, pebbles=8, cracks=1, bands=4, moss=0.0),
    "savanna": dict(soil=P.DRY_SOIL, stone=P.GRANITE, surface=P.GRASS, accent=P.OAK_LEAVES,
                    style="dry_turf", clods=10, pebbles=5, cracks=4, bands=2, moss=0.2),
    "tropical_rainforest": dict(soil=P.DIRT, stone=P.BASALT, surface=P.JUNGLE_LEAVES,
                                accent=P.JUNGLE_LEAVES, style="turf", clods=14, pebbles=2,
                                cracks=1, bands=0, moss=0.9),
    "grassland": dict(soil=P.DIRT, stone=P.LIMESTONE, surface=P.GRASS, accent=P.GRASS,
                      style="turf", clods=8, pebbles=3, cracks=1, bands=2, moss=0.4),
    "wetlands": dict(soil=P.WET_MUD, stone=P.STONE, surface=P.MOSS, accent=P.GRASS,
                     style="moss", clods=12, pebbles=1, cracks=2, bands=2, moss=1.0),
    "swamp": dict(soil=P.MUD, stone=P.SLATE, surface=P.MOSS, accent=P.VINE,
                  style="moss", clods=10, pebbles=2, cracks=3, bands=1, moss=0.9),
    "alpine": dict(soil=P.COARSE_DIRT, stone=P.GRANITE, surface=P.SNOW, accent=P.MOSS,
                   style="snow", clods=6, pebbles=8, cracks=4, bands=2, moss=0.3),
    "volcanic": dict(soil=P.VOLCANIC, stone=P.BASALT, surface=P.VOLCANIC, accent=P.LAVA,
                     style="ember", clods=8, pebbles=4, cracks=5, bands=0, moss=0.0),
    "mushroom_forest": dict(soil=P.MUD, stone=P.STONE, surface=P.MOSS, accent=P.MUSHROOM_PURPLE,
                            style="mycelium", clods=9, pebbles=3, cracks=2, bands=1, moss=0.8),
    "coastal": dict(soil=P.SAND, stone=P.LIMESTONE, surface=P.SAND, accent=P.FOAM,
                    style="shell", clods=2, pebbles=10, cracks=1, bands=3, moss=0.0),
    "underground": dict(soil=P.MUD, stone=P.SLATE, surface=P.MOSS, accent=P.CRYSTAL,
                        style="fungal", clods=7, pebbles=5, cracks=4, bands=3, moss=0.6),
}


def biome_soil(n: int, seed: int, kit: dict) -> TexArt:
    art = soil(n, seed, kit["soil"], clods=kit["clods"], pebbles=kit["pebbles"], roots=2)
    if kit["moss"] > 0:
        m = normalize(fbm(n, (4, 8), seed + 5))
        ramp = merge(kit["soil"], P.MOSS)
        sL = len(kit["soil"])
        tone = np.where(m > 0.62, sL + 2, art.tone)
        tone = np.where(m > 0.72, sL + 3, tone)
        return TexArt(tone, ramp)
    return art


def biome_stone(n: int, seed: int, kit: dict) -> TexArt:
    return rock(n, seed, kit["stone"], cracks=kit["cracks"], facets=3,
                bands=kit["bands"], speckles=6)


def biome_surface(n: int, seed: int, kit: dict) -> TexArt:
    style = kit["style"]
    ramp = kit["surface"]
    if style in ("turf", "dry_turf"):
        return grass_top(n, seed, ramp)
    if style == "snow":
        art = snow(n, seed)
        return TexArt(art.tone, ramp)
    if style == "sand":
        art = sand(n, seed)
        return TexArt(art.tone, ramp)
    if style == "moss":
        return grass_top(n, seed, ramp)
    if style == "mycelium":
        return grass_top(n, seed, ramp)
    if style == "ember":
        L = len(P.VOLCANIC)
        tone = soil(n, seed, P.VOLCANIC, clods=8, pebbles=3).tone
        glow = normalize(fbm(n, (8, 16), seed + 9))
        palette = merge(P.VOLCANIC, P.LAVA)
        tone = np.where(glow > 0.72, L + 2, tone)
        tone = np.where(glow > 0.8, L + 4, tone)
        return TexArt(tone, palette)
    if style == "shell":
        L = len(P.SAND)
        tone = sand(n, seed).tone
        rng = np.random.default_rng(seed)
        for _ in range(n // 4):
            x, y = (int(v) for v in rng.integers(0, n, 2))
            put(tone, x, y, L - 1)
            put(tone, x + 1, y, L - 2)
        return TexArt(tone, P.SAND)
    if style == "fungal":
        L = len(P.MOSS)
        tone = grass_top(n, seed, P.MOSS).tone
        glow = normalize(fbm(n, (8,), seed + 11))
        tone = np.where(glow > 0.78, L - 1, tone)
        return TexArt(tone, P.MOSS)
    return grass_top(n, seed, ramp)


def biome_vegetation(n: int, seed: int, kit: dict) -> TexArt:
    ramp = kit["accent"]
    if ramp is P.VINE:
        from materials_nature import vines
        return vines(n, seed)
    if ramp is P.FOAM:
        from materials_nature import aquatic_plant
        return aquatic_plant(n, seed, ramp, kind="lily")
    return plant(n, seed, ramp, blades=6, height=(12, 26), spread=6)
