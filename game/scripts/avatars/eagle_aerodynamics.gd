class_name EagleAerodynamics
extends RefCounted
## 6-DOF Aerodynamic Flight Simulation for the Himalayan Golden Eagle (EAGLE_001).
## Computes real lift, parasitic + induced drag, wing-generated thrust, gravity,
## Darjeeling thermal updrafts, turbulence, banking turns, diving, and perching.

enum FlightState {
	PERCHING = 0,
	TAKEOFF = 1,
	FLAPPING = 2,
	GLIDING = 3,
	SOARING = 4,
	DIVING = 5,
	LANDING = 6,
}

## Himalayan Golden Eagle (Aquila chrysaetos daphanea) physical parameters
const MASS_KG: float = 4.6
const WING_AREA_M2: float = 0.62
const WING_SPAN_M: float = 2.15
const ASPECT_RATIO: float = 7.45
const CD0: float = 0.032
const OSWALD_E: float = 0.82
const MAX_THRUST_N: float = 82.0
const STALL_ALPHA_RAD: float = 0.314  # ~18 deg

var state: int = FlightState.GLIDING
var pitch_rad: float = 0.0
var bank_rad: float = 0.0
var yaw_rad: float = 0.0
var airspeed_ms: float = 12.0
var angle_of_attack_rad: float = 0.08
var lift_force_n: float = 0.0
var drag_force_n: float = 0.0
var thrust_force_n: float = 0.0
var flap_phase: float = 0.0
var takeoff_timer: float = 0.0
var last_anim_name: String = "Glide"


func reset_flight(yaw: float, initial_speed: float = 14.0) -> void:
	yaw_rad = yaw
	pitch_rad = 0.04
	bank_rad = 0.0
	airspeed_ms = initial_speed
	state = FlightState.GLIDING
	takeoff_timer = 0.0


func trigger_takeoff(vel: Vector3) -> Vector3:
	state = FlightState.TAKEOFF
	takeoff_timer = 0.65
	var fwd := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad)).normalized()
	return vel + fwd * 8.5 + Vector3(0.0, 9.5, 0.0)


func step_flight(
	delta: float,
	pos: Vector3,
	vel: Vector3,
	fwd_input: float,
	turn_input: float,
	climb_input: float,
	sprint: bool,
	sitting: bool,
	on_ground: bool,
	wind_vel: Vector3,
	updraft_ms: float,
	air_density: float = 1.002
) -> Dictionary:
	# 1. Perching on ground/tree/rock
	if sitting and on_ground:
		state = FlightState.PERCHING
		bank_rad = lerpf(bank_rad, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		pitch_rad = lerpf(pitch_rad, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		last_anim_name = "Perch"
		return {
			"velocity": Vector3(0.0, -0.2, 0.0),
			"yaw": yaw_rad,
			"pitch": pitch_rad,
			"bank": bank_rad,
			"state": state,
			"anim": last_anim_name,
			"airspeed": 0.0,
		}

	if takeoff_timer > 0.0:
		takeoff_timer = maxf(0.0, takeoff_timer - delta)

	# 2. Control surfaces: bank, pitch, and coordinated yaw
	var target_bank := clampf(-turn_input * 0.68, -0.78, 0.78)
	bank_rad = lerpf(bank_rad, target_bank, clampf(delta * 5.2, 0.0, 1.0))

	var target_pitch := clampf(climb_input * 0.45 - (0.38 if climb_input < -0.5 else 0.0), -0.75, 0.58)
	pitch_rad = lerpf(pitch_rad, target_pitch, clampf(delta * 4.5, 0.0, 1.0))

	# Coordinated turn rate from bank angle + direct rudder yaw
	var turn_from_bank := -tan(bank_rad) * 1.45
	var direct_yaw := turn_input * 1.35
	yaw_rad += (turn_from_bank + direct_yaw) * delta

	var body_basis := Basis(Vector3.UP, yaw_rad) * Basis(Vector3.RIGHT, -pitch_rad) * Basis(Vector3.FORWARD, bank_rad)
	var fwd_dir := body_basis.z.normalized()
	var up_dir := body_basis.y.normalized()

	# 3. Airflow & Angle of Attack (with wind + Darjeeling ridge thermal updrafts + turbulence)
	var airflow_vel := wind_vel + Vector3(0.0, updraft_ms, 0.0)
	var rel_vel := vel - airflow_vel
	airspeed_ms = rel_vel.length()
	var rel_dir := rel_vel / maxf(airspeed_ms, 0.25)

	# Effective wing AoA (cambered airfoil zero-lift AoA ~ -0.06 rad)
	var flow_pitch := asin(clampf(rel_dir.dot(up_dir), -0.95, 0.95))
	angle_of_attack_rad = clampf(0.08 - flow_pitch + pitch_rad * 0.55, -0.35, 0.55)

	# Lift coefficient Cl(alpha) with gentle stall drop-off above 18 deg
	var cl := 0.0
	if absf(angle_of_attack_rad) <= STALL_ALPHA_RAD:
		cl = 2.0 * PI * 0.72 * (angle_of_attack_rad + 0.05)
	else:
		var stall_blend := clampf((absf(angle_of_attack_rad) - STALL_ALPHA_RAD) / 0.35, 0.0, 1.0)
		cl = lerpf(1.42, 0.58, stall_blend) * signf(angle_of_attack_rad + 0.05)
	cl = clampf(cl, -0.6, 1.55)

	# Dynamic pressure q = 0.5 * rho * v^2
	var q := 0.5 * air_density * airspeed_ms * airspeed_ms
	# Wing area folds during fast dive to reduce drag and gain terminal speed
	var is_diving := climb_input < -0.45 or pitch_rad < -0.28
	var effective_area := WING_AREA_M2 * (0.48 if is_diving else 1.0)

	lift_force_n = q * effective_area * cl
	var cd_induced := (cl * cl) / (PI * ASPECT_RATIO * OSWALD_E)
	var cd := CD0 + cd_induced
	drag_force_n = q * effective_area * cd

	# 4. Wing-generated thrust (flapping when climbing, accelerating, or low airspeed)
	var wants_flap := fwd_input > 0.15 or climb_input > 0.15 or sprint or airspeed_ms < 10.5 or takeoff_timer > 0.0
	if is_diving:
		wants_flap = false
	var thrust_cmd := clampf(maxf(fwd_input, 0.0) * (1.25 if sprint else 0.92) + maxf(climb_input, 0.0) * 0.65, 0.0, 1.35)
	if airspeed_ms < 10.0 and not sitting:
		thrust_cmd = maxf(thrust_cmd, 0.85)
	thrust_force_n = MAX_THRUST_N * thrust_cmd if wants_flap else 0.0

	if wants_flap:
		flap_phase += delta * (9.5 if sprint else 6.8)

	# 5. Sum aerodynamic forces + gravity
	var f_gravity := Vector3(0.0, -MASS_KG * 9.81, 0.0)
	var f_lift := up_dir * lift_force_n
	var f_drag := -rel_dir * drag_force_n
	var f_thrust := fwd_dir * thrust_force_n + up_dir * (thrust_force_n * 0.24)
	# Subtle aerodynamic stabilizer toward forward nose direction so eagle glides smoothly
	var v_horiz := Vector2(vel.x, vel.z).length()
	var target_glide := fwd_dir * maxf(airspeed_ms, 11.5)
	var total_force := f_gravity + f_lift + f_drag + f_thrust
	var accel := total_force / MASS_KG

	var new_vel := vel + accel * delta
	# Keep forward alignment damped smoothly against sideways slip
	var side_dir := body_basis.x.normalized()
	var side_slip := new_vel.dot(side_dir)
	new_vel -= side_dir * (side_slip * clampf(delta * 4.8, 0.0, 0.85))
	# Gentle airspeed floor while airborne unless landing
	if not sitting and v_horiz > 1.0 and new_vel.length() < 7.5 and not on_ground:
		new_vel = new_vel.lerp(target_glide, clampf(delta * 2.0, 0.0, 1.0))
	new_vel = new_vel.limit_length(44.0)

	# 6. Classify flight state & pick synchronized EAGLE_001 animation
	if takeoff_timer > 0.0:
		state = FlightState.TAKEOFF
		last_anim_name = "TakeOff"
	elif is_diving:
		state = FlightState.DIVING
		last_anim_name = "Dive"
	elif wants_flap:
		state = FlightState.FLAPPING
		last_anim_name = "Flap"
	elif updraft_ms > 1.2 and new_vel.y >= -0.2:
		state = FlightState.SOARING
		last_anim_name = "Glide"
	elif sitting and not on_ground:
		state = FlightState.LANDING
		last_anim_name = "Land"
	else:
		state = FlightState.GLIDING
		last_anim_name = "Glide"

	return {
		"velocity": new_vel,
		"yaw": yaw_rad,
		"pitch": pitch_rad,
		"bank": bank_rad,
		"state": state,
		"anim": last_anim_name,
		"airspeed": airspeed_ms,
		"lift_n": lift_force_n,
		"drag_n": drag_force_n,
		"thrust_n": thrust_force_n,
	}
