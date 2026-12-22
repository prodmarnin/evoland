class_name NatureLibrary
extends RefCounted
# Процедурная библиотека природы EVOLAND: деревья (дуб, берёза, клён, сосна,
# ель, ива, пальма, баобаб, сухое, молодое), камни, кристаллы, руды,
# кустарники, папоротники, грибы, цветы, камыши. Каждый вид — составной
# ArrayMesh из низкополигональных примитивов (цилиндры, сферы, призмы, боксы)
# с материалами на поверхностях; меши кэшируются и используются в MultiMesh.

const LEAF_SHADER: String = "res://assets/shaders/foliage.gdshader"
const TREE_SPECIES: Array[StringName] = [
	&"oak", &"birch", &"maple", &"pine", &"spruce", &"willow", &"palm", &"baobab",
	&"dead", &"young",
]
const ROCK_KINDS: Array[StringName] = [&"boulder", &"flat", &"cliff", &"crystal"]
const PROP_KINDS: Array[StringName] = [&"bush", &"fern", &"mushroom", &"flower_red",
	&"flower_yellow", &"flower_blue", &"flower_purple", &"reeds"]

static var _cache: Dictionary = {}


# --- Материалы -------------------------------------------------------------
static func _bark(tex: String, color: Color) -> StandardMaterial3D:
	return MaterialLibrary.make_material(tex, color, 0.94, false, false, false, true)


static func _leaves(tex: String, color: Color, wind: float = 0.10) -> ShaderMaterial:
	return MaterialLibrary.make_shader_material(LEAF_SHADER, tex, color,
		{"wind_strength": wind, "wind_speed": 1.2, "alpha_scissor": 0.45, "use_alpha": 1.0})


static func _stone(tex: String, color: Color, rough: float = 0.92) -> StandardMaterial3D:
	return MaterialLibrary.make_material(tex, color, rough, false, false, false, true)


static func _crystal_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = MaterialLibrary.load_texture("STONE/marble_01.png")
	mat.albedo_color = Color(0.55, 0.85, 1.0)
	mat.roughness = 0.15
	mat.metallic = 0.1
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.45, 0.65)
	mat.emission_energy_multiplier = 0.7
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


# --- Примитивы и сборка -----------------------------------------------------
static func _cyl(top_r: float, bottom_r: float, height: float, segments: int = 7) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh


static func _sph(radius: float, height: float, segments: int = 8, rings: int = 5) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = rings
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _prism(size: Vector3) -> PrismMesh:
	var mesh := PrismMesh.new()
	mesh.size = size
	return mesh


static func _add(st: SurfaceTool, mesh: PrimitiveMesh, pos: Vector3,
		rot_deg: Vector3 = Vector3.ZERO, scale: Vector3 = Vector3.ONE) -> void:
	var basis := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y),
		deg_to_rad(rot_deg.z))).scaled(scale)
	st.append_from(mesh, 0, Transform3D(basis, pos))


static func _layer() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _commit(layers: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var keys: Array = layers.keys()
	keys.sort()
	for key in keys:
		var entry: Array = layers[key]
		var st: SurfaceTool = entry[0]
		st.commit(mesh)
		var surface_index: int = mesh.get_surface_count() - 1
		mesh.surface_set_material(surface_index, entry[1])
	return mesh


static func _ensure_layer(layers: Dictionary, key: String, mat: Material) -> SurfaceTool:
	if layers.has(key):
		return layers[key][0]
	var st := _layer()
	layers[key] = [st, mat]
	return st


# --- Деревья ---------------------------------------------------------------
static func tree(species: StringName, variant: int = 0) -> Dictionary:
	var key: String = "tree|%s|%d" % [str(species), absi(variant) % 2]
	if _cache.has(key):
		return _cache[key]
	var data: Dictionary
	match species:
		&"birch":
			data = _build_birch(variant)
		&"maple":
			data = _build_maple(variant)
		&"pine":
			data = _build_pine(variant)
		&"spruce":
			data = _build_spruce(variant)
		&"willow":
			data = _build_willow(variant)
		&"palm":
			data = _build_palm(variant)
		&"baobab":
			data = _build_baobab(variant)
		&"dead":
			data = _build_dead(variant)
		&"young":
			data = _build_young(variant)
		_:
			data = _build_oak(variant)
	_cache[key] = data
	return data


static func _build_oak(variant: int) -> Dictionary:
	var name_key: String = "variant_%d" % (variant % 2)
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/oak_bark_01.png", Color(0.45, 0.31, 0.20))
	var leaf: ShaderMaterial = _leaves("VEGETATION/oak_leaves_01.png", Color(0.34, 0.56, 0.26))
	var leaf2: ShaderMaterial = _leaves("VEGETATION/oak_leaves_02.png", Color(0.28, 0.48, 0.22), 0.12)
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	_add(st, _cyl(0.28, 0.46, 3.2), Vector3(0.0, 1.6, 0.0))
	_add(st, _cyl(0.42, 0.68, 0.55), Vector3(0.0, 0.28, 0.0))
	var tilt: float = 14.0 if variant % 2 == 0 else -12.0
	_add(st, _cyl(0.10, 0.17, 1.7), Vector3(0.85, 2.7, 0.25), Vector3(0.0, 0.0, -tilt))
	_add(st, _cyl(0.09, 0.16, 1.6), Vector3(-0.80, 2.9, -0.20), Vector3(0.0, 0.0, tilt + 6.0))
	_add(st, _cyl(0.08, 0.14, 1.4), Vector3(0.10, 3.1, 0.80), Vector3(tilt * 0.7, 0.0, 0.0))
	var s1: SurfaceTool = _ensure_layer(layers, "leaves", leaf)
	var s2: SurfaceTool = _ensure_layer(layers, "leaves2", leaf2)
	var blobs: Array = [
		[Vector3(0.0, 4.6, 0.0), 1.9, 2.6],
		[Vector3(1.35, 4.2 + 0.1 * float(variant % 2), 0.35), 1.45, 2.0],
		[Vector3(-1.25, 4.35, -0.30), 1.5, 2.1],
		[Vector3(0.20, 4.10, 1.25), 1.35, 1.9],
		[Vector3(-0.15, 4.20, -1.20), 1.40, 1.95],
		[Vector3(0.45, 5.35, -0.25), 1.15, 1.6],
	]
	for i in range(blobs.size()):
		var b: Array = blobs[i]
		var target: SurfaceTool = s1 if i % 2 == 0 else s2
		_add(target, _sph(b[1], b[2], 8, 5), b[0], Vector3(0.0, float(i * 37 + variant * 53), 0.0),
			Vector3(1.05, 0.86, 1.05))
	return {"mesh": _commit(layers), "height": 6.3, "radius": 2.2, "species": &"oak", "name": name_key}


static func _build_birch(variant: int) -> Dictionary:
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/birch_bark_01.png", Color(0.88, 0.86, 0.80))
	var leaf: ShaderMaterial = _leaves("VEGETATION/birch_leaves_01.png", Color(0.48, 0.68, 0.30))
	var leaf2: ShaderMaterial = _leaves("VEGETATION/birch_leaves_02.png", Color(0.55, 0.74, 0.34))
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	_add(st, _cyl(0.14, 0.22, 4.6), Vector3(0.0, 2.3, 0.0), Vector3(0.0, 0.0, float(variant % 2) * 2.0 - 1.0))
	_add(st, _cyl(0.05, 0.09, 1.4), Vector3(0.45, 3.4, 0.10), Vector3(0.0, 0.0, -32.0))
	_add(st, _cyl(0.05, 0.09, 1.3), Vector3(-0.42, 3.8, -0.15), Vector3(0.0, 0.0, 30.0))
	var s1: SurfaceTool = _ensure_layer(layers, "leaves", leaf)
	var s2: SurfaceTool = _ensure_layer(layers, "leaves2", leaf2)
	var blobs: Array = [
		[Vector3(0.0, 5.15, 0.0), 1.05, 1.7],
		[Vector3(0.55, 4.55, 0.25), 0.85, 1.35],
		[Vector3(-0.55, 4.75, -0.20), 0.90, 1.40],
		[Vector3(0.15, 5.75, -0.10), 0.70, 1.15],
	]
	for i in range(blobs.size()):
		var b: Array = blobs[i]
		var target: SurfaceTool = s1 if i % 2 == 0 else s2
		_add(target, _sph(b[1], b[2], 7, 4),
			b[0] + Vector3(0.15 * float(variant % 2), 0.0, 0.0), Vector3(0.0, float(i * 61), 0.0),
			Vector3(1.0, 0.92, 1.0))
	return {"mesh": _commit(layers), "height": 6.8, "radius": 1.4, "species": &"birch"}


static func _build_maple(variant: int) -> Dictionary:
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/oak_bark_02.png", Color(0.42, 0.28, 0.18))
	var leaf: ShaderMaterial = _leaves("VEGETATION/oak_leaves_03.png", Color(0.82, 0.42, 0.22))
	var leaf2: ShaderMaterial = _leaves("VEGETATION/oak_leaves_04.png", Color(0.92, 0.55, 0.24), 0.12)
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	_add(st, _cyl(0.24, 0.38, 2.9), Vector3(0.0, 1.45, 0.0))
	_add(st, _cyl(0.10, 0.16, 1.5), Vector3(0.65, 2.6, 0.15), Vector3(0.0, 0.0, -28.0))
	_add(st, _cyl(0.10, 0.16, 1.4), Vector3(-0.62, 2.75, -0.10), Vector3(0.0, 0.0, 28.0))
	var s1: SurfaceTool = _ensure_layer(layers, "leaves", leaf)
	var s2: SurfaceTool = _ensure_layer(layers, "leaves2", leaf2)
	var blobs: Array = [
		[Vector3(0.0, 4.35, 0.0), 1.75, 2.3],
		[Vector3(1.15, 3.95, 0.30), 1.30, 1.8],
		[Vector3(-1.10, 4.05, -0.25), 1.35, 1.85],
		[Vector3(0.10, 3.85, 1.10), 1.20, 1.7],
		[Vector3(-0.15, 4.95, 0.15), 1.05, 1.5],
	]
	for i in range(blobs.size()):
		var b: Array = blobs[i]
		var target: SurfaceTool = s1 if i % 2 == 0 else s2
		_add(target, _sph(b[1], b[2], 8, 5),
			b[0] + Vector3(0.10 * float(variant % 2), 0.0, 0.0),
			Vector3(0.0, float(i * 41), 0.0), Vector3(1.02, 0.84, 1.02))
	return {"mesh": _commit(layers), "height": 5.7, "radius": 2.0, "species": &"maple"}


static func _build_pine(variant: int) -> Dictionary:
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/pine_bark_01.png", Color(0.38, 0.27, 0.18))
	var leaf: ShaderMaterial = _leaves("VEGETATION/pine_leaves_01.png", Color(0.22, 0.44, 0.24), 0.07)
	var leaf2: ShaderMaterial = _leaves("VEGETATION/pine_leaves_02.png", Color(0.18, 0.38, 0.22), 0.08)
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	_add(st, _cyl(0.16, 0.30, 4.4), Vector3(0.0, 2.2, 0.0))
	var s1: SurfaceTool = _ensure_layer(layers, "leaves", leaf)
	var s2: SurfaceTool = _ensure_layer(layers, "leaves2", leaf2)
	var offsets: Array = [Vector3.ZERO, Vector3(0.35, 0.0, 0.20), Vector3(-0.30, 0.0, 0.25),
		Vector3(0.15, 0.0, -0.30), Vector3(-0.10, 0.0, -0.15)]
	var radii: Array = [1.75, 1.35, 1.0, 0.68, 0.38]
	var heights: Array = [2.0, 1.8, 1.6, 1.4, 1.2]
	for i in range(5):
		var target: SurfaceTool = s1 if i % 2 == 0 else s2
		var off: Vector3 = offsets[i] + Vector3(0.12 * float(variant % 2), 0.0, 0.0)
		_add(target, _cyl(0.0, radii[i], heights[i], 8),
			Vector3(off.x, 3.6 + float(i) * 0.95, off.z), Vector3(0.0, float(i * 29), 0.0))
	return {"mesh": _commit(layers), "height": 7.4, "radius": 1.8, "species": &"pine"}


static func _build_spruce(variant: int) -> Dictionary:
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/spruce_bark_01.png", Color(0.32, 0.23, 0.16))
	var leaf: ShaderMaterial = _leaves("VEGETATION/spruce_leaves_01.png", Color(0.16, 0.36, 0.24), 0.06)
	var leaf2: ShaderMaterial = _leaves("VEGETATION/spruce_leaves_02.png", Color(0.14, 0.30, 0.21), 0.07)
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	_add(st, _cyl(0.14, 0.28, 3.8), Vector3(0.0, 1.9, 0.0))
	var s1: SurfaceTool = _ensure_layer(layers, "leaves", leaf)
	var s2: SurfaceTool = _ensure_layer(layers, "leaves2", leaf2)
	var radii: Array = [1.55, 1.25, 0.98, 0.70, 0.42]
	var heights: Array = [1.7, 1.6, 1.5, 1.35, 1.2]
	for i in range(5):
		var target: SurfaceTool = s1 if i % 2 == 0 else s2
		_add(target, _cyl(0.0, radii[i], heights[i], 8),
			Vector3(0.0, 3.25 + float(i) * 0.85, 0.0), Vector3(0.0, float(i * 23 + variant * 31), 0.0))
	return {"mesh": _commit(layers), "height": 7.2, "radius": 1.6, "species": &"spruce"}


static func _build_willow(variant: int) -> Dictionary:
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/willow_bark_01.png", Color(0.36, 0.31, 0.22))
	var leaf: ShaderMaterial = _leaves("VEGETATION/willow_leaves_01.png", Color(0.42, 0.58, 0.28), 0.16)
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	_add(st, _cyl(0.26, 0.48, 2.9), Vector3(0.0, 1.45, 0.0))
	_add(st, _cyl(0.36, 0.58, 0.45), Vector3(0.0, 0.22, 0.0))
	var s1: SurfaceTool = _ensure_layer(layers, "leaves", leaf)
	for i in range(4):
		var ang: float = float(i) * PI * 0.5 + float(variant % 2) * 0.4
		_add(s1, _sph(1.35, 1.9, 8, 5),
			Vector3(cos(ang) * 0.95, 4.0, sin(ang) * 0.95), Vector3(0.0, rad_to_deg(ang), 0.0),
			Vector3(1.0, 0.8, 1.0))
	_add(s1, _sph(1.55, 2.2, 8, 5), Vector3(0.0, 4.35, 0.0), Vector3.ZERO, Vector3(1.05, 0.82, 1.05))
	for i in range(8):
		var a2: float = float(i) * TAU / 8.0 + 0.25
		var r: float = 1.75 + 0.25 * float(i % 2)
		_add(s1, _box(Vector3(0.22, 2.1, 0.22)),
			Vector3(cos(a2) * r, 3.2, sin(a2) * r), Vector3(0.0, float(i * 47), 5.0 * float(i % 2)))
	return {"mesh": _commit(layers), "height": 6.0, "radius": 2.2, "species": &"willow"}


static func _build_palm(variant: int) -> Dictionary:
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/palm_bark_01.png", Color(0.50, 0.38, 0.24))
	var leaf: ShaderMaterial = _leaves("VEGETATION/jungle_leaves_01.png", Color(0.30, 0.58, 0.26), 0.18)
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	var lean: float = 0.16 if variant % 2 == 0 else -0.16
	for i in range(5):
		var h: float = 0.55 + float(i) * 1.05
		_add(st, _cyl(0.13, 0.17, 1.1), Vector3(lean * float(i) * float(i) * 0.55, h, 0.0))
	var top := Vector3(lean * 16.0 * 0.55, 5.85, 0.0)
	var s1: SurfaceTool = _ensure_layer(layers, "leaves", leaf)
	for i in range(7):
		var ang: float = float(i) * TAU / 7.0 + float(variant % 2) * 0.3
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var droop: float = 28.0 + float(i % 3) * 8.0
		_add(s1, _prism(Vector3(0.55, 0.10, 2.6)),
			top + dir * 1.15 + Vector3(0.0, 0.15 - float(i % 2) * 0.25, 0.0),
			Vector3(droop, rad_to_deg(-ang) + 90.0, 0.0), Vector3(1.0, 1.0, 1.0))
	_add(s1, _sph(0.38, 0.5, 6, 4), top + Vector3(0.0, 0.15, 0.0))
	return {"mesh": _commit(layers), "height": 6.2, "radius": 2.4, "species": &"palm"}


static func _build_baobab(variant: int) -> Dictionary:
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/oak_bark_03.png", Color(0.52, 0.38, 0.26))
	var leaf: ShaderMaterial = _leaves("VEGETATION/jungle_leaves_02.png", Color(0.34, 0.52, 0.24), 0.08)
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	_add(st, _cyl(0.78, 1.15, 3.3), Vector3(0.0, 1.65, 0.0))
	_add(st, _cyl(0.30, 0.42, 1.7), Vector3(0.55, 3.5, 0.2), Vector3(0.0, 0.0, -24.0))
	_add(st, _cyl(0.30, 0.42, 1.7), Vector3(-0.55, 3.5, -0.15), Vector3(0.0, 0.0, 24.0))
	_add(st, _cyl(0.26, 0.36, 1.4), Vector3(0.05, 3.8, 0.50), Vector3(-22.0, 0.0, 0.0))
	var s1: SurfaceTool = _ensure_layer(layers, "leaves", leaf)
	var blobs: Array = [
		[Vector3(0.0, 4.55, 0.0), 1.55, 1.35],
		[Vector3(1.35, 4.35, 0.25), 1.05, 1.0],
		[Vector3(-1.30, 4.40, -0.15), 1.10, 1.0],
		[Vector3(0.15, 4.45, 1.10), 1.0, 0.95],
	]
	for i in range(blobs.size()):
		var b: Array = blobs[i]
		_add(s1, _sph(b[1], b[2], 7, 4),
			b[0] + Vector3(0.12 * float(variant % 2), 0.0, 0.0), Vector3(0.0, float(i * 53), 0.0),
			Vector3(1.08, 0.78, 1.08))
	return {"mesh": _commit(layers), "height": 5.4, "radius": 2.2, "species": &"baobab"}


static func _build_dead(variant: int) -> Dictionary:
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/dark_oak_bark_01.png", Color(0.34, 0.28, 0.22))
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	_add(st, _cyl(0.16, 0.32, 3.0), Vector3(0.0, 1.5, 0.0), Vector3(0.0, 0.0, 4.0 * float(variant % 2)))
	_add(st, _cyl(0.07, 0.14, 1.9), Vector3(0.65, 2.75, 0.10), Vector3(0.0, 0.0, -42.0))
	_add(st, _cyl(0.06, 0.13, 1.7), Vector3(-0.60, 2.45, -0.15), Vector3(0.0, 0.0, 38.0))
	_add(st, _cyl(0.05, 0.11, 1.5), Vector3(0.10, 2.90, 0.55), Vector3(-35.0, 0.0, 0.0))
	_add(st, _cyl(0.04, 0.09, 1.1), Vector3(0.35, 2.0, 0.25), Vector3(15.0, 0.0, 14.0))
	return {"mesh": _commit(layers), "height": 4.0, "radius": 1.2, "species": &"dead"}


static func _build_young(variant: int) -> Dictionary:
	var layers: Dictionary = {}
	var bark: StandardMaterial3D = _bark("WOOD/oak_bark_01.png", Color(0.44, 0.32, 0.20))
	var leaf: ShaderMaterial = _leaves("VEGETATION/oak_leaves_05.png", Color(0.36, 0.60, 0.28), 0.14)
	var st: SurfaceTool = _ensure_layer(layers, "bark", bark)
	_add(st, _cyl(0.07, 0.12, 1.7), Vector3(0.0, 0.85, 0.0))
	var s1: SurfaceTool = _ensure_layer(layers, "leaves", leaf)
	_add(s1, _sph(0.75, 1.2, 7, 4),
		Vector3(0.0, 2.05, 0.0) + Vector3(0.1 * float(variant % 2), 0.0, 0.0), Vector3.ZERO,
		Vector3(1.0, 0.95, 1.0))
	_add(s1, _sph(0.55, 0.85, 6, 4), Vector3(0.45, 1.75, 0.15), Vector3.ZERO)
	return {"mesh": _commit(layers), "height": 2.7, "radius": 1.0, "species": &"young"}


static func tree_species_for_biome(biome: int, roll: int) -> StringName:
	var r: int = posmod(roll, 100)
	match biome:
		MacroWorld.FOREST:
			if r < 30:
				return &"oak"
			if r < 52:
				return &"birch"
			if r < 66:
				return &"maple"
			if r < 80:
				return &"pine"
			if r < 90:
				return &"spruce"
			if r < 96:
				return &"willow"
			return &"young"
		MacroWorld.PLAINS:
			if r < 34:
				return &"oak"
			if r < 54:
				return &"maple"
			if r < 68:
				return &"birch"
			if r < 82:
				return &"young"
			if r < 92:
				return &"willow"
			return &"dead"
		MacroWorld.TUNDRA:
			if r < 46:
				return &"spruce"
			if r < 76:
				return &"birch"
			return &"dead"
		MacroWorld.MOUNTAINS:
			if r < 56:
				return &"pine"
			if r < 86:
				return &"spruce"
			return &"dead"
		MacroWorld.DESERT:
			if r < 58:
				return &"palm"
			if r < 84:
				return &"baobab"
			return &"dead"
		MacroWorld.BEACH:
			if r < 62:
				return &"palm"
			if r < 82:
				return &"young"
			return &"dead"
	return &"oak"


# --- Камни, кристаллы, руды -------------------------------------------------
static func rock(kind: StringName, variant: int = 0) -> Dictionary:
	var key: String = "rock|%s|%d" % [str(kind), absi(variant) % 2]
	if _cache.has(key):
		return _cache[key]
	var layers: Dictionary = {}
	var data: Dictionary
	match kind:
		&"flat":
			var mat: StandardMaterial3D = _stone("STONE/slate_01.png", Color(0.52, 0.50, 0.46))
			var st: SurfaceTool = _ensure_layer(layers, "stone", mat)
			_add(st, _sph(1.15, 0.55, 7, 4), Vector3(0.0, 0.25, 0.0), Vector3(0.0, float(variant * 37), 0.0),
				Vector3(1.25, 1.0, 0.95))
			_add(st, _sph(0.65, 0.40, 6, 4), Vector3(0.95, 0.14, 0.55), Vector3(0.0, float(variant * 53), 0.0),
				Vector3(1.0, 1.0, 0.9))
			data = {"mesh": _commit(layers), "height": 0.7, "radius": 1.3}
		&"cliff":
			var mat: StandardMaterial3D = _stone("STONE/basalt_01.png", Color(0.42, 0.41, 0.40))
			var st: SurfaceTool = _ensure_layer(layers, "stone", mat)
			_add(st, _prism(Vector3(2.6, 3.4, 2.2)), Vector3(0.0, 1.7, 0.0), Vector3(0.0, float(variant * 29), 0.0))
			_add(st, _sph(1.2, 1.5, 7, 4), Vector3(0.9, 0.6, 0.5), Vector3(0.0, 20.0, 0.0),
				Vector3(1.0, 0.8, 1.0))
			_add(st, _sph(0.95, 1.2, 6, 4), Vector3(-0.85, 0.5, -0.4), Vector3(0.0, 57.0, 0.0),
				Vector3(1.0, 0.9, 1.0))
			data = {"mesh": _commit(layers), "height": 3.4, "radius": 1.8}
		&"crystal":
			var mat: StandardMaterial3D = _crystal_mat()
			var st: SurfaceTool = _ensure_layer(layers, "crystal", mat)
			for i in range(4):
				var off: Vector3 = [Vector3.ZERO, Vector3(0.55, 0.0, 0.2), Vector3(-0.5, 0.0, 0.35),
					Vector3(0.15, 0.0, -0.55)][i]
				_add(st, _cyl(0.0, 0.34 - float(i) * 0.05, 1.5 - float(i) * 0.25, 6),
					off + Vector3(0.0, 0.7 - float(i) * 0.12, 0.0),
					Vector3(float(i % 2) * 12.0 - 6.0, float(i * 43), float(i % 2) * -10.0 + 5.0))
			data = {"mesh": _commit(layers), "height": 1.6, "radius": 0.7, "emissive": true}
		_:
			var mat: StandardMaterial3D = _stone("STONE/granite_01.png" if variant % 2 == 1 else "STONE/stone_01.png",
				Color(0.56, 0.54, 0.50))
			var st: SurfaceTool = _ensure_layer(layers, "stone", mat)
			_add(st, _sph(1.0, 1.35, 7, 4), Vector3(0.0, 0.52, 0.0),
				Vector3(float(variant % 2) * 9.0, 0.0, 0.0), Vector3(1.15, 0.95, 1.0))
			_add(st, _sph(0.58, 0.7, 6, 4), Vector3(0.85, 0.28, 0.42),
				Vector3(0.0, float(variant * 51), 0.0), Vector3(1.0, 0.85, 1.0))
			data = {"mesh": _commit(layers), "height": 1.35, "radius": 1.3}
	_cache[key] = data
	return data


# --- Мелкая растительность --------------------------------------------------
static func prop(kind: StringName, variant: int = 0) -> Dictionary:
	var key: String = "prop|%s|%d" % [str(kind), absi(variant) % 2]
	if _cache.has(key):
		return _cache[key]
	var layers: Dictionary = {}
	var data: Dictionary
	match kind:
		&"fern":
			var mat: ShaderMaterial = _leaves("VEGETATION/fern_01.png", Color(0.30, 0.54, 0.24), 0.22)
			var st: SurfaceTool = _ensure_layer(layers, "leaves", mat)
			for i in range(5):
				var ang: float = float(i) * TAU / 5.0 + float(variant % 2) * 0.3
				_add(st, _prism(Vector3(0.45, 0.08, 1.25)),
					Vector3(cos(ang) * 0.45, 0.42, sin(ang) * 0.45),
					Vector3(34.0, rad_to_deg(-ang) + 90.0, 0.0))
			data = {"mesh": _commit(layers), "height": 0.8, "radius": 0.9}
		&"mushroom":
			var stem_mat: StandardMaterial3D = _stone("VEGETATION/mushroom_brown_01.png", Color(0.80, 0.74, 0.62), 0.85)
			var cap_mat: StandardMaterial3D = MaterialLibrary.make_material(
				"VEGETATION/mushroom_red_01.png" if variant % 2 == 0 else "VEGETATION/mushroom_brown_01.png",
				Color(0.78, 0.28, 0.20), 0.75)
			var st: SurfaceTool = _ensure_layer(layers, "stem", stem_mat)
			_add(st, _cyl(0.06, 0.09, 0.30), Vector3(0.0, 0.15, 0.0))
			var cap: SurfaceTool = _ensure_layer(layers, "cap", cap_mat)
			_add(cap, _sph(0.24, 0.22, 7, 4), Vector3(0.0, 0.34, 0.0), Vector3.ZERO, Vector3(1.0, 0.62, 1.0))
			_add(cap, _sph(0.15, 0.16, 6, 3), Vector3(0.22, 0.24, 0.10), Vector3.ZERO, Vector3(1.0, 0.62, 1.0))
			data = {"mesh": _commit(layers), "height": 0.48, "radius": 0.3}
		&"reeds":
			var mat: ShaderMaterial = _leaves("VEGETATION/reeds_01.png", Color(0.38, 0.56, 0.26), 0.28)
			var st: SurfaceTool = _ensure_layer(layers, "leaves", mat)
			for i in range(6):
				var off := Vector3(float((i * 37 + variant * 11) % 7) * 0.12 - 0.36, 0.0,
					float((i * 53) % 7) * 0.12 - 0.36)
				_add(st, _cyl(0.012, 0.03, 1.2 + float(i % 3) * 0.25, 5), off + Vector3(0.0, 0.65, 0.0),
					Vector3(float(i % 2) * 5.0 - 2.0, 0.0, 0.0))
			data = {"mesh": _commit(layers), "height": 1.6, "radius": 0.5}
		&"flower_red", &"flower_yellow", &"flower_blue", &"flower_purple":
			var tex: String = {
				&"flower_red": "VEGETATION/flowers_red_01.png",
				&"flower_yellow": "VEGETATION/flowers_yellow_01.png",
				&"flower_blue": "VEGETATION/flowers_blue_01.png",
				&"flower_purple": "VEGETATION/flowers_purple_01.png",
			}[kind]
			var color: Color = {
				&"flower_red": Color(0.90, 0.34, 0.36),
				&"flower_yellow": Color(0.96, 0.82, 0.32),
				&"flower_blue": Color(0.42, 0.58, 0.94),
				&"flower_purple": Color(0.66, 0.42, 0.88),
			}[kind]
			var stem_mat: StandardMaterial3D = _stone("VEGETATION/grass_02.png", Color(0.34, 0.52, 0.24), 0.9)
			var petal_mat: ShaderMaterial = _leaves(tex, color, 0.18)
			var st: SurfaceTool = _ensure_layer(layers, "stem", stem_mat)
			_add(st, _cyl(0.018, 0.03, 0.36, 5), Vector3(0.0, 0.18, 0.0))
			var petals: SurfaceTool = _ensure_layer(layers, "petals", petal_mat)
			_add(petals, _sph(0.14, 0.16, 6, 3), Vector3(0.0, 0.40, 0.0), Vector3(0.0, 30.0, 0.0))
			_add(petals, _sph(0.09, 0.11, 5, 3), Vector3(0.14, 0.33, 0.06), Vector3.ZERO)
			data = {"mesh": _commit(layers), "height": 0.5, "radius": 0.2}
		_:
			var mat: ShaderMaterial = _leaves("VEGETATION/bush_01.png", Color(0.26, 0.48, 0.22), 0.14)
			var st: SurfaceTool = _ensure_layer(layers, "leaves", mat)
			_add(st, _sph(0.85, 1.3, 8, 5), Vector3(0.0, 0.55, 0.0), Vector3.ZERO, Vector3(1.15, 0.9, 1.05))
			_add(st, _sph(0.55, 0.9, 7, 4), Vector3(0.62, 0.38, 0.25), Vector3(0.0, float(variant * 47), 0.0))
			_add(st, _sph(0.50, 0.85, 7, 4), Vector3(-0.55, 0.34, -0.2), Vector3(0.0, float(variant * 29), 0.0))
			data = {"mesh": _commit(layers), "height": 1.15, "radius": 1.0}
	_cache[key] = data
	return data


static func clear_cache() -> void:
	_cache.clear()
