class_name CameraRig
extends Node3D
## Three-mode camera system for DARJEELING 3D:
## 0 = First-person cockpit (RHD driver eye), 1 = Third-person chase with collision avoidance, 2 = Cinematic orbit.

signal mode_changed(mode: int, mode_label: String)

enum Mode {
	COCKPIT = 0,
	CHASE = 1,
	CINEMATIC = 2,
}

@export var chase_distance: float = 6.2
@export var chase_height: float = 2.4
@export var min_chase_dist: float = 3.6
@export var max_chase_dist: float = 11.0

var current_mode: int = Mode.CHASE
var target: VehicleBody3D
var camera: Camera3D
var _orbit_angle: float = 0.0
var _smooth_pos: Vector3
var _smooth_look: Vector3
var _initialized: bool = false


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 66.0
	camera.far = float(GraphicsManager.get_spec()["camera_far"])
	camera.near = 0.12
	add_child(camera)
	camera.current = true


func setup(vehicle: VehicleBody3D, initial_mode: int = Mode.CHASE) -> void:
	target = vehicle
	current_mode = clampi(initial_mode, 0, 2)
	if target != null:
		_smooth_pos = target.global_position + Vector3(0.0, chase_height, -chase_distance)
		_smooth_look = target.global_position + Vector3(0.0, 1.2, 0.0)
		_initialized = true
	emit_signal("mode_changed", current_mode, get_mode_label())


func cycle_mode() -> int:
	current_mode = (current_mode + 1) % 3
	emit_signal("mode_changed", current_mode, get_mode_label())
	return current_mode


func set_mode(m: int) -> void:
	current_mode = clampi(m, 0, 2)
	emit_signal("mode_changed", current_mode, get_mode_label())


func get_mode_label() -> String:
	match current_mode:
		Mode.COCKPIT:
			return "Cockpit"
		Mode.CHASE:
			return "Chase"
		Mode.CINEMATIC:
			return "Cinematic"
	return "Chase"


func adjust_distance(delta_d: float) -> void:
	chase_distance = clampf(chase_distance + delta_d, min_chase_dist, max_chase_dist)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			adjust_distance(-0.6)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			adjust_distance(0.6)


func _process(delta: float) -> void:
	if target == null or camera == null:
		return
	if not _initialized:
		setup(target, current_mode)

	var fwd := target.global_transform.basis.z.normalized()
	var up := target.global_transform.basis.y.normalized()

	match current_mode:
		Mode.COCKPIT:
			var anchor := target.get_node_or_null("CockpitAnchor") as Node3D
			var eye_pos := anchor.global_position if anchor != null else target.global_position + Vector3(0.0, 1.3, 0.0)
			camera.global_position = eye_pos
			camera.fov = 72.0
			camera.look_at(eye_pos + fwd * 25.0 - up * 0.6, up)
		Mode.CHASE:
			camera.fov = 66.0
			if GameConfig.gamepad_connected and GameConfig.gamepad_device_id >= 0:
				var rs_y := Input.get_joy_axis(GameConfig.gamepad_device_id, JOY_AXIS_RIGHT_Y)
				if absf(rs_y) > GameConfig.gamepad_deadzone:
					adjust_distance(rs_y * delta * 6.5)
			var pivot := target.global_position + Vector3(0.0, 1.5, 0.0)
			var desired := pivot - fwd * chase_distance + Vector3(0.0, chase_height, 0.0)
			# Collision avoidance raycast so hillside walls/buildings never block chase view
			var space := get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create(pivot, desired, 1 | 2 | 4)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var hp: Vector3 = hit["position"]
				desired = hp.lerp(pivot, 0.16)
			_smooth_pos = _smooth_pos.lerp(desired, clampf(delta * 7.5, 0.0, 1.0))
			_smooth_look = _smooth_look.lerp(pivot + fwd * 3.5, clampf(delta * 10.0, 0.0, 1.0))
			camera.global_position = _smooth_pos
			camera.look_at(_smooth_look, Vector3.UP)
		Mode.CINEMATIC:
			camera.fov = 58.0
			_orbit_angle += delta * 0.28
			var r := 8.8
			var offset := Vector3(cos(_orbit_angle) * r, 3.2 + sin(_orbit_angle * 0.7) * 1.1, sin(_orbit_angle) * r)
			var desired := target.global_position + offset
			_smooth_pos = _smooth_pos.lerp(desired, clampf(delta * 3.8, 0.0, 1.0))
			camera.global_position = _smooth_pos
			camera.look_at(target.global_position + Vector3(0.0, 1.0, 0.0), Vector3.UP)
