class_name AvatarController
extends CharacterBody3D
## Controllable non-vehicle avatar for DARJEELING 3D:
## Supports Man (Explorer), Dog (Bhutia Hill Dog), Cat (Rooftop Agile), and Eagle (Golden Eagle).
## Each avatar features a distinct animated procedural 3D model, movement physics, and unique Skill.

signal skill_triggered(avatar_label: String, skill_label: String)
signal action_triggered(avatar_label: String, action_label: String)
signal bark_pulse(origin: Vector3)

enum Kind {
	MAN = 1,
	DOG = 2,
	CAT = 3,
	EAGLE = 4,
}

const TAP_SEC := 0.1  # A shorter touch on the joystick does nothing
const STICK_TURN := 9.0  # Radians per second
const STICK_TURN_FLYING := 3.2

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
var touch_skill_pressed: bool = false
var touch_sprint: bool = false
var touch_jump_pressed: bool = false
var touch_climb: bool = false
var is_sitting: bool = false
## Story mode: an ordinary person who walks, runs and jumps, without special skills
var is_ordinary: bool = false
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


func _ready() -> void:
	collision_layer = 8
	collision_mask = 7
	_col_shape = CollisionShape3D.new()
	add_child(_col_shape)

	_visual_root = Node3D.new()
	_visual_root.name = "AvatarVisual"
	add_child(_visual_root)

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
	collision_mask |= 8 | PathCar.LAYER


## Which of the story's leads the player is. Shown the next time they are on foot.
func set_person(id: String, look: Dictionary) -> void:
	_person_id = id
	_person_look = look


func stop_input() -> void:
	touch_move = Vector2.ZERO
	touch_stick = Vector2.ZERO
	touch_sprint = false
	touch_jump_pressed = false
	touch_climb = false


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
	is_sitting = false
	touch_climb = false
	touch_sprint = false
	_limb_nodes.clear()
	_person = null
	_wing_l = null
	_wing_r = null
	_tail_node = null
	if _visual_root != null:
		_visual_root.position = Vector3.ZERO
		_visual_root.rotation = Vector3.ZERO
		for c in _visual_root.get_children():
			c.queue_free()

	var cap := CapsuleShape3D.new()
	match kind:
		Kind.MAN:
			move_speed = 6.0
			jump_velocity = 6.4
			gravity_scale = 1.0
			is_flying = false
			skill_name = "Sprint Leap"
			skill_max_cooldown = 3.2
			cap.radius = 0.34; cap.height = 1.72
			if _col_shape: _col_shape.position = Vector3(0, 0.86, 0)
			if _visual_root:
				if is_ordinary:
					_person = CharacterModel.create(_person_id, Color(String(_person_look["jacket"])), _person_look)
					_visual_root.add_child(_person)
				else:
					_build_man(_visual_root)
		Kind.DOG:
			move_speed = 9.0
			jump_velocity = 7.2
			gravity_scale = 1.0
			is_flying = false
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
			skill_name = "Thermal Boost"
			skill_max_cooldown = 3.4
			cap.radius = 0.38; cap.height = 0.65
			if _col_shape: _col_shape.position = Vector3(0, 0.35, 0)
			if _visual_root: _build_eagle(_visual_root)

	if _col_shape:
		_col_shape.shape = cap
	skill_cooldown = 0.0
	_skill_boost_timer = 0.0


func trigger_jump() -> bool:
	is_sitting = false
	if is_flying:
		velocity.y = maxf(velocity.y, jump_velocity)
		AudioManager.play_character_sound(get_kind_label(), "flap")
		emit_signal("action_triggered", get_kind_label(), "Wing Flap")
		return true
	var ground_y := WorldDatabase.get_ground_height(global_position.x, global_position.z)
	if is_on_floor() or touch_climb or absf(global_position.y - ground_y) < 1.8:
		velocity.y = jump_velocity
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


## With the joystick there is no jump button, so pushing against something low hops over it.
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
				velocity.y = jump_velocity * 1.18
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

	if touch_jump_pressed or (InputMap.has_action("avatar_jump") and Input.is_action_just_pressed("avatar_jump")):
		touch_jump_pressed = false
		trigger_jump()
	if (InputMap.has_action("avatar_skill") and Input.is_action_just_pressed("avatar_skill")) or touch_skill_pressed:
		touch_skill_pressed = false
		if is_ordinary:
			trigger_jump()
		else:
			trigger_skill()

	if stick != Vector2.ZERO:
		var steer := _steer_with_stick(stick, delta)
		turn_in = steer.x
		fwd_in = steer.y
	else:
		_stick_time = 0.0
		if absf(turn_in) > 0.05 or absf(fwd_in) > 0.05:
			free_view = false
		var turn_rate := 2.9 if kind != Kind.EAGLE else 2.2
		rotation.y += turn_in * turn_rate * delta

	var speed_mult := 1.0
	if _skill_boost_timer > 0.0 and (kind == Kind.MAN or kind == Kind.EAGLE):
		speed_mult = 1.85
	elif is_sprinting:
		speed_mult = 1.65 if is_flying else 1.75
	if is_sitting:
		speed_mult = 0.0

	var wind_drift := Vector3(GameConfig.wind_kmh * 0.04, 0.0, 0.0) if (is_flying and not is_sitting) else Vector3.ZERO
	var fwd_dir := global_transform.basis.z.normalized()
	var target_vel := fwd_dir * (fwd_in * move_speed * speed_mult) + wind_drift

	if _visual_root != null:
		var target_vy := -0.34 if (is_sitting and not is_flying) else 0.0
		_visual_root.position.y = lerpf(_visual_root.position.y, target_vy, clampf(delta * 10.0, 0.0, 1.0))

	if is_flying:
		var climb := touch_ascend
		if is_climbing:
			climb = maxf(climb, 1.0)
		if InputMap.has_action("avatar_up") and Input.is_action_pressed("avatar_up"):
			climb += 0.75
		if InputMap.has_action("avatar_down") and Input.is_action_pressed("avatar_down"):
			climb -= 0.75
		if _skill_boost_timer > 0.0:
			climb = maxf(climb, 0.78)
		if is_sitting:
			climb = 0.0
		velocity.x = lerpf(velocity.x, target_vel.x, clampf(delta * 4.5, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, target_vel.z, clampf(delta * 4.5, 0.0, 1.0))
		velocity.y = lerpf(velocity.y, climb * 12.5, clampf(delta * 3.8, 0.0, 1.0))
		if _visual_root != null:
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, -turn_in * (0.10 if is_sitting else 0.42), clampf(delta * 5.0, 0.0, 1.0))
		move_and_slide()
		var min_y := WorldDatabase.get_ground_height(global_position.x, global_position.z) + 2.4
		if global_position.y < min_y:
			global_position.y = min_y
			velocity.y = maxf(velocity.y, 1.0)
	else:
		velocity.x = lerpf(velocity.x, target_vel.x, clampf(delta * 8.5, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, target_vel.z, clampf(delta * 8.5, 0.0, 1.0))
		if is_climbing:
			velocity.y = lerpf(velocity.y, 5.4, clampf(delta * 8.0, 0.0, 1.0))
		elif not is_on_floor():
			velocity.y -= 15.8 * gravity_scale * delta
		elif velocity.y < 0.0:
			velocity.y = -0.1
		move_and_slide()
		var ground_y := WorldDatabase.get_ground_height(global_position.x, global_position.z)
		if global_position.y < ground_y - 3.0:
			global_position.y = ground_y + 0.6
			velocity.y = 0.0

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
	if _person != null:
		_person.animate(horiz_speed, delta)
		return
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
	if can_punch() and _punch_wait > 0.13:
		_limb_nodes[2].rotation.x = -1.6 * sin(PI * (_punch_wait - 0.13) / 0.32)
	if _tail_node != null:
		_tail_node.rotation.y = sin(_anim_phase * 2.1) * (0.45 if kind == Kind.DOG else 0.22)


func _mat(col: Color, rough: float = 0.78) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build_man(root: Node3D) -> void:
	var skin := _mat(Color(0.78, 0.58, 0.44))
	var jacket := _mat(Color(0.14, 0.28, 0.48))
	var muffler := _mat(Color(0.78, 0.16, 0.14))
	var pants := _mat(Color(0.18, 0.19, 0.22))
	var cap_m := _mat(Color(0.56, 0.14, 0.18))  # Himalayan Dhaka topi style accent
	var pack := _mat(Color(0.28, 0.34, 0.22))

	_box(root, Vector3(0.46, 0.58, 0.26), Vector3(0, 1.04, 0), jacket)
	_box(root, Vector3(0.32, 0.11, 0.28), Vector3(0, 1.34, 0.02), muffler)
	_box(root, Vector3(0.26, 0.28, 0.26), Vector3(0, 1.52, 0), skin)
	_box(root, Vector3(0.28, 0.12, 0.28), Vector3(0, 1.67, 0), cap_m)
	_box(root, Vector3(0.34, 0.42, 0.16), Vector3(0, 1.08, -0.20), pack)

	for sx in [-0.14, 0.14]:
		var leg := Node3D.new(); leg.position = Vector3(sx, 0.74, 0)
		_box(leg, Vector3(0.15, 0.72, 0.16), Vector3(0, -0.36, 0), pants)
		root.add_child(leg); _limb_nodes.append(leg)
	for sx in [-0.30, 0.30]:
		var arm := Node3D.new(); arm.position = Vector3(sx, 1.24, 0)
		_box(arm, Vector3(0.12, 0.56, 0.13), Vector3(0, -0.26, 0), jacket)
		root.add_child(arm); _limb_nodes.append(arm)


func _build_dog(root: Node3D) -> void:
	var fur := _mat(Color(0.68, 0.46, 0.24), 0.92)
	var chest := _mat(Color(0.92, 0.86, 0.74), 0.92)
	var dark := _mat(Color(0.16, 0.12, 0.09))

	_box(root, Vector3(0.38, 0.34, 0.78), Vector3(0, 0.50, 0), fur)
	_box(root, Vector3(0.26, 0.24, 0.22), Vector3(0, 0.48, 0.34), chest)
	_box(root, Vector3(0.28, 0.26, 0.28), Vector3(0, 0.70, 0.42), fur)
	_box(root, Vector3(0.14, 0.12, 0.18), Vector3(0, 0.64, 0.60), dark)
	for sx in [-0.14, 0.14]:
		_box(root, Vector3(0.08, 0.14, 0.08), Vector3(sx, 0.82, 0.36), dark)
	for p in [[-0.13, 0.28], [0.13, 0.28], [-0.13, -0.28], [0.13, -0.28]]:
		var leg := Node3D.new(); leg.position = Vector3(p[0], 0.34, p[1])
		_box(leg, Vector3(0.10, 0.34, 0.10), Vector3(0, -0.17, 0), fur)
		root.add_child(leg); _limb_nodes.append(leg)
	_tail_node = Node3D.new(); _tail_node.position = Vector3(0, 0.62, -0.39)
	_box(_tail_node, Vector3(0.08, 0.28, 0.08), Vector3(0, 0.12, -0.06), fur)
	root.add_child(_tail_node)


func _build_cat(root: Node3D) -> void:
	var coat := _mat(Color(0.84, 0.52, 0.22), 0.88)
	var white := _mat(Color(0.95, 0.92, 0.88))

	_box(root, Vector3(0.24, 0.22, 0.52), Vector3(0, 0.32, 0), coat)
	_box(root, Vector3(0.20, 0.18, 0.20), Vector3(0, 0.46, 0.26), coat)
	_box(root, Vector3(0.14, 0.10, 0.08), Vector3(0, 0.41, 0.35), white)
	for sx in [-0.08, 0.08]:
		_box(root, Vector3(0.06, 0.10, 0.05), Vector3(sx, 0.58, 0.24), coat)
	for p in [[-0.08, 0.18], [0.08, 0.18], [-0.08, -0.18], [0.08, -0.18]]:
		var leg := Node3D.new(); leg.position = Vector3(p[0], 0.22, p[1])
		_box(leg, Vector3(0.06, 0.22, 0.06), Vector3(0, -0.11, 0), white)
		root.add_child(leg); _limb_nodes.append(leg)
	_tail_node = Node3D.new(); _tail_node.position = Vector3(0, 0.38, -0.26)
	_box(_tail_node, Vector3(0.05, 0.34, 0.05), Vector3(0, 0.16, -0.05), coat)
	root.add_child(_tail_node)


func _build_eagle(root: Node3D) -> void:
	var plumage := _mat(Color(0.24, 0.16, 0.10), 0.85)
	var golden := _mat(Color(0.76, 0.58, 0.22), 0.72)
	var beak := _mat(Color(0.92, 0.72, 0.16), 0.4)

	_box(root, Vector3(0.32, 0.26, 0.78), Vector3(0, 0.30, 0), plumage)
	_box(root, Vector3(0.22, 0.20, 0.24), Vector3(0, 0.40, 0.42), golden)
	_box(root, Vector3(0.08, 0.08, 0.18), Vector3(0, 0.36, 0.60), beak)
	_box(root, Vector3(0.46, 0.05, 0.42), Vector3(0, 0.30, -0.52), plumage)

	_wing_l = Node3D.new(); _wing_l.position = Vector3(0.16, 0.36, 0.06)
	_box(_wing_l, Vector3(1.25, 0.06, 0.46), Vector3(0.62, 0, -0.04), plumage)
	root.add_child(_wing_l)

	_wing_r = Node3D.new(); _wing_r.position = Vector3(-0.16, 0.36, 0.06)
	_box(_wing_r, Vector3(1.25, 0.06, 0.46), Vector3(-0.62, 0, -0.04), plumage)
	root.add_child(_wing_r)
