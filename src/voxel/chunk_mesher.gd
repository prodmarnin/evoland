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


static func build_mesh_data(padded: PackedByteArray, height: int, colors_by_id: Dictionary,
		air_id: int = 0, solid_ids: Dictionary = {}) -> Dictionary:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var collision_vertices := PackedVector3Array()
	var collision_indices := PackedInt32Array()
	var face_count: int = 0
	var expected_padded: int = ChunkGenerator.PADDED_SIZE * ChunkGenerator.PADDED_SIZE * height
	if padded.size() != expected_padded:
		return {
			"vertices": vertices, "normals": normals, "colors": colors, "indices": indices,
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
					for corner_index in range(4):
						var corner: Vector3 = corners[corner_index]
						var vertex_pos := Vector3(float(lx) + corner.x, float(y) + corner.y, float(lz) + corner.z)
						vertices.append(vertex_pos)
						normals.append(normal)
						colors.append(color)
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
		"indices": indices,
		"collision_vertices": collision_vertices,
		"collision_indices": collision_indices,
		"face_count": face_count,
		"vertex_count": vertices.size(),
		"triangle_count": face_count * 2,
	}


static func collision_faces(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	for i in range(indices.size()):
		faces[i] = vertices[indices[i]]
	return faces
