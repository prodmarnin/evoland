class_name GraphicsProfiles
extends RefCounted
# Профили качества EVOLAND: Low / Medium / High / Ultra.
# Профиль задаётся аргументом --graphics=low|medium|high|ultra или
# переменной окружения EVOLAND_GRAPHICS; по умолчанию — Ultra.

enum Level { LOW = 0, MEDIUM = 1, HIGH = 2, ULTRA = 3 }

const NAMES: Array[String] = ["low", "medium", "high", "ultra"]
const PARTICLE_SCALE: Array[float] = [0.40, 0.70, 1.00, 1.30]


static func resolve(profile_name: String = "") -> int:
	var raw: String = profile_name
	if raw == "":
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--graphics="):
				raw = arg.substr(11)
				break
	if raw == "":
		raw = OS.get_environment("EVOLAND_GRAPHICS")
	var key: String = raw.strip_edges().to_lower()
	var idx: int = NAMES.find(key)
	return idx if idx >= 0 else Level.ULTRA


static func profile_name(level: int) -> String:
	return NAMES[clampi(level, 0, NAMES.size() - 1)]


static func particle_scale(level: int) -> float:
	return PARTICLE_SCALE[clampi(level, 0, PARTICLE_SCALE.size() - 1)]


static func apply(env: Environment, sun: DirectionalLight3D, level: int) -> void:
	if env == null:
		return
	var clamped: int = clampi(level, 0, NAMES.size() - 1)
	# SSAO: Medium и выше.
	env.ssao_enabled = clamped >= Level.MEDIUM
	# SSIL и SSR: High и выше.
	env.ssil_enabled = clamped >= Level.HIGH
	env.ssr_enabled = clamped >= Level.HIGH
	if env.ssr_enabled:
		env.ssr_max_steps = 32 if clamped >= Level.ULTRA else 20
	# SDFGI и объёмный туман: только Ultra/High.
	env.sdfgi_enabled = clamped >= Level.ULTRA
	env.volumetric_fog_enabled = clamped >= Level.HIGH
	if env.volumetric_fog_enabled:
		env.volumetric_fog_length = 64.0 if clamped >= Level.ULTRA else 44.0
	# Glow нужен на всех профилях, но слабее на Low.
	env.glow_enabled = true
	env.glow_intensity = 0.16 if clamped == Level.LOW else 0.22
	if sun != null:
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS \
			if clamped >= Level.HIGH else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 260.0 if clamped == Level.LOW else 420.0
