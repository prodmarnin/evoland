class_name MaterialLibrary
extends RefCounted
# Загрузка текстур библиотеки EVOLAND_TEXTURES и создание материалов
# для стилизованного живого мира (terrain, поселения, существа, декор).

const TEX_ROOT: String = "res://assets/textures/EVOLAND_TEXTURES/"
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
	return mat


static func make_shader_material(shader_path: String, rel_path: String, fallback_color: Color,
		params: Dictionary = {}, texture_param: String = "albedo_tex") -> ShaderMaterial:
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
	return mat
