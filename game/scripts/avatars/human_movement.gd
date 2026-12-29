class_name HumanMovement
extends Node
## Moves the person on foot: walk, run, sprint, step back, sidestep, jump, fall and land.
## Keyboard, joystick and gamepad all end up in one direction here, as seen from the camera.
## Lives under an AvatarController, which calls step() once per physics frame.

signal state_changed(state: int)
signal landed(speed_ms: float)

enum State { IDLE, WALK, RUN, SPRINT, BACK, STRAFE_LEFT, STRAFE_RIGHT, TURN, JUMP, FALL, LAND }

@export_group("Speed (m/s)")
@export var walk_speed: float = 1.8
@export var run_speed: float = 5.0
@export var sprint_speed: float = 8.2
@export var back_speed: float = 1.6
@export var strafe_speed: float = 2.6
@export_group("Feel")
@export var acceleration: float = 14.0  # m/s per second
@export var braking: float = 20.0
@export var air_control: float = 5.0
@export var turn_speed: float = 9.0  # Radians per second
@export var sprint_turn_speed: float = 5.5
@export var tap_sec: float = 0.1  # A shorter touch on the joystick does nothing
@export var walk_push: float = 0.55  # The joystick walks up to here and runs beyond it
@export_group("Jump")
@export var jump_velocity: float = 5.8
@export var gravity: float = 15.8
@export var coyote_sec: float = 0.15  # A moment of grace after stepping off an edge
@export var jump_buffer_sec: float = 0.12  # A jump pressed just before landing still counts
@export var hard_landing_ms: float = 7.0
@export_group("Ground")
@export var step_height: float = 0.4
@export var max_slope_deg: float = 50.0
@export var snap_length: float = 0.45  # Keeps the feet on the ground when going downhill

const FREE_LIFT_M := 0.01
const LAND_SEC := 0.16
const HARD_LAND_SEC := 0.45

var state: int = State.IDLE
## Where to look while stepping back or sideways, and which way "up" on the joystick is.
var view_yaw: float = 0.0
## Keeps facing where the camera looks, so every other direction is a step back or sideways.
var face_view: bool = false
## Something other than the player walks the person, in world metres per second. INF means nobody does.
var ordered_velocity: Vector3 = Vector3.INF
var speed_factor: float = 1.0  # Shoes, food and the Sprint Leap
var climb_speed: float = 0.0  # Rises like this instead of falling
var air_sec: float = 0.0  # Since the feet last touched the ground
var step_offset: float = 0.0  # How far the picture still is below a step just climbed

var _body: CharacterBody3D
var _jumping: bool = false
var _jump_wait: float = 0.0
var _land_left: float = 0.0
var _push_time: float = 0.0
var _fall_speed: float = 0.0
var _backing: bool = false


func setup(body: CharacterBody3D) -> void:
	_body = body
	reset()


func reset() -> void:
	state = State.IDLE
	ordered_velocity = Vector3.INF
	step_offset = 0.0
	climb_speed = 0.0
	air_sec = 0.0
	_jumping = false
	_jump_wait = 0.0
	_land_left = 0.0
	_push_time = 0.0
	_backing = false


func jump() -> void:
	_jump_wait = jump_buffer_sec


func can_jump() -> bool:
	return not _jumping and air_sec < coyote_sec


## A jump with its own strength, for special skills.
func leap(speed_ms: float) -> void:
	_jump_wait = 0.0
	_jumping = true
	air_sec = coyote_sec  # One jump at a time
	_body.velocity.y = speed_ms


func is_grounded() -> bool:
	return air_sec < 0.05


## push: x = right, y = forward, length 0 to 1, as seen from the camera.
func step(push: Vector2, walking: bool, sprinting: bool, delta: float) -> void:
	_body.floor_max_angle = deg_to_rad(max_slope_deg)
	_body.floor_snap_length = snap_length
	_land_left = maxf(0.0, _land_left - delta)
	var wish := _wish(push, walking, sprinting, delta)
	var flat := Vector3(_body.velocity.x, 0.0, _body.velocity.z)
	var rate := air_control if air_sec > 0.05 else (acceleration if wish.length_squared() > 0.01 else braking)
	flat = flat.move_toward(wish, rate * delta)
	_body.velocity.x = flat.x
	_body.velocity.z = flat.z
	_jump_or_fall(delta)

	var falling := -_body.velocity.y
	var was := _body.global_position
	_body.move_and_slide()
	if not _jumping and air_sec < 0.05:
		var toward := wish if wish.length() > flat.length() else flat
		var moved := Vector2(_body.global_position.x - was.x, _body.global_position.z - was.z).length()
		if _body.is_on_wall():
			if _body.get_wall_normal().dot(toward.normalized()) < -0.2:
				_climb_step(toward, flat, delta)
		elif moved < flat.length() * delta * 0.1:
			# Far from the middle of the map a touch too fine for the physics to undo can hold the body still
			_body.global_position.y += FREE_LIFT_M
			step_offset -= FREE_LIFT_M
	step_offset = lerpf(step_offset, 0.0, 1.0 - exp(-14.0 * delta))

	if _body.is_on_floor() or _is_stepping_down():
		if air_sec > 0.12:
			_land(maxf(falling, _fall_speed))
		air_sec = 0.0
		_fall_speed = 0.0
		if _body.velocity.y <= 0.1:
			_jumping = false
	else:
		air_sec += delta
		_fall_speed = maxf(_fall_speed, falling)
	_set_state(_find_state(sprinting))


## The wanted velocity along the ground. Also turns the body.
func _wish(push: Vector2, walking: bool, sprinting: bool, delta: float) -> Vector3:
	if ordered_velocity != Vector3.INF:
		var ordered := Vector3(ordered_velocity.x, 0.0, ordered_velocity.z)
		if ordered.length() > 0.05:
			_turn_to(atan2(ordered.x, ordered.z), turn_speed, delta)
		return ordered
	var strength := push.length()
	if strength < 0.05:
		_push_time = 0.0
		_backing = false
		return Vector3.ZERO
	_push_time += delta
	if _push_time < tap_sec:
		return Vector3.ZERO
	var toward := view_yaw - atan2(push.x, push.y)
	var direction := Vector3(sin(toward), 0.0, cos(toward))
	walking = walking or strength <= walk_push
	# A gentle pull back steps backwards. A full pull turns round and runs
	var behind := absf(atan2(push.x, push.y)) > deg_to_rad(110.0 if _backing else 140.0)
	_backing = walking and behind and not sprinting and (_backing or absf(angle_difference(_body.rotation.y, view_yaw)) < 1.0)
	if _backing or face_view:
		_turn_to(view_yaw, turn_speed, delta)
		var ahead := push.y / strength
		if not _backing and ahead > 0.7:
			return direction * _forward_speed(walking, sprinting, strength)
		return direction * minf(lerpf(strafe_speed, back_speed, maxf(0.0, -ahead)), walk_speed if walking else INF) * speed_factor
	_turn_to(toward, sprint_turn_speed if state == State.SPRINT else turn_speed, delta)
	# Walks where the body faces, so a turn is a curve and not a slide
	var facing := Vector3(sin(_body.rotation.y), 0.0, cos(_body.rotation.y))
	return facing * _forward_speed(walking, sprinting, strength) * maxf(0.0, facing.dot(direction))


func _forward_speed(walking: bool, sprinting: bool, strength: float) -> float:
	var speed := run_speed
	if sprinting:
		speed = sprint_speed
	elif walking:
		speed = walk_speed * clampf(strength / walk_push, 0.45, 1.0)
	return speed * speed_factor * (0.35 if _land_left > LAND_SEC else 1.0)


func _turn_to(yaw: float, rate: float, delta: float) -> void:
	_body.rotation.y += clampf(angle_difference(_body.rotation.y, yaw), -rate * delta, rate * delta)


func _jump_or_fall(delta: float) -> void:
	if climb_speed > 0.0:
		_body.velocity.y = lerpf(_body.velocity.y, climb_speed, clampf(delta * 8.0, 0.0, 1.0))
		return
	if _jump_wait > 0.0:
		_jump_wait -= delta
		if can_jump():
			leap(jump_velocity)
			return
	if not _body.is_on_floor():
		_body.velocity.y -= gravity * delta
	elif _body.velocity.y < 0.0:
		_body.velocity.y = -0.1


func _land(speed_ms: float) -> void:
	_land_left = HARD_LAND_SEC if speed_ms > hard_landing_ms else LAND_SEC
	landed.emit(speed_ms)


## Lifts the body onto a kerb or a stair when there is room above it and level ground behind the edge.
func _climb_step(toward: Vector3, flat: Vector3, delta: float) -> void:
	if toward.length() < 0.3:
		return
	var from := _body.global_transform
	var ahead := toward.normalized() * maxf(toward.length() * delta, 0.12)
	var up := Vector3.UP * step_height
	if _body.test_move(from, up):
		return
	var over := from.translated(up)
	if _body.test_move(over, ahead):
		return
	over = over.translated(ahead)
	var ground := KinematicCollision3D.new()
	if not _body.test_move(over, -up, ground) or ground.get_normal().angle_to(Vector3.UP) > _body.floor_max_angle:
		return
	var height := (over.origin + ground.get_travel()).y - from.origin.y
	if height < 0.02:
		return
	_body.global_position = over.origin + ground.get_travel()
	_body.velocity = Vector3(flat.x, 0.0, flat.z)
	air_sec = 0.0
	step_offset -= height


## While the round foot of the body rolls over the edge of a stair it touches no floor, but nobody is falling.
func _is_stepping_down() -> bool:
	if _jumping or air_sec > 0.05 or climb_speed > 0.0:
		return false
	var feet := _body.global_position
	var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.3, feet + Vector3.DOWN * step_height, _body.collision_mask, [_body.get_rid()])
	return not _body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _find_state(sprinting: bool) -> int:
	if air_sec > 0.05 and (_jumping or air_sec > 0.2):
		return State.JUMP if _body.velocity.y > 0.0 else State.FALL
	if _land_left > 0.0:
		return State.LAND
	var local := _body.global_transform.basis.inverse() * _body.velocity
	var speed := Vector2(local.x, local.z).length()
	if speed < 0.3:
		return State.TURN if _push_time > tap_sec else State.IDLE
	if local.z < -speed * 0.6:
		return State.BACK
	if absf(local.x) > speed * 0.75:
		return State.STRAFE_LEFT if local.x > 0.0 else State.STRAFE_RIGHT
	if sprinting and speed > run_speed * 1.1:
		return State.SPRINT
	return State.RUN if speed > (walk_speed + run_speed) * 0.5 else State.WALK


func _set_state(new_state: int) -> void:
	if new_state != state:
		state = new_state
		state_changed.emit(state)
