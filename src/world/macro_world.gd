class_name MacroWorld
extends RefCounted
# Макро-модель мира EVOLAND: сетка 16×16 блоков (64×64 клеток для мира 1024×1024).
# Хранит высоту поверхности, температуру, влажность, биом, реки и маску ресурсов.
# Генерация полностью детерминирована (seed + версия генератора).

const GENERATOR_VERSION: int = 1
const CELL_SIZE: int = 16
const DEFAULT_SIZE_X: int = 1024
const DEFAULT_SIZE_Z: int = 1024
const DEFAULT_HEIGHT: int = 128
const SEA_LEVEL: int = 46

const OCEAN: int = 0
const BEACH: int = 1
const PLAINS: int = 2
const FOREST: int = 3
const DESERT: int = 4
const TUNDRA: int = 5
const MOUNTAINS: int = 6
const BIOMES: Array[StringName] = [&"ocean", &"beach", &"plains", &"forest", &"desert", &"tundra", &"mountains"]

const RES_COAL: int = 1
const RES_IRON: int = 2
const RES_CLAY: int = 4
const RIVER_FLOW_THRESHOLD: int = 16

var seed: int = 1
var size_x: int = DEFAULT_SIZE_X
var size_z: int = DEFAULT_SIZE_Z
var height: int = DEFAULT_HEIGHT
var sea_level: int = SEA_LEVEL
var cell_size: int = CELL_SIZE
var grid_width: int = 64
var grid_height: int = 64
var generator_version: int = GENERATOR_VERSION

var elevation: PackedInt32Array = PackedInt32Array()
var temperature: PackedFloat32Array = PackedFloat32Array()
var moisture: PackedFloat32Array = PackedFloat32Array()
var biome_id: PackedInt32Array = PackedInt32Array()
var river: PackedByteArray = PackedByteArray()
var resource_mask: PackedInt32Array = PackedInt32Array()


func _init(world_seed: int = 1, p_size_x: int = DEFAULT_SIZE_X, p_size_z: int = DEFAULT_SIZE_Z,
		p_height: int = DEFAULT_HEIGHT, p_sea_level: int = SEA_LEVEL, p_cell_size: int = CELL_SIZE) -> void:
	seed = world_seed
	size_x = p_size_x
	size_z = p_size_z
	height = p_height
	sea_level = p_sea_level
	cell_size = p_cell_size
	if size_x <= 0 or size_z <= 0 or size_x % cell_size != 0 or size_z % cell_size != 0:
		push_error("MacroWorld: размеры мира должны быть положительными и кратными cell_size")
		grid_width = 1
		grid_height = 1
	else:
		grid_width = size_x / cell_size
		grid_height = size_z / cell_size
	_generate()


func cell_count() -> int:
	return grid_width * grid_height


func _make_noise(stream: String, frequency: float, octaves: int,
		fractal: int = FastNoiseLite.FRACTAL_FBM,
		noise_kind: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = int(EvolRng.seed_from_parts([seed, stream]) & 0x7FFFFFFF)
	noise.noise_type = noise_kind
	noise.frequency = frequency
	noise.fractal_type = fractal
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.5
	noise.fractal_lacunarity = 2.0
	return noise


func _generate() -> void:
	var count := grid_width * grid_height
	elevation.resize(count)
	temperature.resize(count)
	moisture.resize(count)
	biome_id.resize(count)
	river.resize(count)
	resource_mask.resize(count)
	river.fill(0)
	resource_mask.fill(0)

	var n_cont := _make_noise("elev_cont", 0.0018, 5)
	var n_detail := _make_noise("elev_detail", 0.011, 3)
	var n_ridge := _make_noise("elev_ridge", 0.0035, 4, FastNoiseLite.FRACTAL_RIDGED)
	var n_temp := _make_noise("temperature", 0.0022, 3)
	var n_moist := _make_noise("moisture", 0.0026, 4)
	var n_coal := _make_noise("res_coal", 0.006, 3)
	var n_iron := _make_noise("res_iron", 0.005, 3)
	var n_clay := _make_noise("res_clay", 0.010, 2)

	var half_cell: float = float(cell_size) * 0.5
	for cz in range(grid_height):
		for cx in range(grid_width):
			var idx: int = cz * grid_width + cx
			var wx: float = float(cx * cell_size) + half_cell
			var wz: float = float(cz * cell_size) + half_cell

			var cont: float = n_cont.get_noise_2d(wx, wz)
			var detail: float = n_detail.get_noise_2d(wx, wz)
			var ridge: float = n_ridge.get_noise_2d(wx, wz)
			var mountain_mask: float = clampf((cont + 0.25) * 1.8, 0.0, 1.0)
			var v: float = 0.44 + cont * 0.34 + detail * 0.05 + maxf(0.0, ridge) * 0.28 * mountain_mask
			var hf: float = clampf(8.0 + v * float(height - 16), 4.0, float(height - 4))
			var h: int = int(roundf(hf))
			elevation[idx] = h

			var lat: float = absf((wz / float(maxi(size_z - 1, 1))) * 2.0 - 1.0)
			var temp_noise: float = n_temp.get_noise_2d(wx, wz)
			var temp: float = clampf(0.96 - lat * 0.80 - maxf(0.0, float(h - sea_level)) * 0.0075 + temp_noise * 0.10, 0.0, 1.0)
			var moist_noise: float = n_moist.get_noise_2d(wx, wz)
			var moist: float = clampf(0.50 + moist_noise * 0.38 + (0.10 if h <= sea_level + 3 else 0.0), 0.0, 1.0)
			temperature[idx] = temp
			moisture[idx] = moist

			var b: int = PLAINS
			if h < sea_level:
				b = OCEAN
			elif h <= sea_level + 2:
				b = BEACH
			elif h >= 86 or (h >= 78 and temp < 0.35):
				b = MOUNTAINS
			elif temp < 0.22:
				b = TUNDRA
			elif moist < 0.28:
				b = DESERT
			elif moist > 0.56 and temp > 0.38:
				b = FOREST
			biome_id[idx] = b

			var mask: int = 0
			if h >= sea_level:
				if h >= sea_level + 8 and b != BEACH and n_coal.get_noise_2d(wx, wz) > 0.08:
					mask |= RES_COAL
				if h >= sea_level + 14 and n_iron.get_noise_2d(wx, wz) > 0.14:
					mask |= RES_IRON
				if (h <= sea_level + 4 or b == DESERT) and n_clay.get_noise_2d(wx, wz) > 0.03:
					mask |= RES_CLAY
			resource_mask[idx] = mask

	_generate_rivers()


func _generate_rivers() -> void:
	var count := grid_width * grid_height
	var offsets: Array[Vector2i] = [
		Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
	]
	var downstream: PackedInt32Array = PackedInt32Array()
	downstream.resize(count)
	downstream.fill(-1)

	for cz in range(grid_height):
		for cx in range(grid_width):
			var idx: int = cz * grid_width + cx
			var h: int = elevation[idx]
			if h <= sea_level:
				continue
			var best_slope: float = 0.0
			var best_idx: int = -1
			for off in offsets:
				var nx: int = cx + off.x
				var nz: int = cz + off.y
				if nx < 0 or nz < 0 or nx >= grid_width or nz >= grid_height:
					continue
				var ni: int = nz * grid_width + nx
				var nh: int = elevation[ni]
				if nh >= h:
					continue
				var dist: float = 1.41421356 if (off.x != 0 and off.y != 0) else 1.0
				var slope: float = float(h - nh) / dist
				if slope > best_slope:
					best_slope = slope
					best_idx = ni
			downstream[idx] = best_idx

	var buckets: Array = []
	for y in range(height):
		buckets.append([])
	for idx in range(count):
		buckets[elevation[idx]].append(idx)

	var flow: PackedInt32Array = PackedInt32Array()
	flow.resize(count)
	flow.fill(1)
	for y in range(height - 1, -1, -1):
		for raw_idx in buckets[y]:
			var idx: int = int(raw_idx)
			var d: int = downstream[idx]
			if d != -1:
				flow[d] += flow[idx]

	for idx in range(count):
		if flow[idx] >= RIVER_FLOW_THRESHOLD and elevation[idx] > sea_level + 1:
			river[idx] = 1


func fingerprint() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(elevation.to_byte_array())
	ctx.update(temperature.to_byte_array())
	ctx.update(moisture.to_byte_array())
	ctx.update(biome_id.to_byte_array())
	ctx.update(river)
	ctx.update(resource_mask.to_byte_array())
	return ctx.finish().hex_encode()


func serialize_meta() -> Dictionary:
	return {
		"seed": seed,
		"size_x": size_x,
		"size_z": size_z,
		"height": height,
		"sea_level": sea_level,
		"cell_size": cell_size,
		"grid_width": grid_width,
		"grid_height": grid_height,
		"generator_version": generator_version,
	}


func in_bounds_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_width and cell.y < grid_height


func cell_index(cell: Vector2i) -> int:
	return cell.y * grid_width + cell.x


func cell_of(x: int, z: int) -> Vector2i:
	if x < 0 or z < 0 or x >= size_x or z >= size_z:
		return Vector2i(-1, -1)
	return Vector2i(x / cell_size, z / cell_size)


func cell_center_world(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x * cell_size + cell_size / 2, cell.y * cell_size + cell_size / 2)


func height_at_cell(cell: Vector2i) -> int:
	if not in_bounds_cell(cell):
		return 0
	return elevation[cell_index(cell)]


func height_at_world(x: int, z: int) -> int:
	var cell := cell_of(x, z)
	if cell.x < 0:
		return 0
	return height_at_cell(cell)


func biome_at_cell(cell: Vector2i) -> StringName:
	if not in_bounds_cell(cell):
		return &""
	return BIOMES[biome_id[cell_index(cell)]]


func biome_at_world(x: int, z: int) -> StringName:
	var cell := cell_of(x, z)
	if cell.x < 0:
		return &""
	return biome_at_cell(cell)


func temperature_at_cell(cell: Vector2i) -> float:
	if not in_bounds_cell(cell):
		return 0.0
	return temperature[cell_index(cell)]


func moisture_at_cell(cell: Vector2i) -> float:
	if not in_bounds_cell(cell):
		return 0.0
	return moisture[cell_index(cell)]


func climate_at_cell(cell: Vector2i) -> Dictionary:
	if not in_bounds_cell(cell):
		return {}
	var idx := cell_index(cell)
	return {"temperature": temperature[idx], "moisture": moisture[idx]}


func is_river_at_cell(cell: Vector2i) -> bool:
	if not in_bounds_cell(cell):
		return false
	return river[cell_index(cell)] != 0


func resource_mask_at_cell(cell: Vector2i) -> int:
	if not in_bounds_cell(cell):
		return 0
	return resource_mask[cell_index(cell)]


func get_region(cell: Vector2i) -> Dictionary:
	if not in_bounds_cell(cell):
		return {}
	var idx := cell_index(cell)
	return {
		"cell": cell,
		"height": elevation[idx],
		"biome": BIOMES[biome_id[idx]],
		"temperature": temperature[idx],
		"moisture": moisture[idx],
		"river": river[idx] != 0,
		"resource_mask": resource_mask[idx],
	}


func find_spawn() -> Vector3i:
	var center_x: int = grid_width / 2
	var center_z: int = grid_height / 2
	var best := Vector2i(-1, -1)
	var best_dist: float = INF
	for cz in range(grid_height):
		for cx in range(grid_width):
			var idx: int = cz * grid_width + cx
			if elevation[idx] < sea_level + 1 or river[idx] != 0 or biome_id[idx] == OCEAN:
				continue
			var dx: float = float(cx - center_x)
			var dz: float = float(cz - center_z)
			var dist: float = dx * dx + dz * dz
			if dist < best_dist or (dist == best_dist and (cz < best.y or (cz == best.y and cx < best.x))):
				best_dist = dist
				best = Vector2i(cx, cz)
	if best.x < 0:
		best = Vector2i(center_x, center_z)
	var h: int = elevation[cell_index(best)]
	var world_x: int = best.x * cell_size + cell_size / 2
	var world_z: int = best.y * cell_size + cell_size / 2
	return Vector3i(world_x, h + 1, world_z)
