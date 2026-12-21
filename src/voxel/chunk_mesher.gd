class_name ChunkMesher
extends RefCounted
# Face-culling мешер колонки 16×height×16 по padded-данным 18×height×18.
# Меш состоит из треугольников с vertex color (один материал на всё).

const FACE_NORMALS: Array[Vector3] = [
	Vector3(1, 0, 0), Vector3(-1, 0, 0),
	Vector3(0, 1, 0), Vector3(0, -1, 0),
	Vector3(0, 0, 1), Vector3(0, 0, -1),
]

const FACE_CORNERS: Array = [
	[Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)],
	[Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0)],
	[Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)],
	[Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)],
	[Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1)],
	[Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0)],
]

# UV углов граней (v=0 — верх текстуры, v=1 — низ).
const FACE_UV_CORNERS: Array[Vector2] = [
	Vector2(0.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0),
]


static func _variant_index(block_id: int, lx: int, y: int, lz: int, face_index: int, variants: int) -> int:
	if variants <= 1:
		return 0
	var h: int = (block_id * 73856093) ^ (lx * 19349663) ^ (y * 83492791) ^ (lz * 297121507)
	h = (h ^ (face_index * 2654435761)) & 0x7FFFFFFF
	return h % variants


static func _face_kind(face_index: int) -> String:
	if face_index == 2:
		return "top"
	if face_index == 3:
		return "bottom"
	return "side"


static func build_mesh_data(padded: PackedByteArray, height: int, colors_by_id: Dictionary,
		air_id: int = 0, solid_ids: Dictionary = {}, texture_faces: Dictionary = {}) -> Dictionary:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var collision_vertices := PackedVector3Array()
	var collision_indices := PackedInt32Array()
	var face_count: int = 0
	var textured: bool = not texture_faces.is_empty()
	var expected_padded: int = ChunkGenerator.PADDED_SIZE * ChunkGenerator.PADDED_SIZE * height
	if padded.size() != expected_padded:
		return {
			"vertices": vertices, "normals": normals, "colors": colors, "uvs": uvs, "indices": indices,
			"collision_vertices": collision_vertices, "collision_indices": collision_indices,
			"face_count": 0, "vertex_count": 0, "triangle_count": 0,
		}


	for y in range(height):
		for lz in range(ChunkColumn.DEPTH):
			for lx in range(ChunkColumn.WIDTH):
				var block_id: int = int(padded[ChunkGenerator.padded_index(lx + 1, y, lz + 1)])
				if block_id == air_id:
					continue
				var color: Color = colors_by_id.get(block_id, Color.MAGENTA)
				var face_map: Dictionary = texture_faces.get(block_id, {})
				for face_index in range(6):
					var normal: Vector3 = FACE_NORMALS[face_index]
					var nx: int = lx + 1 + int(normal.x)
					var ny: int = y + int(normal.y)
					var nz: int = lz + 1 + int(normal.z)
					var neighbor: int = air_id
					if ny < 0:
						neighbor = 1  # нижняя грань мира скрыта
					elif ny >= height:
						neighbor = air_id
					else:
						neighbor = int(padded[ChunkGenerator.padded_index(nx, ny, nz)])
					if neighbor != air_id:
						continue
					var base_index: int = vertices.size()
					var corners: Array = FACE_CORNERS[face_index]
					var is_solid_for_collision: bool = not solid_ids.is_empty() and bool(solid_ids.get(block_id, false))
					var collision_base: int = collision_vertices.size()
					var tile_rect := Rect2()
					var has_rect: bool = false
					if not face_map.is_empty():
						var kind: String = _face_kind(face_index)
						var rects: Array = face_map.get(kind, [])
						if not rects.is_empty():
							tile_rect = rects[_variant_index(block_id, lx, y, lz, face_index, rects.size())]
							has_rect = true
					for corner_index in range(4):
						var corner: Vector3 = corners[corner_index]
						var vertex_pos := Vector3(float(lx) + corner.x, float(y) + corner.y, float(lz) + corner.z)
						vertices.append(vertex_pos)
						normals.append(normal)
						colors.append(color)
						if textured:
							if has_rect:
								var uv_corner: Vector2 = FACE_UV_CORNERS[corner_index]
								uvs.append(Vector2(
									tile_rect.position.x + tile_rect.size.x * uv_corner.x,
									tile_rect.position.y + tile_rect.size.y * uv_corner.y))
							else:
								uvs.append(Vector2.ZERO)
						if is_solid_for_collision:
							collision_vertices.append(vertex_pos)
					indices.append(base_index)
					indices.append(base_index + 1)
					indices.append(base_index + 2)
					indices.append(base_index)
					indices.append(base_index + 2)
					indices.append(base_index + 3)
					if is_solid_for_collision:
						collision_indices.append(collision_base)
						collision_indices.append(collision_base + 1)
						collision_indices.append(collision_base + 2)
						collision_indices.append(collision_base)
						collision_indices.append(collision_base + 2)
						collision_indices.append(collision_base + 3)
					face_count += 1

	return {
		"vertices": vertices,
		"normals": normals,
		"colors": colors,
		"uvs": uvs,
		"indices": indices,
		"collision_vertices": collision_vertices,
		"collision_indices": collision_indices,
		"face_count": face_count,
		"vertex_count": vertices.size(),
		"triangle_count": face_count * 2,
	}


static func collision_faces(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	# Индексы рендера дают обход против часовой стрелки (cross наружу), а
	# ConcavePolygonShape3D Godot считает лицевой часовую обмотку. Меняем
	# порядок вершин в каждом треугольнике, чтобы коллизия смотрела наружу
	# при backface_collision=false.
	var faces := PackedVector3Array()
	var tri_count: int = indices.size() / 3
	faces.resize(tri_count * 3)
	for tri in range(tri_count):
		var base: int = tri * 3
		faces[base] = vertices[indices[base]]
		faces[base + 1] = vertices[indices[base + 2]]
		faces[base + 2] = vertices[indices[base + 1]]
	return faces
