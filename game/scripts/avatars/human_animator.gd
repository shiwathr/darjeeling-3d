class_name HumanAnimator
extends Node
## Blends the poses of the stand-in figure: every joint is worked out from how the body moves.
## Forward, back and sideways steps come from one blend, so no change of direction makes the figure jump.

## Speed, stride for two steps, hip swing, knee lift, elbow bend, arm swing and forward lean
const GAITS := [
	[0.0, 0.9, 0.10, 0.10, 0.18, 0.04, 0.00],
	[1.8, 1.45, 0.42, 0.75, 0.30, 0.38, 0.03],
	[5.0, 2.70, 0.72, 1.35, 1.35, 0.70, 0.12],
	[8.2, 3.70, 0.95, 1.80, 1.60, 1.00, 0.24],
]
const THIGH := 0.42
const SHIN := 0.44
const FOOT_APART := 0.095
const PUNCH_SEC := 0.32
enum Seat { NONE, GROUND, CAR }

var _hips: Node3D
var _torso: Node3D
var _legs: Array[Node3D] = []  # Left thigh and shin, right thigh and shin
var _arms: Array[Node3D] = []

var _local := Vector3.ZERO  # Smoothed velocity as the body feels it
var _phase: float = 0.0
var _time: float = 0.0
var _air: float = 0.0
var _rising: float = 0.0
var _crouch: float = 0.0
var _seat: float = 0.0
var _seat_bend := Vector2.ZERO  # Hip and knee
var _lean := Vector2.ZERO
var _turning: float = 0.0
var _last_yaw: float = INF
var _punch_left: float = 0.0


func setup(hips: Node3D, torso: Node3D, legs: Array[Node3D], arms: Array[Node3D]) -> void:
	_hips = hips
	_torso = torso
	_legs = legs
	_arms = arms


func punch() -> void:
	_punch_left = PUNCH_SEC


## Bends the knees after a landing: 0 is nothing, 1 is a hard one.
func land(strength: float) -> void:
	_crouch = maxf(_crouch, strength)


## velocity is in the body's own directions: +z forward, +x to its left.
func pose(velocity: Vector3, yaw: float, grounded: bool, seated: Seat, ground_normal: Vector3, delta: float) -> void:
	_time += delta
	_punch_left = maxf(0.0, _punch_left - delta)
	var soft := 1.0 - exp(-11.0 * delta)
	var before := _local
	_local = _local.lerp(Vector3(velocity.x, 0.0, velocity.z), soft)
	_air = lerpf(_air, 0.0 if grounded else 1.0, 1.0 - exp(-(16.0 if grounded else 9.0) * delta))
	_rising = lerpf(_rising, clampf(velocity.y / 4.0, -1.0, 1.0), soft)
	_crouch = move_toward(_crouch, 0.0, delta * 3.2)
	_seat = lerpf(_seat, 0.0 if seated == Seat.NONE else 1.0, soft)
	if seated != Seat.NONE:
		_seat_bend = Vector2(2.1, 2.3) if seated == Seat.GROUND else Vector2(1.45, 1.35)
	var turn := 0.0 if _last_yaw == INF else angle_difference(_last_yaw, yaw) / maxf(delta, 0.001)
	_last_yaw = yaw
	_turning = lerpf(_turning, clampf(turn, -8.0, 8.0), soft)

	var speed := _local.length()
	var gait := _gait(speed)
	var ahead := _local.z / maxf(speed, 0.4)
	var aside := _local.x / maxf(speed, 0.4)
	var on_spot := clampf(absf(_turning) / 5.0, 0.0, 1.0) * clampf(1.0 - speed, 0.0, 1.0)  # Small steps while turning
	_phase = fposmod(_phase + (speed / float(gait[1]) + on_spot * 1.6) * TAU * delta, TAU)
	var push := (_local.z - before.z) / maxf(delta, 0.001)
	_lean = _lean.lerp(Vector2(float(gait[6]) * ahead + clampf(push * 0.012, -0.12, 0.12), clampf(_turning * speed * 0.006, -0.16, 0.16)), soft)

	_pose_legs(gait, ahead, aside, on_spot, ground_normal)
	_pose_arms(gait, ahead, speed)
	_torso.rotation = Vector3(
		_lean.x + _crouch * 0.30 + _air * 0.08 - _seat * 0.05 + sin(_time * 1.7) * 0.008,
		sin(_phase) * 0.10 * clampf(speed / 3.0, 0.0, 1.0) * ahead,
		-_lean.y)


func _gait(speed: float) -> Array:
	for i in range(1, GAITS.size()):
		if speed <= float(GAITS[i][0]) or i == GAITS.size() - 1:
			var from: Array = GAITS[i - 1]
			var to: Array = GAITS[i]
			var t := clampf(inverse_lerp(float(from[0]), float(to[0]), speed), 0.0, 1.0)
			var out := []
			for k in range(from.size()):
				out.append(lerpf(float(from[k]), float(to[k]), t))
			return out
	return GAITS[0]


func _pose_legs(gait: Array, ahead: float, aside: float, on_spot: float, normal: Vector3) -> void:
	var moving := clampf(absf(ahead) + absf(aside), 0.0, 1.0) * (1.0 - _air)
	var bend := acos(clampf(1.0 - _crouch * 0.30, 0.5, 1.0))
	var lowest := INF
	var slope := Vector2(-normal.x, -normal.z) / maxf(normal.y, 0.5)
	var under := [slope.x * FOOT_APART, -slope.x * FOOT_APART]  # Height of the ground below each foot
	for i in range(2):
		var side := 1.0 if i == 0 else -1.0
		var p := _phase + (0.0 if i == 0 else PI)
		var lift := maxf(0.0, cos(p))  # The leg that swings through is off the ground
		var hip := sin(p) * float(gait[2]) * ahead
		var out := sin(p) * float(gait[2]) * 0.55 * aside
		var knee := 0.06 + lift * maxf(float(gait[3]) * moving, on_spot * 0.7)
		hip += lift * (knee * 0.35)
		# Standing on a slope, the leg on the high side bends
		var high := clampf(float(under[i]) - minf(under[0], under[1]), 0.0, 0.25) * (1.0 - moving) * (1.0 - _air)
		var short := acos(1.0 - high / (THIGH + SHIN))
		hip += bend + short
		knee += (bend + short) * 2.0
		# In the air one knee comes up, and both reach for the ground when falling
		hip = lerpf(hip, lerpf(0.30, 0.75, maxf(0.0, _rising)) if i == 0 else 0.05, _air)
		knee = lerpf(knee, lerpf(0.45, 1.15, maxf(0.0, _rising)) if i == 0 else 0.50, _air)
		hip = lerpf(hip, _seat_bend.x, _seat)
		knee = lerpf(knee, _seat_bend.y, _seat)
		_legs[i * 2].rotation = Vector3(-hip, 0.0, out + side * _seat * 0.06)
		_legs[i * 2 + 1].rotation = Vector3(knee, 0.0, 0.0)
		var foot := -(THIGH * cos(hip) + SHIN * cos(hip - knee)) * cos(out)
		var reach := THIGH * sin(hip) + SHIN * sin(hip - knee)
		lowest = minf(lowest, foot - float(under[i]) - slope.y * reach * (1.0 - _air))
	# The lowest foot stands on the ground
	var height := -lowest if _air < 0.5 else THIGH + SHIN - 0.04
	_hips.position.y = lerpf(_hips.position.y, height, 0.6)


func _pose_arms(gait: Array, ahead: float, speed: float) -> void:
	for i in range(2):
		var side := 1.0 if i == 0 else -1.0
		var swing := -sin(_phase + (0.0 if i == 0 else PI)) * float(gait[5]) * (ahead if speed > 0.3 else 0.0)
		var elbow := float(gait[4]) + maxf(0.0, swing) * 0.3
		var out := 0.05 + 0.02 * sin(_time * 1.7) + _air * lerpf(0.75, 0.35, maxf(0.0, _rising)) + _crouch * 0.25
		swing = lerpf(swing, 0.35 * _rising, _air)
		swing = lerpf(swing, 0.75, _seat)
		elbow = lerpf(elbow, 0.55, maxf(_air, _seat))
		if i == 1 and _punch_left > 0.0:
			var hit := sin(PI * _punch_left / PUNCH_SEC)
			swing = lerpf(swing, 1.55, hit)
			elbow = lerpf(1.5, 0.05, hit)
		_arms[i * 2].rotation = Vector3(-swing, 0.0, side * out)
		_arms[i * 2 + 1].rotation = Vector3(-elbow, 0.0, 0.0)
