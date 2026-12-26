class_name PoliceManager
extends Node3D
## Wanted level from 0 to 3 stars. Jeeps follow the player's own trail, so they can go wherever the player drove.
## Staying out of their sight long enough loses them; letting one stay close gets the player caught.

signal wanted_changed(stars: int, hidden: bool)
signal crime_reported(reason: String)
signal caught_progress(share: float)
signal busted(stars: int)
signal escaped

const MAX_STARS := 3
const SPEED_MS := [0.0, 8.5, 10.0, 11.5]
const TRAIL_STEP_M := 3.0
const TRAIL_MAX := 260
const SPAWN_BEHIND_M := 75.0
const SPAWN_EVERY_SEC := 2.5
const KEEP_GAP_M := 5.2
const CAUGHT_RANGE_M := 9.0
const CAUGHT_RANGE_FOOT_M := 6.5
const CAUGHT_BELOW_KMH := 25.0
const CAUGHT_SEC := 7.0
const CAUGHT_STOPPED_SEC := 3.0
const SEARCH_SPEED_SHARE := 0.35
const FIND_SEC := 20.0
const FROM_AHEAD_AFTER_SEC := 8.0
const LEAVE_BEHIND_M := 60.0

var stars: int = 0
var enabled: bool = false

var _target: Node3D
var _trail: PackedVector3Array = PackedVector3Array()
var _trail_start: int = 0  # Index of _trail[0] since the chase began, as old points are dropped
var _seen_at: int = 0      # Trail index where the player was last seen
var _jeeps: Array[Dictionary] = []  # {car, trail_i}: trail_i is -1 until its first path is done
var _leaving: Array[PathCar] = []
var _spawn_timer: float = 0.0
var _look_timer: float = 0.0
var _hidden_sec: float = 0.0
var _been_seen: bool = false  # Hiding only counts once they have found the player, or had time to
var _chase_sec: float = 0.0
var _caught: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func set_target(node: Node3D) -> void:
	_target = node


func hide_seconds() -> float:
	return 6.0 + 3.0 * stars


func add_star(reason: String) -> void:
	if enabled and stars < MAX_STARS:
		set_wanted(stars + 1)
		emit_signal("crime_reported", reason)


func set_wanted(count: int) -> void:
	if count > 0 and stars == 0:
		_hidden_sec = 0.0
		_been_seen = false
		_chase_sec = 0.0
		_caught = 0.0
		_spawn_timer = SPAWN_EVERY_SEC
		_seen_at = _trail_end()
	stars = clampi(count, 0, MAX_STARS)
	AudioManager.set_siren(stars > 0)
	if stars == 0:
		for jeep in _jeeps:
			jeep["car"].stop_flashing()
			jeep["car"].collision_layer = 0  # Must not block the road once it has given up
			_leaving.append(jeep["car"])
		_jeeps.clear()
		_caught = 0.0
		emit_signal("caught_progress", 0.0)
	emit_signal("wanted_changed", stars, false)


## Removes everything at once, for example when a mission restarts somewhere else.
func reset() -> void:
	set_wanted(0)
	for car in _leaving:
		car.queue_free()
	_leaving.clear()
	_trail = PackedVector3Array()
	_trail_start = 0


func nearest_jeep_m() -> float:
	var best := 1e9
	for jeep in _jeeps:
		best = minf(best, jeep["car"].global_position.distance_to(_target.global_position))
	return best


func jeep_positions() -> Array:
	return _jeeps.map(func(j): return j["car"].global_position)


func _physics_process(delta: float) -> void:
	if _target == null or not enabled:
		return
	_record_trail()
	_let_leave()
	if stars == 0:
		return
	_spawn_timer += delta
	if _jeeps.size() < stars and _spawn_timer >= SPAWN_EVERY_SEC:
		_spawn_timer = 0.0
		_spawn_jeep()
	_look_timer += delta
	if _look_timer >= 0.25:
		_look(_look_timer)
		_look_timer = 0.0
		if stars == 0:
			return
	for jeep in _jeeps:
		_drive(jeep, delta)
	_update_caught(delta)


func _trail_end() -> int:
	return _trail_start + _trail.size() - 1


func _record_trail() -> void:
	var here := _target.global_position
	if not _trail.is_empty():
		var gap := _trail[_trail.size() - 1].distance_to(here)
		if gap < TRAIL_STEP_M:
			return
		if gap > 40.0:  # Moved by a reset or a new mission
			_trail = PackedVector3Array()
			_trail_start = 0
			_seen_at = 0
			for jeep in _jeeps:
				jeep["car"].queue_free()
			_jeeps.clear()
	_trail.append(here)
	if _trail.size() > TRAIL_MAX:
		_trail = _trail.slice(1)
		_trail_start += 1


func _spawn_jeep() -> void:
	var start := _spawn_on_trail()
	if start < 0:
		var road := _spawn_path()
		if road.is_empty():
			return
		_add_jeep(road, -1)
	else:
		_add_jeep(PackedVector3Array([_trail[start], _trail[start + 1]]), _trail_start + start + 1)


func _add_jeep(points: PackedVector3Array, trail_i: int) -> void:
	var car := PathCar.create("police", Color(0.92, 0.93, 0.95))
	add_child(car)
	car.set_path(points)
	_jeeps.append({"car": car, "trail_i": trail_i, "join": _trail_end()})


## Far enough back along the player's trail, or -1 when the trail is too short.
func _spawn_on_trail() -> int:
	var walked := 0.0
	for i in range(_trail.size() - 1, 0, -1):
		walked += _trail[i].distance_to(_trail[i - 1])
		if walked > SPAWN_BEHIND_M and _jeeps.all(func(j): return j["car"].global_position.distance_to(_trail[i - 1]) > 9.0):
			return i - 1
	return -1


## A road into the player's position from a junction nearby, arriving from behind if there is one.
func _spawn_path() -> PackedVector3Array:
	var here := _target.global_position
	var ids: Array = WorldDatabase.road_graph.get("main_component_node_ids", [])
	var near := ids.filter(func(id):
		var d := RoutePlanner.get_node_pos(String(id)).distance_to(here)
		return d > 60.0 and d < 220.0
	)
	var fwd := _target.global_transform.basis.z
	var fallback := PackedVector3Array()
	near.shuffle()
	for id in near.slice(0, 8):
		var pts: PackedVector3Array = RoutePlanner.find_route(RoutePlanner.get_node_pos(String(id)), here)["points"]
		if pts.size() > 2 and RoutePlanner.path_length(pts) < 420.0:
			for i in range(pts.size()):
				pts[i].y += RoadBuilder.ROAD_DECK_OFFSET_M
			if (pts[pts.size() - 1] - pts[pts.size() - 2]).dot(fwd) > 0.0:
				return pts
			fallback = pts
	return fallback if _chase_sec > FROM_AHEAD_AFTER_SEC else PackedVector3Array()


func _drive(jeep: Dictionary, delta: float) -> void:
	var car: PathCar = jeep["car"]
	car.flash(delta)
	if car.at_end():
		if jeep["trail_i"] < 0:
			jeep["trail_i"] = jeep["join"]
		jeep["trail_i"] = maxi(jeep["trail_i"], _trail_start)
		if jeep["trail_i"] > _trail_end():
			return
		car.path = PackedVector3Array([_trail[jeep["trail_i"] - _trail_start]])
		car.path_i = 0
		jeep["trail_i"] += 1
	var here := _target.global_position
	var gap := car.global_position.distance_to(here)
	if gap < KEEP_GAP_M:
		return
	for other in _jeeps:
		if other != jeep:
			var to: Vector3 = other["car"].global_position - car.global_position
			if to.length() < 6.0 and to.dot(car.global_transform.basis.z) > 0.0 and other["car"].global_position.distance_to(here) < gap:
				return
	var speed: float = SPEED_MS[stars] * car.bend_factor()
	if jeep["trail_i"] > _seen_at + 3:
		speed *= SEARCH_SPEED_SHARE  # Lost sight here: look around slowly
	car.drive(speed * delta, delta)


func _look(elapsed: float) -> void:
	var seen := false
	for jeep in _jeeps:
		if _can_see(jeep["car"]):
			seen = true
			_cut_across(jeep)
	_chase_sec += elapsed
	var was_hidden := _hidden_sec > 0.0
	if seen:
		_seen_at = _trail_end()
		_hidden_sec = 0.0
		_been_seen = true
	elif _been_seen or _chase_sec > FIND_SEC:
		_hidden_sec += elapsed
		if _hidden_sec >= hide_seconds():
			set_wanted(0)
			emit_signal("escaped")
			return
	if was_hidden != (_hidden_sec > 0.0):
		emit_signal("wanted_changed", stars, _hidden_sec > 0.0)


## When the player turns back past a jeep, skip the part of the trail it no longer needs.
func _cut_across(jeep: Dictionary) -> void:
	if jeep["trail_i"] < 0 and _trail.size() < 4:
		return
	var at: Vector3 = jeep["car"].global_position
	for i in range(_trail.size() - 1, maxi(-1, jeep["trail_i"] - _trail_start), -1):
		if _trail[i].distance_to(at) < 5.0:
			jeep["trail_i"] = _trail_start + i
			jeep["car"].path = PackedVector3Array()
			jeep["car"].path_i = 0
			return


func sight_range_m() -> float:
	var reach := 95.0
	match GameConfig.weather_preset:
		GameConfig.WeatherPreset.HEAVY_FOG: reach = 42.0
		GameConfig.WeatherPreset.RAIN: reach = 70.0
	var car := _target as VehicleBase
	if GameConfig.time_preset == GameConfig.TimePreset.NIGHT and (car == null or not car.headlights_on):
		reach *= 0.6
	if car == null:
		reach *= 0.7  # A person is harder to spot than a car
	return reach


func _can_see(car: PathCar) -> bool:
	var eye := car.global_position + Vector3(0, 1.7, 0)
	var goal := _target.global_position + Vector3(0, 1.3, 0)
	if eye.distance_to(goal) > sight_range_m():
		return false
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, 1 | 4)).is_empty()


func _update_caught(delta: float) -> void:
	var on_foot := not _target is VehicleBase
	var speed_kmh: float = 0.0 if on_foot else _target.linear_velocity.length() * 3.6
	var close := nearest_jeep_m() < (CAUGHT_RANGE_FOOT_M if on_foot else CAUGHT_RANGE_M)
	if close and (on_foot or speed_kmh < CAUGHT_BELOW_KMH):
		_caught += delta / (CAUGHT_STOPPED_SEC if on_foot or speed_kmh < 5.0 else CAUGHT_SEC)
	else:
		_caught = maxf(0.0, _caught - delta * 0.35)
	emit_signal("caught_progress", minf(_caught, 1.0))
	if _caught >= 1.0:
		var had := stars
		set_wanted(0)
		emit_signal("busted", had)


## Jeeps that gave up stay parked until the player is out of the way.
func _let_leave() -> void:
	for i in range(_leaving.size() - 1, -1, -1):
		if _leaving[i].global_position.distance_to(_target.global_position) > LEAVE_BEHIND_M:
			_leaving[i].queue_free()
			_leaving.remove_at(i)
