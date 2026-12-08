
class_name MapGridUtils
extends RefCounted


var width: int
var depth: int


func _init(map_width: int, map_depth: int) -> void:
	width = map_width
	depth = map_depth


# --------------------------------------------------
# GRID UTILITIES
# --------------------------------------------------

func get_size() -> Vector2i:
	return Vector2i(width, depth)

func is_valid(pos: Vector2i) -> bool:
	return (
		pos.x >= 0
		and pos.y >= 0
		and pos.x < width
		and pos.y < depth
	)


func to_index(pos: Vector2i) -> int:
	if not is_valid(pos):
		return -1

	var map_y := depth - 1 - pos.y
	return map_y * width + pos.x


func to_coord(index: int) -> Vector2i:
	if width <= 0 or depth <= 0:
		return Vector2i(-1, -1)

	if index < 0 or index >= width * depth:
		return Vector2i(-1, -1)

	var map_x := index % width
	var map_y := index / width

	return Vector2i(
		map_x,
		depth - 1 - map_y
	)
