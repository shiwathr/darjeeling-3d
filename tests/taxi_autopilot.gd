extends SceneTree
## Drives taxi trips from start to finish with the real vehicle physics, to prove they can be completed.
## Run all:  godot4 --headless --fixed-fps 60 --path game -s ../tests/taxi_autopilot.gd
## Run one:  ... -s ../tests/taxi_autopilot.gd -- --trip=3

const MAX_TRIP_SEC := 1200.0
const CRUISE_KMH := 30.0

var _wedged_sec: float = 0.0
var _reverse_sec: float = 0.0
var _back_ups: int = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var only := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trip="):
			only = int(arg.trim_prefix("--trip=")) - 1
	var cfg = root.get_node("GameConfig")
	cfg.current_mode = 1  # TAXI
	cfg.taxi_trip_index = maxi(only, 0)
	var world = (load("res://scenes/world/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	var failed := 0
	for i in (range(10) if only < 0 else [only]):
		if not await _drive(world, i):
			failed += 1
	print("=== AUTOPILOT: %d FAILED ===" % failed)
	quit(1 if failed > 0 else 0)


func _drive(world, index: int) -> bool:
	var m = world.missions
	var v = world.vehicle
	m.start_trip(index)
	var results: Array = []
	var log_loss: Array = []
	var on_done := func(_i: int, r: Dictionary): results.append(r)
	var on_loss := func(_p: float, why: String): if why != "": log_loss.append("%s@%.0f,%.0f" % [why, v.global_position.x, v.global_position.z])
	m.trip_finished.connect(on_done)
	m.comfort_changed.connect(on_loss)
	if OS.has_environment("AUTOPILOT_SKIP_M"):
		_skip_ahead(world, float(OS.get_environment("AUTOPILOT_SKIP_M")))
	var t := 0.0
	var stuck := 0.0
	var resets := 0
	_back_ups = 0
	var length := 0.0
	while results.is_empty() and t < MAX_TRIP_SEC:
		await physics_frame
		var dt := 1.0 / Engine.physics_ticks_per_second
		t += dt
		if m._phase == 2 and length == 0.0:
			length = m._remaining_distance()
		if not _back_up_if_wedged(v, dt):
			_steer(m, v)
		stuck = stuck + dt if v.speed_kmh < 2.0 else 0.0
		if OS.has_environment("AUTOPILOT_TRACE") and int(t) != int(t - dt):
			var p: Vector3 = v.global_position
			print("  %d s: phase %d, %.0f m left, %.0f km/h at %.0f,%.1f,%.0f (ground %.1f) steer %.2f gas %.2f surface %s up %.2f" % [int(t), m._phase, m._remaining_distance(), v.speed_kmh, p.x, p.y, p.z, root.get_node("WorldDatabase").get_ground_height(p.x, p.z), v.touch_steer, v.touch_throttle, v.current_surface_name, v.global_transform.basis.y.y])
		if stuck > 6.0 and results.is_empty():
			stuck = 0.0
			resets += 1
			var touching: Array = v.get_colliding_bodies().map(func(b): return String(b.name))
			log_loss.append("STUCK@%.0f,%.0f against %s" % [v.global_position.x, v.global_position.z, touching])
			world._reset_to_nearest_road()
	m.trip_finished.disconnect(on_done)
	m.comfort_changed.disconnect(on_loss)
	var ok := not results.is_empty() and resets == 0
	print("%s trip %d: %.0f m in %.0f s (target %.0f s), %d resets, %d back-ups, result %s %s" % [
		"[PASS]" if ok else "[FAIL]", index + 1, length, m._trip_seconds, m._trip_target_sec, resets, _back_ups, results, log_loss.slice(0, 12)])
	return ok


## For looking at one spot quickly: board the passenger, then jump some way along the route.
func _skip_ahead(world, skip_m: float) -> void:
	world.missions._board_passenger()
	var route: PackedVector3Array = world.missions._route
	var walked := 0.0
	for i in range(1, route.size() - 1):
		walked += route[i].distance_to(route[i - 1])
		if walked >= skip_m:
			var dir := route[i + 1] - route[i]
			world.streamer.force_load_around(route[i], 1)
			world.vehicle.reset_to_pose(route[i] + Vector3.UP * 1.4, rad_to_deg(atan2(-dir.x, -dir.z)))
			world.missions._plan_route()
			return


## Back up for a moment when wedged against something, as a driver would at a tight switchback.
func _back_up_if_wedged(v, dt: float) -> bool:
	if _reverse_sec > 0.0:
		_reverse_sec -= dt
		v.touch_reverse = _reverse_sec > 0.0
		v.touch_throttle = 0.0
		v.touch_brake = 0.0
		return true
	_wedged_sec = _wedged_sec + dt if v.speed_kmh < 4.0 and v.touch_throttle > 0.5 else 0.0
	if _wedged_sec > 2.0:
		_wedged_sec = 0.0
		_reverse_sec = 1.8
		_back_ups += 1
		v.touch_steer = -v.touch_steer
	return false


func _steer(m, v) -> void:
	var route: PackedVector3Array = m._route
	if route.size() < 2:
		return
	var here: Vector3 = v.global_position
	var flat := Vector2(here.x, here.z)
	# Nearest spot on the route line, then a point a little further along it
	var seg := 0
	var at := Vector2.ZERO
	var best := 1e18
	for i in range(maxi(0, m._route_i - 2), mini(route.size() - 1, m._route_i + 3)):
		var c := Geometry2D.get_closest_point_to_segment(flat, Vector2(route[i].x, route[i].z), Vector2(route[i + 1].x, route[i + 1].z))
		if flat.distance_to(c) < best:
			best = flat.distance_to(c)
			seg = i
			at = c
	var look: float = 4.0 + v.speed_kmh * 0.10
	var aim := _along(route, seg, at, look)
	var ahead := _along(route, seg, at, look + 9.0)
	var local: Vector3 = v.global_transform.affine_inverse() * Vector3(aim.x, here.y, aim.y)
	var angle: float = atan2(local.x, local.z)
	v.touch_steer = clampf(angle * 2.5, -1.0, 1.0)
	var bend: float = absf((aim - flat).angle_to(ahead - aim))
	var dist: float = Vector2(here.x - m._target_pos.x, here.z - m._target_pos.z).length()
	var want: float = CRUISE_KMH * clampf(1.1 - maxf(absf(angle), bend) * 0.9, 0.25, 1.0)
	if dist < 40.0:
		want = minf(want, 12.0)
	if dist < 12.0:
		want = 0.0
	v.touch_throttle = clampf((want - v.speed_kmh) * 0.15, 0.0, 1.0)
	v.touch_brake = clampf((v.speed_kmh - want) * 0.08, 0.0, 1.0) if v.speed_kmh > want + 2.0 else 0.0


func _along(route: PackedVector3Array, seg: int, from: Vector2, metres: float) -> Vector2:
	var p := from
	for i in range(seg + 1, route.size()):
		var q := Vector2(route[i].x, route[i].z)
		var d := p.distance_to(q)
		if d >= metres:
			return p.lerp(q, metres / d)
		metres -= d
		p = q
	return p
