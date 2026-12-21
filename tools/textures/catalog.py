# catalog.py — каталог всех текстур EVOLAND.
#
# Одна запись = одна текстура (с вариантами). Имя файла: <name>_<вариант>.png.
# Категория задаёт каталог внутри EVOLAND_TEXTURES/.

from __future__ import annotations

from dataclasses import dataclass
from typing import Callable

import palettes as P
import materials_build as B
import materials_entities as E
import materials_nature as N
import materials_terrain as T
import materials_world as W


@dataclass(frozen=True)
class Tex:
    category: str
    name: str
    size: int
    variants: int
    build: Callable[[int, int], object]
    tile: str | None = None  # переопределение режима тайлинга


CATALOG: list[Tex] = []


def add(category: str, name: str, size: int, variants: int, build, tile: str | None = None) -> None:
    CATALOG.append(Tex(category, name, size, variants, build, tile))


def rep(category: str, name: str, size: int, variants: int, ramp, fn, **kw) -> None:
    add(category, name, size, variants, lambda n, s: fn(n, s, ramp, **kw))


# ---------------------------------------------------------------------------
# TERRAIN — почва и грунт
# ---------------------------------------------------------------------------
add("TERRAIN", "grass_top", 32, 5, T.grass_top)
add("TERRAIN", "grass_side", 32, 5, T.grass_side, tile="x")
add("TERRAIN", "dirt", 32, 5, T.dirt)
add("TERRAIN", "coarse_dirt", 32, 3, T.coarse_dirt)
add("TERRAIN", "mud", 32, 3, T.mud)
add("TERRAIN", "wet_mud", 32, 3, T.wet_mud)
add("TERRAIN", "clay", 32, 3, T.clay)
add("TERRAIN", "gravel", 32, 3, T.gravel)
add("TERRAIN", "sand", 32, 5, T.sand)
add("TERRAIN", "red_sand", 32, 3, T.red_sand)
add("TERRAIN", "dry_soil", 32, 3, T.dry_soil)
add("TERRAIN", "snow", 32, 3, T.snow)
add("TERRAIN", "packed_snow", 32, 3, T.packed_snow)
add("TERRAIN", "ice", 32, 3, T.ice)
add("TERRAIN", "permafrost", 32, 3, T.permafrost)
add("TERRAIN", "moss", 32, 3, T.moss)

# ---------------------------------------------------------------------------
# STONE
# ---------------------------------------------------------------------------
for name, ramp, kw in [
    ("stone", P.STONE, dict(cracks=3, facets=4)),
    ("granite", P.GRANITE, dict(cracks=2, facets=3, speckles=12, contrast=1.1)),
    ("diorite", P.DIORITE, dict(cracks=1, facets=3, speckles=18, contrast=1.2)),
    ("andesite", P.ANDESITE, dict(cracks=2, facets=2, speckles=10, contrast=0.9)),
    ("limestone", P.LIMESTONE, dict(cracks=1, facets=2, bands=4, speckles=4)),
    ("sandstone", P.SANDSTONE, dict(cracks=0, facets=1, bands=5, speckles=2, dither=0.55)),
    ("red_sandstone", P.RED_SANDSTONE, dict(cracks=0, facets=1, bands=5, speckles=2, dither=0.55)),
    ("slate", P.SLATE, dict(cracks=1, facets=2)),
    ("basalt", P.BASALT, dict(cracks=2, facets=1, speckles=6, contrast=1.1)),
    ("marble", P.MARBLE, dict(cracks=0, facets=1, veins=5, contrast=0.7, dither=0.5)),
    ("obsidian", P.OBSIDIAN, dict(cracks=1, facets=2, veins=4, contrast=1.2)),
    ("volcanic_rock", P.VOLCANIC, dict(cracks=3, facets=2, speckles=8, contrast=1.2)),
    ("cracked_stone", P.STONE, dict(cracks=7, facets=2)),
]:
    rep("STONE", name, 32, 5 if name == "stone" else 3, ramp, T.rock, **kw)
add("STONE", "mossy_stone", 32, 3, T.mossy_stone)

# ---------------------------------------------------------------------------
# MINERALS
# ---------------------------------------------------------------------------
for name, ramp in [
    ("coal", P.COAL), ("copper", P.COPPER), ("iron", P.IRON), ("gold", P.GOLD),
    ("silver", P.SILVER), ("tin", P.TIN), ("uranium", P.URANIUM), ("crystal", P.CRYSTAL),
]:
    rep("MINERALS", f"{name}_ore", 32, 2, ramp, T.ore, blobs=3)
for name, ramp in [
    ("diamond", P.DIAMOND), ("emerald", P.EMERALD), ("ruby", P.RUBY), ("sapphire", P.SAPPHIRE),
]:
    rep("MINERALS", name, 32, 2, ramp, T.gem_block)

# ---------------------------------------------------------------------------
# WOOD
# ---------------------------------------------------------------------------
WOOD_SPECIES = {
    "oak": (P.OAK_BARK, P.OAK_WOOD),
    "birch": (P.BIRCH_BARK, P.BIRCH_WOOD),
    "spruce": (P.SPRUCE_BARK, P.SPRUCE_WOOD),
    "pine": (P.PINE_BARK, P.PINE_WOOD),
    "willow": (P.WILLOW_BARK, P.WILLOW_WOOD),
    "acacia": (P.ACACIA_BARK, P.ACACIA_WOOD),
    "jungle": (P.JUNGLE_BARK, P.JUNGLE_WOOD),
    "dark_oak": (P.DARK_OAK_BARK, P.DARK_OAK_WOOD),
    "cedar": (P.CEDAR_BARK, P.CEDAR_WOOD),
    "palm": (P.PALM_BARK, P.PALM_WOOD),
}
for species, (bark_ramp, wood_ramp) in WOOD_SPECIES.items():
    add("WOOD", f"{species}_bark", 32, 3, lambda n, s, r=bark_ramp: T.bark(n, s, r))
    add("WOOD", f"{species}_log_side", 32, 3, lambda n, s, r=wood_ramp: T.log_side(n, s, r))
    add("WOOD", f"{species}_log_top", 32, 2, lambda n, s, r=wood_ramp: T.log_top(n, s, r))
    add("WOOD", f"{species}_planks", 32, 5, lambda n, s, r=wood_ramp: T.planks(n, s, r))
    add("WOOD", f"{species}_processed", 32, 2, lambda n, s, r=wood_ramp: T.processed_wood(n, s, r))

# ---------------------------------------------------------------------------
# VEGETATION
# ---------------------------------------------------------------------------
add("VEGETATION", "grass", 32, 3, lambda n, s: N.tall_grass(n, s))
add("VEGETATION", "tall_grass", 32, 3, lambda n, s: N.plant(n, s, P.GRASS, blades=7, height=(16, 29), spread=7))
add("VEGETATION", "fern", 32, 3, N.fern)
add("VEGETATION", "bush", 32, 3, N.bush)
add("VEGETATION", "moss_patch", 32, 3, lambda n, s: N.plant(n, s, P.MOSS, blades=1, height=(4, 8), bush=True))
for name, ramp in [
    ("oak", P.OAK_LEAVES), ("birch", P.BIRCH_LEAVES), ("spruce", P.SPRUCE_LEAVES),
    ("pine", P.PINE_LEAVES), ("willow", P.WILLOW_LEAVES), ("jungle", P.JUNGLE_LEAVES),
]:
    rep("VEGETATION", f"{name}_leaves", 32, 5, ramp, N.leaves)
for name, ramp in [
    ("red", P.FLOWER_RED), ("yellow", P.FLOWER_YELLOW), ("blue", P.FLOWER_BLUE),
    ("purple", P.FLOWER_PURPLE), ("white", P.FLOWER_WHITE),
]:
    add("VEGETATION", f"flowers_{name}", 32, 2, lambda n, s, r=ramp: N.flowers(n, s, r))
add("VEGETATION", "mushroom_red", 32, 2, lambda n, s: N.mushroom(n, s, P.MUSHROOM_RED, spots=True))
add("VEGETATION", "mushroom_brown", 32, 2, lambda n, s: N.mushroom(n, s, P.MUSHROOM_BROWN))
add("VEGETATION", "mushroom_purple", 32, 2, lambda n, s: N.mushroom(n, s, P.MUSHROOM_PURPLE, spots=True))
add("VEGETATION", "cactus", 32, 2, N.cactus)
add("VEGETATION", "reeds", 32, 3, N.reeds)
add("VEGETATION", "vines", 32, 3, N.vines)
add("VEGETATION", "roots", 32, 3, N.roots)
add("VEGETATION", "aquatic_kelp", 32, 3, lambda n, s: N.aquatic_plant(n, s, P.VINE, kind="kelp"))
add("VEGETATION", "aquatic_lily", 32, 2, lambda n, s: N.aquatic_plant(n, s, P.GRASS, kind="lily"))

# ---------------------------------------------------------------------------
# BIOMES
# ---------------------------------------------------------------------------
for biome, kit in W.BIOME_KITS.items():
    add("BIOMES", f"{biome}_soil", 64, 2, lambda n, s, k=kit: W.biome_soil(n, s, k))
    add("BIOMES", f"{biome}_stone", 64, 2, lambda n, s, k=kit: W.biome_stone(n, s, k))
    add("BIOMES", f"{biome}_surface", 64, 2, lambda n, s, k=kit: W.biome_surface(n, s, k))
    add("BIOMES", f"{biome}_vegetation", 64, 2, lambda n, s, k=kit: W.biome_vegetation(n, s, k))

# ---------------------------------------------------------------------------
# WATER и погодные эффекты
# ---------------------------------------------------------------------------
add("WATER", "clear_water", 64, 3, lambda n, s: N.water(n, s, P.WATER, alpha=170))
add("WATER", "deep_water", 64, 3, lambda n, s: N.water(n, s, P.DEEP_WATER))
add("WATER", "ocean_water", 64, 3, lambda n, s: N.water(n, s, P.WATER, waves=5, foam=6))
add("WATER", "muddy_water", 64, 3, lambda n, s: N.water(n, s, P.MUDDY_WATER, alpha=200))
add("WATER", "swamp_water", 64, 3, lambda n, s: N.water(n, s, P.SWAMP_WATER, alpha=210))
add("WATER", "cracked_ice", 64, 3, lambda n, s: T.ice(n, s))
add("WATER", "lava", 64, 3, N.lava)
add("WATER", "foam", 64, 3, N.foam_overlay)
add("WATER", "bubbles", 64, 3, N.bubbles_overlay)
add("WATER", "underwater_ground", 64, 3, N.underwater_ground)
add("WATER", "wet_stone", 64, 3, N.wet_stone)
add("WATER", "wet_dirt", 64, 3, N.wet_dirt)
add("WATER", "rain", 64, 2, N.rain)
add("WATER", "snow_fall", 64, 2, N.snow_overlay)
add("WATER", "hail", 64, 2, N.hail)
add("WATER", "dust", 64, 2, N.dust)
add("WATER", "fog", 64, 2, N.fog)
add("WATER", "storm", 64, 2, N.storm)
add("WATER", "ash", 64, 2, N.ash)
add("WATER", "drought", 64, 2, N.drought)

# ---------------------------------------------------------------------------
# CREATURES
# ---------------------------------------------------------------------------
for name, ramp in [
    ("deer_fur", P.DEER_FUR), ("wolf_fur", P.WOLF_FUR), ("bear_fur", P.BEAR_FUR),
    ("rabbit_fur", P.RABBIT_FUR), ("fox_fur", P.FOX_FUR), ("boar_skin", P.BOAR_SKIN),
]:
    rep("CREATURES", name, 64, 3, ramp, E.fur)
for name, ramp in [
    ("feather_white", P.FEATHER_LIGHT), ("feather_brown", P.FEATHER_BROWN),
    ("feather_blue", P.FEATHER_BLUE), ("feather_dark", P.FEATHER_DARK),
]:
    rep("CREATURES", name, 64, 2, ramp, E.feather)
add("CREATURES", "beak", 64, 2, E.beak)
add("CREATURES", "talon", 64, 2, E.talon)
rep("CREATURES", "scales", 64, 3, P.SCALES, E.scales)
add("CREATURES", "snake_skin", 64, 2, E.snake_skin)
add("CREATURES", "turtle_shell", 64, 2, E.turtle_shell)
add("CREATURES", "crocodile_skin", 64, 2, E.croc_skin)
add("CREATURES", "fish_scales", 64, 3, E.fish_scales)
add("CREATURES", "amphibian_skin", 64, 2, E.amphibian_skin)
add("CREATURES", "aquatic_creature_materials", 64, 2, E.aquatic_creature)
add("CREATURES", "insect_exoskeleton", 64, 2, E.insect_exoskeleton)
add("CREATURES", "insect_wings", 64, 2, E.insect_wing)
add("CREATURES", "carapace", 64, 2, E.carapace)
add("CREATURES", "mandibles", 64, 2, E.mandibles)

# ---------------------------------------------------------------------------
# CHARACTERS
# ---------------------------------------------------------------------------
for name, ramp in [
    ("skin_light", P.SKIN_LIGHT), ("skin_tan", P.SKIN_TAN), ("skin_brown", P.SKIN_BROWN),
    ("skin_dark", P.SKIN_DARK), ("skin_olive", P.SKIN_OLIVE),
]:
    rep("CHARACTERS", name, 64, 2, ramp, E.skin)
for name, ramp in [
    ("hair_black", P.HAIR_BLACK), ("hair_brown", P.HAIR_BROWN), ("hair_blond", P.HAIR_BLOND),
    ("hair_red", P.HAIR_RED), ("hair_white", P.HAIR_WHITE),
]:
    rep("CHARACTERS", name, 64, 2, ramp, E.hair)
for name, ramp in [
    ("eyes_green", P.EYE_IRIS), ("eyes_blue", P.EYE_IRIS_BLUE), ("eyes_amber", P.EYE_IRIS_AMBER),
]:
    rep("CHARACTERS", name, 64, 2, ramp, E.eye)
add("CHARACTERS", "sapient_fur", 64, 2, lambda n, s: E.fur(n, s, P.WOLF_FUR))
add("CHARACTERS", "sapient_scales", 64, 2, lambda n, s: E.scales(n, s, P.SCALES))
add("CHARACTERS", "sapient_feathers", 64, 2, lambda n, s: E.feather(n, s, P.FEATHER_BLUE))
rep("CHARACTERS", "fabric_linen", 64, 2, P.LINEN, E.fabric, weave=2, fuzz=6)
rep("CHARACTERS", "fabric_wool", 64, 2, P.WOOL, E.fabric, weave=3, fuzz=14)
rep("CHARACTERS", "fabric_cotton", 64, 2, P.COTTON, E.fabric, weave=2, fuzz=4)
rep("CHARACTERS", "fabric_silk", 64, 2, P.SILK, E.fabric, weave=1, fuzz=0)
rep("CHARACTERS", "leather_brown", 64, 2, P.LEATHER, E.leather)
rep("CHARACTERS", "leather_dark", 64, 2, P.LEATHER_DARK, E.leather)
add("CHARACTERS", "armor_metal", 64, 2, lambda n, s: E.metal_armor(n, s))
add("CHARACTERS", "armor_cloth", 64, 2, lambda n, s: E.cloth_armor(n, s))

# ---------------------------------------------------------------------------
# ARCHITECTURE
# ---------------------------------------------------------------------------
ARCH: list[tuple[str, str, Callable]] = [
    # Primitive Age
    ("primitive", "raw_wood", lambda n, s: T.planks(n, s, P.OAK_WOOD, boards=3)),
    ("primitive", "stone", lambda n, s: T.rock(n, s, P.PRIMITIVE_STONE, cracks=4, facets=3)),
    ("primitive", "animal_hide", lambda n, s: E.leather(n, s, P.ANIMAL_HIDE)),
    ("primitive", "straw", lambda n, s: B.roof_tiles(n, s, P.STRAW)),
    ("primitive", "bone", lambda n, s: B.ashlar(n, s, P.BONE, block=10)),
    ("primitive", "clay", lambda n, s: B.ashlar(n, s, P.CLAY, block=8)),
    # Ancient Age
    ("ancient", "cut_stone", lambda n, s: B.ashlar(n, s, P.CUT_STONE, block=12)),
    ("ancient", "marble", lambda n, s: T.rock(n, s, P.MARBLE, cracks=0, veins=4, facets=1)),
    ("ancient", "brick", lambda n, s: B.brick(n, s, P.ANCIENT_BRICK, rows=8, bw=16)),
    ("ancient", "limestone_blocks", lambda n, s: B.ashlar(n, s, P.LIMESTONE, block=14)),
    ("ancient", "terracotta", lambda n, s: B.ashlar(n, s, P.TERRACOTTA, block=10)),
    ("ancient", "decorative_stone", lambda n, s: B.ashlar(n, s, P.MARBLE, block=8)),
    # Medieval Age
    ("medieval", "stone", lambda n, s: T.rock(n, s, P.MEDIEVAL_STONE, cracks=3, facets=4)),
    ("medieval", "castle_brick", lambda n, s: B.brick(n, s, P.CASTLE_BRICK, rows=6, bw=14)),
    ("medieval", "timber", lambda n, s: B.timber_frame(n, s)),
    ("medieval", "roof_tiles", lambda n, s: B.roof_tiles(n, s, P.ROOF_TILES)),
    ("medieval", "cobblestone", lambda n, s: B.cobble_wall(n, s, P.COBBLESTONE)),
    ("medieval", "dark_wood", lambda n, s: T.planks(n, s, P.DARK_OAK_WOOD, boards=4)),
    # Industrial Age
    ("industrial", "iron", lambda n, s: B.forged_metal(n, s, P.IRON_METAL)),
    ("industrial", "steel", lambda n, s: B.steel_panel(n, s, P.STEEL_METAL, rivets=True)),
    ("industrial", "concrete", lambda n, s: B.concrete(n, s, P.CONCRETE)),
    ("industrial", "brick", lambda n, s: B.brick(n, s, P.INDUSTRIAL_BRICK, rows=7, bw=14)),
    ("industrial", "rusted_metal", lambda n, s: B.cast_metal(n, s, P.RUSTED_METAL, patina=P.COPPER)),
    ("industrial", "factory_metal", lambda n, s: B.steel_panel(n, s, P.FACTORY_METAL, rivets=True)),
    # Modern Age
    ("modern", "concrete", lambda n, s: B.concrete(n, s, P.CONCRETE)),
    ("modern", "glass", lambda n, s: B.glass(n, s, P.GLASS, alpha=150)),
    ("modern", "asphalt", lambda n, s: B.asphalt(n, s)),
    ("modern", "brick", lambda n, s: B.brick(n, s, P.MODERN_BRICK, rows=7, bw=12)),
    ("modern", "steel_panels", lambda n, s: B.steel_panel(n, s, P.STEEL_PANEL, rivets=False)),
    ("modern", "ceramic_tiles", lambda n, s: B.ceramic(n, s)),
    # Future Age
    ("future", "advanced_metal", lambda n, s: B.polished_metal(n, s, P.ADVANCED_METAL)),
    ("future", "composite_panels", lambda n, s: B.composite(n, s)),
    ("future", "futuristic_glass", lambda n, s: B.future_glass(n, s)),
    ("future", "synthetic_material", lambda n, s: B.composite(n, s, P.SYNTHETIC)),
    ("future", "energy_surface", lambda n, s: B.energy_surface(n, s)),
    ("future", "advanced_concrete", lambda n, s: B.concrete(n, s, P.ADVANCED_CONCRETE)),
]
for era, name, fn in ARCH:
    add("ARCHITECTURE", f"{era}_{name}", 64, 2, fn)

# ---------------------------------------------------------------------------
# ITEMS
# ---------------------------------------------------------------------------
ITEMS: list[tuple[str, Callable]] = [
    ("tool_flint", lambda n, s: B.knapped_stone(n, s)),
    ("tool_copper", lambda n, s: B.cast_metal(n, s, P.COPPER, patina=P.CRYSTAL)),
    ("tool_bronze", lambda n, s: B.cast_metal(n, s, P.METAL_BRONZE)),
    ("tool_iron", lambda n, s: B.forged_metal(n, s, P.METAL_IRON)),
    ("tool_steel", lambda n, s: B.polished_metal(n, s)),
    ("weapon_bone", lambda n, s: B.ashlar(n, s, P.BONE, block=8)),
    ("weapon_bronze", lambda n, s: B.cast_metal(n, s, P.METAL_BRONZE)),
    ("weapon_iron", lambda n, s: B.forged_metal(n, s, P.METAL_IRON)),
    ("weapon_steel", lambda n, s: B.polished_metal(n, s)),
    ("weapon_crystal", lambda n, s: T.gem_block(n, s, P.CRYSTAL_EDGE)),
    ("armor_hide", lambda n, s: E.leather(n, s, P.ANIMAL_HIDE)),
    ("armor_bronze_scale", lambda n, s: B.scale_armor(n, s, P.METAL_BRONZE)),
    ("armor_iron_plate", lambda n, s: E.metal_armor(n, s, P.METAL_IRON)),
    ("armor_steel_plate", lambda n, s: E.metal_armor(n, s, P.METAL_STEEL)),
    ("clothing_linen", lambda n, s: E.fabric(n, s, P.LINEN, weave=2, fuzz=6)),
    ("clothing_wool", lambda n, s: E.fabric(n, s, P.WOOL, weave=3, fuzz=14)),
    ("clothing_silk", lambda n, s: E.fabric(n, s, P.SILK, weave=1)),
    ("food_bread", B.food_bread),
    ("food_meat", B.food_meat),
    ("food_vegetable", lambda n, s: T.rock(n, s, P.VEG_SKIN, cracks=0, facets=2, speckles=6)),
    ("furniture_polished_wood", lambda n, s: T.processed_wood(n, s, P.DARK_OAK_WOOD)),
    ("furniture_upholstery", lambda n, s: E.fabric(n, s, P.SILK, weave=2, fuzz=2)),
    ("machinery_brass_gears", lambda n, s: B.machinery(n, s, P.BRASS)),
    ("machinery_copper_pipe", lambda n, s: B.cast_metal(n, s, P.COPPER, patina=P.CRYSTAL)),
    ("machinery_rubber", lambda n, s: B.composite(n, s, P.RUBBER)),
    ("vehicle_painted_metal", lambda n, s: B.painted_metal(n, s)),
    ("vehicle_tire_rubber", lambda n, s: B.composite(n, s, P.RUBBER)),
    ("industrial_equipment_steel", lambda n, s: B.forged_metal(n, s, P.METAL_STEEL)),
    ("military_equipment_gunmetal", lambda n, s: B.forged_metal(n, s, P.GUNMETAL)),
    ("military_equipment_camo", lambda n, s: B.camo_fabric(n, s)),
]
for name, fn in ITEMS:
    add("ITEMS", name, 32, 2, fn)

# ---------------------------------------------------------------------------
# EQUIPMENT
# ---------------------------------------------------------------------------
EQUIPMENT: list[tuple[str, Callable]] = [
    ("handle_wood", lambda n, s: T.log_side(n, s, P.OAK_WOOD)),
    ("grip_leather", lambda n, s: E.leather(n, s, P.LEATHER)),
    ("blade_edge", lambda n, s: B.polished_metal(n, s)),
    ("armor_chain", lambda n, s: B.scale_armor(n, s, P.METAL_IRON)),
    ("shield_wood", lambda n, s: T.planks(n, s, P.OAK_WOOD, boards=2)),
    ("shield_metal_boss", lambda n, s: B.cast_metal(n, s, P.METAL_STEEL)),
    ("cloth_wrap", lambda n, s: E.fabric(n, s, P.LINEN, weave=2)),
    ("bone_grip", lambda n, s: B.ashlar(n, s, P.BONE, block=8)),
    ("obsidian_blade", lambda n, s: T.rock(n, s, P.OBSIDIAN, cracks=1, veins=4, facets=2)),
    ("crystal_focus", lambda n, s: T.gem_block(n, s, P.CRYSTAL)),
    ("gold_inlay", lambda n, s: B.forged_metal(n, s, P.GOLD)),
    ("iron_rivets", lambda n, s: B.steel_panel(n, s, P.METAL_IRON, rivets=True)),
    ("padded_liner", lambda n, s: E.cloth_armor(n, s, P.PADDED_CLOTH)),
    ("tool_hardened_steel", lambda n, s: B.polished_metal(n, s, P.STEEL_METAL)),
    ("weapon_obsidian_edge", lambda n, s: T.rock(n, s, P.OBSIDIAN, cracks=2, facets=3, veins=2)),
]
for name, fn in EQUIPMENT:
    add("EQUIPMENT", name, 64, 2, fn)
