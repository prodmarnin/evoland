extends RefCounted
# Тесты детерминированного SplitMix64 RNG.

func test_known_vectors_seed_zero(t) -> bool:
	var rng := EvolRng.new(0)
	t.eq(EvolRng.u64_to_hex(rng.next_u64()), "e220a8397b1dcdaf", "SplitMix64(0) #1")
	t.eq(EvolRng.u64_to_hex(rng.next_u64()), "6e789e6aa1b965f4", "SplitMix64(0) #2")
	t.eq(EvolRng.u64_to_hex(rng.next_u64()), "06c45d188009454f", "SplitMix64(0) #3")
	return true

func test_same_seed_same_sequence(t) -> bool:
	var a := EvolRng.new(12345)
	var b := EvolRng.new(12345)
	for i in 10:
		t.eq(a.next_u64(), b.next_u64(), "совпадение #%d" % i)
	return true

func test_different_seed_differs(t) -> bool:
	var a := EvolRng.new(1)
	var b := EvolRng.new(2)
	t.ne(a.next_u64(), b.next_u64(), "разные seed дают разные значения")
	return true

func test_state_save_restore(t) -> bool:
	var a := EvolRng.new(777)
	a.next_u64()
	a.next_u64()
	var saved := a.get_state()
	var expected_next := a.next_u64()
	var b := EvolRng.new(0)
	b.set_state(saved)
	t.eq(b.next_u64(), expected_next, "продолжение после restore")
	return true

func test_fork_deterministic_and_independent(t) -> bool:
	var root := EvolRng.new(42)
	var f1 := root.fork(["world", "chunk", 1])
	var f2 := EvolRng.new(42).fork(["world", "chunk", 1])
	var f3 := root.fork(["world", "chunk", 2])
	t.eq(f1.next_u64(), f2.next_u64(), "одинаковые части дают одинаковый поток")
	t.ne(f1.next_u64(), f3.next_u64(), "разные части дают разные потоки")
	return true

func test_seed_from_parts(t) -> bool:
	var a := EvolRng.seed_from_parts(["a", 1])
	var b := EvolRng.seed_from_parts(["a", 1])
	var c := EvolRng.seed_from_parts(["a", 2])
	t.eq(a, b, "seed_from_parts детерминирован")
	t.ne(a, c, "seed_from_parts различает части")
	return true

func test_next_float_range(t) -> bool:
	var rng := EvolRng.new(99)
	for i in 200:
		var v := rng.next_float()
		if v < 0.0 or v >= 1.0:
			t.fail("next_float вне [0,1): %s" % str(v))
			return false
	t.eq(true, true, "next_float в [0,1)")
	return true

func test_range_int_inclusive_bounds(t) -> bool:
	var rng := EvolRng.new(2026)
	var seen := {}
	for i in 300:
		var v := rng.range_int(1, 6)
		if v < 1 or v > 6:
			t.fail("range_int вне [1,6]: %s" % str(v))
			return false
		seen[v] = true
	t.gt(seen.size(), 1, "range_int выдаёт разные значения")
	var same_a := EvolRng.new(5).range_int(10, 20)
	var same_b := EvolRng.new(5).range_int(10, 20)
	t.eq(same_a, same_b, "range_int детерминирован")
	return true

func test_range_int_invalid_args(t) -> bool:
	var rng := EvolRng.new(1)
	t.eq(rng.range_int(5, 5), 5, "диапазон из одного числа")
	t.eq(rng.range_int(7, 3), 7, "обратный диапазон безопасно возвращает from")
	return true
