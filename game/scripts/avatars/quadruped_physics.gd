class_name QuadrupedPhysics
extends RefCounted
## Quadruped physics and locomotion state controller for Dogs and Cats in DARJEELING 3D.
## Computes paw-ground slope alignment, gait transitions (walk/trot/run/stalk/jump/sit/lie),
## tail counter-balance, and cat rooftop climbing agility.

enum Gait {
	IDLE = 0,
	WALK = 1,
	TROT = 2,
	RUN = 3,
	STALK = 4,
	JUMP = 5,
	CLIMB = 6,
	SIT = 7,
	LIE_DOWN = 8,
}

var species: String = "dog"  # "dog" or "cat"
var gait: int = Gait.IDLE
var body_pitch: float = 0.0
var body_roll: float = 0.0
var tail_balance_angle: float = 0.0
var paw_contacts: int = 4
var is_lying_down: bool = false
var _idle_timer: float = 0.0


func configure(is_cat: bool) -> void:
	species = "cat" if is_cat else "dog"
	gait = Gait.IDLE
	is_lying_down = false


func step_quadruped(
	delta: float,
	horiz_speed: float,
	turn_rate: float,
	is_grounded: bool,
	is_sprinting: bool,
	is_climbing: bool,
	is_sitting: bool,
	floor_normal: Vector3,
	fwd_dir: Vector3,
	right_dir: Vector3
) -> Dictionary:
	if not is_grounded:
		_idle_timer = 0.0
		gait = Gait.CLIMB if (species == "cat" and is_climbing) else Gait.JUMP
	elif is_sitting:
		_idle_timer += delta
		if species == "dog" and _idle_timer > 4.5:
			is_lying_down = true
			gait = Gait.LIE_DOWN
		else:
			is_lying_down = false
			gait = Gait.SIT
	elif horiz_speed < 0.25:
		_idle_timer += delta
		gait = Gait.IDLE
	else:
		_idle_timer = 0.0
		is_lying_down = false
		if species == "cat" and horiz_speed < 2.2 and not is_sprinting:
			gait = Gait.STALK
		elif is_sprinting or horiz_speed > 5.8:
			gait = Gait.RUN
		elif horiz_speed > 2.8:
			gait = Gait.TROT
		else:
			gait = Gait.WALK

	# Align quadruped spine pitch & roll to mountain slope normal + lean into turns
	var n := floor_normal.normalized() if is_grounded and floor_normal.length_squared() > 0.1 else Vector3.UP
	var target_pitch := clampf(asin(clampf(-n.dot(fwd_dir), -0.7, 0.7)), -0.55, 0.55)
	var slope_roll := clampf(asin(clampf(n.dot(right_dir), -0.5, 0.5)), -0.4, 0.4)
	var turn_lean := clampf(-turn_rate * horiz_speed * 0.035, -0.32, 0.32)
	var target_roll := slope_roll + turn_lean

	body_pitch = lerpf(body_pitch, target_pitch, clampf(delta * 10.0, 0.0, 1.0))
	body_roll = lerpf(body_roll, target_roll, clampf(delta * 10.0, 0.0, 1.0))

	# Tail acts as dynamic counter-balance during sharp turns & climbs
	var target_tail := clampf(turn_rate * 0.55, -0.65, 0.65)
	tail_balance_angle = lerpf(tail_balance_angle, target_tail, clampf(delta * 8.0, 0.0, 1.0))
	paw_contacts = 4 if is_grounded else (2 if gait == Gait.CLIMB else 0)

	return {
		"gait": gait,
		"pitch": body_pitch,
		"roll": body_roll,
		"tail_angle": tail_balance_angle,
		"paw_contacts": paw_contacts,
		"sit_drop_y": -0.38 if gait == Gait.LIE_DOWN else (-0.24 if gait == Gait.SIT else 0.0),
	}
