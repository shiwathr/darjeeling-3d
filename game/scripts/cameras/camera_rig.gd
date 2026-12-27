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

var indoors: bool = false  # Closer and lower, so the walls and ceiling stay out of the way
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
var _touch_starts: Dictionary = {}
var _drag_active: Dictionary = {}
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
	_user_yaw_offset = 0.0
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
		_user_yaw_offset = 0.0
		var is_car := target is VehicleBody3D
		var flat_fwd := _flat_forward(target)
		var dist := chase_distance if is_car else maxf(3.8, chase_distance * 0.72)
		var h := chase_height if is_car else 2.2
		var pivot := target.global_position + Vector3(0.0, 1.5 if is_car else 1.0, 0.0)
		_smooth_pos = pivot - flat_fwd * dist + Vector3(0.0, h, 0.0)
		_smooth_look = pivot + flat_fwd * 3.5
		_heading = atan2(flat_fwd.x, flat_fwd.z)
		if camera != null:
			camera.global_position = _smooth_pos
			camera.look_at(_smooth_look, Vector3.UP)


func cycle_mode() -> int:
	return set_mode((current_mode + 1) % 4)


func set_mode(m: int) -> int:
	current_mode = clampi(m, 0, 3)
	_user_yaw_offset = 0.0
	_clear_pointer_state()
	if current_mode == Mode.BIRD_EYE:
		_bird_pan = Vector3.ZERO
	elif current_mode == Mode.CHASE and target != null:
		var is_car := target is VehicleBody3D
		var flat_fwd := _flat_forward(target)
		var dist := chase_distance if is_car else maxf(3.8, chase_distance * 0.72)
		var h := chase_height if is_car else 2.2
		var pivot := target.global_position + Vector3(0.0, 1.5 if is_car else 1.0, 0.0)
		_smooth_pos = pivot - flat_fwd * dist + Vector3(0.0, h, 0.0)
		_smooth_look = pivot + flat_fwd * 3.5
		_heading = atan2(flat_fwd.x, flat_fwd.z)
	emit_signal("mode_changed", current_mode, get_mode_label())
	return current_mode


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


func _clear_pointer_state() -> void:
	_touches.clear()
	_touch_starts.clear()
	_drag_active.clear()
	_prev_pinch_dist = -1.0
	_mouse_dragging = false


func _is_point_over_ui(pos: Vector2) -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	for child in tree.root.get_children():
		if _node_blocks_point(child, pos):
			return true
	var cur := tree.current_scene
	if cur != null:
		for child in cur.get_children():
			if child is CanvasLayer and _node_blocks_point(child, pos):
				return true
	return false


func _node_blocks_point(node: Node, pos: Vector2) -> bool:
	if (node is CanvasItem or node is CanvasLayer) and not node.visible:
		return false
	if node is Node3D:
		# The map has thousands of parts. Only the screens lying over it can hold buttons
		for ch in node.get_children():
			if ch is CanvasLayer and _node_blocks_point(ch, pos):
				return true
		return false
	if node is TouchStick:
		var stick := node as TouchStick
		var r: Rect2 = stick.get_global_rect().grow(TouchStick.GRAB_MARGIN)
		if r.has_point(pos):
			return true
	elif node is Control:
		var ctrl := node as Control
		if ctrl.is_visible_in_tree():
			var interactive: bool = (ctrl is BaseButton) or (ctrl is Slider) or (ctrl is LineEdit) or (ctrl is TextEdit) or (ctrl is MinimapControl) or (ctrl.mouse_filter == Control.MOUSE_FILTER_STOP)
			if interactive and ctrl.get_global_rect().has_point(pos):
				return true
	for ch in node.get_children():
		if _node_blocks_point(ch, pos):
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if user_input_blocked or TouchStick.locked:
		_clear_pointer_state()
		return

	# Mouse wheel zoom & right/middle drag
	if event is InputEventMouseButton:
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				adjust_distance(-0.7)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				adjust_distance(0.7)
			elif (event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE) and not _is_point_over_ui(event.position):
				_mouse_dragging = true
		else:
			if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
				_mouse_dragging = false
	elif event is InputEventMouseMotion and _mouse_dragging:
		_handle_drag(event.relative)

	# Full Multi-Touch responsiveness (1-finger drag + 2-finger pinch zoom)
	# Fingers that start on TouchStick or HUD buttons are ignored so driving/walking never moves the camera.
	elif event is InputEventScreenTouch:
		if event.pressed:
			if not _is_point_over_ui(event.position):
				_touches[event.index] = event.position
				_touch_starts[event.index] = event.position
				_drag_active[event.index] = false
		else:
			_touches.erase(event.index)
			_touch_starts.erase(event.index)
			_drag_active.erase(event.index)
			if _touches.size() < 2:
				_prev_pinch_dist = -1.0
	elif event is InputEventScreenDrag:
		if not _touches.has(event.index):
			return  # This finger started on a button
		_touches[event.index] = event.position
		if _touches.size() == 1:
			if not bool(_drag_active.get(event.index, false)):
				var start_p: Vector2 = _touch_starts.get(event.index, event.position)
				if event.position.distance_to(start_p) < 6.0:
					return
				_drag_active[event.index] = true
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


static func _flat_forward(node: Node3D) -> Vector3:
	var f: Vector3 = node.global_transform.basis.z
	f.y = 0.0
	if f.length_squared() < 0.0001:
		return Vector3.FORWARD
	return f.normalized()


func _process(delta: float) -> void:
	if target == null or camera == null:
		return
	if not _initialized:
		setup(target, current_mode)

	var is_car := target is VehicleBody3D
	var fwd := target.global_transform.basis.z.normalized()
	var flat_fwd := _flat_forward(target)
	var up := target.global_transform.basis.y.normalized()

	# Right Stick camera control (Game Controller)
	if GameConfig.gamepad_connected and GameConfig.gamepad_device_id >= 0 and not user_input_blocked and not TouchStick.locked:
		var dz: float = maxf(GameConfig.gamepad_deadzone, 0.20)
		var rs_y := Input.get_joy_axis(GameConfig.gamepad_device_id, JOY_AXIS_RIGHT_Y)
		var rs_x := Input.get_joy_axis(GameConfig.gamepad_device_id, JOY_AXIS_RIGHT_X)
		if absf(rs_y) > dz:
			adjust_distance(rs_y * delta * 6.5)
		if absf(rs_x) > dz:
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
			var dist := chase_distance if is_car else (3.3 if indoors else maxf(3.8, chase_distance * 0.72))
			var h := chase_height if is_car else (1.1 if indoors else 2.2)
			if not is_car and target.get("free_view") == true:
				# Come round gently while walking sideways. Walking towards the camera does not turn it
				_heading += _user_yaw_offset
				_user_yaw_offset = 0.0
				var speed: float = Vector2(target.velocity.x, target.velocity.z).length()
				_heading += sin(angle_difference(_heading, target.global_rotation.y)) * FOLLOW_TURN * minf(speed / 4.0, 1.0) * delta
			else:
				if not _mouse_dragging and _touches.is_empty():
					_user_yaw_offset = lerpf(_user_yaw_offset, 0.0, clampf(delta * 0.45, 0.0, 1.0))
				_heading = atan2(flat_fwd.x, flat_fwd.z) + _user_yaw_offset
			var orbit_fwd := Vector3(sin(_heading), 0.0, cos(_heading))
			var pivot := target.global_position + Vector3(0.0, 1.5 if is_car else 1.0, 0.0)
			var desired := pivot - orbit_fwd * dist + Vector3(0.0, h, 0.0)
			var space := get_world_3d().direct_space_state
			if space != null:
				var q := PhysicsRayQueryParameters3D.create(pivot, desired, 1 | 2)
				q.hit_from_inside = false
				q.hit_back_faces = false
				if target is CollisionObject3D:
					q.exclude = [(target as CollisionObject3D).get_rid()]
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
