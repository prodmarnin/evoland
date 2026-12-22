class_name ProceduralWilds
extends RefCounted
# Бесконечные внешние земли за границей симулируемого ядра мира.
# Чистые детерминированные функции высоты и биома от seed и мировых координат:
# никаких узлов и состояния, удобно тестировать headless.

const HEIGHT_MIN: float = -14.0
const HEIGHT_MAX: float = 46.0


static func hash_int(world_seed: int, x: int, z: int, salt: int = 0) -> int:
	var h: int = (world_seed ^ (salt * 374761393)) & 0x7FFFFFFF
	h = (h * 668265263 + (x & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 1274126177 + (z & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return h ^ (h >> 16)


static func hash01(world_seed: int, x: int, z: int, salt: int = 0) -> float:
	return float(hash_int(world_seed, x, z, salt) % 100000) / 100000.0


static func value_noise(world_seed: int, x: float, z: float, salt: int = 0) -> float:
	var x0: int = floori(x)
	var z0: int = floori(z)
	var tx: float = x - float(x0)
	var tz: float = z - float(z0)
	tx = tx * tx * (3.0 - 2.0 * tx)
	tz = tz * tz * (3.0 - 2.0 * tz)
	var a: float = hash01(world_seed, x0, z0, salt)
	var b: float = hash01(world_seed, x0 + 1, z0, salt)
	var c: float = hash01(world_seed, x0, z0 + 1, salt)
	var d: float = hash01(world_seed, x0 + 1, z0 + 1, salt)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


static func fbm(world_seed: int, x: float, z: float, octaves: int = 4, salt: int = 0) -> float:
	var total: float = 0.0
	var amplitude: float = 0.5
	var norm: float = 0.0
	var px: float = x
	var pz: float = z
	for i in range(octaves):
		total += value_noise(world_seed, px, pz, salt + i * 17) * amplitude
		norm += amplitude
		px *= 2.03
		pz *= 2.03
		amplitude *= 0.5
	return total / maxf(norm, 0.0001)


static func height_at(world_seed: int, wx: float, wz: float) -> float:
	var continent: float = fbm(world_seed, wx * 0.0032, wz * 0.0032, 4, 1)
	var detail: float = fbm(world_seed, wx * 0.021, wz * 0.021, 3, 2)
	var ridge: float = 1.0 - absf(fbm(world_seed, wx * 0.0065, wz * 0.0065, 3, 3) * 2.0 - 1.0)
	var h: float = (continent - 0.42) * 58.0 + detail * 5.0 + maxf(0.0, ridge - 0.55) * 28.0
	return clampf(h, HEIGHT_MIN, HEIGHT_MAX)


static func biome_at(world_seed: int, wx: float, wz: float) -> int:
	var h: float = height_at(world_seed, wx, wz)
	if h < 0.0:
		return MacroWorld.OCEAN
	if h < 1.2:
		return MacroWorld.BEACH
	var temperature: float = fbm(world_seed, wx * 0.0021 + 311.0, wz * 0.0021 - 157.0, 3, 4)
	var moisture: float = fbm(world_seed, wx * 0.0027 - 91.0, wz * 0.0027 + 233.0, 3, 5)
	if h > 28.0 or (h > 22.0 and temperature < 0.38):
		return MacroWorld.MOUNTAINS
	if temperature < 0.30:
		return MacroWorld.TUNDRA
	if moisture < 0.34:
		return MacroWorld.DESERT
	if moisture > 0.56:
		return MacroWorld.FOREST
	return MacroWorld.PLAINS
