extends RefCounted
# Тесты GraphicsProfiles: имена, масштаб частиц и переключение функций окружения.

func test_resolve_names_and_fallback(t) -> bool:
	t.eq(GraphicsProfiles.resolve("low"), GraphicsProfiles.Level.LOW, "low распознан")
	t.eq(GraphicsProfiles.resolve("MEDIUM"), GraphicsProfiles.Level.MEDIUM, "medium регистронезависим")
	t.eq(GraphicsProfiles.resolve("high"), GraphicsProfiles.Level.HIGH, "high распознан")
	t.eq(GraphicsProfiles.resolve("ultra"), GraphicsProfiles.Level.ULTRA, "ultra распознан")
	t.eq(GraphicsProfiles.resolve("unknown"), GraphicsProfiles.Level.ULTRA, "неизвестный — Ultra")
	t.eq(GraphicsProfiles.profile_name(GraphicsProfiles.Level.HIGH), "high", "имя профиля")
	t.check(GraphicsProfiles.particle_scale(GraphicsProfiles.Level.ULTRA)
		> GraphicsProfiles.particle_scale(GraphicsProfiles.Level.LOW), "частицы растут с профилем")
	return true


func test_apply_toggles_features(t) -> bool:
	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	GraphicsProfiles.apply(env, sun, GraphicsProfiles.Level.LOW)
	t.eq(env.ssao_enabled, false, "Low: SSAO выключен")
	t.eq(env.sdfgi_enabled, false, "Low: SDFGI выключен")
	t.eq(env.volumetric_fog_enabled, false, "Low: объёмный туман выключен")
	t.eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "Low: 2 каскада")
	GraphicsProfiles.apply(env, sun, GraphicsProfiles.Level.MEDIUM)
	t.eq(env.ssao_enabled, true, "Medium: SSAO включён")
	t.eq(env.ssr_enabled, false, "Medium: SSR выключен")
	GraphicsProfiles.apply(env, sun, GraphicsProfiles.Level.HIGH)
	t.eq(env.ssr_enabled, true, "High: SSR включён")
	t.eq(env.ssil_enabled, true, "High: SSIL включён")
	t.eq(env.sdfgi_enabled, false, "High: SDFGI выключен")
	GraphicsProfiles.apply(env, sun, GraphicsProfiles.Level.ULTRA)
	t.eq(env.sdfgi_enabled, true, "Ultra: SDFGI включён")
	t.eq(env.volumetric_fog_enabled, true, "Ultra: объёмный туман включён")
	t.eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "Ultra: 4 каскада")
	sun.free()
	return true
