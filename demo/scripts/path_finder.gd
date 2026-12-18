
class_name PathFinder
extends RefCounted

const SQRT2: float = 1.41421356237
const INF_COST: float = 1.0e30

# Movement directions: 8 neighboring cells.
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(-1, -1)
]


var _width: int
var _depth: int

var _grid_utils: MapGridUtils
var _heights: PackedFloat32Array

var _g_score: PackedFloat32Array
var _parent: PackedInt32Array
var _closed: PackedByteArray

# Binary min-heap.
# x = node index
# y = stored f-score (g + h)
var _heap: Array[Vector2] = []


# --------------------------------------------------
# PUBLIC API
# --------------------------------------------------

func initialize(
	shape: HeightMapShape3D,
	grid_utils: MapGridUtils
) -> bool:
	if shape == null:
		push_error("PathFinder: HeightMapShape3D is null.")
		return false

	if grid_utils == null:
		push_error("PathFinder: MapGridUtils is null.")
		return false

	_width = shape.map_width
	_depth = shape.map_depth

	if _width <= 0 or _depth <= 0:
		push_error("PathFinder: Invalid heightmap dimensions.")
		return false

	if grid_utils.width != _width or grid_utils.depth != _depth:
		push_error("PathFinder: MapGridUtils dimensions do not match the heightmap.")
		return false

	_heights = shape.map_data

	if _heights.size() != _width * _depth:
		push_error("PathFinder: Invalid heightmap data.")
		return false

	_grid_utils = grid_utils
	return true


func find_path(
	start: Vector2i,
	goal: Vector2i,
	max_step_height: float = INF,
	height_cost_multiplier: float = 0.0
) -> Array[Vector2i]:

	if _grid_utils == null or _heights.is_empty():
		return []

	# Negative weights could create negative movement costs and break A*.
	var height_weight := maxf(height_cost_multiplier, 0.0)

	if not _in_bounds(start) or not _in_bounds(goal):
		return []

	var start_id: int = _to_index(start)
	var goal_id: int = _to_index(goal)

	if not _is_walkable(start_id) or not _is_walkable(goal_id):
		return []

	if start_id == goal_id:
		return [start]

	# Initialize working arrays.
	var total: int = _width * _depth

	_g_score = PackedFloat32Array()
	_g_score.resize(total)
	_g_score.fill(INF_COST)

	_parent = PackedInt32Array()
	_parent.resize(total)
	_parent.fill(-1)

	_closed = PackedByteArray()
	_closed.resize(total)
	_closed.fill(0)

	_heap.clear()

	_g_score[start_id] = 0.0

	_heap_push(Vector2(
		float(start_id),
		_heuristic(start, goal)
	))

	# Main A* search loop.
	while not _heap.is_empty():
		var current_item: Vector2 = _heap_pop()

		var current_id: int = int(current_item.x)
		var current_f: float = current_item.y

		# Skip outdated heap entries.
		var expected_f: float = (
			_g_score[current_id]
			+ _heuristic(_to_coord(current_id), goal)
		)

		if current_f > expected_f + 0.0001:
			continue

		if _closed[current_id] == 1:
			continue

		if current_id == goal_id:
			return _reconstruct_path(start_id, goal_id)

		_closed[current_id] = 1

		var current_pos: Vector2i = _to_coord(current_id)
		var current_height: float = _heights[current_id]

		# Check all neighboring cells.
		for direction in DIRECTIONS:
			var next_pos: Vector2i = current_pos + direction

			if not _in_bounds(next_pos):
				continue

			var next_id: int = _to_index(next_pos)

			if _closed[next_id] == 1:
				continue

			if not _is_walkable(next_id):
				continue

			var next_height: float = _heights[next_id]

			var height_delta: float = absf(
				next_height - current_height
			)

			# Check the maximum allowed height difference.
			if height_delta > max_step_height:
				continue

			var diagonal: bool = (
				direction.x != 0 and direction.y != 0
			)

			# Prevent diagonal movement through blocked corners.
			if diagonal:
				var side_a: Vector2i = Vector2i(
					current_pos.x + direction.x,
					current_pos.y
				)

				var side_b: Vector2i = Vector2i(
					current_pos.x,
					current_pos.y + direction.y
				)

				if not _is_walkable(_to_index(side_a)):
					continue

				if not _is_walkable(_to_index(side_b)):
					continue

			# Calculate the geometric movement cost.
			var move_cost: float = SQRT2 if diagonal else 1.0

			# Add an optional penalty for height differences.
			move_cost += height_delta * height_weight

			var tentative_g: float = (
				_g_score[current_id] + move_cost
			)

			if tentative_g >= _g_score[next_id]:
				continue

			_parent[next_id] = current_id
			_g_score[next_id] = tentative_g

			var f_score: float = (
				tentative_g + _heuristic(next_pos, goal)
			)

			_heap_push(Vector2(
				float(next_id),
				f_score
			))

	# No path was found.
	return []


# --------------------------------------------------
# GRID UTILITIES
# --------------------------------------------------
func _in_bounds(pos: Vector2i) -> bool:
	return _grid_utils.is_valid(pos)


func _to_index(pos: Vector2i) -> int:
	return _grid_utils.to_index(pos)


func _to_coord(index: int) -> Vector2i:
	return _grid_utils.to_coord(index)


func _is_walkable(index: int) -> bool:
	return not is_nan(_heights[index])


# --------------------------------------------------
# A* HEURISTIC
# --------------------------------------------------

func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx: float = absf(float(a.x - b.x))
	var dy: float = absf(float(a.y - b.y))

	# Calculate octile distance for 8-directional movement.
	var diagonal: float = minf(dx, dy)
	var straight: float = maxf(dx, dy) - diagonal

	return diagonal * SQRT2 + straight


# --------------------------------------------------
# PATH RECONSTRUCTION
# --------------------------------------------------

func _reconstruct_path(
	start_id: int,
	goal_id: int
) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var current: int = goal_id

	while current != -1:
		result.push_back(_to_coord(current))

		if current == start_id:
			break

		current = _parent[current]

	result.reverse()

	return result


# --------------------------------------------------
# BINARY MIN HEAP
# --------------------------------------------------

func _heap_push(item: Vector2) -> void:
	_heap.push_back(item)
	var index: int = _heap.size() - 1

	while index > 0:
		var parent_index: int = (index - 1) / 2

		if _heap[parent_index].y <= _heap[index].y:
			break

		var temp: Vector2 = _heap[parent_index]

		_heap[parent_index] = _heap[index]
		_heap[index] = temp

		index = parent_index


func _heap_pop() -> Vector2:
	var result: Vector2 = _heap[0]
	var last: Vector2 = _heap.pop_back()

	if _heap.is_empty():
		return result

	_heap[0] = last

	var index: int = 0

	while true:
		var left: int = index * 2 + 1
		var right: int = left + 1

		var smallest: int = index

		if (
			left < _heap.size()
			and _heap[left].y < _heap[smallest].y
		):
			smallest = left

		if (
			right < _heap.size()
			and _heap[right].y < _heap[smallest].y
		):
			smallest = right

		if smallest == index:
			break

		var temp: Vector2 = _heap[index]

		_heap[index] = _heap[smallest]
		_heap[smallest] = temp

		index = smallest

	return result
