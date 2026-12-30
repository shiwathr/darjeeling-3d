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

@export_group("On foot")
@export var foot_distance_share: float = 0.62  # Of chase_distance, which pinch and wheel change
@export var foot_min_distance: float = 2.3
@export var foot_pivot_height: float = 1.62
@export var foot_pitch_deg: float = 12.0
@export var indoor_distance: float = 2.6
@export var follow_wait_sec: float = 1.5  # After looking around, before the camera comes round behind again
@export_group("Looking around")
@export var drag_turn: float = 0.0055  # Radians per pixel, times the camera speed in the settings
@export var pitch_up_deg: float = -30.0  # The furthest the camera looks up
@export var pitch_down_deg: float = 65.0
@export var probe_radius: float = 0.22  # The camera keeps this far from walls
@export var blend_sec: float = 0.7  # Getting in or out of a car

const FOLLOW_TURN := 0.7  # Radians per second at most
const SOLID := 1 | 2 | 4 | RoadBuilder.PATH_LAYER
const BLEND_WITHIN_M := 14.0  # Further away the camera cuts instead

var indoors: bool = false  # Closer and lower, so the walls and ceiling stay out of the way
var current_mode: int = Mode.CHASE
var target: Node3D
var camera: Camera3D
var user_input_blocked: bool = false  # True while editor tap places a building

var _orbit_angle: float = 0.0
var _user_yaw_offset: float = 0.0
var _heading: float = 0.0  # Where the chase camera looks, as a turn around the up axis
var _pitch: float = 0.0  # Radians, positive looks down
var _pivot: Vector3
var _reach: float = 4.0  # How far behind the pivot the camera is now. Walls shorten it
var _still_sec: float = 0.0  # Since the player last looked around
var _blend_left: float = 0.0
var _blend_from: Transform3D
var _blend_fov: float = 66.0
var _probe: SphereShape3D
var _hides_target: bool = false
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
	_probe = SphereShape3D.new()
	_probe.radius = probe_radius


func setup(target_node: Node3D, initial_mode: int = Mode.CHASE) -> void:
	target = target_node
	current_mode = clampi(initial_mode, 0, 3)
	_user_yaw_offset = 0.0
	if target != null:
		_smooth_pos = target.global_position + Vector3(0.0, chase_height, -chase_distance)
		_smooth_look = target.global_position + Vector3(0.0, 1.2, 0.0)
		_initialized = true
	emit_signal("mode_changed", current_mode, get_mode_label())


## Without snap the camera glides over, as when getting in or out of a car.
func set_target(target_node: Node3D, snap: bool = false) -> void:
	var glide := not snap and target != null and target_node != target and camera != null \
		and current_mode in [Mode.CHASE, Mode.COCKPIT] and camera.global_position.distance_to(target_node.global_position) < BLEND_WITHIN_M
	var looked := _view_yaw()
	_show_target()
	target = target_node
	if current_mode == Mode.BIRD_EYE:
		_bird_pan = Vector3.ZERO
	if target == null:
		return
	if glide:
		_blend_from = camera.global_transform
		_blend_fov = camera.fov
		_blend_left = blend_sec
	elif not snap and current_mode != Mode.CHASE:
		return
	_place_behind()
	if glide:
		# Keep looking the same way. The car's camera then comes round behind it by itself
		_heading = looked
		if target is VehicleBody3D:
			var forward := _flat_forward(target)
			_user_yaw_offset = angle_difference(atan2(forward.x, forward.z), looked)
	elif snap:
		_blend_left = 0.0
		camera.global_position = _smooth_pos
		camera.look_at(_smooth_look, Vector3.UP)


## Starts right behind the target.
func _place_behind() -> void:
	var is_car := target is VehicleBody3D
	var forward := _flat_forward(target)
	_user_yaw_offset = 0.0
	_heading = atan2(forward.x, forward.z)
	_pitch = deg_to_rad(foot_pitch_deg) if _is_person() else 0.0
	_pivot = _pivot_of(is_car)
	_reach = _foot_distance()
	_still_sec = 0.0
	if not _is_person():
		_smooth_pos = _pivot - forward * chase_distance + Vector3(0.0, chase_height, 0.0)
	else:
		_reach = _clear_distance(_pivot, -_look_direction(), _reach)
		_smooth_pos = _pivot - _look_direction() * _reach
	_smooth_look = _pivot + forward * 3.5


## Where the player looks, as a turn around the up axis. Movement on foot goes by this.
func get_heading() -> float:
	return _heading


func is_looking_with_mouse() -> bool:
	return _mouse_dragging


func _view_yaw() -> float:
	if camera == null:
		return _heading
	var ahead := -camera.global_transform.basis.z
	return atan2(ahead.x, ahead.z)


func _look_direction() -> Vector3:
	return Vector3(sin(_heading) * cos(_pitch), -sin(_pitch), cos(_heading) * cos(_pitch))


func _pivot_of(is_car: bool) -> Vector3:
	if is_car:
		return target.global_position + Vector3(0.0, 1.5, 0.0)
	return target.global_position + Vector3(0.0, foot_pivot_height if _is_person() else 1.0, 0.0)


func _is_person() -> bool:
	return target is AvatarController and (target as AvatarController).kind == AvatarController.Kind.MAN


func _foot_distance() -> float:
	return indoor_distance if indoors else maxf(foot_min_distance, chase_distance * foot_distance_share)


func cycle_mode() -> int:
	return set_mode((current_mode + 1) % 4)


func set_mode(m: int) -> int:
	current_mode = clampi(m, 0, 3)
	_user_yaw_offset = 0.0
	_clear_pointer_state()
	if current_mode == Mode.BIRD_EYE:
		_bird_pan = Vector3.ZERO
	elif target != null and current_mode in [Mode.CHASE, Mode.COCKPIT]:
		_place_behind()
		_pitch = 0.0 if current_mode == Mode.COCKPIT else _pitch
	_blend_left = 0.0
	_show_target()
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
		_look_around(rel * drag_turn * GameConfig.camera_sensitivity)


## Turns the view, in radians. x to the right, y down.
func _look_around(turn: Vector2) -> void:
	_still_sec = 0.0
	_user_yaw_offset -= turn.x
	# The camera of a car or an animal starts above it
	var rest := 0.0 if _is_person() else atan2(chase_height, chase_distance)
	_pitch = clampf(_pitch + turn.y * (-1.0 if GameConfig.camera_invert_y else 1.0), deg_to_rad(pitch_up_deg) - rest, deg_to_rad(pitch_down_deg) - rest)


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
			if current_mode == Mode.BIRD_EYE:
				adjust_distance(rs_y * delta * 6.5)
			else:
				_look_around(Vector2(0.0, rs_y * delta * 1.4 * GameConfig.camera_sensitivity))
		if absf(rs_x) > dz:
			if current_mode == Mode.BIRD_EYE:
				_bird_pan.x += rs_x * delta * bird_height * 0.85
			else:
				_look_around(Vector2(rs_x * delta * 1.8 * GameConfig.camera_sensitivity, 0.0))

	_still_sec = 0.0 if _mouse_dragging or not _touches.is_empty() else _still_sec + delta
	if _is_person() and current_mode in [Mode.CHASE, Mode.COCKPIT]:
		_view_on_foot(delta)
		_finish_blend(delta)
		return
	match current_mode:
		Mode.COCKPIT:
			var anchor := target.get_node_or_null("CockpitAnchor") as Node3D
			var eye_pos := anchor.global_position if (is_car and anchor != null) else target.global_position + Vector3(0.0, 1.55 if is_car else 1.45, 0.0)
			camera.global_position = eye_pos
			camera.fov = 72.0
			camera.look_at(eye_pos + fwd * 25.0 - up * 0.5, Vector3.UP if not is_car else up)
		Mode.CHASE:
			camera.fov = 66.0
			if _still_sec > 0.0:
				_pitch = lerpf(_pitch, 0.0, clampf(delta * 0.45, 0.0, 1.0))
			if not is_car and target.get("free_view") == true:
				# Come round gently while walking sideways. Walking towards the camera does not turn it
				_heading += _user_yaw_offset
				_user_yaw_offset = 0.0
				var speed: float = Vector2(target.velocity.x, target.velocity.z).length()
				_heading += sin(angle_difference(_heading, target.global_rotation.y)) * FOLLOW_TURN * minf(speed / 4.0, 1.0) * delta
			else:
				if _still_sec > 0.0:
					_user_yaw_offset = lerpf(_user_yaw_offset, 0.0, clampf(delta * 0.45, 0.0, 1.0))
				_heading = atan2(flat_fwd.x, flat_fwd.z) + _user_yaw_offset
			var orbit_fwd := Vector3(sin(_heading), 0.0, cos(_heading))
			var pivot := _pivot_of(is_car)
			var arm := Vector2(chase_distance, chase_height) if is_car else Vector2(maxf(3.8, chase_distance * 0.72), 2.2)
			var high := arm.angle() + _pitch
			var wanted := (-orbit_fwd * cos(high) + Vector3.UP * sin(high)) * arm.length()
			var free := _clear_distance(pivot, wanted.normalized(), arm.length())
			var desired := pivot + wanted.normalized() * free
			_smooth_pos = _smooth_pos.lerp(desired, clampf(delta * 7.5, 0.0, 1.0))
			_smooth_look = _smooth_look.lerp(pivot + (orbit_fwd * cos(_pitch) + Vector3.DOWN * sin(_pitch)) * 3.5, clampf(delta * 10.0, 0.0, 1.0))
			# The way from the old place to the new one can lead through a wall
			var out := _smooth_pos - pivot
			var room := _clear_distance(pivot, out.normalized(), out.length())
			camera.global_position = pivot + out.normalized() * room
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
	_finish_blend(delta)


## The person's camera: it looks exactly where the player turned it, and only its distance gives way to walls.
func _view_on_foot(delta: float) -> void:
	_heading += _user_yaw_offset
	_user_yaw_offset = 0.0
	if current_mode == Mode.COCKPIT:
		_pivot = target.global_position + Vector3(0.0, 1.6, 0.0)
		camera.fov = 72.0
		camera.global_position = _pivot + Vector3(sin(_heading), 0.0, cos(_heading)) * 0.12
		camera.look_at(camera.global_position + _look_direction(), Vector3.UP)
		_hide_target()
		return
	if _still_sec > follow_wait_sec:
		# Come round gently while walking sideways. Walking towards the camera does not turn it
		var speed: float = Vector2(target.velocity.x, target.velocity.z).length()
		_heading += sin(angle_difference(_heading, target.global_rotation.y)) * FOLLOW_TURN * minf(speed / 4.0, 1.0) * delta
	var wanted := _pivot_of(false)
	if _pivot.distance_to(wanted) > 6.0:
		_pivot = wanted  # Moved by the game, not on foot
	# Up and down more slowly, so stairs and rough ground don't shake the picture
	var flat := 1.0 - exp(-22.0 * delta)
	var height := 1.0 - exp(-10.0 * delta)
	_pivot = Vector3(lerpf(_pivot.x, wanted.x, flat), lerpf(_pivot.y, wanted.y, height), lerpf(_pivot.z, wanted.z, flat))
	var behind := -_look_direction()
	var free := _clear_distance(_pivot, behind, _foot_distance())
	# In at once, so no wall is ever in the picture, and out again slowly
	_reach = free if free < _reach else lerpf(_reach, free, 1.0 - exp(-4.0 * delta))
	camera.fov = 66.0
	camera.global_position = _pivot + behind * _reach
	camera.look_at(_pivot + _look_direction(), Vector3.UP)
	_smooth_pos = camera.global_position
	_smooth_look = _pivot
	if _reach < 0.7:
		_hide_target()  # Pressed against a wall: don't look through the person's head
	else:
		_show_target()


func _hide_target() -> void:
	if target == null:
		return
	var visual := target.get_node_or_null("ExplorerVisual") as Node3D
	if visual == null:
		visual = target.get_node_or_null("AvatarVisual") as Node3D
	if visual != null:
		visual.visible = false
		_hides_target = true


func _show_target() -> void:
	if _hides_target and is_instance_valid(target):
		_hides_target = false
		var visual := target.get_node_or_null("ExplorerVisual") as Node3D
		if visual == null:
			visual = target.get_node_or_null("AvatarVisual") as Node3D
		if visual != null:
			visual.visible = true


## How far the camera can go from a point before it touches the ground, a road or a building.
func _clear_distance(from: Vector3, direction: Vector3, wanted: float) -> float:
	var space := get_world_3d().direct_space_state
	if space == null or wanted <= 0.01:
		return wanted
	var skip: Array[RID] = []
	if target is CollisionObject3D:
		skip.append((target as CollisionObject3D).get_rid())
	var free := wanted
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.transform = Transform3D(Basis(), from)
	q.motion = direction * wanted
	q.collision_mask = SOLID
	q.exclude = skip
	free = wanted * space.cast_motion(q)[0]
	# The ball starts inside something, or slipped through a thin sheet
	var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + direction * (wanted + probe_radius), SOLID, skip))
	var seen := wanted if ray.is_empty() else maxf(0.0, from.distance_to(ray["position"]) - probe_radius)
	return minf(seen, free) if free > 0.05 else seen


func _finish_blend(delta: float) -> void:
	if _blend_left <= 0.0:
		return
	_blend_left = maxf(0.0, _blend_left - delta)
	var part := smoothstep(0.0, 1.0, 1.0 - _blend_left / blend_sec)
	camera.global_transform = _blend_from.interpolate_with(camera.global_transform, part)
	camera.fov = lerpf(_blend_fov, camera.fov, part)
