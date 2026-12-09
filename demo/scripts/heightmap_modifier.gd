class_name HeightMapModifier
extends RefCounted


const NORMAL_THRESHOLD := 0.1
const EPSILON := 0.00001


var _grid_utils: MapGridUtils
var _static_body: StaticBody3D


func initialize(
	grid_utils: MapGridUtils,
	static_body: StaticBody3D
) -> void:

	_grid_utils = grid_utils
	_static_body = static_body


func modify(
	source_data: PackedFloat32Array,
	bridges: Array[MeshInstance3D]
) -> PackedFloat32Array:
	var result := source_data.duplicate()
	var size := _grid_utils.get_size()

	# Отмечаем вершины, уже обработанные мостами.
	var bridge_mask := PackedByteArray()
	bridge_mask.resize(result.size())
	bridge_mask.fill(0)

	var body_inverse := _static_body.global_transform.affine_inverse()

	for bridge in bridges:
		if not is_instance_valid(bridge):
			continue

		if bridge.mesh == null:
			continue

		_apply_bridge(
			result,
			bridge_mask,
			bridge,
			body_inverse,
			size
		)

	return result


func _apply_bridge(
	data: PackedFloat32Array,
	bridge_mask: PackedByteArray,
	bridge: MeshInstance3D,
	body_inverse: Transform3D,
	size: Vector2i
) -> void:
	# Получаем все треугольники меша.
	var faces := bridge.mesh.get_faces()

	if faces.is_empty():
		return

	# Переводим вершины меша в систему координат карты.
	var mesh_to_body := body_inverse * bridge.global_transform

	for i in range(0, faces.size(), 3):
		var a := mesh_to_body * faces[i]
		var b := mesh_to_body * faces[i + 1]
		var c := mesh_to_body * faces[i + 2]

		_rasterize_triangle(
			data,
			bridge_mask,
			a,
			b,
			c,
			size
		)


func _rasterize_triangle(
	data: PackedFloat32Array,
	bridge_mask: PackedByteArray,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	size: Vector2i
) -> void:
	# Отсекаем вертикальные и почти вертикальные грани.
	# Они не являются поверхностью для навигации.
	var normal := (b - a).cross(c - a)

	if normal.length_squared() < EPSILON:
		return

	if absf(normal.y) / normal.length() < NORMAL_THRESHOLD:
		return

	# Преобразуем координаты в индексы сетки.
	var p0 := _body_to_grid(a, size)
	var p1 := _body_to_grid(b, size)
	var p2 := _body_to_grid(c, size)

	var area := (p1 - p0).cross(p2 - p0)

	if absf(area) < EPSILON:
		return

	# AABB треугольника.
	var min_x := clampi(
		floori(minf(p0.x, minf(p1.x, p2.x))),
		0,
		size.x - 1
	)

	var max_x := clampi(
		ceili(maxf(p0.x, maxf(p1.x, p2.x))),
		0,
		size.x - 1
	)

	var min_z := clampi(
		floori(minf(p0.y, minf(p1.y, p2.y))),
		0,
		size.y - 1
	)

	var max_z := clampi(
		ceili(maxf(p0.y, maxf(p1.y, p2.y))),
		0,
		size.y - 1
	)

	for z in range(min_z, max_z + 1):
		for x in range(min_x, max_x + 1):

			var point := Vector2(x, z)
			var weights := _get_barycentric(
				point,
				p0,
				p1,
				p2
			)

			if weights.x < -EPSILON:
				continue

			if weights.y < -EPSILON:
				continue

			if weights.z < -EPSILON:
				continue

			var height := (
				a.y * weights.x +
				b.y * weights.y +
				c.y * weights.z
			)

			var index := _grid_utils.to_index(Vector2i(x, z))

			if index < 0 or index >= data.size():
				continue

			# Если несколько мостов пересекаются,
			# оставляем верхнюю поверхность.
			if bridge_mask[index] == 0:
				data[index] = height
				bridge_mask[index] = 1
			else:
				data[index] = maxf(data[index], height)


func _body_to_grid(
	point: Vector3,
	size: Vector2i
) -> Vector2:
	var center_x := (size.x - 1) * 0.5
	var center_z := (size.y - 1) * 0.5

	return Vector2(
		point.x + center_x,
		center_z - point.z
	)


func _get_barycentric(
	p: Vector2,
	a: Vector2,
	b: Vector2,
	c: Vector2
) -> Vector3:
	var denominator := (b - a).cross(c - a)

	if absf(denominator) < EPSILON:
		return Vector3(-1, -1, -1)

	var w0 := (b - p).cross(c - p) / denominator
	var w1 := (c - p).cross(a - p) / denominator
	var w2 := 1.0 - w0 - w1

	return Vector3(w0, w1, w2)
