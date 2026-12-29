class_name ExplorerController
extends CharacterBody3D
## Exploration-only controller for DARJEELING 3D.
## Supports First-Person walking, Third-Person walking, and Free Camera 3D navigation
## across Darjeeling's roads, paths, stairs, landmarks, and terrain—with zero game/combat systems.

signal location_changed(pos: Vector3)

var is_free_cam: bool = false
var fly_speed: float = 28.0
var walk_only: bool = false

var touch_move: Vector2 = Vector2.ZERO
var touch_stick: Vector2 = Vector2.ZERO
var touch_sprint: bool = false
var touch_jump_pressed: bool = false
var touch_ascend: float = 0.0
var free_view: bool = true

var human: HumanMovement
var _visual_root: Node3D
var _person: CharacterModel
var _col_shape: CollisionShape3D
var _step_timer: float = 0.0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 7 | RoadBuilder.PATH_LAYER
	_col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.86, 0.0)
	add_child(_col_shape)

	_visual_root = Node3D.new()
	_visual_root.name = "ExplorerVisual"
	add_child(_visual_root)

	_person = CharacterModel.create("explorer", Color("24487a"), {"jacket": "24487a", "scarf": "a02c26", "hat": "7c2430", "pack": "4a5638"})
	_visual_root.add_child(_person)

	human = HumanMovement.new()
	human.name = "HumanMovement"
	add_child(human)
	human.setup(self)
	human.landed.connect(func(_spd: float): AudioManager.play_character_sound("Man", "footstep"))


func set_free_camera(enabled: bool) -> void:
	is_free_cam = enabled
	_col_shape.disabled = enabled
	if _visual_root != null:
		_visual_root.visible = not enabled
	velocity = Vector3.ZERO
	if enabled and global_position.y < WorldDatabase.get_surface_height(global_position.x, global_position.z) + 3.0:
		global_position.y += 4.5


func teleport_to(pos: Vector3, yaw_deg: float = 0.0) -> void:
	var target_y := pos.y
	if not is_free_cam:
		target_y = maxf(pos.y, WorldDatabase.get_surface_height(pos.x, pos.z) + 0.5)
	global_position = Vector3(pos.x, target_y, pos.z)
	rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	velocity = Vector3.ZERO
	if human != null:
		human.reset()
	emit_signal("location_changed", global_position)


func stop_input() -> void:
	touch_move = Vector2.ZERO
	touch_stick = Vector2.ZERO
	touch_sprint = false
	touch_jump_pressed = false
	touch_ascend = 0.0


func _physics_process(delta: float) -> void:
	var fwd_in := Input.get_action_strength("throttle") - Input.get_action_strength("brake") + touch_move.y
	var turn_in := Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right") - touch_move.x
	var stick := touch_stick
	fwd_in = clampf(fwd_in, -1.0, 1.0)
	turn_in = clampf(turn_in, -1.0, 1.0)

	var is_sprinting := touch_sprint or (InputMap.has_action("avatar_sprint") and Input.is_action_pressed("avatar_sprint"))
	var cam := get_viewport().get_camera_3d()
	var rig := cam.get_parent() as CameraRig if cam != null else null

	if is_free_cam:
		var climb := touch_ascend
		if InputMap.has_action("avatar_up") and Input.is_action_pressed("avatar_up"):
			climb += 1.0
		if InputMap.has_action("avatar_down") and Input.is_action_pressed("avatar_down"):
			climb -= 1.0
		if InputMap.has_action("avatar_jump") and Input.is_action_pressed("avatar_jump"):
			climb += 0.8
		var view_basis := cam.global_transform.basis if cam != null else global_transform.basis
		var move_dir := (-view_basis.z * (fwd_in + stick.y)) + (view_basis.x * (-turn_in + stick.x))
		move_dir.y += climb
		var spd := fly_speed * (2.2 if is_sprinting else 1.0)
		velocity = velocity.lerp(move_dir.limit_length(1.0) * spd, clampf(delta * 8.0, 0.0, 1.0))
		global_position += velocity * delta
		var min_y := WorldDatabase.get_ground_height(global_position.x, global_position.z) + 1.4
		if global_position.y < min_y:
			global_position.y = min_y
			velocity.y = maxf(0.0, velocity.y)
		return

	# Grounded First-Person / Third-Person exploration
	if touch_jump_pressed or (InputMap.has_action("avatar_jump") and Input.is_action_just_pressed("avatar_jump")):
		touch_jump_pressed = false
		if human.can_jump():
			human.leap(human.jump_velocity)
		else:
			human.jump()

	var first_person := rig != null and rig.current_mode == CameraRig.Mode.COCKPIT
	if rig != null and rig.current_mode in [CameraRig.Mode.CHASE, CameraRig.Mode.COCKPIT]:
		human.view_yaw = rig.get_heading()
	elif cam != null:
		human.view_yaw = atan2(-cam.global_transform.basis.z.x, -cam.global_transform.basis.z.z)
	if first_person:
		rotation.y = human.view_yaw
	human.face_view = first_person or (rig != null and rig.is_looking_with_mouse())
	human.climb_speed = 0.0

	var push := (Vector2(-turn_in, fwd_in) + stick).limit_length(1.0)
	human.step(push, walk_only and stick == Vector2.ZERO, is_sprinting, delta)

	if human.air_sec > 0.45 and not _is_above_ground():
		global_position.y = WorldDatabase.get_surface_height(global_position.x, global_position.z) + 0.35
		velocity = Vector3.ZERO
		human.reset()

	# Footstep audio
	var h_spd := Vector2(velocity.x, velocity.z).length()
	_step_timer -= delta
	if human.is_grounded() and h_spd > 0.8:
		if _step_timer <= 0.0:
			_step_timer = (0.5 + 0.17 * h_spd) / h_spd
			AudioManager.play_character_sound("Man", "footstep")
	else:
		_step_timer = 0.08

	if _person != null:
		_visual_root.position = Vector3(0.0, human.step_offset, 0.0)
		var turned := global_transform.basis.inverse()
		var normal := turned * get_floor_normal() if is_on_floor() else Vector3.UP
		_person.animate_motion(human.state, turned * velocity, rotation.y, human.is_grounded(), HumanAnimator.Seat.NONE, normal, delta)


func _is_above_ground() -> bool:
	var from := global_position + Vector3.UP
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 80.0, 3)).is_empty()
