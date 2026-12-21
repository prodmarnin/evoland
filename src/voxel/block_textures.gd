class_name BlockTextures
extends RefCounted
# Загрузка атласа текстур блоков (data/textures/atlas.json + PNG-атлас).
# Готовит UV-прямоугольники тайлов и варианты текстур по граням для ChunkMesher.

const DEFAULT_ATLAS_PATH: String = "res://assets/textures/EVOLAND_ATLAS.json"
const TEXTURE_ROOT: String = "res://assets/textures/EVOLAND_TEXTURES/"
const FACES: Array[String] = ["top", "side", "bottom"]

var last_error: String = ""
var texture: Texture2D = null
var atlas_size: Vector2i = Vector2i.ZERO
var tile_size: int = 0
var tiles: Dictionary = {}        # key String -> Rect2 (UV с отступом пол-текселя)
var tile_paths: Dictionary = {}   # key String -> путь к исходному PNG
var face_uvs: Dictionary = {}     # block numeric id -> {"top"/"side"/"bottom": Array[Rect2]}
var block_tile_keys: Dictionary = {} # block numeric id -> {"top"/"side"/"bottom": Array[String]}


static func _int_like(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = value
		return is_finite(f) and f == floorf(f)
	return false


func load_default(registry: BlockRegistry) -> bool:
	return load_from_file(DEFAULT_ATLAS_PATH, registry)


func load_from_file(path: String = DEFAULT_ATLAS_PATH, registry: BlockRegistry = null) -> bool:
	if not FileAccess.file_exists(path):
		last_error = "файл атласа не найден: %s" % path
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		last_error = "некорректный JSON атласа: %s" % path
		return false
	var data: Dictionary = parsed
	if not data.has("version") or not _int_like(data["version"]) or int(data["version"]) != 1:
		last_error = "неподдерживаемая версия атласа"
		return false
	var raw_size: Variant = data.get("atlas_size", null)
	if typeof(raw_size) != TYPE_ARRAY or (raw_size as Array).size() != 2:
		last_error = "atlas_size должен быть [w,h]"
		return false
	if not _int_like(raw_size[0]) or not _int_like(raw_size[1]):
		last_error = "atlas_size должен содержать целые"
		return false
	var aw: int = int(raw_size[0])
	var ah: int = int(raw_size[1])
	if aw <= 0 or ah <= 0:
		last_error = "атлас пустого размера"
		return false
	if not data.has("tile_size") or not _int_like(data["tile_size"]) or int(data["tile_size"]) <= 0:
		last_error = "некорректный tile_size"
		return false
	var t_size: int = int(data["tile_size"])
	var raw_tiles: Variant = data.get("tiles", null)
	if typeof(raw_tiles) != TYPE_DICTIONARY or (raw_tiles as Dictionary).is_empty():
		last_error = "tiles должен быть непустым объектом"
		return false
	var temp_tiles: Dictionary = {}
	var temp_paths: Dictionary = {}
	for raw_key in (raw_tiles as Dictionary).keys():
		var key: String = str(raw_key)
		var raw_rect: Variant = raw_tiles[raw_key]
		if typeof(raw_rect) != TYPE_ARRAY or (raw_rect as Array).size() != 4:
			last_error = "тайл %s: прямоугольник должен быть [x,y,w,h]" % key
			return false
		for value in raw_rect:
			if not _int_like(value):
				last_error = "тайл %s: координаты должны быть целыми" % key
				return false
		var x: int = int(raw_rect[0])
		var y: int = int(raw_rect[1])
		var w: int = int(raw_rect[2])
		var h: int = int(raw_rect[3])
		if x < 0 or y < 0 or w <= 0 or h <= 0 or x + w > aw or y + h > ah:
			last_error = "тайл %s вне атласа" % key
			return false
		# Небольшой отступ к центрам крайних текселей исключает протекание соседних тайлов.
		var uv_rect := Rect2(
			(float(x) + 0.5) / float(aw), (float(y) + 0.5) / float(ah),
			float(w - 1) / float(aw), float(h - 1) / float(ah))
		temp_tiles[key] = uv_rect
		temp_paths[key] = TEXTURE_ROOT + key

	var raw_blocks: Variant = data.get("blocks", null)
	if typeof(raw_blocks) != TYPE_DICTIONARY or (raw_blocks as Dictionary).is_empty():
		last_error = "blocks должен быть непустым объектом"
		return false
	var temp_uvs: Dictionary = {}
	var temp_keys: Dictionary = {}
	for raw_block in (raw_blocks as Dictionary).keys():
		var block_name: String = str(raw_block)
		if registry != null:
			var numeric_id: int = registry.get_id(StringName(block_name))
			if numeric_id < 0:
				last_error = "атлас ссылается на неизвестный блок %s" % block_name
				return false
			if numeric_id == registry.get_id(&"air"):
				continue
		var faces_value: Variant = raw_blocks[raw_block]
		if typeof(faces_value) != TYPE_DICTIONARY:
			last_error = "блок %s: описание граней не объект" % block_name
			return false
		var faces_source: Dictionary = faces_value
		var block_uvs: Dictionary = {}
		var block_keys: Dictionary = {}
		for face in FACES:
			var raw_list: Variant = faces_source.get(face, null)
			if typeof(raw_list) != TYPE_ARRAY or (raw_list as Array).is_empty():
				last_error = "блок %s: пустой список текстур для грани %s" % [block_name, face]
				return false
			var rects: Array = []
			var keys: Array = []
			for raw_tile in raw_list:
				if typeof(raw_tile) != TYPE_STRING and typeof(raw_tile) != TYPE_STRING_NAME:
					last_error = "блок %s: некорректный ключ тайла" % block_name
					return false
				var tile_key: String = str(raw_tile)
				if not temp_tiles.has(tile_key):
					last_error = "блок %s: тайл %s отсутствует в атласе" % [block_name, tile_key]
					return false
				rects.append(temp_tiles[tile_key])
				keys.append(tile_key)
			block_uvs[face] = rects
			block_keys[face] = keys
		# Для блоков без registry используем строковый ключ; с registry — numeric id.
		var map_key: Variant = StringName(block_name) if registry == null else registry.get_id(StringName(block_name))
		temp_uvs[map_key] = block_uvs
		temp_keys[map_key] = block_keys

	if registry != null:
		var air_id: int = registry.get_id(&"air")
		for numeric_id in registry.all_numeric_ids():
			if numeric_id == air_id:
				continue
			if not temp_uvs.has(numeric_id):
				last_error = "нет текстур для блока %s (id=%d)" % [registry.get_display_name(numeric_id), numeric_id]
				return false

	var texture_path: String = str(data.get("texture", ""))
	if texture_path == "" or not ResourceLoader.exists(texture_path):
		last_error = "текстура атласа не найдена: %s" % texture_path
		return false
	var loaded: Resource = load(texture_path)
	if not (loaded is Texture2D):
		last_error = "не удалось загрузить текстуру атласа: %s" % texture_path
		return false
	var tex_size: Vector2 = (loaded as Texture2D).get_size()
	if int(round(tex_size.x)) != aw or int(round(tex_size.y)) != ah:
		last_error = "размер текстуры %s не совпадает с atlas_size %dx%d" % [str(tex_size), aw, ah]
		return false

	texture = loaded as Texture2D
	atlas_size = Vector2i(aw, ah)
	tile_size = t_size
	tiles = temp_tiles
	tile_paths = temp_paths
	face_uvs = temp_uvs
	block_tile_keys = temp_keys
	last_error = ""
	return true
