@tool
extends W3MapNodeEditor

signal selector_changed(coords: Vector2i)

var _grid_utils: MapGridUtils
var _path_finder: PathFinder

var _path_start: Vector2i = Vector2i(64, 64)

@onready var _path_visualizer: PathVisualizer3D = $PathVisualizer3D
@onready var _collision: CollisionShape3D = $StaticBody3D/CollisionShape3D
@onready var _start_flag: StartPositionFlag3D = $StartFlag3D

func _unhandled_input(event):
	if event is InputEventMouseButton:
		if event.button_index == MouseButton.MOUSE_BUTTON_LEFT and event.pressed:
			var cell_coords = map.pick_cell_by_screen_position(event.position)
			if cell_coords is Vector2i:
				selected_coords = cell_coords
				selector_changed.emit(cell_coords)

				print("selected_coords ", cell_coords)

				var path = _path_finder.find_path(_path_start, cell_coords)
				if path.is_empty():
					print("Path not found.")
				else:
					print("Path found. Number of points: ", path.size())
					_path_visualizer.show_path(path)

		if event.button_index == MouseButton.MOUSE_BUTTON_MIDDLE and event.pressed:
			var cell_coords = map.pick_cell_by_screen_position(event.position)
			if cell_coords is Vector2i:
				_path_start = cell_coords
				_start_flag.set_start_position(_path_start)
				print("path_start=", cell_coords)

func _ready():
	print("Map node ready: ", name)
	get_viewport().physics_object_picking = false

func _on_map_initialized(_map_node: Object) -> void:
	var map_name = map.get_map_name()
	var map_size = map.get_map_size()
	print("Map '%s' initilized." % [map_name])

	var map_info_ui = $"%MapInfoUI"
	map_info_ui.map_name = map_name
	map_info_ui.map_size = map_size

	if not Engine.is_editor_hint():
		_grid_utils = MapGridUtils.new(map_size.x, map_size.y)

		var collision_node = $StaticBody3D
		collision_node.initialize(self, _grid_utils)

		var height_shape: HeightMapShape3D = \
			_collision.shape as HeightMapShape3D
		_path_finder = PathFinder.new()
		_path_finder.initialize(height_shape, _grid_utils)

		_path_visualizer.initialize(_collision, _grid_utils)

		if _start_flag.initialize(_collision, _grid_utils):
			_start_flag.set_start_position(_path_start)
			_start_flag.show_flag()

func _on_map_info_ui_create_new_map(size_x: int, size_y: int) -> void:
	var size := Vector2i(size_x, size_y)
	editor.create_map(size, 1, 1)

func _on_map_initialization_progress(_map_node: Object, percent: int) -> void:
	var pb = %ProgressBarMapLoad
	pb.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pb.value = percent;
	if percent < 100:
		pb.visible = true
	else:
		pb.visible = false

func _on_map_info_ui_toggle_normals() -> void:
	var terrain_surface = $W3SurfaceTerrain
	terrain_surface.render_debug = !terrain_surface.render_debug
