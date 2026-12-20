class_name ChunkColumn
extends RefCounted
# Колонка воксельного мира 16×height×16 (height по умолчанию 128).
# blocks индексируются (y * 16 + lz) * 16 + lx; значения — numeric_id блоков.

const WIDTH: int = 16
const DEPTH: int = 16

var coord: Vector2i = Vector2i.ZERO
var height: int = 128
var blocks: PackedByteArray = PackedByteArray()


func _init(p_coord: Vector2i, p_height: int = 128, p_blocks: PackedByteArray = PackedByteArray()) -> void:
	coord = p_coord
	height = p_height
	var expected: int = WIDTH * DEPTH * height
	if p_blocks.size() == expected:
		blocks = p_blocks
	else:
		blocks = PackedByteArray()
		blocks.resize(expected)
		blocks.fill(0)


static func index(lx: int, y: int, lz: int) -> int:
	return (y * WIDTH + lz) * WIDTH + lx


func in_local_bounds(lx: int, y: int, lz: int) -> bool:
	return lx >= 0 and lx < WIDTH and lz >= 0 and lz < DEPTH and y >= 0 and y < height


func get_block(lx: int, y: int, lz: int) -> int:
	if not in_local_bounds(lx, y, lz):
		return 0
	return int(blocks[index(lx, y, lz)])


func set_block(lx: int, y: int, lz: int, block_id: int) -> void:
	if in_local_bounds(lx, y, lz):
		blocks[index(lx, y, lz)] = block_id & 0xFF


func get_world_block(wx: int, wy: int, wz: int) -> int:
	var lx: int = wx - coord.x * WIDTH
	var lz: int = wz - coord.y * DEPTH
	return get_block(lx, wy, lz)
