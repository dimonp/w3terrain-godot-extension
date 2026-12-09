class_name HeightMapGenerator
extends RefCounted

enum CellTypes {
	GROUND = 1 << 0,
	CLIFF = 1 << 1,
	RAMP = 1 << 2,
	WATER = 1 << 3
}

var _map
var _grid_utils: MapGridUtils
var _cell_size: float


func initialize(
	map: Object,
	grid_utils: MapGridUtils,
	cell_size: float
) -> void:
	_map = map
	_grid_utils = grid_utils
	_cell_size = cell_size


func generate_height_data() -> PackedFloat32Array:
	var size := _grid_utils.get_size()

	var data := PackedFloat32Array()
	data.resize(size.x * size.y)
	data.fill(NAN)

	var padding: int = (size.x / 100) * 5

	for y in range(size.y):
		for x in range(size.x):
			if x < padding or x > size.x - padding:
				continue

			if y < padding or y > size.y - padding:
				continue

			var coord := Vector2i(x, y)
			var cell_type = _map.get_cellpoint_type(coord)

			if _is_water(cell_type):
				continue

			if _is_ground(cell_type):
				_set_height(data, coord)

	return data


func _set_height(
	data: PackedFloat32Array,
	coord: Vector2i
) -> void:
	var index := _grid_utils.to_index(coord)
	if index < 0:
		return

	var cell_height = _map.get_cell_height(coord)

	# Z is mirrored by MapGridUtils.
	data[index] = cell_height / _cell_size


func _is_ground(type: int) -> bool:
	return type is int and (type & CellTypes.GROUND) != 0


func _is_water(type: int) -> bool:
	return type is int and (type & CellTypes.WATER) != 0
