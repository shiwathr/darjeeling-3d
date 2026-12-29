extends SceneTree
## Plays taxi trips and story missions from start to finish with the real physics, to prove they can be completed.
## Run all:  godot4 --headless --fixed-fps 60 --path game -s ../tests/taxi_autopilot.gd
## Run one:  ... -s ../tests/taxi_autopilot.gd -- --trip=3
## Story:    ... -s ../tests/taxi_autopilot.gd -- --story=2   (0 plays every mission; --pick=1 takes the second choice)
## Drafts:   ... -- --story=5 --drafts   (chases, races and police escapes that later acts will use)

const MAX_TRIP_SEC := 1200.0
const MAX_MISSION_SEC := 500.0

var _cruise_kmh: float = 30.0

var _wedged_sec: float = 0.0
var _reverse_sec: float = 0.0
var _back_ups: int = 0
var _turn_leg: int = 0  # 1 forward, -1 backward, 0 not turning round
var _turn_side: float = 1.0
var _turn_ticks: int = 0
var _turn_still: int = 0
var _turn_legs: int = 0
var _turn_pause: float = 0.0
var _walk_frames: int = 0
var _walk_spot: Vector3 = Vector3.ZERO
var _walk_turn: float = 0.0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var only := -1
	if "--drafts" in OS.get_cmdline_user_args():
		load("res://scripts/gameplay/story_missions.gd").use_file(ProjectSettings.globalize_path("res://").path_join("../tests/data/story_drafts.json"))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trip="):
			only = int(arg.trim_prefix("--trip=")) - 1
		if arg.begins_with("--story="):
			await _run_story(int(arg.trim_prefix("--story=")) - 1)
			return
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
	_turn_leg = 0
	var length := 0.0
	while results.is_empty() and t < MAX_TRIP_SEC:
		await physics_frame
		var dt := 1.0 / Engine.physics_ticks_per_second
		t += dt
		if m._phase == 2 and length == 0.0:
			length = m.guide.remaining_m()
		if not _back_up_if_wedged(v, dt):
			_steer(m.guide, v)
		stuck = stuck + dt if v.speed_kmh < 2.0 else 0.0
		if OS.has_environment("AUTOPILOT_TRACE") and int(t) != int(t - dt):
			var p: Vector3 = v.global_position
			print("  %d s: phase %d, %.0f m left, %.0f km/h at %.0f,%.1f,%.0f (ground %.1f) steer %.2f gas %.2f surface %s up %.2f" % [int(t), m._phase, m.guide.remaining_m(), v.speed_kmh, p.x, p.y, p.z, root.get_node("WorldDatabase").get_ground_height(p.x, p.z), v.touch_steer, v.touch_throttle, v.current_surface_name, v.global_transform.basis.y.y])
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
	var route: PackedVector3Array = world.missions.guide.route
	var walked := 0.0
	for i in range(1, route.size() - 1):
		walked += route[i].distance_to(route[i - 1])
		if walked >= skip_m:
			var dir := route[i + 1] - route[i]
			world.streamer.force_load_around(route[i], 1)
			world.vehicle.reset_to_pose(route[i] + Vector3.UP * 1.4, rad_to_deg(atan2(-dir.x, -dir.z)))
			world.missions.guide.plan(route[i])
			return


## Back up for a moment when wedged against something, as a driver would at a tight switchback.
func _back_up_if_wedged(v, dt: float) -> bool:
	_turn_pause = maxf(0.0, _turn_pause - dt)
	if _turn_leg != 0:
		return false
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


func _steer(guide, v) -> void:
	var route: PackedVector3Array = guide.route
	if route.size() < 2:
		return
	var here: Vector3 = v.global_position
	var flat := Vector2(here.x, here.z)
	# Nearest spot on the route line, then a point a little further along it
	var seg := 0
	var at := Vector2.ZERO
	var best := 1e18
	for i in range(maxi(0, guide.route_i - 2), mini(route.size() - 1, guide.route_i + 3)):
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
	if _turn_round(v, angle, guide.route_i <= 2):
		return
	v.touch_steer = clampf(angle * 2.5, -1.0, 1.0)
	var bend: float = absf((aim - flat).angle_to(ahead - aim))
	var dist: float = Vector2(here.x - guide.target_pos.x, here.z - guide.target_pos.z).length()
	var want: float = _cruise_kmh * clampf(1.1 - maxf(absf(angle), bend) * 0.9, 0.25, 1.0)
	if _cruise_kmh > 35.0:
		# Fast driving needs braking before the bend, not in it
		for ahead_m in [10.0, 18.0, 27.0]:
			var p1 := _along(route, seg, at, ahead_m)
			var turn: float = absf((p1 - _along(route, seg, at, ahead_m - 7.0)).angle_to(_along(route, seg, at, ahead_m + 7.0) - p1))
			want = minf(want, clampf(_cruise_kmh * (1.15 - turn * 0.95), 11.0, _cruise_kmh) + (ahead_m - 10.0) * 0.5)
	if dist < 40.0:
		want = minf(want, 12.0)
	if dist < 12.0:
		want = 0.0
	v.touch_throttle = clampf((want - v.speed_kmh) * 0.15, 0.0, 1.0)
	v.touch_brake = clampf((v.speed_kmh - want) * 0.08, 0.0, 1.0) if v.speed_kmh > want + 2.0 else 0.0


## Setting off the wrong way: a three-point turn, as a player would do it. Hairpins further on are just driven.
func _turn_round(v, angle: float, setting_off: bool) -> bool:
	if _turn_leg == 0:
		if not setting_off or absf(angle) < 2.0 or v.speed_kmh > 15.0 or _turn_pause > 0.0:
			return false
		_turn_leg = 1
		_turn_side = signf(angle)
		_turn_ticks = 0
		_turn_legs = 0
	elif absf(angle) < 0.9 or _turn_legs > 8:  # Give up for a while where turning does not work
		_turn_pause = 0.0 if absf(angle) < 0.9 else 15.0
		_turn_leg = 0
		v.touch_reverse = false
		return false
	_turn_ticks += 1
	_turn_still = _turn_still + 1 if v.speed_kmh < 1.5 else 0
	if _turn_still > 50 or _turn_ticks > 200:
		_turn_leg = -_turn_leg
		_turn_legs += 1
		_turn_still = 0
		_turn_ticks = 0
	v.touch_reverse = _turn_leg < 0
	v.touch_steer = _turn_side * _turn_leg
	v.touch_throttle = 0.6 if _turn_leg > 0 else 0.0
	v.touch_brake = 0.0 if _turn_leg > 0 else 0.6
	return true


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


# --- Story missions ---

func _run_story(only: int) -> void:
	var cfg = root.get_node("GameConfig")
	cfg.current_mode = 4  # STORY
	cfg.story_mission_index = maxi(only, 0)
	var world = (load("res://scenes/world/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	_cruise_kmh = 46.0
	var failed := 0
	for i in (range(load("res://scripts/gameplay/story_missions.gd").count()) if only < 0 else [only]):
		if not await _play_mission(world, i):
			failed += 1
	print("=== STORY AUTOPILOT: %d FAILED ===" % failed)
	quit(1 if failed > 0 else 0)


func _play_mission(world, index: int) -> bool:
	var s = world.story
	var v = world.vehicle
	var av = world.avatar_mgr.avatar
	s.start_mission(index)
	var outcome: Array = []
	var on_done := func(_i: int, r: int): outcome.append("done, earned %d" % r)
	var on_fail := func(_i: int, why: String): outcome.append("FAILED: " + why)
	s.mission_finished.connect(on_done)
	s.mission_failed.connect(on_fail)
	# Used to follow a rival or run from the police, when the game itself shows no route
	var own = load("res://scripts/gameplay/route_guide.gd").new()
	world.add_child(own)
	var stops = load("res://scripts/gameplay/taxi_trips.gd")
	var talk_sec := 0.0
	var step := -1
	var t := 0.0
	var stuck := 0.0
	var resets := 0
	var notes: Array = []
	var last_spot := Vector3.INF
	_back_ups = 0
	_turn_leg = 0
	while outcome.is_empty() and t < MAX_MISSION_SEC:
		await physics_frame
		var dt := 1.0 / Engine.physics_ticks_per_second
		t += dt
		var kind: String = s.current_step_type()
		if kind == "":
			continue
		if s.step_i != step:
			step = s.step_i
			notes.append("%s@%.0fs" % [kind, t])
			if kind == "chase":
				own.target_pos = stops.stop_pos(String(s._step["to"]))
				own.plan(v.global_position)
			elif kind == "lose_police":
				own.target_pos = stops.stop_pos("station" if v.global_position.distance_to(stops.stop_pos("station")) > 1200.0 else "ghoom")
				own.plan(v.global_position)
		if OS.has_environment("AUTOPILOT_TRACE") and int(t) != int(t - dt):
			var p: Vector3 = world.avatar_mgr.get_active_node().global_position
			print("  %d s: %s, %.0f km/h at %.0f,%.1f,%.0f stars %d jeeps %d nearest %.0f hidden %.1f caught %.2f rival %s catch %.1f | %s" % [int(t), kind, v.speed_kmh, p.x, p.y, p.z, world.police.stars, world.police._jeeps.size(), world.police.nearest_jeep_m(), world.police._hidden_sec, world.police._caught, "%.0f m" % s.rival.global_position.distance_to(p) if s.rival != null else "-", s._catch, world.hud._mission_detail.text])
		if s._choosing:
			world.hud._result_btns[1 if "--pick=1" in OS.get_cmdline_user_args() else 0].pressed.emit()
			continue
		if s._talking or s._use_left >= 0.0:
			av.touch_stick = Vector2.ZERO
			v.touch_throttle = 0.0
			v.touch_brake = 1.0 if v.speed_kmh > 3.0 else 0.0  # Holding the brake would reverse the car
			talk_sec += dt
			if talk_sec > 1.0:  # Read a little, then press NEXT
				talk_sec = 0.0
				if s._talking:
					s.press_action()
			continue
		var in_car: bool = kind == "use" and bool(s._step.get("in_car", false))
		if kind in ["talk", "use", "photo"] and not in_car:
			var goal: Vector3 = s.guide.target_pos if kind != "use" or s._step.has("at") else v.global_position
			if not s.is_on_foot():
				v.touch_throttle = 0.0
				v.touch_reverse = false
				v.touch_brake = 1.0 if v.speed_kmh > 3.0 else 0.0
				s.press_action()
			elif s._step_action() != "":
				av.touch_stick = Vector2.ZERO
				s.press_action()
			elif s.guide.route.size() > 1 and s.guide.flat_distance(av.global_position) > 30.0:
				var g = s.guide
				_walk_to(av, g.route[mini(g.route_i + 2, g.route.size() - 1)])
				av.touch_sprint = true
			else:
				av.touch_sprint = false
				# Too close for a photo: walk away from it, then turn round
				var flat: float = s.guide.flat_distance(av.global_position)
				if kind == "photo" and flat < 3.5:
					_walk_to(av, av.global_position * 2.0 - goal)
				else:
					_walk_to(av, goal)
			continue
		if in_car and not s.is_on_foot():
			v.touch_throttle = 0.0
			v.touch_brake = 1.0 if v.speed_kmh > 3.0 else 0.0  # Holding the brake would reverse the car
			s.press_action()
			continue
		if s.is_on_foot():
			_walk_to(av, v.global_position)
			s.press_action()
			continue
		var guide = s.guide if kind in ["drive", "race"] else own
		guide.update(v.global_position, dt)
		if not _back_up_if_wedged(v, dt):
			_steer(guide, v)
		# Wedged when it has barely moved for 12 seconds
		stuck += dt
		if v.global_position.distance_to(last_spot) > 8.0:
			last_spot = v.global_position
			stuck = 0.0
		if stuck > 12.0:
			stuck = 0.0
			resets += 1
			notes.append("STUCK@%.0f,%.0f against %s" % [v.global_position.x, v.global_position.z, v.get_colliding_bodies().map(func(b): return String(b.name))])
			world._reset_to_nearest_road()
	if outcome.is_empty():
		outcome.append("TIMED OUT in %s, on foot %s, car at %s going %.0f km/h, player at %s" % [s.current_step_type(), s.is_on_foot(), v.global_position, v.speed_kmh, world.avatar_mgr.get_active_node().global_position])
	s.mission_finished.disconnect(on_done)
	s.mission_failed.disconnect(on_fail)
	own.queue_free()
	var ok: bool = not outcome.is_empty() and String(outcome[0]).begins_with("done")
	print("%s mission %d: %s after %.0f s, %d resets, %d back-ups %s" % ["[PASS]" if ok else "[FAIL]", index + 1, outcome, t, resets, _back_ups, notes])
	return ok


## Walk towards a goal, and go around whatever is in the way, such as the car just parked.
func _walk_to(av, goal: Vector3) -> void:
	var to: Vector3 = goal - av.global_position
	_walk_frames += 1
	if _walk_frames % 45 == 0:
		if av.global_position.distance_to(_walk_spot) < 1.0:
			_walk_turn = 1.35 if _walk_turn <= 0.0 else -1.35
			_walk_frames = -45  # Keep to the side for a moment
		elif _walk_frames >= 0:
			_walk_turn = 0.0
		_walk_spot = av.global_position
	# The joystick goes by where the camera looks, as for a real player
	var turn: float = av.human.view_yaw - (atan2(to.x, to.z) + _walk_turn)
	av.touch_stick = Vector2(sin(turn), cos(turn))
