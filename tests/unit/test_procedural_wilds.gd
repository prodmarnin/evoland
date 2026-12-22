extends RefCounted
# Тесты ProceduralWilds: детерминизм, непрерывность, диапазоны высот и биомов.

func test_deterministic_and_seeded(t) -> bool:
	var a: float = ProceduralWilds.height_at(2026, 100.0, 200.0)
	var b: float = ProceduralWilds.height_at(2026, 100.0, 200.0)
	t.almost_eq(a, b, 0.000001, "высота детерминирована")
	var other: float = ProceduralWilds.height_at(2027, 100.0, 200.0)
	t.check(absf(a - other) > 0.0001, "другой seed даёт другой мир")
	t.eq(ProceduralWilds.biome_at(2026, 100.0, 200.0),
		ProceduralWilds.biome_at(2026, 100.0, 200.0), "биом детерминирован")
	return true


func test_height_continuous_and_bounded(t) -> bool:
	var max_jump: float = 0.0
	var previous: float = ProceduralWilds.height_at(2026, 0.0, 0.0)
	for i in range(1, 120):
		var h: float = ProceduralWilds.height_at(2026, float(i) * 0.5, 33.0)
		t.check(is_finite(h), "высота конечна (%d)" % i)
		t.check(h >= ProceduralWilds.HEIGHT_MIN and h <= ProceduralWilds.HEIGHT_MAX, "высота в диапазоне")
		max_jump = maxf(max_jump, absf(h - previous))
		previous = h
	t.check(max_jump < 4.0, "рельеф без разрывов (макс шаг %.2f на 0.5)" % max_jump)
	return true


func test_biomes_valid(t) -> bool:
	var seen: Dictionary = {}
	for i in range(300):
		var wx: float = float(i) * 37.0 - 5000.0
		var wz: float = float(i) * 61.0 - 4000.0
		var biome: int = ProceduralWilds.biome_at(2026, wx, wz)
		t.check(biome >= 0 and biome < MacroWorld.BIOMES.size(), "биом в диапазоне")
		seen[biome] = true
	t.gt(seen.size(), 2, "встречается несколько биомов (%d)" % seen.size())
	return true
