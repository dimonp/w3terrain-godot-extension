
extends StaticBody3D

var _grid_utils: MapGridUtils
var _heightmap_generator: HeightMapGenerator
var _heightmap_modifier: HeightMapModifier

@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var _map

const CELL_SIZE = 128.0


func initialize(
	map_node: Object,
	grid_utils: MapGridUtils
) -> void:
	_map = map_node.map
	_grid_utils = grid_utils

	_heightmap_generator = HeightMapGenerator.new()
	_heightmap_generator.initialize(
		_map,
		_grid_utils,
		CELL_SIZE
	)
	
	_heightmap_modifier = HeightMapModifier.new()
	_heightmap_modifier.initialize(
		_grid_utils,
		self
	)	

	collision_shape.shape = _generate_terrain_collision()
	collision_shape.owner = null

	print("Collision shape generated.")


func _generate_terrain_collision() -> HeightMapShape3D:
	var size := _grid_utils.get_size()

	var position_x = CELL_SIZE * (size.x / 2) + CELL_SIZE / 2.0
	var position_z = -CELL_SIZE * (size.y / 2) - CELL_SIZE / 2.0

	var node_transform = Transform3D() \
		.scaled(Vector3(CELL_SIZE, CELL_SIZE, CELL_SIZE)) \
		.translated(Vector3(position_x, 10.0, position_z))

	set_transform(node_transform)
	print("Height shape transform: ", node_transform)

	var heightmap_shape := HeightMapShape3D.new()
	heightmap_shape.map_width = size.x
	heightmap_shape.map_depth = size.y

	var map_data := _heightmap_generator.generate_height_data()
	print("Height maps size: ", map_data.size())
	
	# Получаем все мосты из группы.
	var bridges: Array[MeshInstance3D] = []

	for node in get_tree().get_nodes_in_group("bridges"):
		if node is MeshInstance3D:
			bridges.append(node)

	# Применяем модификатор.
	map_data = _heightmap_modifier.modify(
		map_data,
		bridges
	)

	heightmap_shape.map_data = map_data

	return heightmap_shape
