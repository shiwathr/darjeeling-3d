class_name ParkedCars
extends Node3D
## Cars parked at the roadside near the player, which the player can get into.
## Each spot always has the same car, so the town feels the same when you come back.

const COLORS := [
	Color(0.80, 0.16, 0.14), Color(0.88, 0.88, 0.90), Color(0.18, 0.30, 0.52),
	Color(0.55, 0.57, 0.60), Color(0.86, 0.66, 0.14), Color(0.16, 0.34, 0.24),
]
const SPACING_POINTS := 5
const NEAR_M := 28.0
const FAR_M := 170.0
const FORGET_M := 230.0
const CLEAR_OF_STOPS_M := 16.0
const CLEAR_OF_JUNCTIONS_M := 12.0
const LEFT_BEHIND_MAX := 4

var _target: Node3D
var _cars: Array[Dictionary] = []  # {node, kind, color, key, mine}
var _used: Dictionary = {}
var _spots: Dictionary = {}  # chunk -> parking spots
var _timer: float = 0.0
var _box: BoxShape3D


func _ready() -> void:
	_box = BoxShape3D.new()
	_box.size = Vector3(1.7, 1.0, 3.9)


func set_target(node: Node3D) -> void:
	_target = node


func _physics_process(delta: float) -> void:
	if _target == null:
		return
	_timer += delta
	if _timer >= 0.5:
		_timer = 0.0
		_maintain()


func nearest(pos: Vector3, radius: float) -> Dictionary:
	var best := {}
	for car in _cars:
		var d: float = car["node"].global_position.distance_to(pos)
		if d < radius:
			radius = d
			best = car
	return best


func take(car: Dictionary) -> void:
	_used[car["key"]] = true
	car["node"].queue_free()
	_cars.erase(car)


## Leaves a car standing where the player got out of it.
func leave(kind: String, color: Color, at: Transform3D, mine: bool) -> void:
	_add(kind, color, at, "left_%d" % Time.get_ticks_usec(), mine)
	var left := _cars.filter(func(c): return String(c["key"]).begins_with("left_") and not c["mine"])
	if left.size() > LEFT_BEHIND_MAX:
		take(left[0])


func remove_mine() -> void:
	for car in _cars.filter(func(c): return c["mine"]):
		take(car)


func find_mine() -> Dictionary:
	for car in _cars:
		if car["mine"]:
			return car
	return {}


## Keeps mission stops free of parked cars that are in the way.
func clear_around(pos: Vector3, radius: float) -> void:
	for car in _cars.filter(func(c): return not c["mine"] and c["node"].global_position.distance_to(pos) < radius):
		take(car)


func _add(kind: String, color: Color, at: Transform3D, key: String, mine: bool) -> void:
	var body := StaticBody3D.new()
	body.name = "ParkedCar"
	body.collision_layer = PathCar.LAYER
	body.collision_mask = 0
	if kind == "taxi":
		var visuals := TaxiVisuals.new()
		body.add_child(visuals)
		visuals.build_taxi_meshes(GameConfig.get_paint_info())
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = CarMesh.get_mesh(kind, color)
		body.add_child(mi)
	CarMesh.add_shape(body)
	add_child(body)
	body.global_transform = at
	_cars.append({"node": body, "kind": kind, "color": color, "key": key, "mine": mine})


func _maintain() -> void:
	var here := _target.global_position
	for i in range(_cars.size() - 1, -1, -1):
		var car := _cars[i]
		if not car["mine"] and car["node"].global_position.distance_to(here) > FORGET_M:
			car["node"].queue_free()
			_cars.remove_at(i)
	if _cars.size() >= (7 if GameConfig.is_phone else 14):
		return
	var chunk := WorldDatabase.get_chunk_coords(here)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for spot in _spots_in(chunk.x + dx, chunk.y + dz):
				var d: float = spot["pos"].distance_to(here)
				if d < NEAR_M or d > FAR_M or _used.has(spot["key"]) or _is_out(spot["key"]):
					continue
				if not _is_free(spot):
					_used[spot["key"]] = true
					continue
				var pick := hash(spot["key"])
				_add(["hatch", "hatch", "sedan", "jeep"][pick % 4], COLORS[(pick / 7) % COLORS.size()], Transform3D(spot["basis"], spot["pos"]), spot["key"], false)
				return  # One at a time keeps frames smooth


func _is_out(key: String) -> bool:
	for car in _cars:
		if car["key"] == key:
			return true
	return false


func _is_free(spot: Dictionary) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _box
	q.transform = Transform3D(spot["basis"], spot["pos"] + Vector3(0, 1.0, 0))
	q.collision_mask = 4 | 8 | PathCar.LAYER
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _spots_in(cx: int, cz: int) -> Array:
	var chunk_key := Vector2i(cx, cz)
	if _spots.has(chunk_key):
		return _spots[chunk_key]
	var out: Array = []
	for road in WorldDatabase.load_chunk_data(cx, cz).get("roads", []):
		if not bool(road.get("drivable", false)) or float(road.get("width_m", 0.0)) < 5.5:
			continue
		var pts: Array = road["points"]
		for i in range(2, pts.size() - 2, SPACING_POINTS):
			var p := Vector3(pts[i][0], pts[i][1], pts[i][2])
			if WorldDatabase.get_chunk_coords(p) != chunk_key:
				continue
			var ahead := Vector3(pts[i + 1][0], pts[i + 1][1], pts[i + 1][2]) - p
			var left := Vector3(ahead.z, 0.0, -ahead.x).normalized()
			# Half on the shoulder, so the lane stays open
			var pos := p + left * (float(road["width_m"]) * 0.5 + 0.15) + Vector3(0.0, RoadBuilder.ROAD_DECK_OFFSET_M, 0.0)
			if _is_clear_of_stops(pos):
				out.append({"key": "%s:%d" % [road["id"], i], "pos": pos, "basis": Basis.looking_at(-ahead.normalized(), Vector3.UP)})
	_spots[chunk_key] = out
	return out


func _is_clear_of_stops(pos: Vector3) -> bool:
	for id in StoryMissions.place_ids():
		if StoryMissions.place_pos(id).distance_to(pos) < CLEAR_OF_STOPS_M:
			return false
	for p in WorldDatabase.road_graph["nodes"].values():
		if Vector2(float(p[0]) - pos.x, float(p[2]) - pos.z).length() < CLEAR_OF_JUNCTIONS_M:
			return false
	return true
