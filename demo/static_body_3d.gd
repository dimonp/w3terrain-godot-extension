extends StaticBody3D

var _grid_utils: MapGridUtils

@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var _map

const CELL_SIZE = 128.0
enum CellTypes {
	GROUND	= 1 << 0,
	CLIFF	= 1 << 1,
	RAMP	= 1 << 2,
	WATER 	= 1 << 3
}

func initialize(
	map_node: Object,
	grid_utils: MapGridUtils
) -> void:
	_map = map_node.map
	_grid_utils = grid_utils
	collision_shape.shape = _generate_terrain_collision()
	collision_shape.owner = null
	print("Collision shape generated.")

# Create a new HeightMapShape3D resource
func _generate_terrain_collision() -> HeightMapShape3D:
	var size_2d = _map.get_map_size()

	var position_x = CELL_SIZE * (size_2d.x / 2) + CELL_SIZE / 2.0
	var position_z = -CELL_SIZE * (size_2d.y / 2) - CELL_SIZE / 2.0
	var node_transform = Transform3D() \
		.scaled(Vector3(CELL_SIZE, CELL_SIZE, CELL_SIZE)) \
		.translated(Vector3(position_x, 10.0, position_z))

	set_transform(node_transform)
	print("Height shape transform: ", node_transform)

	var heightmap_shape = HeightMapShape3D.new()
	heightmap_shape.map_width = size_2d.x
	heightmap_shape.map_depth = size_2d.y

	var map_data: PackedFloat32Array = _generate_height_data(size_2d)
	print("Height maps size: ", map_data.size())

	heightmap_shape.map_data = map_data
	return heightmap_shape


func _is_ground(type: int) -> bool:
	return type is int and type & CellTypes.GROUND

func _is_water(type: int) -> bool:
	return type is int and type & CellTypes.WATER

func _is_cliff(type: int) -> bool:
	return type is int and type & CellTypes.CLIFF

func _is_coord_valid(x: int, y: int, size: Vector2i):
	return x < size.x and y < size.y

func _set_height(data: PackedFloat32Array, x: int, y: int, size: Vector2i):
	if _is_coord_valid(x, y, size):
		var coord: Vector2i = Vector2i(x, y)
		var index := _grid_utils.to_index(coord)
		if index < 0: 
			return

		var cell_height = _map.get_cell_height(coord)
		# z is mirrored
		data[index] = cell_height / CELL_SIZE

func _generate_height_data(size: Vector2i) -> PackedFloat32Array:
	var data: PackedFloat32Array = PackedFloat32Array()
	data.resize(size.x * size.y)
	data.fill(NAN)
	var padding: int = (size.x / 100) * 5
	for y in range(size.y):
		for x in range(size.x):
			if (x < padding or x > size.x - padding): continue
			if (y < padding or y > size.y - padding): continue

			var coord: Vector2i = Vector2i(x, y)
			var cell_type = _map.get_cellpoint_type(coord)
			if _is_water(cell_type): continue

			if _is_ground(cell_type):
				_set_height(data, x, y, size)

	return data
