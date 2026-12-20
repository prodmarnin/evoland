class_name ChunkGenerator
extends RefCounted
# Детерминированная генерация воксельных колонок 16×height×16 из MacroWorld.
# Padded-версия 18×height×18 включает 1 блок соседей для корректного face-culling
# на границах чанков без зависимости от загруженных соседей.

const CHUNK_SIZE: int = 16
const PADDED_SIZE: int = 18
const TREE_REACH: int = 2
const ORE_SALT: int = 7919
const TREE_SALT: int = 104729
const BEDROCK_SALT: int = 31

var macro: MacroWorld
var registry: BlockRegistry

var _air: int = 0
var _stone: int = 0
var _dirt: int = 0
var _grass: int = 0
var _sand: int = 0
var _water: int = 0
var _wood: int = 0
var _leaves: int = 0
var _coal_ore: int = 0
var _iron_ore: int = 0
var _clay: int = 0
var _snow: int = 0
var _bedrock: int = 0


func _init(p_macro: MacroWorld, p_registry: BlockRegistry) -> void:
	macro = p_macro
	registry = p_registry
	_air = registry.get_id(&"air")
	_stone = registry.get_id(&"stone")
	_dirt = registry.get_id(&"dirt")
	_grass = registry.get_id(&"grass")
	_sand = registry.get_id(&"sand")
	_water = registry.get_id(&"water")
	_wood = registry.get_id(&"wood")
	_leaves = registry.get_id(&"leaves")
	_coal_ore = registry.get_id(&"coal_ore")
	_iron_ore = registry.get_id(&"iron_ore")
	_clay = registry.get_id(&"clay")
	_snow = registry.get_id(&"snow")
	_bedrock = registry.get_id(&"bedrock")


static func padded_index(lx_pad: int, y: int, lz_pad: int) -> int:
	return (y * PADDED_SIZE + lz_pad) * PADDED_SIZE + lx_pad


func _hash3(x: int, y: int, z: int, salt: int) -> int:
	var h: int = int(macro.seed) & 0x7FFFFFFF
	h = (h * 31 + salt) & 0x7FFFFFFF
	h = (h * 131 + (x & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (y & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (z & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return h ^ (h >> 16)


func _profile(wx: int, wz: int) -> Dictionary:
	var cell: Vector2i = macro.cell_of(wx, wz)
	if cell.x < 0:
		return {"valid": false, "solid_top": -1, "water_top": -1}
	var idx: int = macro.cell_index(cell)
	var h: int = macro.elevation[idx]
	var biome: int = macro.biome_id[idx]
	var river_flag: bool = macro.river[idx] != 0
	var mask: int = macro.resource_mask[idx]
	if h < macro.sea_level:
		return {
			"valid": true, "solid_top": h, "water_top": macro.sea_level,
			"surface": _sand, "subsurface": _sand, "biome": biome, "river": false, "mask": mask,
		}
	if river_flag and h > macro.sea_level + 1:
		return {
			"valid": true, "solid_top": h - 1, "water_top": h,
			"surface": _sand, "subsurface": _dirt, "biome": biome, "river": true, "mask": mask,
		}
	var surface: int = _grass
	var subsurface: int = _dirt
	match biome:
		MacroWorld.BEACH, MacroWorld.DESERT:
			surface = _sand
			subsurface = _sand
		MacroWorld.TUNDRA:
			surface = _snow
			subsurface = _dirt
		MacroWorld.MOUNTAINS:
			surface = _snow if h >= 86 else _stone
			subsurface = _stone
		_:
			surface = _grass
			subsurface = _dirt
	return {
		"valid": true, "solid_top": h, "water_top": -1,
		"surface": surface, "subsurface": subsurface, "biome": biome, "river": false, "mask": mask,
	}


func _terrain_block_for_y(wx: int, y: int, wz: int, profile: Dictionary) -> int:
	if y < 0 or y >= macro.height:
		return _air
	if y == 0:
		return _bedrock
	if not profile.get("valid", false):
		return _air
	var solid_top: int = profile["solid_top"]
	if y > solid_top:
		var water_top: int = profile["water_top"]
		if water_top >= 0 and y <= water_top:
			return _water
		return _air
	if y == solid_top:
		return profile["surface"]
	if y >= solid_top - 3:
		var mask: int = profile["mask"]
		if (mask & MacroWorld.RES_CLAY) != 0 and _hash3(wx, y, wz, ORE_SALT) % 1000 < 25:
			return _clay
		return profile["subsurface"]
	var hv: int = _hash3(wx, y, wz, ORE_SALT)
	var resource: int = profile["mask"]
	if (resource & MacroWorld.RES_COAL) != 0 and hv % 1000 < 16:
		return _coal_ore
	if (resource & MacroWorld.RES_IRON) != 0 and ((hv / 17) % 1000) < 12:
		return _iron_ore
	return _stone


func _tree_origin_info(tx: int, tz: int) -> Dictionary:
	if tx < 0 or tz < 0 or tx >= macro.size_x or tz >= macro.size_z:
		return {}
	var cell: Vector2i = macro.cell_of(tx, tz)
	var idx: int = macro.cell_index(cell)
	var biome: int = macro.biome_id[idx]
	if biome != MacroWorld.FOREST and biome != MacroWorld.PLAINS:
		return {}
	if macro.river[idx] != 0:
		return {}
	var h: int = macro.elevation[idx]
	if h <= macro.sea_level + 1:
		return {}
	var hv: int = _hash3(tx, 0, tz, TREE_SALT)
	var chance: int = 55 if biome == MacroWorld.FOREST else 8
	if hv % 1000 >= chance:
		return {}
	var trunk_h: int = 4 + ((hv / 1000) % 3)
	var top: int = h + trunk_h
	if top + TREE_REACH >= macro.height:
		return {}
	return {"x": tx, "z": tz, "base_y": h, "trunk_h": trunk_h, "top": top}


func _block_from_tree_at(info: Dictionary, wx: int, y: int, wz: int) -> int:
	if info.is_empty():
		return _air
	var dx: int = wx - int(info["x"])
	var dz: int = wz - int(info["z"])
	var base_y: int = info["base_y"]
	var top: int = info["top"]
	if dx == 0 and dz == 0 and y >= base_y + 1 and y <= base_y + int(info["trunk_h"]):
		return _wood
	if absi(dx) > TREE_REACH or absi(dz) > TREE_REACH:
		return _air
	var maxd: int = maxi(absi(dx), absi(dz))
	var sumd: int = absi(dx) + absi(dz)
	if (y == top - 1 or y == top) and maxd <= 2 and sumd <= 3:
		return _leaves
	if y == top + 1 and maxd <= 1:
		return _leaves
	if y == top + 2 and dx == 0 and dz == 0:
		return _leaves
	return _air


func _set_padded(padded: PackedByteArray, cx: int, cz: int, wx: int, y: int, wz: int,
		block_id: int, only_if_air: bool) -> void:
	var lx_pad: int = wx - (cx * CHUNK_SIZE - 1)
	var lz_pad: int = wz - (cz * CHUNK_SIZE - 1)
	if lx_pad < 0 or lx_pad >= PADDED_SIZE or lz_pad < 0 or lz_pad >= PADDED_SIZE:
		return
	if y < 0 or y >= macro.height:
		return
	var idx: int = padded_index(lx_pad, y, lz_pad)
	if only_if_air and int(padded[idx]) != _air:
		return
	padded[idx] = block_id & 0xFF


func generate_padded(cx: int, cz: int) -> PackedByteArray:
	var height: int = macro.height
	var padded := PackedByteArray()
	padded.resize(PADDED_SIZE * PADDED_SIZE * height)
	padded.fill(_air)
	var x0: int = cx * CHUNK_SIZE - 1
	var z0: int = cz * CHUNK_SIZE - 1
	for lz_pad in range(PADDED_SIZE):
		for lx_pad in range(PADDED_SIZE):
			var wx: int = x0 + lx_pad
			var wz: int = z0 + lz_pad
			var profile := _profile(wx, wz)
			if not profile.get("valid", false):
				continue
			for y in range(height):
				var block_id: int = _terrain_block_for_y(wx, y, wz, profile)
				if block_id != _air:
					padded[padded_index(lx_pad, y, lz_pad)] = block_id & 0xFF

	# Деревья: сканируем с запасом TREE_REACH вокруг padded-области.
	for tz in range(cz * CHUNK_SIZE - 1 - TREE_REACH, cz * CHUNK_SIZE + CHUNK_SIZE + TREE_REACH + 1):
		for tx in range(cx * CHUNK_SIZE - 1 - TREE_REACH, cx * CHUNK_SIZE + CHUNK_SIZE + TREE_REACH + 1):
			var info := _tree_origin_info(tx, tz)
			if info.is_empty():
				continue
			var base_y: int = info["base_y"]
			var trunk_h: int = info["trunk_h"]
			var top: int = info["top"]
			for ty in range(base_y + 1, base_y + trunk_h + 1):
				_set_padded(padded, cx, cz, tx, ty, tz, _wood, false)
			for dy in range(-1, 3):
				for dz in range(-TREE_REACH, TREE_REACH + 1):
					for dx in range(-TREE_REACH, TREE_REACH + 1):
						var wy: int = top + dy
						if _block_from_tree_at(info, tx + dx, wy, tz + dz) != _leaves:
							continue
						_set_padded(padded, cx, cz, tx + dx, wy, tz + dz, _leaves, true)
	return padded


func extract_center(padded: PackedByteArray) -> PackedByteArray:
	var height: int = macro.height
	var out := PackedByteArray()
	out.resize(CHUNK_SIZE * CHUNK_SIZE * height)
	for y in range(height):
		for lz in range(CHUNK_SIZE):
			for lx in range(CHUNK_SIZE):
				out[ChunkColumn.index(lx, y, lz)] = padded[padded_index(lx + 1, y, lz + 1)]
	return out


func generate_column(cx: int, cz: int) -> PackedByteArray:
	return extract_center(generate_padded(cx, cz))


func apply_deltas_to_padded(padded: PackedByteArray, cx: int, cz: int, deltas: Dictionary) -> PackedByteArray:
	var result: PackedByteArray = padded.duplicate()
	var base_x: int = cx * CHUNK_SIZE - 1
	var base_z: int = cz * CHUNK_SIZE - 1
	for raw_pos in deltas.keys():
		var pos: Vector3i = raw_pos
		var y: int = pos.y
		if y < 0 or y >= macro.height:
			continue
		var lx_pad: int = pos.x - base_x
		var lz_pad: int = pos.z - base_z
		if lx_pad < 0 or lx_pad >= PADDED_SIZE or lz_pad < 0 or lz_pad >= PADDED_SIZE:
			continue
		result[padded_index(lx_pad, y, lz_pad)] = int(deltas[raw_pos]) & 0xFF
	return result


func block_at_world(wx: int, y: int, wz: int) -> int:
	var height: int = macro.height
	if y < 0 or y >= height:
		return _air
	if y == 0:
		return _bedrock
	if wx < 0 or wz < 0 or wx >= macro.size_x or wz >= macro.size_z:
		return _air
	var profile := _profile(wx, wz)
	var base_block: int = _terrain_block_for_y(wx, y, wz, profile)
	if base_block != _air:
		return base_block
	# Проверка деревьев: только для блоков выше поверхности/воды.
	for tz in range(wz - TREE_REACH, wz + TREE_REACH + 1):
		for tx in range(wx - TREE_REACH, wx + TREE_REACH + 1):
			var info := _tree_origin_info(tx, tz)
			if info.is_empty():
				continue
			var tree_block: int = _block_from_tree_at(info, wx, y, wz)
			if tree_block != _air:
				return tree_block
	return _air
