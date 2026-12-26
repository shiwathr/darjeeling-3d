class_name CameraRig
extends Node3D
## Four-mode touch-responsive camera system for DARJEELING 3D:
## 0 = Cockpit (RHD car eye / avatar FPV), 1 = Chase (orbit + pinch zoom + collision avoidance),
## 2 = Cinematic orbit, 3 = Bird's-Eye aerial overview (touch pan, pinch zoom, map exploration).

signal mode_changed(mode: int, mode_label: String)

enum Mode {
	COCKPIT = 0,
	CHASE = 1,
	CINEMATIC = 2,
	BIRD_EYE = 3,
}

@export var chase_distance: float = 6.2
@export var chase_height: float = 2.4
@export var min_chase_dist: float = 2.8
@export var max_chase_dist: float = 16.0
@export var bird_height: float = 195.0
@export var bird_tilt_z: float = 95.0

const FOLLOW_TURN := 0.7  # Radians per second at most

var current_mode: int = Mode.CHASE
var target: Node3D
var camera: Camera3D
var user_input_blocked: bool = false  # True while editor tap places a building

var _orbit_angle: float = 0.0
var _user_yaw_offset: float = 0.0
var _heading: float = 0.0  # Where the chase camera looks, as a turn around the up axis
var _bird_pan: Vector3 = Vector3.ZERO
var _smooth_pos: Vector3
var _smooth_look: Vector3
var _initialized: bool = false

## Multi-touch gesture tracking (drag orbit/pan + 2-finger pinch zoom)
var _touches: Dictionary = {}
var _prev_pinch_dist: float = -1.0
var _mouse_dragging: bool = false


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 66.0
	camera.far = float(GraphicsManager.get_spec()["camera_far"])
	camera.near = 0.12
	add_child(camera)
	camera.current = true


func setup(target_node: Node3D, initial_mode: int = Mode.CHASE) -> void:
	target = target_node
	current_mode = clampi(initial_mode, 0, 3)
	if target != null:
		_smooth_pos = target.global_position + Vector3(0.0, chase_height, -chase_distance)
		_smooth_look = target.global_position + Vector3(0.0, 1.2, 0.0)
		_initialized = true
	emit_signal("mode_changed", current_mode, get_mode_label())


func set_target(target_node: Node3D, snap: bool = false) -> void:
	target = target_node
	if current_mode == Mode.BIRD_EYE:
		_bird_pan = Vector3.ZERO
	if snap and target != null:
		var is_car := target is VehicleBody3D
		var fwd := target.global_transform.basis.z.normalized()
		var dist := chase_distance if is_car else maxf(3.8, chase_distance * 0.72)
		var h := chase_height if is_car else 2.2
		var pivot := target.global_position + Vector3(0.0, 1.5 if is_car else 1.0, 0.0)
		_smooth_pos = pivot - fwd * dist + Vector3(0.0, h, 0.0)
		_smooth_look = pivot + fwd * 3.5
		if camera != null:
			camera.global_position = _smooth_pos
			camera.look_at(_smooth_look, Vector3.UP)


func cycle_mode() -> int:
	current_mode = (current_mode + 1) % 4
	if current_mode == Mode.BIRD_EYE:
		_bird_pan = Vector3.ZERO
	emit_signal("mode_changed", current_mode, get_mode_label())
	return current_mode


func set_mode(m: int) -> void:
	current_mode = clampi(m, 0, 3)
	if current_mode == Mode.BIRD_EYE:
		_bird_pan = Vector3.ZERO
	emit_signal("mode_changed", current_mode, get_mode_label())


func get_mode_label() -> String:
	match current_mode:
		Mode.COCKPIT: return "Cockpit"
		Mode.CHASE: return "Chase"
		Mode.CINEMATIC: return "Cinematic"
		Mode.BIRD_EYE: return "Bird-Eye"
	return "Chase"


func adjust_distance(delta_d: float) -> void:
	if current_mode == Mode.BIRD_EYE:
		bird_height = clampf(bird_height + delta_d * 22.0, 38.0, 680.0)
		bird_tilt_z = bird_height * 0.48
	else:
		chase_distance = clampf(chase_distance + delta_d, min_chase_dist, max_chase_dist)


func _unhandled_input(event: InputEvent) -> void:
	if user_input_blocked:
		return

	# Mouse wheel zoom
	if event is InputEventMouseButton:
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				adjust_distance(-0.7)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				adjust_distance(0.7)
			elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
				_mouse_dragging = true
		else:
			if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
				_mouse_dragging = false
	elif event is InputEventMouseMotion and _mouse_dragging:
		_handle_drag(event.relative)

	# Full Multi-Touch responsiveness (1-finger drag + 2-finger pinch zoom)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
			if _touches.size() < 2:
				_prev_pinch_dist = -1.0
	elif event is InputEventScreenDrag:
		if not _touches.has(event.index):
			return  # This finger started on a button
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_handle_drag(event.relative)
		elif _touches.size() >= 2:
			var keys := _touches.keys()
			var p0: Vector2 = _touches[keys[0]]
			var p1: Vector2 = _touches[keys[1]]
			var d := p0.distance_to(p1)
			if _prev_pinch_dist > 0.0:
				var pinch_delta := (_prev_pinch_dist - d) * 0.03
				adjust_distance(pinch_delta)
			_prev_pinch_dist = d


func _handle_drag(rel: Vector2) -> void:
	if current_mode == Mode.BIRD_EYE:
		var pan_scale := bird_height * 0.0022
		_bird_pan.x -= rel.x * pan_scale
		_bird_pan.z -= rel.y * pan_scale
		_bird_pan.x = clampf(_bird_pan.x, -2600.0, 2600.0)
		_bird_pan.z = clampf(_bird_pan.z, -2600.0, 2600.0)
	else:
		_user_yaw_offset -= rel.x * 0.0055


func _process(delta: float) -> void:
	if target == null or camera == null:
		return
	if not _initialized:
		setup(target, current_mode)

	var is_car := target is VehicleBody3D
	var fwd := target.global_transform.basis.z.normalized()
	var up := target.global_transform.basis.y.normalized()

	# Right Stick camera control (Game Controller)
	if GameConfig.gamepad_connected and GameConfig.gamepad_device_id >= 0:
		var rs_y := Input.get_joy_axis(GameConfig.gamepad_device_id, JOY_AXIS_RIGHT_Y)
		var rs_x := Input.get_joy_axis(GameConfig.gamepad_device_id, JOY_AXIS_RIGHT_X)
		if absf(rs_y) > GameConfig.gamepad_deadzone:
			adjust_distance(rs_y * delta * 6.5)
		if absf(rs_x) > GameConfig.gamepad_deadzone:
			if current_mode == Mode.BIRD_EYE:
				_bird_pan.x += rs_x * delta * bird_height * 0.85
			else:
				_user_yaw_offset -= rs_x * delta * 1.8

	match current_mode:
		Mode.COCKPIT:
			var anchor := target.get_node_or_null("CockpitAnchor") as Node3D
			var eye_pos := anchor.global_position if (is_car and anchor != null) else target.global_position + Vector3(0.0, 1.55 if is_car else 1.45, 0.0)
			camera.global_position = eye_pos
			camera.fov = 72.0
			camera.look_at(eye_pos + fwd * 25.0 - up * 0.5, Vector3.UP if not is_car else up)
		Mode.CHASE:
			camera.fov = 66.0
			var dist := chase_distance if is_car else maxf(3.8, chase_distance * 0.72)
			var h := chase_height if is_car else 2.2
			if not is_car and target.get("free_view") == true:
				# Come round gently while walking sideways. Walking towards the camera does not turn it
				_heading += _user_yaw_offset
				_user_yaw_offset = 0.0
				var speed: float = Vector2(target.velocity.x, target.velocity.z).length()
				_heading += sin(angle_difference(_heading, target.global_rotation.y)) * FOLLOW_TURN * minf(speed / 4.0, 1.0) * delta
			else:
				_user_yaw_offset = lerpf(_user_yaw_offset, 0.0, clampf(delta * 0.45, 0.0, 1.0))
				_heading = atan2(fwd.x, fwd.z) + _user_yaw_offset
			var orbit_fwd := Vector3(sin(_heading), 0.0, cos(_heading))
			if is_car:
				orbit_fwd = fwd.rotated(Vector3.UP, _user_yaw_offset)
			var pivot := target.global_position + Vector3(0.0, 1.5 if is_car else 1.0, 0.0)
			var desired := pivot - orbit_fwd * dist + Vector3(0.0, h, 0.0)
			var space := get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create(pivot, desired, 1 | 2 | 4)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				desired = (hit["position"] as Vector3).lerp(pivot, 0.16)
			_smooth_pos = _smooth_pos.lerp(desired, clampf(delta * 7.5, 0.0, 1.0))
			_smooth_look = _smooth_look.lerp(pivot + orbit_fwd * 3.5, clampf(delta * 10.0, 0.0, 1.0))
			camera.global_position = _smooth_pos
			camera.look_at(_smooth_look, Vector3.UP)
		Mode.CINEMATIC:
			camera.fov = 58.0
			_orbit_angle += delta * 0.28
			var r := 8.8 if is_car else 5.5
			var offset := Vector3(cos(_orbit_angle + _user_yaw_offset) * r, 3.2 + sin(_orbit_angle * 0.7) * 1.1, sin(_orbit_angle + _user_yaw_offset) * r)
			var desired := target.global_position + offset
			_smooth_pos = _smooth_pos.lerp(desired, clampf(delta * 3.8, 0.0, 1.0))
			camera.global_position = _smooth_pos
			camera.look_at(target.global_position + Vector3(0.0, 1.0, 0.0), Vector3.UP)
		Mode.BIRD_EYE:
			camera.fov = 56.0
			var focus := target.global_position + _bird_pan
			var desired := focus + Vector3(0.0, bird_height, bird_tilt_z)
			_smooth_pos = _smooth_pos.lerp(desired, clampf(delta * 6.0, 0.0, 1.0))
			_smooth_look = _smooth_look.lerp(focus, clampf(delta * 8.0, 0.0, 1.0))
			camera.global_position = _smooth_pos
			camera.look_at(_smooth_look, Vector3.UP)
