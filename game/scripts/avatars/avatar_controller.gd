class_name AvatarController
extends CharacterBody3D
## Controllable non-vehicle avatar for DARJEELING 3D:
## Supports Man (Explorer), Dog (Bhutia Hill Dog), Cat (Rooftop Agile), and Eagle (Golden Eagle).
## Each avatar features a distinct animated procedural 3D model, movement physics, and unique Skill.
## The Man is moved by HumanMovement and posed by CharacterModel. This script collects the input and handles the animals.

signal skill_triggered(avatar_label: String, skill_label: String)
signal action_triggered(avatar_label: String, action_label: String)
signal bark_pulse(origin: Vector3)

enum Kind {
	MAN = 1,
	DOG = 2,
	CAT = 3,
	EAGLE = 4,
}

const EXPLORER_LOOK := {"jacket": "24487a", "scarf": "a02c26", "hat": "7c2430", "pack": "4a5638"}
const TAP_SEC := 0.1  # A shorter touch on the joystick does nothing
const STICK_TURN := 9.0  # Radians per second
const STICK_TURN_FLYING := 3.2

var _air_sec: float = 0.0
var kind: int = Kind.MAN
var move_speed: float = 5.8
var jump_velocity: float = 6.2
var gravity_scale: float = 1.0
var is_flying: bool = false

## Touch / external input overrides
var touch_move: Vector2 = Vector2.ZERO  # x = steer/strafe (+right, -left), y = forward (+1) / back (-1)
## The joystick: x = right, y = up. The character faces where it is pushed, as seen on the screen.
var touch_stick: Vector2 = Vector2.ZERO
## True while the joystick steers. The camera then follows slowly instead of staying right behind.
var free_view: bool = false
var _stick_time: float = 0.0
var _blocked_time: float = 0.0
var _punch_wait: float = 0.0
var touch_ascend: float = 0.0           # Eagle vertical lift (+1 up, -1 down)
var touch_flap: bool = false
var touch_glide: bool = false
var touch_land: bool = false
var eagle_speed_scale: float = 1.0
var touch_skill_pressed: bool = false
var touch_sprint: bool = false
var touch_jump_pressed: bool = false
var touch_climb: bool = false
var is_sitting: bool = false
## Story mode: an ordinary person who walks, runs and jumps, without special skills
var is_ordinary: bool = false
var energy_sec: float = 0.0
var human: HumanMovement
## Held to keep facing where the camera looks: other directions are then steps back or sideways
var touch_face: bool = false
var walk_only: bool = false  # Keyboard: Caps Lock changes between walking and running
## While getting in or out of a car: the figure sits, this far from where the body stands
var seat: HumanAnimator.Seat = HumanAnimator.Seat.NONE
var visual_shift: Vector3 = Vector3.ZERO
var _person: CharacterModel
var _person_id: String = "aarav"
var _person_look: Dictionary = {"jacket": "24487a"}

## Skill & fire runtime state
var skill_name: String = "Sprint Leap"
var skill_cooldown: float = 0.0
var skill_max_cooldown: float = 3.5
var fire_cooldown: float = 0.0
var _skill_boost_timer: float = 0.0

## Animation parts
var _visual_root: Node3D
var _limb_nodes: Array[Node3D] = []
var _wing_l: Node3D
var _wing_r: Node3D
var _tail_node: Node3D
var _anim_phase: float = 0.0
var _col_shape: CollisionShape3D
var _pulse_ring: MeshInstance3D
var _pulse_timer: float = 0.0
var _step_timer: float = 0.0
var _projectiles: Array[Dictionary] = []
var eagle_aero: EagleAerodynamics = EagleAerodynamics.new()
var quad_phys: QuadrupedPhysics = QuadrupedPhysics.new()
var _eagle_anim_player: AnimationPlayer = null


func _ready() -> void:
	collision_layer = 8
	collision_mask = 7 | RoadBuilder.PATH_LAYER
	_col_shape = CollisionShape3D.new()
	add_child(_col_shape)

	_visual_root = Node3D.new()
	_visual_root.name = "AvatarVisual"
	add_child(_visual_root)

	human = HumanMovement.new()
	human.name = "HumanMovement"
	add_child(human)
	human.setup(self)
	human.landed.connect(_on_landed)
	human.state_changed.connect(func(s: int): if s == HumanMovement.State.JUMP and human.climb_speed <= 0.0: AudioManager.play_character_sound("Man", "jump"))

	# Expanding pulse ring used by Dog "Bark & Sense" skill
	_pulse_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9; tm.outer_radius = 1.05
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(1.0, 0.84, 0.24, 0.72)
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.emission_enabled = true
	pm.emission = Color(1.0, 0.80, 0.20)
	pm.emission_energy_multiplier = 2.2
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.material = pm
	_pulse_ring.mesh = tm
	_pulse_ring.visible = false
	add_child(_pulse_ring)

	configure(kind)


func enter_story_mode() -> void:
	is_ordinary = true
	_set_mask()


## People don't walk through cars and other people. The animals slip past.
func _set_mask() -> void:
	collision_mask = 7 | RoadBuilder.PATH_LAYER | (8 | PathCar.LAYER if kind == Kind.MAN or is_ordinary else 0)


## Which of the story's leads the player is. Shown the next time they are on foot.
func set_person(id: String, look: Dictionary) -> void:
	_person_id = id
	_person_look = look


func person_id() -> String:
	return _person_id if is_ordinary else "explorer"


## Puts on what this person owns: a bought jacket and running shoes.
func dress() -> void:
	if _person != null:
		_person.queue_free()
	var look := _person_look if is_ordinary else EXPLORER_LOOK
	_person = CharacterModel.create(person_id(), Color(String(SaveManager.data["jackets"].get(person_id(), look["jacket"]))), look)
	_visual_root.add_child(_person)


## Food gives energy: running is faster for this long.
func eat(sec: float) -> void:
	energy_sec = maxf(energy_sec, sec)


func stop_input() -> void:
	touch_move = Vector2.ZERO
	touch_stick = Vector2.ZERO
	touch_sprint = false
	touch_jump_pressed = false
	touch_climb = false
	touch_face = false


func get_kind_label() -> String:
	match kind:
		Kind.MAN:
			return "Man"
		Kind.DOG:
			return "Dog"
		Kind.CAT:
			return "Cat"
		Kind.EAGLE:
			return "Eagle"
	return "Man"


func configure(new_kind: int) -> void:
	free_view = false  # Start with the camera behind
	kind = new_kind
	_set_mask()
	is_sitting = false
	seat = HumanAnimator.Seat.NONE
	visual_shift = Vector3.ZERO
	if _pulse_ring != null:
		_pulse_ring.visible = false
	_pulse_timer = 0.0
	if human != null:
		human.reset()
	touch_climb = false
	touch_sprint = false
	_limb_nodes.clear()
	_person = null
	_wing_l = null
	_wing_r = null
	_eagle_anim_player = null
	_tail_node = null
	if _visual_root != null:
		_visual_root.position = Vector3.ZERO
		_visual_root.rotation = Vector3.ZERO
		for c in _visual_root.get_children():
			c.queue_free()

	var cap := CapsuleShape3D.new()
	match kind:
		Kind.MAN:
			jump_velocity = 6.4
			gravity_scale = 1.0
			is_flying = false
			skill_name = "Sprint Leap"
			skill_max_cooldown = 3.2
			cap.radius = 0.34; cap.height = 1.72
			if _col_shape: _col_shape.position = Vector3(0, 0.86, 0)
			if _visual_root:
				dress()
		Kind.DOG:
			move_speed = 9.0
			jump_velocity = 7.2
			gravity_scale = 1.0
			is_flying = false
			quad_phys.configure(false)
			skill_name = "Bark & Sense"
			skill_max_cooldown = 3.0
			cap.radius = 0.32; cap.height = 0.78
			if _col_shape: _col_shape.position = Vector3(0, 0.44, 0)
			if _visual_root: _build_dog(_visual_root)
		Kind.CAT:
			move_speed = 7.8
			jump_velocity = 11.4
			gravity_scale = 0.78
			is_flying = false
			quad_phys.configure(true)
			skill_name = "High Pounce"
			skill_max_cooldown = 1.8
			cap.radius = 0.24; cap.height = 0.56
			if _col_shape: _col_shape.position = Vector3(0, 0.30, 0)
			if _visual_root: _build_cat(_visual_root)
		Kind.EAGLE:
			move_speed = 23.0
			jump_velocity = 10.0
			gravity_scale = 0.0
			is_flying = true
			eagle_aero.reset_flight(rotation.y, 14.0)
			skill_name = "Thermal Boost"
			skill_max_cooldown = 3.4
			cap.radius = 0.38; cap.height = 0.65
			if _col_shape: _col_shape.position = Vector3(0, 0.35, 0)
			if _visual_root: _build_eagle(_visual_root)

	if _col_shape:
		_col_shape.shape = cap
	skill_cooldown = 0.0
	_skill_boost_timer = 0.0
	if PhysicsManager != null:
		PhysicsManager.register_entity("player_avatar", get_kind_label().to_lower(), self, cap.radius)


func trigger_jump() -> bool:
	is_sitting = false
	if is_flying:
		velocity = eagle_aero.trigger_takeoff(velocity)
		AudioManager.play_character_sound(get_kind_label(), "flap")
		emit_signal("action_triggered", get_kind_label(), "Wing Flap")
		return true
	if kind == Kind.MAN:
		var ready := human.can_jump()
		if ready:
			human.leap(human.jump_velocity)
		else:
			human.jump()  # Counts if the landing is close
		return ready
	if _air_sec < 0.15 or touch_climb:  # A moment of grace, for walking downhill
		velocity.y = jump_velocity
		_air_sec = 0.15  # One jump at a time
		AudioManager.play_character_sound(get_kind_label(), "jump")
		emit_signal("action_triggered", get_kind_label(), "Jump")
		return true
	return false


func can_punch() -> bool:
	return kind == Kind.MAN


func punch() -> bool:
	if not can_punch() or _punch_wait > 0.0:
		return false
	_punch_wait = 0.45
	is_sitting = false
	if _person != null:
		_person.punch()
	return true


## Animals: with the joystick, pushing against something low hops over it.
func _hop_over(delta: float) -> void:
	var fwd := global_transform.basis.z.normalized()
	if touch_stick.length() < 0.6 or not is_on_wall() or not is_on_floor() or get_wall_normal().dot(fwd) > -0.6:
		_blocked_time = 0.0
		return
	_blocked_time += delta
	if _blocked_time < 0.4:
		return
	_blocked_time = 0.0
	var from := global_position + Vector3.UP * 1.15
	var ray := PhysicsRayQueryParameters3D.create(from, from + fwd * 1.0, collision_mask, [get_rid()])
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		trigger_jump()


func toggle_sit() -> bool:
	is_sitting = not is_sitting
	var lbl := ("Perch" if is_sitting else "Soar") if is_flying else ("Sit" if is_sitting else "Stand")
	emit_signal("action_triggered", get_kind_label(), lbl)
	return is_sitting


func trigger_fire() -> bool:
	if fire_cooldown > 0.0:
		return false
	fire_cooldown = 0.36
	AudioManager.play_character_sound(get_kind_label(), "fire")
	var fwd := global_transform.basis.z.normalized()
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22 if kind == Kind.EAGLE else (0.18 if kind == Kind.MAN else 0.14)
	sm.height = sm.radius * 2.0
	var mat := StandardMaterial3D.new()
	var col := Color(1.0, 0.84, 0.22)
	var action_lbl := "Sky Bolt"
	match kind:
		Kind.MAN:
			col = Color(1.0, 0.36, 0.16)
			action_lbl = "Signal Flare"
		Kind.DOG:
			col = Color(1.0, 0.92, 0.36)
			action_lbl = "Sonic Bark"
			_pulse_timer = 0.8
			_pulse_ring.visible = true
			_pulse_ring.scale = Vector3(0.4, 0.4, 0.4)
		Kind.CAT:
			col = Color(0.26, 0.92, 1.0)
			action_lbl = "Claw Spark"
		Kind.EAGLE:
			col = Color(1.0, 0.78, 0.16)
			action_lbl = "Sky Bolt"
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	orb.mesh = sm
	var spawn_off := Vector3(0.0, 0.55 if kind != Kind.MAN else 1.25, 0.0) + fwd * 0.9
	var parent_node := get_parent()
	if parent_node != null:
		orb.position = global_position + spawn_off
		parent_node.add_child(orb)
		_projectiles.append({
			"node": orb,
			"vel": fwd * (42.0 if is_flying else 28.0) + Vector3(0.0, 1.6 if kind == Kind.MAN else 0.0, 0.0),
			"life": 1.6,
		})
	GameConfig.trigger_rumble(0.18, 0.28, 0.08)
	emit_signal("action_triggered", get_kind_label(), action_lbl)
	return true


func trigger_skill() -> bool:
	if skill_cooldown > 0.0:
		return false
	is_sitting = false
	skill_cooldown = skill_max_cooldown
	match kind:
		Kind.MAN:
			_skill_boost_timer = 2.0
			if is_on_floor():
				human.leap(jump_velocity * 1.18)
			AudioManager.play_character_sound("man", "skill")
		Kind.DOG:
			_pulse_timer = 1.2
			_pulse_ring.visible = true
			_pulse_ring.scale = Vector3(0.4, 0.4, 0.4)
			AudioManager.play_character_sound("dog", "bark")
			emit_signal("bark_pulse", global_position)
		Kind.CAT:
			velocity.y = jump_velocity * 1.28
			var fwd := global_transform.basis.z.normalized()
			velocity.x += fwd.x * 7.5
			velocity.z += fwd.z * 7.5
			AudioManager.play_character_sound("cat", "meow")
		Kind.EAGLE:
			_skill_boost_timer = 1.9
			velocity.y = 14.0
			AudioManager.play_character_sound("eagle", "screech")
	GameConfig.trigger_rumble(0.28, 0.35, 0.12)
	emit_signal("skill_triggered", get_kind_label(), skill_name)
	return true


func _physics_process(delta: float) -> void:
	if not _projectiles.is_empty():
		var keep: Array[Dictionary] = []
		for pr in _projectiles:
			var life := float(pr["life"]) - delta
			var node := pr["node"] as Node3D
			if life > 0.0 and is_instance_valid(node):
				var pvel: Vector3 = pr["vel"]
				pvel.y -= 3.2 * delta
				node.global_position += pvel * delta
				pr["vel"] = pvel
				pr["life"] = life
				keep.append(pr)
			elif is_instance_valid(node):
				node.queue_free()
		_projectiles = keep

	if not visible:
		return
	_punch_wait = maxf(0.0, _punch_wait - delta)
	if skill_cooldown > 0.0:
		skill_cooldown = maxf(0.0, skill_cooldown - delta)
	if fire_cooldown > 0.0:
		fire_cooldown = maxf(0.0, fire_cooldown - delta)
	if _skill_boost_timer > 0.0:
		_skill_boost_timer = maxf(0.0, _skill_boost_timer - delta)

	# Gather keyboard / gamepad / touch input
	var fwd_in := Input.get_action_strength("throttle") - Input.get_action_strength("brake") + touch_move.y
	var turn_in := Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right") - touch_move.x
	var stick := touch_stick
	if GameConfig.gamepad_connected:
		var pad := Vector2(Input.get_joy_axis(GameConfig.gamepad_device_id, JOY_AXIS_LEFT_X), -Input.get_joy_axis(GameConfig.gamepad_device_id, JOY_AXIS_LEFT_Y))
		if pad.length() > 0.2:
			stick = pad.limit_length(1.0)
			turn_in = 0.0  # The stick's sideways part is already in steer_left and steer_right
	fwd_in = clampf(fwd_in, -1.0, 1.0)
	turn_in = clampf(turn_in, -1.0, 1.0)

	var is_sprinting := touch_sprint or (InputMap.has_action("avatar_sprint") and Input.is_action_pressed("avatar_sprint"))
	var is_climbing := (touch_climb or (InputMap.has_action("avatar_climb") and Input.is_action_pressed("avatar_climb"))) and not is_ordinary

	if absf(fwd_in) > 0.15 or stick != Vector2.ZERO or is_climbing or is_sprinting:
		is_sitting = false

	if human.ordered_velocity != Vector3.INF:  # On the way to a car door
		touch_jump_pressed = false
		touch_skill_pressed = false
		_move_person(Vector2.ZERO, false, false, delta)
		return
	if touch_jump_pressed or (InputMap.has_action("avatar_jump") and Input.is_action_just_pressed("avatar_jump")):
		touch_jump_pressed = false
		trigger_jump()
	if (InputMap.has_action("avatar_skill") and Input.is_action_just_pressed("avatar_skill")) or touch_skill_pressed:
		touch_skill_pressed = false
		if is_ordinary:
			trigger_jump()
		else:
			trigger_skill()

	if kind == Kind.MAN:
		_move_person(Vector2(-turn_in, fwd_in) + stick, is_sprinting, is_climbing, delta)
		return
	if stick != Vector2.ZERO:
		var steer := _steer_with_stick(stick, delta)
		turn_in = steer.x
		fwd_in = steer.y
	else:
		_stick_time = 0.0
		if absf(turn_in) > 0.05 or absf(fwd_in) > 0.05:
			free_view = false
		var turn_rate := 2.9 if kind != Kind.EAGLE else 2.2
		if not is_flying:
			rotation.y += turn_in * turn_rate * delta

	var speed_mult := 1.0
	if _skill_boost_timer > 0.0 and kind == Kind.EAGLE:
		speed_mult = 1.85
	elif is_sprinting:
		speed_mult = 1.65 if is_flying else 1.75
	if is_sitting:
		speed_mult = 0.0

	var fwd_dir := global_transform.basis.z.normalized()
	var target_vel := fwd_dir * (fwd_in * move_speed * speed_mult)

	if is_flying:
		var climb := touch_ascend
		if is_climbing:
			climb = maxf(climb, 1.0)
		if InputMap.has_action("avatar_up") and Input.is_action_pressed("avatar_up"):
			climb += 0.75
		if InputMap.has_action("avatar_down") and Input.is_action_pressed("avatar_down"):
			climb -= 0.75
		if touch_flap:
			climb = maxf(climb, 0.85)
			fwd_in = maxf(fwd_in, 0.6)
		if touch_land:
			climb = -0.85
			is_sitting = true
		if _skill_boost_timer > 0.0:
			climb = maxf(climb, 0.78)
		if is_sitting and not touch_flap:
			climb = -0.45 if not touch_land else -0.85
		var ground_y := WorldDatabase.get_surface_height(global_position.x, global_position.z)
		var near_ground := global_position.y <= ground_y + 1.2
		var wind_vec := PhysicsManager.get_wind_at(global_position) if PhysicsManager != null else Vector3(GameConfig.wind_kmh * 0.08, 0.0, 0.0)
		var updraft := PhysicsManager.get_thermal_updraft_at(global_position) if PhysicsManager != null else 1.2
		var air_rho := PhysicsManager.AIR_DENSITY if PhysicsManager != null else 1.002
		eagle_aero.yaw_rad = rotation.y
		var eff_fwd := clampf(fwd_in * eagle_speed_scale, -1.0, 1.4)
		if touch_glide:
			eff_fwd = 0.05
			climb = maxf(climb, -0.05)
		var aero := eagle_aero.step_flight(
			delta, global_position, velocity,
			maxf(eff_fwd, 0.0), turn_in, climb, is_sprinting or _skill_boost_timer > 0.0 or eagle_speed_scale > 1.25,
			is_sitting and near_ground, near_ground, wind_vec, updraft, air_rho
		)
		var new_vel: Vector3 = aero["velocity"]
		# Allow explicit backward flight / air-braking when holding Back/Down
		if fwd_in < -0.15 and not touch_land:
			var back_dir := -global_transform.basis.z.normalized()
			new_vel = new_vel.lerp(back_dir * (8.5 * eagle_speed_scale * absf(fwd_in)) + Vector3(0.0, climb * 5.0, 0.0), clampf(delta * 5.0, 0.0, 1.0))
		else:
			new_vel.x *= clampf(eagle_speed_scale, 0.5, 1.8)
			new_vel.z *= clampf(eagle_speed_scale, 0.5, 1.8)
		velocity = new_vel
		rotation.y = float(aero["yaw"])
		if _visual_root != null:
			_visual_root.rotation.x = float(aero["pitch"])
			_visual_root.rotation.z = float(aero["bank"])
		if _eagle_anim_player != null:
			var target_anim := "Glide" if touch_glide else ("Flap" if touch_flap else String(aero["anim"]))
			if _eagle_anim_player.has_animation(target_anim) and _eagle_anim_player.current_animation != target_anim:
				_eagle_anim_player.play(target_anim, 0.2)
		move_and_slide()
		var min_y := ground_y + (0.42 if (is_sitting or touch_land) else 2.0)
		if global_position.y < min_y:
			global_position.y = min_y
			velocity.y = maxf(velocity.y, 0.0 if (is_sitting or touch_land) else 1.2)
	else:
		velocity.x = lerpf(velocity.x, target_vel.x, clampf(delta * 8.5, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, target_vel.z, clampf(delta * 8.5, 0.0, 1.0))
		if is_climbing:
			velocity.y = lerpf(velocity.y, 5.4, clampf(delta * 8.0, 0.0, 1.0))
		elif not is_on_floor():
			velocity.y -= 15.8 * gravity_scale * delta
		elif velocity.y < 0.0:
			velocity.y = -0.1
		if PhysicsManager != null:
			var buoy := PhysicsManager.compute_buoyancy_force(global_position, 0.04, 0.6, velocity)
			if buoy != Vector3.ZERO:
				velocity += buoy * delta
		move_and_slide()
		_air_sec = 0.0 if is_on_floor() else _air_sec + delta
		if _air_sec > 0.35 and not _is_above_ground():
			_return_to_surface()
		_step_out_from_under_road()

		var q_res := quad_phys.step_quadruped(
			delta, Vector2(velocity.x, velocity.z).length(), turn_in,
			is_on_floor(), is_sprinting, is_climbing, is_sitting,
			get_floor_normal(), global_transform.basis.z.normalized(), global_transform.basis.x.normalized()
		)
		if _visual_root != null:
			_visual_root.position.y = lerpf(_visual_root.position.y, float(q_res["sit_drop_y"]), clampf(delta * 10.0, 0.0, 1.0))
			_visual_root.rotation.x = float(q_res["pitch"])
			_visual_root.rotation.z = float(q_res["roll"])

	if PhysicsManager != null:
		PhysicsManager.update_entity_state("player_avatar", global_position, velocity, false)

	if not is_flying and GameConfig.is_phone and GameConfig.simple_controls:
		_hop_over(delta)

	var h_spd := Vector2(velocity.x, velocity.z).length()
	if not is_flying and not is_sitting:
		if is_climbing:
			_step_timer -= delta
			if _step_timer <= 0.0:
				_step_timer = 0.34
				AudioManager.play_character_sound(get_kind_label(), "climb")
		elif is_on_floor() and h_spd > 1.2:
			_step_timer -= delta
			if _step_timer <= 0.0:
				_step_timer = clampf(1.65 / h_spd, 0.20, 0.48)
				AudioManager.play_character_sound(get_kind_label(), "footstep")
		else:
			_step_timer = 0.08
	_animate(delta, h_spd * (1.35 if is_sprinting else 1.0))

	if _pulse_timer > 0.0:
		_pulse_timer -= delta
		var t := 1.0 - (_pulse_timer / 1.2)
		var sc := lerpf(0.6, 28.0, t)
		_pulse_ring.scale = Vector3(sc, 1.0, sc)
		if _pulse_timer <= 0.0:
			_pulse_ring.visible = false


## push: x = right, y = forward, as seen from the camera.
func _move_person(push: Vector2, sprinting: bool, climbing: bool, delta: float) -> void:
	if InputMap.has_action("avatar_walk") and Input.is_action_just_pressed("avatar_walk"):
		walk_only = not walk_only
	if is_sitting:
		push = Vector2.ZERO
	free_view = true
	var cam := get_viewport().get_camera_3d()
	var rig := cam.get_parent() as CameraRig if cam != null else null
	var first_person := rig != null and rig.current_mode == CameraRig.Mode.COCKPIT
	if rig != null and rig.current_mode in [CameraRig.Mode.CHASE, CameraRig.Mode.COCKPIT]:
		human.view_yaw = rig.get_heading()
	elif cam != null:
		human.view_yaw = atan2(-cam.global_transform.basis.z.x, -cam.global_transform.basis.z.z)
	if first_person and human.ordered_velocity == Vector3.INF:
		rotation.y = human.view_yaw
	human.face_view = first_person or touch_face or (rig != null and rig.is_looking_with_mouse()) \
		or (InputMap.has_action("avatar_face") and Input.is_action_pressed("avatar_face"))

	human.speed_factor = 1.15 if bool(SaveManager.data["running_shoes"]) else 1.0
	if _skill_boost_timer > 0.0:
		human.speed_factor *= 1.85
	if energy_sec > 0.0:
		energy_sec -= delta
		human.speed_factor *= 1.2
	human.climb_speed = 5.4 if climbing else 0.0
	human.step(push.limit_length(1.0), walk_only and touch_stick == Vector2.ZERO, sprinting, delta)

	_air_sec = human.air_sec
	if _air_sec > 0.35 and not _is_above_ground():
		_return_to_surface()
	_step_out_from_under_road()
	_person_sounds(climbing, delta)
	pose_person(delta)


func _person_sounds(climbing: bool, delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	_step_timer -= delta
	if climbing:
		if _step_timer <= 0.0:
			_step_timer = 0.34
			AudioManager.play_character_sound("Man", "climb")
	elif not human.is_grounded() or speed < 0.8:
		_step_timer = 0.08
	elif _step_timer <= 0.0:
		_step_timer = (0.5 + 0.17 * speed) / speed  # One step of the walk or run that is shown
		AudioManager.play_character_sound("Man", "footstep")


## Shows the pose that fits the movement. Also called while a car door sequence moves the figure.
func pose_person(delta: float) -> void:
	if _person == null:
		return
	_visual_root.position = visual_shift + Vector3(0.0, human.step_offset, 0.0)
	var turned := global_transform.basis.inverse()
	var normal := turned * get_floor_normal() if is_on_floor() else Vector3.UP
	var sits := seat if seat != HumanAnimator.Seat.NONE else (HumanAnimator.Seat.GROUND if is_sitting else HumanAnimator.Seat.NONE)
	_person.animate_motion(human.state, turned * velocity, rotation.y, human.is_grounded(), sits, normal, delta)


func _on_landed(speed_ms: float) -> void:
	AudioManager.play_character_sound("Man", "footstep")
	if _person != null:
		_person.land(clampf((speed_ms - 1.5) / 8.0, 0.15, 1.0))
	if speed_ms > human.hard_landing_ms:
		GameConfig.trigger_rumble(0.3, 0.4, 0.12)


func _is_above_ground() -> bool:
	var from := global_position + Vector3.UP
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 80.0, 3)).is_empty()


## Only for someone who really is below the ground. It must not go by the hill's original height:
## roads are cut several metres into it, and people on such a road would be thrown into the air.
func _return_to_surface() -> void:
	global_position.y = WorldDatabase.get_surface_height(global_position.x, global_position.z) + 0.3
	velocity = Vector3.ZERO
	_air_sec = 0.0
	human.reset()


## The bank of a road is not solid, so someone can walk in under its edge from the downhill side.
func _step_out_from_under_road() -> void:
	var low := global_position + Vector3.UP * 0.4  # Looking down, because a road is only solid from above
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(low + Vector3.UP * 2.6, low, 2 | RoadBuilder.PATH_LAYER))
	if not hit.is_empty():
		global_position.y = (hit["position"] as Vector3).y + 0.05
		velocity.y = 0.0


## Turns towards the joystick's direction and stops there. Returns how hard to turn and to walk.
func _steer_with_stick(stick: Vector2, delta: float) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	var rig := cam.get_parent() as CameraRig if cam != null else null
	if rig != null and rig.current_mode == CameraRig.Mode.COCKPIT:
		# The view turns with the character here, so sideways has to be a gentle turn
		rotation.y -= stick.x * 1.6 * delta
		return Vector2(-stick.x, stick.y)
	free_view = true
	_stick_time += delta
	if _stick_time < TAP_SEC:
		return Vector2.ZERO
	var view := -cam.global_transform.basis.z if cam != null else global_transform.basis.z
	var left := angle_difference(rotation.y, atan2(view.x, view.z) - atan2(stick.x, stick.y))
	var most := (STICK_TURN if not is_flying else STICK_TURN_FLYING) * delta
	rotation.y += clampf(left, -most, most)
	return Vector2(clampf(left, -1.0, 1.0), stick.length() * maxf(0.0, cos(left)))


func _animate(delta: float, horiz_speed: float) -> void:
	if is_flying:
		_anim_phase += delta * (9.5 if _skill_boost_timer > 0.0 else 6.2)
		var flap := sin(_anim_phase) * 0.55
		if _wing_l != null: _wing_l.rotation.z = flap
		if _wing_r != null: _wing_r.rotation.z = -flap
		return

	var moving := horiz_speed > 0.35
	_anim_phase += delta * (horiz_speed * 2.2 + 2.0)
	var swing := sin(_anim_phase) * (0.55 if moving else 0.04)
	for i in range(_limb_nodes.size()):
		var dir := 1.0 if (i % 2 == 0) else -1.0
		_limb_nodes[i].rotation.x = swing * dir
	if _tail_node != null:
		_tail_node.rotation.y = sin(_anim_phase * 2.1) * (0.45 if kind == Kind.DOG else 0.22)


func _add_part(parent: Node3D, part: String, coat: Color, at: Vector3) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = AnimalMesh.get_mesh(part, coat)
	mi.position = at
	parent.add_child(mi)
	return mi


func _build_dog(root: Node3D) -> void:
	var coat := Color(0.62, 0.43, 0.25)
	_add_part(root, "dog", coat, Vector3.ZERO)
	for p in [[-0.09, 0.24], [0.09, 0.24], [-0.09, -0.28], [0.09, -0.28]]:
		_limb_nodes.append(_add_part(root, "dog_leg", coat, Vector3(p[0], 0.38, p[1])))
	_tail_node = _add_part(root, "dog_tail", coat, Vector3(0, 0.56, -0.38))


func _build_cat(root: Node3D) -> void:
	var coat := Color(0.76, 0.47, 0.22)
	_add_part(root, "cat", coat, Vector3.ZERO)
	for p in [[-0.055, 0.17], [0.055, 0.17], [-0.055, -0.18], [0.055, -0.18]]:
		_limb_nodes.append(_add_part(root, "cat_leg", coat, Vector3(p[0], 0.22, p[1])))
	_tail_node = _add_part(root, "cat_tail", coat, Vector3(0, 0.33, -0.25))


func _build_eagle(root: Node3D) -> void:
	var hero := ModelLibrary.scene("characters/EAGLE_001")
	if hero != null:
		hero.name = "EagleHero"
		root.add_child(hero)
		var ap := hero.find_child("*", true, false)
		for child in hero.find_children("*", "AnimationPlayer", true, false):
			var player := child as AnimationPlayer
			_eagle_anim_player = player
			if player.has_animation("Glide"):
				player.play("Glide")
			break
		return
	var coat := Color(0.25, 0.17, 0.11)
	_add_part(root, "eagle", coat, Vector3.ZERO)
	_wing_l = _add_part(root, "wing_left", coat, Vector3(0.10, 0.36, 0.10))
	_wing_r = _add_part(root, "wing_right", coat, Vector3(-0.10, 0.36, 0.10))
