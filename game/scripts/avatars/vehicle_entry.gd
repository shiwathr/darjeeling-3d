class_name VehicleEntry
extends Node
## Getting in and out of cars, and the one place that says what the player is doing.
## The person walks to the driver's door and slides into the seat; only then does AvatarManager hand over the controls.
## The person and the car never listen to the player at the same time.

signal state_changed(state: int)

enum State { ON_FOOT, ENTERING_VEHICLE, DRIVING, EXITING_VEHICLE, PAUSED }

@export var reach_m: float = 4.0  # How close a car has to be to get in
@export var walk_ms: float = 3.0
@export var longest_walk_sec: float = 3.0  # Then the person gets in from where they are
@export var slide_sec: float = 0.4
@export var door_side_m: float = 1.45  # From the middle of the car
@export var stay_sec: float = 0.3  # A double tap doesn't throw the driver out again
@export var longest_drop_m: float = 1.3  # Nobody steps out over the edge of a hill

const SEAT := Vector3(-0.38, 0.12, 0.05)  # The driver sits on the right, which is -x
const WALLS := 4 | 8 | PathCar.LAYER

var state: int = State.DRIVING
var _manager: AvatarManager
var _car: Node3D
var _when_seated: Callable
var _time: float = 0.0
var _seated_sec: float = 0.0
var _sliding: bool = false
var _slide_from: Vector3
var _path: Array[Vector3] = []


func setup(manager: AvatarManager) -> void:
	_manager = manager


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		state_changed.emit(get_state())


func get_state() -> int:
	return State.PAUSED if is_inside_tree() and get_tree().paused else state


func is_busy() -> bool:
	return state == State.ENTERING_VEHICLE or state == State.EXITING_VEHICLE


func can_get_out() -> bool:
	return state == State.DRIVING and _seated_sec >= stay_sec


## Called when the avatar manager has swapped person and car, also when a mission does so in the middle of a sequence.
func settle(in_car: bool) -> void:
	_stop()
	_seated_sec = 0.0
	_set_state(State.DRIVING if in_car else State.ON_FOOT)


## Walks to the driver's door of a car and calls when_seated once the person sits in it.
func get_in(car: Node3D, when_seated: Callable) -> void:
	if is_busy():
		return
	var avatar := _manager.avatar
	_car = car
	_when_seated = when_seated
	_time = 0.0
	_sliding = false
	_path = _way_to_door(car, avatar.global_position)
	avatar.stop_input()
	avatar.is_sitting = false
	_set_state(State.ENTERING_VEHICLE)


## Shows the person climbing out. The body already stands at the safe place beside the car.
func slide_out(car: Node3D) -> void:
	_car = car
	_time = 0.0
	_sliding = true
	_slide_from = car.global_transform * SEAT
	_manager.avatar.set_physics_process(false)
	_set_state(State.EXITING_VEHICLE)
	_slide(0.0)


func _physics_process(delta: float) -> void:
	_seated_sec += delta
	if not is_busy():
		return
	if not is_instance_valid(_car) or _car.is_queued_for_deletion():
		settle(false)  # The car is gone: stay on foot
		return
	_time += delta
	if state == State.EXITING_VEHICLE:
		_slide(minf(_time / slide_sec, 1.0))
		_manager.avatar.pose_person(delta)
		if _time >= slide_sec:
			settle(false)
	elif _sliding:
		_slide(maxf(0.0, 1.0 - _time / slide_sec))
		_manager.avatar.pose_person(delta)
		if _time >= slide_sec:
			var seated := _when_seated
			settle(false)  # From here the avatar manager decides
			seated.call()
	else:
		_walk_to_door()


func _walk_to_door() -> void:
	var avatar := _manager.avatar
	while not _path.is_empty():
		var to := _path[0] - avatar.global_position
		to.y = 0.0
		if to.length() > (0.18 if _path.size() == 1 else 0.45):
			if _time < longest_walk_sec:
				avatar.human.ordered_velocity = to.normalized() * minf(walk_ms, to.length() * 8.0)
				return
			break
		_path.remove_at(0)
	_time = 0.0
	_sliding = true
	_slide_from = _car.global_transform * SEAT
	avatar.human.ordered_velocity = Vector3.INF
	avatar.velocity = Vector3.ZERO
	avatar.set_physics_process(false)


## part: 0 is in the seat, 1 is where the body stands.
func _slide(part: float) -> void:
	var avatar := _manager.avatar
	var forward := _car.global_transform.basis.z
	avatar.rotation.y = atan2(forward.x, forward.z)
	avatar.seat = HumanAnimator.Seat.CAR if part < 0.6 else HumanAnimator.Seat.NONE
	avatar.visual_shift = (avatar.global_transform.affine_inverse() * _slide_from).lerp(Vector3.ZERO, smoothstep(0.0, 1.0, part))


func _stop() -> void:
	_path.clear()
	_car = null
	_sliding = false
	var avatar := _manager.avatar
	avatar.human.ordered_velocity = Vector3.INF
	avatar.touch_jump_pressed = false
	avatar.seat = HumanAnimator.Seat.NONE
	avatar.visual_shift = Vector3.ZERO
	avatar.set_physics_process(avatar.visible)


func _set_state(new_state: int) -> void:
	if new_state != state:
		state = new_state
		state_changed.emit(get_state())


## From the other side of the car the way goes round its front or back, whichever is shorter.
func _way_to_door(car: Node3D, from: Vector3) -> Array[Vector3]:
	var at := car.global_transform.orthonormalized()
	var local := at.affine_inverse() * from
	var way: Array[Vector3] = []
	if local.x > -0.9:
		var z := 2.6 if local.z > 0.0 else -2.6
		if local.x > 0.9 and absf(local.z) < 2.4:
			way.append(at * Vector3(1.5, 0.0, z))
		way.append(at * Vector3(-1.5, 0.0, z))
	way.append(at * Vector3(-door_side_m, 0.0, 0.05))
	return way


## A free place beside the car with ground under it: the doors first, then behind and in front, then the roof.
func exit_spot(car: Node3D) -> Vector3:
	var at := car.global_transform.orthonormalized()
	for side in [Vector3(-1.45, 0, 0.1), Vector3(1.45, 0, 0.1), Vector3(-1.45, 0, -1.2), Vector3(1.45, 0, -1.2), Vector3(0, 0, -2.7), Vector3(0, 0, 2.9)]:
		var spot := _free_spot(car, at.origin, at * side)
		if spot != Vector3.INF:
			return spot
	return at.origin + Vector3(0.0, 2.2, 0.0)


func _free_spot(car: Node3D, middle: Vector3, wanted: Vector3) -> Vector3:
	var space := car.get_world_3d().direct_space_state
	var skip: Array[RID] = [_manager.avatar.get_rid()]
	if car is CollisionObject3D:
		skip.append((car as CollisionObject3D).get_rid())
	var chest := Vector3(wanted.x, middle.y + 1.0, wanted.z)
	# Nothing between the seat and the place, such as a thin wall
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(middle + Vector3.UP, chest, WALLS | 1, skip)).is_empty():
		return Vector3.INF
	var down := PhysicsRayQueryParameters3D.create(chest + Vector3.UP * 0.6, chest + Vector3.DOWN * (1.0 + longest_drop_m), 1 | 2 | RoadBuilder.PATH_LAYER, skip)
	var ground := space.intersect_ray(down)
	if ground.is_empty():
		return Vector3.INF
	var spot: Vector3 = ground["position"] + Vector3.UP * 0.05
	var body := CapsuleShape3D.new()
	body.radius = 0.30
	body.height = 1.5
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = body
	room.transform = Transform3D(Basis(), spot + Vector3.UP * 1.0)
	room.collision_mask = WALLS
	room.exclude = skip
	return spot if space.intersect_shape(room, 1).is_empty() else Vector3.INF
