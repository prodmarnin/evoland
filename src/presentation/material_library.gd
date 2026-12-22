class_name MaterialLibrary
extends RefCounted
# Загрузка текстур библиотеки EVOLAND_TEXTURES и создание материалов
# для стилизованного живого мира (terrain, поселения, существа, декор).

const TEX_ROOT: String = "res://assets/textures/EVOLAND_TEXTURES/"
# Кэш материалов: один материал на набор параметров (переиспользование памяти).
static var _material_cache: Dictionary = {}
static var _season_materials: Array = []
static var _season_state: Dictionary = {"season": 1.0, "snowfall": 0.0}
# Палитра Evoland из официального style prompt (HEX → Color).
const PALETTE := {
	&"forest": Color("#315B35"), &"grass": Color("#669447"), &"moss": Color("#A3B96C"),
	&"earth": Color("#594A3B"), &"stone": Color("#777D80"), &"ice": Color("#B9D7E8"),
	&"water": Color("#267C9D"), &"sunset": Color("#E5A45C"), &"sand": Color("#D8C6A0"),
	&"autumn": Color("#9B5539"), &"night": Color("#344D70"), &"cloud": Color("#E9E1CE"),
}


static func load_texture(rel_path: String) -> Texture2D:
	var full_path: String = rel_path if rel_path.begins_with("res://") else TEX_ROOT + rel_path
	if not ResourceLoader.exists(full_path):
		return null
	var resource: Resource = load(full_path)
	if resource is Texture2D:
		return resource as Texture2D
	return null


static func make_material(rel_path: String, fallback_color: Color,
		roughness: float = 0.9, alpha_scissor: bool = false, transparent: bool = false,
		double_sided: bool = true, linear_filter: bool = true,
		use_vertex_color: bool = false) -> StandardMaterial3D:
	var key: String = "std|%s|%s|%s|%s|%s|%s|%s|%s" % [rel_path, fallback_color.to_html(),
		roughness, alpha_scissor, transparent, double_sided, linear_filter, use_vertex_color]
	if _material_cache.has(key):
		var cached: Variant = _material_cache[key]
		if cached is StandardMaterial3D:
			return cached as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	var tex: Texture2D = load_texture(rel_path)
	if tex != null:
		mat.albedo_texture = tex
		mat.albedo_color = Color(1.0, 1.0, 1.0)
	else:
		mat.albedo_color = fallback_color
	mat.roughness = roughness
	mat.metallic = 0.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if linear_filter \
		else BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif alpha_scissor:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED if double_sided else BaseMaterial3D.CULL_BACK
	mat.vertex_color_use_as_albedo = use_vertex_color
	_material_cache[key] = mat
	return mat


static func make_shader_material(shader_path: String, rel_path: String, fallback_color: Color,
		params: Dictionary = {}, texture_param: String = "albedo_tex") -> ShaderMaterial:
	var params_key: String = ""
	var keys: Array = params.keys()
	keys.sort()
	for key in keys:
		params_key += "%s=%s;" % [str(key), str(params[key])]
	var cache_key: String = "shd|%s|%s|%s|%s|%s" % [
		shader_path, rel_path, fallback_color.to_html(), texture_param, params_key]
	if _material_cache.has(cache_key):
		var cached: Variant = _material_cache[cache_key]
		if cached is ShaderMaterial:
			return cached as ShaderMaterial
	var mat := ShaderMaterial.new()
	var shader: Shader = load(shader_path) as Shader
	if shader != null:
		mat.shader = shader
	var tex: Texture2D = load_texture(rel_path)
	if tex != null:
		mat.set_shader_parameter(texture_param, tex)
	mat.set_shader_parameter("tint", fallback_color)
	for key in params.keys():
		mat.set_shader_parameter(str(key), params[key])
	if shader_path.ends_with("terrain.gdshader") or shader_path.ends_with("foliage.gdshader"):
		mat.set_shader_parameter("season", float(_season_state["season"]))
		mat.set_shader_parameter("snowfall", float(_season_state["snowfall"]))
		_season_materials.append(weakref(mat))
	_material_cache[cache_key] = mat
	return mat


static func apply_season(season: int, snowfall: float = 0.0) -> void:
	_season_state["season"] = float(clampi(season, 0, 3))
	_season_state["snowfall"] = clampf(snowfall, 0.0, 1.0)
	var alive: Array = []
	for ref in _season_materials:
		var mat: Variant = ref.get_ref() if ref is WeakRef else null
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
			(mat as ShaderMaterial).set_shader_parameter("season", float(_season_state["season"]))
			(mat as ShaderMaterial).set_shader_parameter("snowfall", float(_season_state["snowfall"]))
			alive.append(ref)
	_season_materials = alive


static func clear_caches() -> void:
	_material_cache.clear()
	_season_materials.clear()
