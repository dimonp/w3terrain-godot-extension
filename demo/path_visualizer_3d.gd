
class_name PathVisualizer3D
extends Node3D

var _grid_utils: MapGridUtils

# HeightMap collision shape used to calculate route positions.
@export var collision_shape: CollisionShape3D

# Ribbon settings.
@export_group("Ribbon")
@export_range(0.1, 100.0, 1.0) var ribbon_width: float = 50.0
@export_range(0.001, 1.0, 0.001) var surface_offset: float = 1.0
@export_range(0.5, 50.0, 0.1) var arrow_spacing: float = 20.0
@export var ribbon_color := Color(0.05, 0.45, 1.0, 0.28)
@export var arrow_color := Color(0.3, 0.85, 1.0, 0.95)
@export_range(0.0, 10.0, 0.1) var glow_strength: float = 2.5
@export_range(1.0, 5.0, 0.1) var miter_limit: float = 2.5
@export_range(-50.0, 50.0, 0.1) var arrow_speed: float = 0.0

# Marker animation settings.
@export_group("Marker Animation")
@export_range(0.1, 5.0, 0.1) var marker_pulse_speed: float = 2.0
@export_range(-5.0, 5.0, 0.1) var marker_rotation_speed: float = 1.0
@export_range(0.1, 5.0, 0.1) var marker_wave_speed: float = 0.5

# Marker geometry settings.
@export_group("Marker Geometry")
@export_range(1.0, 100.0, 1.0) var marker_radius: float = 12.0
@export_range(1.0, 50.0, 0.5) var marker_ring_spacing: float = 8.0
@export_range(0.1, 5.0, 0.1) var marker_ring_width: float = 1.0
@export_range(1, 8, 1) var marker_ring_count: int = 3

# Marker colors.
@export_group("Marker Colors")
@export var start_marker_color := Color(0.1, 1.0, 0.3, 1.0)
@export var end_marker_color := Color(1.0, 0.15, 0.1, 1.0)


var _start_marker: MeshInstance3D
var _end_marker: MeshInstance3D

var _mesh_instance: MeshInstance3D

var _ribbon_material: ShaderMaterial
var _marker_material: ShaderMaterial

var _height_map: HeightMapShape3D
var _heights: PackedFloat32Array

var _map_width: int
var _map_depth: int


func _ready() -> void:
	_mesh_instance = MeshInstance3D.new()
	add_child(_mesh_instance)

	_initialize_materials()

	# Call initialize() after creating MapGridUtils for the heightmap.


# Creates and initializes all shared shader materials.
func _initialize_materials() -> void:
	var ribbon_shader := preload(
		"res://assets/shaders/path_ribbon.gdshader"
	)

	var marker_shader := preload(
		"res://assets/shaders/path_marker.gdshader"
	)

	# Initialize the ribbon material.
	_ribbon_material = ShaderMaterial.new()
	_ribbon_material.shader = ribbon_shader

	_ribbon_material.set_shader_parameter("ribbon_color", ribbon_color)
	_ribbon_material.set_shader_parameter("arrow_color", arrow_color)
	_ribbon_material.set_shader_parameter("arrow_spacing", arrow_spacing)
	_ribbon_material.set_shader_parameter("glow_strength", glow_strength)
	_ribbon_material.set_shader_parameter("arrow_speed", arrow_speed)

	# Initialize the shared marker material.
	_marker_material = ShaderMaterial.new()
	_marker_material.shader = marker_shader

	_marker_material.set_shader_parameter("glow_strength", glow_strength)
	_marker_material.set_shader_parameter("pulse_speed", marker_pulse_speed)
	_marker_material.set_shader_parameter("rotation_speed", marker_rotation_speed)
	_marker_material.set_shader_parameter("wave_speed", marker_wave_speed)
	_marker_material.set_shader_parameter("ring_width", marker_ring_width)
	_marker_material.set_shader_parameter("ring_count", float(marker_ring_count))


# Initializes the visualizer with a HeightMapShape3D.
func initialize(
	shape_node: CollisionShape3D,
	grid_utils: MapGridUtils
) -> bool:
	if shape_node == null:
		push_error("PathVisualizer3D: CollisionShape3D is null.")
		return false

	if not shape_node.shape is HeightMapShape3D:
		push_error("PathVisualizer3D: Expected HeightMapShape3D.")
		return false

	if grid_utils == null:
		push_error("PathVisualizer3D: MapGridUtils is null.")
		return false

	var height_map := shape_node.shape as HeightMapShape3D
	var map_width := height_map.map_width
	var map_depth := height_map.map_depth

	if map_width <= 0 or map_depth <= 0:
		push_error("PathVisualizer3D: Invalid heightmap dimensions.")
		return false

	if grid_utils.width != map_width or grid_utils.depth != map_depth:
		push_error("PathVisualizer3D: MapGridUtils dimensions do not match the heightmap.")
		return false

	var heights := height_map.map_data

	if heights.size() != map_width * map_depth:
		push_error("PathVisualizer3D: Invalid heightmap data.")
		return false

	collision_shape = shape_node
	_height_map = height_map
	_map_width = map_width
	_map_depth = map_depth
	_heights = heights
	_grid_utils = grid_utils

	return true


# Displays a route defined by HeightMap grid coordinates.
func show_path(path: Array[Vector2i]) -> bool:
	if _height_map == null or _grid_utils == null:
		push_error("PathVisualizer3D: Call initialize() before show_path().")
		return false

	var points := PackedVector3Array()

	for grid_point in path:
		# Stop if the grid coordinate is outside the heightmap.
		if not _grid_utils.is_valid(grid_point):
			break

		# Convert the grid coordinate to the heightmap array index.
		var index := _grid_utils.to_index(grid_point)
		var map_y := index / _map_width
		var height := _heights[index]

		# NaN indicates that no terrain surface exists at this point.
		if is_nan(height):
			break

		# Calculate the point in HeightMap local coordinates.
		var local_position := Vector3(
			float(grid_point.x) - float(_map_width - 1) * 0.5,
			height,
			float(map_y) - float(_map_depth - 1) * 0.5
		)

		# Convert the point into world coordinates.
		var world_position := (
			collision_shape.global_transform * local_position
		)

		var world_up := (
			collision_shape.global_transform.basis.y.normalized()
		)

		world_position += world_up * surface_offset

		# Convert the point into PathVisualizer local coordinates.
		var visualizer_position := (
			global_transform.affine_inverse() * world_position
		)

		points.append(visualizer_position)

	# Build the route only if at least two valid points remain.
	if points.size() >= 2:
		_build_ribbon(points)
	else:
		clear_path()

	return true

# Removes the route and endpoint markers.
func clear_path() -> void:
	if _mesh_instance != null:
		_mesh_instance.mesh = null

	_clear_endpoint_markers()


# Builds the ribbon geometry along the route.
func _build_ribbon(points: PackedVector3Array) -> void:
	var count := points.size()

	if count < 2:
		clear_path()
		return

	# Get the terrain normal in visualizer local coordinates.
	var up := (
		global_transform.basis.inverse()
		* collision_shape.global_transform.basis.y
	).normalized()

	var left := PackedVector3Array()
	var right := PackedVector3Array()
	var distances := PackedFloat32Array()

	distances.resize(count)
	distances[0] = 0.0

	# Calculate cumulative route distances.
	for i in range(1, count):
		distances[i] = (
			distances[i - 1]
			+ points[i].distance_to(points[i - 1])
		)

	# Calculate the left and right ribbon edges.
	for i in range(count):
		var tangent: Vector3

		if i == 0:
			tangent = points[1] - points[0]
		elif i == count - 1:
			tangent = points[i] - points[i - 1]
		else:
			tangent = points[i + 1] - points[i - 1]

		tangent = tangent.normalized()

		var side := up.cross(tangent).normalized()

		if side.length_squared() < 0.0001:
			side = Vector3.RIGHT

		var width_scale := 1.0

		# Calculate the miter direction at intermediate points.
		if i > 0 and i < count - 1:
			var tangent_a := (
				points[i] - points[i - 1]
			).normalized()

			var tangent_b := (
				points[i + 1] - points[i]
			).normalized()

			var side_a := up.cross(tangent_a).normalized()
			var side_b := up.cross(tangent_b).normalized()

			var miter := side_a + side_b

			if miter.length_squared() > 0.0001:
				miter = miter.normalized()
				side = miter

				var denominator := absf(miter.dot(side_b))

				width_scale = minf(
					1.0 / maxf(denominator, 0.001),
					miter_limit
				)

		var half_width := ribbon_width * 0.5 * width_scale

		left.append(points[i] - side * half_width)
		right.append(points[i] + side * half_width)

	_create_mesh(left, right, distances)

	_build_endpoint_markers(
		points[0],
		points[count - 1]
	)


# Creates the ribbon ArrayMesh.
func _create_mesh(
	left: PackedVector3Array,
	right: PackedVector3Array,
	distances: PackedFloat32Array
) -> void:
	var count := left.size()

	if count < 2:
		return

	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	# Create two vertices and UV coordinates for each route point.
	for i in range(count):
		vertices.append(left[i])
		vertices.append(right[i])

		uvs.append(Vector2(distances[i], 0.0))
		uvs.append(Vector2(distances[i], 1.0))

	# Connect adjacent route segments.
	for i in range(count - 1):
		var a := i * 2

		indices.append_array([
			a, a + 2, a + 1,
			a + 1, a + 2, a + 3
		])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)

	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()

	mesh.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES,
		arrays
	)

	mesh.surface_set_material(0, _ribbon_material)
	_mesh_instance.mesh = mesh


# Creates markers at the beginning and end of the route.
func _build_endpoint_markers(
	start_point: Vector3,
	end_point: Vector3
) -> void:
	_clear_endpoint_markers()

	_start_marker = _create_ring_marker(
		start_point,
		start_marker_color
	)

	_end_marker = _create_ring_marker(
		end_point,
		end_marker_color
	)


# Removes existing endpoint markers.
func _clear_endpoint_markers() -> void:
	if is_instance_valid(_start_marker):
		_start_marker.queue_free()

	if is_instance_valid(_end_marker):
		_end_marker.queue_free()

	_start_marker = null
	_end_marker = null


# Creates a flat animated marker aligned with the terrain surface.
func _create_ring_marker(
	center: Vector3,
	color: Color
) -> MeshInstance3D:
	var marker := MeshInstance3D.new()
	add_child(marker)

	# Calculate marker axes in world space.
	var world_up := (
		collision_shape.global_transform.basis.y.normalized()
	)

	var reference := Vector3.FORWARD

	if absf(world_up.dot(reference)) > 0.95:
		reference = Vector3.RIGHT

	var axis_x_world := world_up.cross(reference).normalized()
	var axis_z_world := world_up.cross(axis_x_world).normalized()

	# Convert world-space offsets into visualizer local coordinates.
	var inverse_basis := global_transform.basis.inverse()

	var extent := (
		marker_radius
		+ float(marker_ring_count) * marker_ring_spacing
	)

	var offset_x := inverse_basis * (axis_x_world * extent)
	var offset_z := inverse_basis * (axis_z_world * extent)

	var surface_offset_local := (
		inverse_basis * (world_up * 0.05)
	)

	# Create a square surface with normalized UV coordinates.
	var vertices := PackedVector3Array([
		center + surface_offset_local - offset_x - offset_z,
		center + surface_offset_local + offset_x - offset_z,
		center + surface_offset_local + offset_x + offset_z,
		center + surface_offset_local - offset_x + offset_z
	])

	var uvs := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(1.0, 1.0),
		Vector2(0.0, 1.0)
	])

	var indices := PackedInt32Array([
		0, 1, 2,
		0, 2, 3
	])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)

	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()

	mesh.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES,
		arrays
	)

	marker.mesh = mesh

	# Create an independent material so each marker keeps its own color.
	var material := _marker_material.duplicate() as ShaderMaterial

	_setup_marker_material(material, color)

	marker.material_override = material
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	return marker


# Configures all shader parameters for an individual marker.
func _setup_marker_material(
	material: ShaderMaterial,
	color: Color
) -> void:
	var extent := (
		marker_radius
		+ float(marker_ring_count) * marker_ring_spacing
	)

	var diameter := extent * 2.0

	material.set_shader_parameter("marker_color", color)
	material.set_shader_parameter("glow_strength", glow_strength)
	material.set_shader_parameter("pulse_speed", marker_pulse_speed)
	material.set_shader_parameter("rotation_speed", marker_rotation_speed)
	material.set_shader_parameter("wave_speed", marker_wave_speed)

	material.set_shader_parameter(
		"base_radius",
		marker_radius / diameter
	)

	material.set_shader_parameter(
		"ring_spacing",
		marker_ring_spacing / diameter
	)

	material.set_shader_parameter(
		"ring_width",
		marker_ring_width / diameter
	)

	material.set_shader_parameter(
		"ring_count",
		float(marker_ring_count)
	)


# Refreshes materials without rebuilding route geometry.
func refresh_material() -> void:
	_initialize_materials()

	# Update the ribbon material.
	if _mesh_instance != null and _mesh_instance.mesh != null:
		_mesh_instance.mesh.surface_set_material(
			0,
			_ribbon_material
		)

	# Update the start marker material.
	if is_instance_valid(_start_marker):
		var material := _marker_material.duplicate() as ShaderMaterial
		_setup_marker_material(material, start_marker_color)
		_start_marker.material_override = material

	# Update the end marker material.
	if is_instance_valid(_end_marker):
		var material := _marker_material.duplicate() as ShaderMaterial
		_setup_marker_material(material, end_marker_color)
		_end_marker.material_override = material
