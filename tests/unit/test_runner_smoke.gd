extends RefCounted
# Проверка самого TestContext: успешные проверки считаются, провалы фиксируются.

func test_context_counts_passes_and_failures(t) -> bool:
	var ok := TestContext.new()
	ok.eq(2 + 2, 4, "eq")
	ok.ne(1, 2, "ne")
	ok.almost_eq(1.0005, 1.0, 0.001, "almost_eq")
	ok.gt(3, 2, "gt")
	t.eq(ok.failed, 0, "успешный контекст не имеет ошибок")
	t.eq(ok.passed, 4, "посчитаны все успешные проверки")

	var bad := TestContext.new()
	bad.eq(1, 2, "намеренная ошибка eq")
	bad.fail("намеренный fail")
	t.eq(bad.failed, 2, "ошибки посчитаны")
	t.gt(bad.failures.size(), 0, "сообщения об ошибках сохранены")
	return true

func test_check_returns_bool(t) -> bool:
	var ctx := TestContext.new()
	t.eq(ctx.check(true, "истина"), true, "check(true) возвращает true")
	t.eq(ctx.check(false, "ложь"), false, "check(false) возвращает false")
	t.eq(ctx.failed, 1, "ложная проверка увеличивает failed")
	return true
