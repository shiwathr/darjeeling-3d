extends SceneTree
## Walks the person about on a small test course in the sky and through the real town, and checks movement, camera,
## touch controls and getting in and out of the car.
## Run: godot --headless --fixed-fps 60 --path game -s ../tests/run_character_tests.gd

const SKY := Vector2(620, 210)  # A part of the screen without buttons
const TOP := Vector3(0, 500, 0)  # The course is far above the town

var passed: int = 0
var failed: int = 0
var world: Node
var av  # AvatarController
var rig  # CameraRig
var S: Dictionary  # HumanMovement.State


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])
	if ok:
		passed += 1
	else:
		failed += 1


func _run() -> void:
	var cfg = root.get_node("GameConfig")
	cfg.current_mode = cfg.GameMode.STORY
	cfg.play_story_opening = false
	cfg.graphics_preset = cfg.GraphicsPreset.LOW
	cfg.crowd_enabled = false
	cfg.traffic_enabled = false
	cfg.is_phone = true
	cfg.simple_controls = true
	var save = root.get_node("SaveManager")
	save.data["running_shoes"] = false
	world = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(world)
	await _frames(20)
	world.story.enter_free_roam()
	world.story.set_physics_process(false)
	av = world.avatar_mgr.avatar
	rig = world.camera_rig
	S = av.human.State
	_build_course()
	await _movement()
	await _ground()
	await _animation()
	await _camera()
	await _touch_controls()
	world.story.set_physics_process(true)
	await _car()
	await _explore_mode()
	print("=== CHARACTER: %d PASSED, %d FAILED ===" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame


func _box(size: Vector3, at: Vector3, layer: int = 4, tilt_deg: float = 0.0) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.collision_layer = layer
	world.add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(tilt_deg)), TOP + at)


## Everything lies ahead (+z) of its own lane, 20 m apart.
func _build_course() -> void:
	_box(Vector3(240, 1, 80), Vector3(0, -0.5, 0), 1)
	_box(Vector3(8, 4, 0.3), Vector3(20, 2, 6))  # A wall
	for i in range(6):
		_box(Vector3(6, 0.17 * (i + 1), 0.30), Vector3(40, 0.085 * (i + 1), 4 + i * 0.30))  # A staircase
	_box(Vector3(6, 1.02, 6), Vector3(40, 0.51, 4 + 6 * 0.30 + 2.85))
	_box(Vector3(6, 0.8, 1), Vector3(60, 0.4, 5))  # A low wall
	_box(Vector3(6, 1, 20), Vector3(80, 3.3 - 0.5, 14), 1, -20)  # A steep road
	_box(Vector3(6, 1, 20), Vector3(100, 5.0, 10), 1, -62)  # A cliff
	_box(Vector3(6, 3, 8), Vector3(-20, 1.5, 8))  # A drop of 3 m


## Puts the person at a lane, looking along +z, with the camera behind.
func _stand(at: Vector3) -> void:
	av.stop_input()
	_release_keys()
	av.human.reset()
	av.global_position = TOP + at
	av.rotation = Vector3.ZERO
	av.velocity = Vector3.ZERO
	rig.set_mode(1)
	rig.set_target(av, true)
	await _frames(15)


func _release_keys() -> void:
	for key in ["throttle", "brake", "steer_left", "steer_right", "avatar_sprint", "avatar_face", "avatar_jump"]:
		Input.action_release(key)


func _speed() -> float:
	return Vector2(av.velocity.x, av.velocity.z).length()


func _movement() -> void:
	print("-- Movement")
	await _stand(Vector3.ZERO)
	var at: Vector3 = av.global_position
	await _frames(60)
	_check(av.global_position.distance_to(at) < 0.01 and av.human.state == S.IDLE, "Stands still without sliding")

	av.walk_only = true
	Input.action_press("throttle")
	await _frames(60)
	_check(absf(_speed() - av.human.walk_speed) < 0.1 and av.human.state == S.WALK, "Caps Lock: walks at %.1f m/s" % _speed())
	av.walk_only = false
	await _frames(1)
	var after_one := _speed()
	await _frames(60)
	_check(after_one < 2.4 and absf(_speed() - av.human.run_speed) < 0.1 and av.human.state == S.RUN, "Runs at %.1f m/s after speeding up step by step" % _speed())
	_check(av.global_position.z > TOP.z + 4.0 and absf(av.global_position.x) < 0.3, "Forward is away from the camera")
	Input.action_press("avatar_sprint")
	await _frames(60)
	_check(absf(_speed() - av.human.sprint_speed) < 0.1 and av.human.state == S.SPRINT, "Shift: sprints at %.1f m/s" % _speed())
	_release_keys()
	at = av.global_position
	await _frames(3)
	var slowing := _speed()
	await _frames(60)
	_check(slowing > 4.0 and _speed() < 0.02 and av.global_position.distance_to(at) < 2.2, "Comes to a stop over %.1f m" % av.global_position.distance_to(at))

	await _stand(Vector3.ZERO)
	Input.action_press("brake")
	await _frames(60)
	_check(absf(angle_difference(av.rotation.y, PI)) < 0.2 and av.velocity.z < -4.0, "S turns round and runs towards the camera")
	await _stand(Vector3.ZERO)
	Input.action_press("steer_right")
	await _frames(12)
	_check(av.velocity.x < -0.3 and av.rotation.y < -0.6, "D goes to the right of the picture")
	var most := 0.0
	var was: float = av.rotation.y
	for i in range(60):
		await physics_frame
		most = maxf(most, absf(angle_difference(was, av.rotation.y)))
		was = av.rotation.y
	_check(most < 0.16, "Turns smoothly, never more than %.0f degrees in one step" % rad_to_deg(most))

	await _stand(Vector3.ZERO)
	Input.action_press("avatar_face")
	Input.action_press("steer_right")
	await _frames(40)
	_check(av.human.state == S.STRAFE_RIGHT and absf(av.rotation.y) < 0.15 and av.velocity.x < -2.0, "Facing ahead, D is a sidestep to the right")
	Input.action_release("steer_right")
	Input.action_press("steer_left")
	await _frames(40)
	_check(av.human.state == S.STRAFE_LEFT and av.velocity.x > 2.0, "And A one to the left")
	Input.action_release("steer_left")
	Input.action_press("brake")
	await _frames(40)
	_check(av.human.state == S.BACK and absf(av.rotation.y) < 0.15 and absf(av.velocity.z + av.human.back_speed) < 0.1, "And S steps backwards at %.1f m/s" % -av.velocity.z)
	await _stand(Vector3.ZERO)
	av.touch_stick = Vector2(0, -0.4)
	await _frames(40)
	_check(av.human.state == S.BACK and absf(av.rotation.y) < 0.15, "A gentle pull on the joystick steps backwards")
	av.touch_stick = Vector2(0, -1)
	await _frames(40)
	_check(av.velocity.z < -4.0 and absf(angle_difference(av.rotation.y, PI)) < 0.2, "A full pull turns round and runs")

	await _stand(Vector3.ZERO)
	av.touch_jump_pressed = true
	var high := 0.0
	var jumps := 0
	var states := {}
	var last := 0
	for i in range(90):
		if i in [12, 20]:
			av.touch_jump_pressed = true  # Pressing again in the air
		await physics_frame
		high = maxf(high, av.global_position.y - TOP.y)
		states[av.human.state] = true
		if av.human.state == S.JUMP and last != S.JUMP:
			jumps += 1
		last = av.human.state
	_check(high > 0.9 and high < 1.25 and jumps == 1, "Jumps once, %.2f m high" % high)
	_check(states.has(S.JUMP) and states.has(S.FALL) and states.has(S.LAND) and av.human.state == S.IDLE, "Goes through jump, fall and landing, then stands")
	await _stand(Vector3(20, 0, 0))
	Input.action_press("throttle")
	Input.action_press("avatar_sprint")
	await _frames(150)
	_check(av.global_position.z < TOP.z + 5.6 and av.global_position.z > TOP.z + 5.0, "A wall stops a sprint")


func _ground() -> void:
	print("-- Steps and slopes")
	await _stand(Vector3(40, 0, 0))
	av.touch_stick = Vector2(0, 1)
	var air := 0
	var back := 0.0
	var top := 0.0
	for i in range(110):
		var z: float = av.global_position.z
		await physics_frame
		back = maxf(back, z - av.global_position.z)
		air = maxi(air, 0 if av.human.is_grounded() else air + 1)
		top = maxf(top, av.global_position.y - TOP.y)
	_check(top > 1.0 and air == 0 and back < 0.02, "Runs up a staircase of 17 cm steps without a jump (%.2f m up)" % top)
	await _stand(Vector3(40, 1.1, 8))
	av.rotation.y = PI
	rig.set_target(av, true)
	av.touch_stick = Vector2(0, 0.5)
	var longest := 0
	air = 0
	for i in range(320):
		await physics_frame
		air = 0 if av.human.is_grounded() else air + 1
		longest = maxi(longest, air)
	_check(av.global_position.y < TOP.y + 0.05 and longest <= 2, "Walks down the stairs with the feet on them (%.2f m, %d steps in the air)" % [av.global_position.y - TOP.y, longest])
	await _stand(Vector3(60, 0, 0))
	av.touch_stick = Vector2(0, 1)
	await _frames(100)
	_check(av.global_position.z < TOP.z + 4.5 and av.global_position.y < TOP.y + 0.1, "A wall of 80 cm is not a step")
	av.touch_jump_pressed = true
	await _frames(40)
	_check(av.global_position.z > TOP.z + 4.6, "But a jump gets over it")

	await _stand(Vector3(80, 0, 0))
	av.touch_stick = Vector2(0, 1)
	await _frames(170)
	_check(av.global_position.y > TOP.y + 2.0 and av.is_on_floor(), "Runs up a 20 degree road (%.1f m up)" % (av.global_position.y - TOP.y))
	av.touch_stick = Vector2.ZERO
	await _frames(30)
	var at: Vector3 = av.global_position
	await _frames(90)
	_check(av.global_position.distance_to(at) < 0.02, "Stands on the slope without sliding down")
	av.rotation.y = PI
	rig.set_target(av, true)
	av.touch_stick = Vector2(0, 1)
	av.touch_sprint = true
	longest = 0
	air = 0
	for i in range(45):
		await physics_frame
		air = 0 if av.is_on_floor() else air + 1
		longest = maxi(longest, air)
	_check(longest <= 2 and av.global_position.y < at.y - 0.8, "Sprints down it without flying off")
	await _stand(Vector3(100, 0, 0))
	av.touch_stick = Vector2(0, 1)
	await _frames(150)
	_check(av.global_position.y < TOP.y + 1.2, "Nobody walks up a cliff")
	await _stand(Vector3(-20, 3.05, 8))
	av.touch_stick = Vector2(0, 1)
	var hardest := [0.0]
	var on_land := func(v: float): hardest[0] = maxf(hardest[0], v)
	av.human.landed.connect(on_land)
	await _frames(120)
	av.human.landed.disconnect(on_land)
	_check(hardest[0] > 8.0 and absf(av.global_position.y - TOP.y) < 0.05, "A drop of 3 m ends in a hard landing (%.1f m/s)" % hardest[0])

	# The real town
	var db = root.get_node("WorldDatabase")
	var worst := 0.0
	var gone := 0.0
	for spot in [Vector2(135, 63), Vector2(311, -406), Vector2(-60, 200)]:
		var road: Vector3 = db.get_nearest_road_point(Vector3(spot.x, 0, spot.y))["pos"]
		world.streamer.force_load_around(road, 1)
		av.stop_input()
		av.global_position = road + Vector3.UP * 0.6
		av.velocity = Vector3.ZERO
		rig.set_target(av, true)
		await _frames(30)
		var start: Vector3 = av.global_position
		for i in range(420):
			av.touch_stick = Vector2(sin(i * 0.011), cos(i * 0.011))
			await physics_frame
			gone = maxf(gone, start.distance_to(av.global_position))
			if i % 6 == 0:
				var p: Vector3 = av.global_position
				var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 8.0, 35)
				var hit: Dictionary = av.get_world_3d().direct_space_state.intersect_ray(ray)
				worst = maxf(worst, 9.0 if hit.is_empty() else hit["position"].y - p.y)
	av.stop_input()
	_check(worst < 0.45 and gone > 8.0, "Runs about on three real hillsides and never sinks into the ground (%.2f m at worst, up to %.0f m away)" % [worst, gone])
	# The lip in front of this hostel is a centimetre high, and once held the person running on the spot
	var hostel: Dictionary = root.get_node("WorldDatabase").doors.filter(func(d): return d["name"] == "Trippers Hostel")[0]
	var road := Vector3(hostel["road"][0], hostel["road"][1], hostel["road"][2])
	var door := Vector3(hostel["door"][0], hostel["door"][1], hostel["door"][2])
	world.streamer.force_load_around(road, 1)
	await _frames(3)
	var held := 0
	for side in range(5):
		av.stop_input()
		av.global_position = road + (road - door).slide(Vector3.UP).normalized() * 0.9 + Vector3(side * 0.3 - 0.6, 1.0, 0)
		av.velocity = Vector3.ZERO
		await _frames(25)
		for i in range(150):
			var d: Vector3 = door - av.global_position
			d.y = 0.0
			if d.length() < 1.2:
				break
			var turn: float = av.human.view_yaw - atan2(d.x, d.z)
			av.touch_stick = Vector2(sin(turn), cos(turn))
			var was: Vector3 = av.global_position
			await physics_frame
			if i > 30 and not av.is_on_wall() and av.velocity.length() > 2.0 and av.global_position.distance_to(was) < 0.002:
				held += 1
	av.stop_input()
	_check(held == 0, "Never runs on the spot at the low edge in front of a door (%d frames)" % held)


func _animation() -> void:
	print("-- Animation")
	await _stand(Vector3.ZERO)
	var pose = av._person._poser
	var swings := {}
	for row in [["walk", 0.45, false], ["run", 1.0, false], ["sprint", 1.0, true]]:
		await _stand(Vector3.ZERO)
		av.touch_stick = Vector2(0, row[1])
		av.touch_sprint = row[2]
		await _frames(50)
		var widest := 0.0
		var knee := 0.0
		var jerk := 0.0
		var was: float = pose._legs[0].rotation.x
		var low := INF
		for i in range(60):
			await physics_frame
			var now: float = pose._legs[0].rotation.x
			widest = maxf(widest, absf(now))
			knee = maxf(knee, pose._legs[1].rotation.x)
			jerk = maxf(jerk, absf(now - was))
			was = now
			for shin in [pose._legs[1], pose._legs[3]]:
				low = minf(low, (shin.global_transform * Vector3(0, -0.44, 0)).y - av.global_position.y)
		swings[row[0]] = [widest, knee]
		_check(jerk < 0.35 and low > -0.12, "%s: the legs swing %.0f degrees, knees bend %.0f, feet stay on the ground" % [row[0], rad_to_deg(widest), rad_to_deg(knee)])
	_check(swings["walk"][0] < swings["run"][0] and swings["run"][0] < swings["sprint"][0] and swings["walk"][1] < swings["run"][1], "Walk, run and sprint look different")

	# A model with a skeleton: the right clip for each state, and a stand-in for missing ones
	var player := AnimationPlayer.new()
	var library := AnimationLibrary.new()
	for clip in ["idle", "walk", "run", "jump", "strafe_left"]:
		library.add_animation(clip, Animation.new())
		library.get_animation(clip).length = 1.0
	player.add_animation_library("", library)
	var scene := Node3D.new()
	scene.add_child(player)
	var model = load("res://scripts/avatars/character_model.gd").new()
	root.add_child(model)
	model.use_scene(scene)
	var played: Array = []
	for row in [[S.IDLE, 0.0], [S.WALK, 1.8], [S.BACK, 1.6], [S.STRAFE_LEFT, 2.6], [S.STRAFE_RIGHT, 2.6], [S.SPRINT, 8.0], [S.JUMP, 3.0], [S.FALL, 3.0], [S.LAND, 0.0]]:
		model.animate_motion(row[0], Vector3(0, 0, row[1]), 0.0, true, 0, Vector3.UP, 0.016)
		played.append(player.assigned_animation + ("-" if player.speed_scale < 0.0 else ""))
	_check(played == ["idle", "walk", "walk-", "strafe_left", "walk", "run", "jump", "jump", "idle"], "A model with clips plays the right ones, or the nearest it has %s" % [played])
	_check(Array(model.missing_clips()) == ["sprint", "walk_back", "strafe_right", "turn", "fall", "land"], "And says which are missing")
	model.queue_free()


func _camera() -> void:
	print("-- Camera")
	await _stand(Vector3(-60, 0, 0))
	await _frames(30)
	var cam: Camera3D = rig.camera
	var gap := func() -> float: return cam.global_position.distance_to(av.global_position + Vector3.UP * 1.62)
	var rest: float = gap.call()
	_check(rest > 3.0 and rest < 4.6 and cam.is_position_in_frustum(av.global_position + Vector3.UP), "The camera is %.1f m behind the person" % rest)
	av.touch_stick = Vector2(0, 1)
	av.touch_sprint = true
	var jump := 0.0
	var most := 0.0
	var before := cam.global_position
	for i in range(90):
		await process_frame
		jump = maxf(jump, cam.global_position.distance_to(before))
		before = cam.global_position
		most = maxf(most, gap.call())
	_check(jump < 0.35 and most < rest + 1.2, "It follows a sprint smoothly (never more than %.1f m away)" % most)
	av.stop_input()
	await _frames(40)

	var yaw: float = rig.get_heading()
	_drag(3, SKY, Vector2(120, 0))
	await _frames(3)
	var turned: float = angle_difference(yaw, rig.get_heading())
	_check(turned < -0.4, "Dragging right turns the view right (%.0f degrees)" % rad_to_deg(-turned))
	_check(absf(av.rotation.y) < 0.05, "Without turning the person")
	var pitch: float = rig._pitch
	_drag(3, SKY, Vector2(0, 90))
	await _frames(3)
	_check(rig._pitch > pitch + 0.3, "Dragging down looks from higher up")
	for i in range(12):
		_drag(3, SKY, Vector2(0, 400))
	await _frames(3)
	var down: float = rig._pitch
	for i in range(24):
		_drag(3, SKY, Vector2(0, -400))
	await _frames(20)
	_check(absf(down - deg_to_rad(rig.pitch_down_deg)) < 0.01 and absf(rig._pitch - deg_to_rad(rig.pitch_up_deg)) < 0.01, "It stops at its highest and lowest angle")
	_check(cam.global_position.y > TOP.y + 0.1, "And stays above the ground when looking up")
	var cfg = root.get_node("GameConfig")
	cfg.camera_sensitivity = 2.2
	yaw = rig.get_heading()
	_drag(3, SKY, Vector2(120, 0))
	await _frames(3)
	_check(absf(angle_difference(yaw, rig.get_heading())) > absf(turned) * 1.9, "The camera speed setting works")
	cfg.camera_sensitivity = 1.0

	# Pinch
	var far: float = rig.chase_distance
	_finger(3, SKY, true)
	_finger(4, SKY + Vector2(120, 0), true)
	for i in range(8):
		_slide(4, SKY + Vector2(120 + i * 15, 0), Vector2(15, 0))
	_finger(3, Vector2.ZERO, false)
	_finger(4, Vector2.ZERO, false)
	_check(rig.chase_distance < far - 1.0, "Spreading two fingers comes closer")
	rig.chase_distance = far

	# A wall behind the person
	await _stand(Vector3(20, 0, 7.0))
	await _frames(40)
	_check(cam.global_position.z > TOP.z + 6.2, "A wall behind the person keeps the camera on their side")
	await _stand(Vector3(20, 0, 8.5))
	var inside := 0
	yaw = rig.get_heading()
	var round_deg := 0.0
	for i in range(150):
		_drag(3, SKY, Vector2(14, 0))
		await process_frame
		round_deg += absf(rad_to_deg(angle_difference(yaw, rig.get_heading())))
		yaw = rig.get_heading()
		var c := cam.global_position - TOP
		if absf(c.x - 20) < 4.0 and absf(c.z - 6.0) < 0.15:
			inside += 1
	_check(inside == 0 and round_deg > 360.0, "Turning all the way round beside a wall never puts the camera into it (%d frames inside, turned %.0f degrees)" % [inside, round_deg])
	await _stand(Vector3(-60, 0, 0))
	av.touch_stick = Vector2(1, 0)
	jump = 0.0
	before = cam.global_position
	for i in range(240):
		if i % 60 == 0:
			av.touch_stick = av.touch_stick.rotated(PI * 0.75)
		await process_frame
		jump = maxf(jump, cam.global_position.distance_to(before))
		before = cam.global_position
	_check(jump < 0.35, "Sudden changes of direction don't make the camera jump")
	av.stop_input()
	rig.set_mode(0)
	await _frames(5)
	Input.action_press("steer_right")
	await _frames(30)
	_check(absf(angle_difference(av.rotation.y, rig.get_heading())) < 0.05 and av.human.state == S.STRAFE_RIGHT, "In first person the body faces the view and A and D step sideways")
	_release_keys()
	rig.set_mode(1)
	await process_frame
	_check(av.get_node("AvatarVisual").visible, "The person can be seen again after first person")


func _finger(index: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = down
	root.push_input(e, true)


func _slide(index: int, at: Vector2, by: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	e.relative = by
	root.push_input(e, true)


## Several small moves of one finger, as a real screen sends them. The first few pixels don't count.
func _drag(index: int, from: Vector2, by: Vector2) -> void:
	_finger(index, from, true)
	for i in range(1, 11):
		_slide(index, from + by * i / 10.0, by / 10.0)
	_finger(index, from + by, false)


func _touch_controls() -> void:
	print("-- Touch")
	var hud = world.hud
	hud.set_touch_visible(true)
	await _stand(Vector3(-60, 0, -30))
	await process_frame
	var stick = hud._touch_avatar_root.find_children("*", "TouchStick", true, false)[0]
	var c: Vector2 = stick.get_global_rect().get_center()
	var r: float = stick.size.x * 0.5
	_check(hud._btn_jump.is_visible_in_tree() and hud._btn_sprint.is_visible_in_tree() and hud._main_btn.is_visible_in_tree(), "RUN, JUMP and the action button are on the screen")
	_finger(0, c, true)
	_slide(0, c - Vector2(0, r * 0.35), Vector2.ZERO)
	await _frames(40)
	_check(av.human.state == S.WALK, "A small push walks (%.1f m/s)" % _speed())
	_slide(0, c - Vector2(0, r), Vector2.ZERO)
	await _frames(40)
	_check(av.human.state == S.RUN, "A full push runs (%.1f m/s)" % _speed())
	var run: Vector2 = hud._btn_sprint.get_global_rect().get_center()
	_finger(1, run, true)
	await _frames(40)
	_check(av.human.state == S.SPRINT, "Holding RUN with another finger sprints (%.1f m/s)" % _speed())
	var yaw: float = rig.get_heading()
	_finger(2, SKY, true)
	for i in range(10):
		_slide(2, SKY + Vector2(i * 10, 0), Vector2(10, 0))
		await physics_frame
	_check(absf(angle_difference(yaw, rig.get_heading())) > 0.3 and av.human.state == S.SPRINT, "A third finger turns the camera meanwhile")
	_finger(2, Vector2.ZERO, false)
	await _frames(30)
	_finger(1, run, false)
	await _frames(40)
	_check(av.human.state == S.RUN, "Letting go of RUN after holding it stops the sprint")
	_finger(1, run, true)
	_finger(1, run, false)
	await _frames(40)
	_check(av.human.state == S.SPRINT, "One tap on RUN keeps sprinting")
	yaw = rig.get_heading()
	var jump: Vector2 = hud._btn_jump.get_global_rect().get_center()
	_finger(1, jump, true)
	_slide(1, jump + Vector2(30, 0), Vector2(30, 0))
	_finger(1, jump, false)
	await _frames(6)
	_check(av.human.state == S.JUMP and av.touch_stick.length() > 0.9, "JUMP works while the joystick is held")
	_check(absf(angle_difference(yaw, rig.get_heading())) < 0.02, "A finger on a button never turns the camera")
	_finger(0, Vector2.ZERO, false)
	await _frames(70)
	_check(_speed() < 0.02 and not av.touch_sprint, "Letting go of the joystick stops, also the sprint")


func _car() -> void:
	print("-- Car")
	var mgr = world.avatar_mgr
	var car = world.vehicle
	var entry = mgr.entry
	var E: Dictionary = entry.State
	world.streamer.force_load_around(car.global_position, 1)
	var both := [0]
	var watch := func() -> void:
		if av.visible and av.is_physics_processing() and car.is_physics_processing():
			both[0] += 1
	physics_frame.connect(watch)
	var beside: Vector3 = car.global_transform * Vector3(-3.0, 0.4, 1.0)
	av.stop_input()
	av.global_position = beside
	av.velocity = Vector3.ZERO
	rig.set_target(av, true)
	await _frames(40)
	world.story._update_prompt()
	_check(world.hud._prompt.begins_with("GET IN") and entry.get_state() == E.ON_FOOT, "Near the car the button says GET IN")
	var parked: Transform3D = car.global_transform
	var before: Vector3 = av.global_position
	world.story.press_action()
	_check(entry.get_state() == E.ENTERING_VEHICLE and mgr.current_type == 1, "Pressing it starts the walk to the door")
	var step := 0.0
	var cam_jump := 0.0
	var cam_before: Vector3 = rig.camera.global_position
	var sec := 0.0
	av.touch_jump_pressed = true
	while entry.is_busy() and sec < 5.0:
		before = av.global_position
		await physics_frame
		sec += 1.0 / 60.0
		if mgr.current_type == 1:
			step = maxf(step, av.global_position.distance_to(before))
		cam_jump = maxf(cam_jump, rig.camera.global_position.distance_to(cam_before))
		cam_before = rig.camera.global_position
	_check(entry.get_state() == E.DRIVING and mgr.current_type == 0 and not av.visible, "Then the person sits in the car after %.1f s" % sec)
	_check(step < 0.12, "They walk there instead of jumping (%.2f m at most in one step)" % step)
	_check(car.global_transform.origin.distance_to(parked.origin) < 0.05 and car.is_physics_processing() and not av.is_physics_processing(), "The car didn't move, and only the car listens now")
	for i in range(60):
		await physics_frame
		cam_jump = maxf(cam_jump, rig.camera.global_position.distance_to(cam_before))
		cam_before = rig.camera.global_position
	_check(cam_jump < 0.6, "The camera glides over (%.2f m at most in one frame)" % cam_jump)
	paused = true
	_check(entry.get_state() == E.PAUSED, "The game knows it is paused")
	paused = false
	_check(entry.get_state() == E.DRIVING, "And driving again afterwards")
	car.touch_throttle = 1.0
	await _frames(90)
	_check(car.linear_velocity.length() > 2.0, "The car drives")
	car.touch_throttle = 0.0
	car.touch_brake = 1.0
	for i in range(240):
		await physics_frame
		if car.linear_velocity.length() < 0.5:
			break
	car.touch_brake = 0.0
	world.story.press_action()
	_check(entry.get_state() == E.EXITING_VEHICLE, "Getting out has its own state")
	await _frames(45)
	_check(entry.get_state() == E.ON_FOOT and av.visible and av.global_position.distance_to(car.global_position) < 3.2, "Out beside the car")
	av.touch_stick = Vector2(0, 1)
	await _frames(40)
	_check(_speed() > 3.0, "And walking works again")
	av.stop_input()
	physics_frame.disconnect(watch)
	_check(both[0] == 0, "Person and car never listened at the same time")

	# Both doors blocked by walls
	car.set_parked(true)
	var side: Vector3 = car.global_transform.basis.x.normalized()
	for s in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		wall.collision_layer = 4
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(0.2, 6, 12)
		wall.add_child(shape)
		world.add_child(wall)
		wall.global_transform = Transform3D(car.global_transform.basis.orthonormalized(), car.global_position + side * s * 1.2)
	await _frames(3)
	var spot: Vector3 = entry.exit_spot(car)
	var local: Vector3 = car.global_transform.affine_inverse() * spot
	_check(absf(local.x) < 0.9 and absf(local.z) > 2.0, "With walls at both doors the way out is behind the car (%.1f, %.1f)" % [local.x, local.z])


## Outside the story the same button gets in and out of the player's own car.
func _explore_mode() -> void:
	print("-- Explore")
	world.queue_free()
	await _frames(3)
	var cfg = root.get_node("GameConfig")
	cfg.current_mode = cfg.GameMode.FREE_DRIVE
	world = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(world)
	await _frames(20)
	var mgr = world.avatar_mgr
	mgr.switch_to(0)
	await _frames(90)
	mgr.switch_to(1)
	await _frames(20)
	_check(mgr.avatar.global_position.distance_to(world.vehicle.global_position) < 3.2 and world.hud._prompt.begins_with("GET IN"), "Explore: the person stands beside the car, which can be entered")
	world._press_action()
	for i in range(300):
		await physics_frame
		if not mgr.entry.is_busy():
			break
	var early: bool = mgr.entry.can_get_out()
	await _frames(25)
	_check(not early and mgr.entry.can_get_out(), "A double tap doesn't throw the driver out again")
	_check(mgr.current_type == 0 and world.hud._prompt.begins_with("GET OUT"), "Explore: gets in")
	world._press_action()
	await _frames(45)
	_check(mgr.current_type == 1 and not mgr.avatar.is_ordinary and mgr.entry.get_state() == mgr.entry.State.ON_FOOT, "Explore: gets out, still with the special skills")
	world.missions.start_next_trip()
	await _frames(10)
	_check(mgr.current_type == 0 and world.missions.is_trip_active() and world.hud._prompt == "", "A taxi trip starts in the car, without a GET OUT button")
	for kind in [2, 3, 4, 1, 0]:
		mgr.switch_to(kind)
		await _frames(10)
	_check(mgr.current_type == 0 and mgr.entry.get_state() == mgr.entry.State.DRIVING, "Dog, cat, eagle and person can still be chosen")
