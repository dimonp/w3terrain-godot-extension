@tool
class_name StartPositionFlag3D
extends Node3D

## A standalone glowing flag that marks a start cell on a HeightMap grid.
## Initialize it with the terrain collision shape and MapGridUtils, then call
## set_start_position() with a Vector2i grid coordinate.

@export_group("Flag")
@export var flag_color: Color = Color(0.1, 1.0, 0.35, 1.0)
@export_range(0.5, 200.0, 0.1) var pole_height: float = 8.0
@export_range(0.5, 200.0, 0.1) var flag_width: float = 5.0
@export_range(0.5, 100.0, 0.1) var flag_height: float = 3.0
@export_range(0.02, 1.0, 0.01) var pole_radius: float = 0.12
@export_range(0.0, 20.0, 0.1) var glow_strength: float = 4.0
@export_range(0.0, 10.0, 0.1) var wave_strength: float = 0.35
@export_range(0.0, 10.0, 0.1) var wave_speed: float = 2.0

@export_group("Ground")
## Small lift above the terrain surface to prevent z-fighting.
@export_range(0.0, 2.0, 0.01) var ground_offset: float = 0.08

var _collision_shape: CollisionShape3D
var _grid_utils: MapGridUtils
var _height_map: HeightMapShape3D
var _heights: PackedFloat32Array
var _map_width: int
var _map_depth: int

var _pole: MeshInstance3D
var _flag: MeshInstance3D
var _base: MeshInstance3D
var _flag_material: ShaderMaterial


func _ready() -> void:
	_build_flag()


## Initializes terrain data used to convert grid coordinates into world positions.
func initialize(
	shape_node: CollisionShape3D,
	grid_utils: MapGridUtils
) -> bool:
	if shape_node == null:
		push_error("StartPositionFlag3D: CollisionShape3D is null.")
		return false

	if not shape_node.shape is HeightMapShape3D:
		push_error("StartPositionFlag3D: Expected HeightMapShape3D.")
		return false

	if grid_utils == null:
		push_error("StartPositionFlag3D: MapGridUtils is null.")
		return false

	var height_map := shape_node.shape as HeightMapShape3D
	var map_width := height_map.map_width
	var map_depth := height_map.map_depth

	if map_width <= 0 or map_depth <= 0:
		push_error("StartPositionFlag3D: Invalid heightmap dimensions.")
		return false

	if grid_utils.width != map_width or grid_utils.depth != map_depth:
		push_error("StartPositionFlag3D: MapGridUtils dimensions do not match the heightmap.")
		return false

	var heights := height_map.map_data
	if heights.size() != map_width * map_depth:
		push_error("StartPositionFlag3D: Invalid heightmap data.")
		return false

	_collision_shape = shape_node
	_grid_utils = grid_utils
	_height_map = height_map
	_heights = heights
	_map_width = map_width
	_map_depth = map_depth
	return true


## Places the flag at the terrain cell specified by a 2D grid coordinate.
func set_start_position(grid_position: Vector2i) -> bool:
	if _height_map == null or _grid_utils == null or _collision_shape == null:
		push_error("StartPositionFlag3D: Call initialize() before set_start_position().")
		return false

	if not _grid_utils.is_valid(grid_position):
		push_warning("StartPositionFlag3D: Grid coordinate is outside the heightmap.")
		return false

	var index := _grid_utils.to_index(grid_position)
	if index < 0 or index >= _heights.size():
		push_warning("StartPositionFlag3D: Grid coordinate produced an invalid heightmap index.")
		return false

	var height := _heights[index]
	if is_nan(height):
		push_warning("StartPositionFlag3D: No terrain surface exists at this grid coordinate.")
		return false

	var map_y := index / _map_width
	var local_position := Vector3(
		float(grid_position.x) - float(_map_width - 1) * 0.5,
		height,
		float(map_y) - float(_map_depth - 1) * 0.5
	)

	var world_position := _collision_shape.global_transform * local_position
	var world_up := _collision_shape.global_transform.basis.y.normalized()
	global_position = world_position + world_up * ground_offset
	visible = true
	return true


## Hides the flag without removing the node.
func hide_flag() -> void:
	visible = false


## Makes the flag visible.
func show_flag() -> void:
	visible = true


## Removes the flag from the scene tree.
func clear_flag() -> void:
	queue_free()


func _build_flag() -> void:
	if _pole != null:
		return

	# Create the vertical pole.
	_pole = MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = pole_radius * 0.65
	pole_mesh.bottom_radius = pole_radius
	pole_mesh.height = pole_height
	_pole.mesh = pole_mesh
	_pole.position.y = pole_height * 0.5
	add_child(_pole)

	var pole_material := StandardMaterial3D.new()
	pole_material.albedo_color = Color(0.12, 0.18, 0.22)
	pole_material.metallic = 0.75
	pole_material.roughness = 0.25
	_pole.material_override = pole_material
	_pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Create the small circular base.
	_base = MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = pole_radius * 2.8
	base_mesh.bottom_radius = pole_radius * 3.2
	base_mesh.height = pole_radius * 0.7
	_base.mesh = base_mesh
	_base.position.y = pole_radius * 0.35
	add_child(_base)

	var base_material := StandardMaterial3D.new()
	base_material.albedo_color = flag_color.darkened(0.45)
	base_material.metallic = 0.45
	_base.material_override = base_material

	# Create the flag cloth to the right of the pole in the XY plane.
	_flag = MeshInstance3D.new()
	_flag.mesh = _make_flag_mesh()
	_flag.position = Vector3(pole_radius * 0.8, pole_height * 0.88, 0.0)
	add_child(_flag)

	_flag_material = ShaderMaterial.new()
	_flag_material.shader = _make_flag_shader()
	_flag_material.set_shader_parameter("flag_color", flag_color)
	_flag_material.set_shader_parameter("glow_strength", glow_strength)
	_flag_material.set_shader_parameter("wave_strength", wave_strength)
	_flag_material.set_shader_parameter("wave_speed", wave_speed)
	_flag.material_override = _flag_material
	_flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_flag_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var columns := 40
	var rows := 24

	for y in range(rows + 1):
		for x in range(columns + 1):
			var u := float(x) / float(columns)
			var v := float(y) / float(rows)
			vertices.append(Vector3(u * flag_width, -v * flag_height, 0.0))
			uvs.append(Vector2(u, v))

	for y in range(rows):
		for x in range(columns):
			var a := y * (columns + 1) + x
			var b := a + 1
			var c := a + columns + 1
			var d := c + 1
			indices.append_array([a, c, b, b, c, d])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


func _make_flag_shader() -> Shader:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform vec4 flag_color : source_color = vec4(0.1, 1.0, 0.35, 1.0);
uniform float glow_strength = 4.0;
uniform float wave_strength = 0.35;
uniform float wave_speed = 2.0;

// Main wind parameters
uniform float wind_gust_strength = 0.22;
uniform float wind_frequency = 0.65;

// Small fabric folds
uniform float detail_strength = 0.045;

void vertex() {
	float x = UV.x;
	float y = UV.y;

	// Keep the fabric attached to the pole while allowing
	// stronger movement toward the free edge.
	float edge_mask = pow(x, 1.45);

	// Smooth wind gust variations.
	float gust = 0.75
		+ 0.25 * sin(TIME * wind_frequency)
		+ 0.12 * sin(TIME * wind_frequency * 0.47 + 1.8);

	// Main wave propagating from the pole toward the free edge.
	float phase = TIME * wave_speed - x * 7.0;

	float main_wave = sin(phase + y * 1.8);

	// Secondary wave creates more complex fabric folds.
	float secondary_wave = sin(
		TIME * wave_speed * 0.72
		- x * 11.0
		+ y * 3.2
	);

	// Small irregular fabric movements.
	float detail_wave = sin(
		TIME * wave_speed * 1.8
		- x * 19.0
		+ y * 5.0
	);

	// Combine all wave components into the final displacement.
	float displacement = (
		main_wave * 0.65
		+ secondary_wave * 0.25
		+ detail_wave * detail_strength
	) * wave_strength * edge_mask * gust;

	// Move the fabric forward and backward.
	VERTEX.z += displacement;

	// Add subtle vertical movement to simulate soft fabric.
	VERTEX.y += (
		sin(phase - x * 2.0 + y * 2.5)
		* wave_strength
		* 0.16
		* edge_mask
		* gust
	);
}

void fragment() {
	float x = UV.x;
	float y = UV.y;

	// Add subtle lighting variations along the fabric folds.
	float folds = sin(
		x * 22.0
		- TIME * wave_speed
		+ y * 2.0
	);

	float lighting = 0.88 + folds * 0.12;

	vec3 color = flag_color.rgb * lighting;

	ALBEDO = color;
	EMISSION = color * glow_strength;
}
"""
	return shader


func _process(_delta: float) -> void:
	if _flag_material == null:
		return
	_flag_material.set_shader_parameter("flag_color", flag_color)
	_flag_material.set_shader_parameter("glow_strength", glow_strength)
	_flag_material.set_shader_parameter("wave_strength", wave_strength)
	_flag_material.set_shader_parameter("wave_speed", wave_speed)
