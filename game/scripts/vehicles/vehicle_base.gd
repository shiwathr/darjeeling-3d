class_name VehicleBase
extends VehicleBody3D
## Modular mountain-road vehicle physics controller for DARJEELING 3D.
## Supports PC keyboard inputs and Android touch controls, 5-speed + reverse gearbox,
## hill-climb torque scaling, downhill engine braking, lighting, and wet-road grip.

signal camera_switch_requested
signal bumped(speed_change_ms: float)
signal telemetry_updated(speed_kmh: float, gear_label: String, rpm_norm: float)

@export var max_engine_force: float = 3400.0
@export var max_brake_force: float = 72.0
@export var handbrake_force: float = 110.0
@export var max_steer_deg: float = 38.0
@export var steer_speed: float = 3.2
@export var max_speed_kmh: float = 95.0

## Touch input overrides (driven by HUD touch controls on Android / testing)
var touch_throttle: float = 0.0
var touch_brake: float = 0.0
var touch_reverse: bool = false
var touch_steer: float = 0.0
var touch_handbrake: bool = false

## External modifiers
var wet_grip_multiplier: float = 1.0
var surface_grip_multiplier: float = 1.0
var current_surface_name: String = "Paved road"
var current_road_name: String = "Hill Cart Road"

## Lighting & driver state
var headlights_on: bool = false
var indicator_left_on: bool = false
var indicator_right_on: bool = false
var _blink_timer: float = 0.0
var _blink_state: bool = false
var _exhaust_particles: CPUParticles3D
var _prev_speed_ms: float = 0.0

## Telemetry
var speed_kmh: float = 0.0
var gear: int = 1  # -1 = R, 0 = N, 1..5 = forward gears
var gear_label: String = "1"
var rpm_norm: float = 0.14
var is_reversing: bool = false

## Gear ratios & speed bands (km/h) for hill-tuned hatchback taxi
const GEAR_TORQUE_MULT := [1.0, 1.55, 1.22, 0.96, 0.78, 0.62]
const GEAR_SPEED_THRESH := [0.0, 16.0, 32.0, 50.0, 72.0, 110.0]

const VEHICLE_SPECS := {
	"taxi": {"mass": 980.0, "engine": 3400.0, "brake": 72.0, "steer_deg": 38.0, "top_kmh": 95.0, "com_y": -0.24},
	"jeep": {"mass": 1680.0, "engine": 5200.0, "brake": 96.0, "steer_deg": 36.0, "top_kmh": 105.0, "com_y": -0.18},
	"bus": {"mass": 7800.0, "engine": 14500.0, "brake": 210.0, "steer_deg": 32.0, "top_kmh": 72.0, "com_y": -0.05},
	"truck": {"mass": 9200.0, "engine": 16800.0, "brake": 240.0, "steer_deg": 30.0, "top_kmh": 68.0, "com_y": -0.04},
	"motorcycle": {"mass": 210.0, "engine": 1450.0, "brake": 46.0, "steer_deg": 42.0, "top_kmh": 118.0, "com_y": -0.32},
}

var vehicle_class: String = "taxi"
var structural_integrity: float = 1.0  # 1.0 = pristine, 0.0 = heavily damaged
var longitudinal_transfer: float = 0.0
var lateral_transfer: float = 0.0
var is_rolled_over: bool = false
var _prev_vel_vec: Vector3 = Vector3.ZERO

var _visuals: Node3D
var _wheels: Array[VehicleWheel3D] = []
var _front_wheels: Array[VehicleWheel3D] = []
var _rear_wheels: Array[VehicleWheel3D] = []
var _headlights: Array[SpotLight3D] = []
var _other_body: MeshInstance3D  # Shown instead of the taxi when driving another car
var _force_scale: float = 1.0


func _ready() -> void:
	apply_vehicle_spec("taxi")
	body_entered.connect(_on_body_entered)
	if PhysicsManager != null:
		PhysicsManager.register_entity("player_vehicle", "vehicle", self, 2.2)

	for child in get_children():
		if child is VehicleWheel3D:
			var w := child as VehicleWheel3D
			_wheels.append(w)
			if w.use_as_steering:
				_front_wheels.append(w)
			else:
				_rear_wheels.append(w)

	_visuals = get_node_or_null("Visuals") as Node3D
	if _visuals != null and _visuals.has_method("build_taxi_meshes"):
		_visuals.call("build_taxi_meshes", GameConfig.get_paint_info())
		_fit_wheels("taxi")
		for h in _visuals.find_children("HeadlightBeam*", "SpotLight3D", true, false):
			_headlights.append(h as SpotLight3D)

	# Lightweight cool-mountain exhaust steam puff
	_exhaust_particles = CPUParticles3D.new()
	_exhaust_particles.name = "ExhaustSteam"
	_exhaust_particles.position = Vector3(-0.46, 0.26, -1.98)
	_exhaust_particles.amount = 14
	_exhaust_particles.lifetime = 0.65
	_exhaust_particles.direction = Vector3(0.0, 0.35, -1.0)
	_exhaust_particles.spread = 18.0
	_exhaust_particles.initial_velocity_min = 0.6
	_exhaust_particles.initial_velocity_max = 1.4
	var pmesh := SphereMesh.new()
	pmesh.radius = 0.11; pmesh.height = 0.22; pmesh.radial_segments = 6; pmesh.rings = 4
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.86, 0.89, 0.92, 0.26)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmesh.material = pmat
	_exhaust_particles.mesh = pmesh
	_exhaust_particles.emitting = true
	add_child(_exhaust_particles)

	apply_wet_grip(GameConfig.weather_preset == GameConfig.WeatherPreset.RAIN)
	_apply_lights(false)


func apply_vehicle_spec(kind_key: String) -> void:
	var spec: Dictionary = VEHICLE_SPECS.get(kind_key, VEHICLE_SPECS["taxi"])
	vehicle_class = kind_key if VEHICLE_SPECS.has(kind_key) else "taxi"
	mass = float(spec["mass"])
	max_engine_force = float(spec["engine"])
	max_brake_force = float(spec["brake"])
	handbrake_force = max_brake_force * 1.52
	max_steer_deg = float(spec["steer_deg"])
	max_speed_kmh = float(spec["top_kmh"])
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, float(spec["com_y"]), 0.06)


func _on_body_entered(_body: Node) -> void:
	var impact := absf(linear_velocity.length() - _prev_speed_ms)
	if impact > 1.8:
		if impact > 4.5:
			structural_integrity = clampf(structural_integrity - (impact - 4.0) * 0.025, 0.25, 1.0)
		emit_signal("bumped", impact)
		GameConfig.trigger_rumble(clampf(impact * 0.10, 0.2, 0.8), clampf(impact * 0.14, 0.3, 1.0), 0.14)


func _update_surface_physics() -> void:
	var new_surface := current_surface_name
	var new_mult := surface_grip_multiplier
	for w in _wheels:
		var cb := w.get_contact_body()
		if cb != null:
			var bn := cb.name
			if bn.begins_with("MainRoad"):
				new_surface = "Paved road"
				new_mult = 1.0
				break
			elif bn.begins_with("MinorRoad"):
				new_surface = "Minor Road"
				new_mult = 0.88
				break
			elif bn.begins_with("Terrain"):
				new_surface = "Hillside Soil/Grass"
				new_mult = 0.68
				break
	if new_surface != current_surface_name or not is_equal_approx(new_mult, surface_grip_multiplier):
		current_surface_name = new_surface
		surface_grip_multiplier = new_mult
		_refresh_wheel_friction()


func _refresh_wheel_friction() -> void:
	var total := wet_grip_multiplier * surface_grip_multiplier
	for w in _wheels:
		w.wheel_friction_slip = (3.5 if w.use_as_traction else 3.2) * total


func _physics_process(delta: float) -> void:
	var throttle_in := maxf(Input.get_action_strength("throttle"), touch_throttle)
	var brake_in := maxf(Input.get_action_strength("brake"), touch_brake)
	var raw_steer := Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right") + touch_steer
	var shaped_steer := apply_steering_curve(clampf(raw_steer, -1.0, 1.0))
	var steer_in := clampf(shaped_steer * GameConfig.steering_sensitivity, -1.0, 1.0)
	var hb_in := Input.is_action_pressed("handbrake") or touch_handbrake

	# Compute forward speed along vehicle +Z axis (Godot VehicleBody3D forward)
	var fwd_dir := global_transform.basis.z.normalized()
	var fwd_speed_ms := linear_velocity.dot(fwd_dir)
	speed_kmh = absf(fwd_speed_ms) * 3.6

	# Speed-sensitive steering (tight turning radius at slow Darjeeling speeds)
	var speed_factor := lerpf(1.0, 0.42, clampf(speed_kmh / 70.0, 0.0, 1.0))
	var target_steer := clampf(steer_in, -1.0, 1.0) * deg_to_rad(max_steer_deg) * speed_factor
	steering = move_toward(steering, target_steer, steer_speed * delta)

	# Determine forward vs reverse intent
	var drive_force := 0.0
	var brake_val := 0.0
	is_reversing = false

	if hb_in:
		brake_val = handbrake_force
		drive_force = 0.0
		if speed_kmh > 10.0:
			GameConfig.trigger_rumble(0.25, 0.45, 0.08)
	elif touch_reverse:
		is_reversing = true
		drive_force = -max_engine_force * 0.68 * maxf(0.4, throttle_in if throttle_in > 0.05 else 1.0)
	elif brake_in > 0.05 and fwd_speed_ms > 0.7:
		# Service braking while moving forward
		brake_val = max_brake_force * brake_in
	elif brake_in > 0.05 and fwd_speed_ms <= 0.7:
		# Auto-reverse when stopped and holding S / Down
		is_reversing = true
		if speed_kmh < 28.0:
			drive_force = -max_engine_force * 0.62 * brake_in
	elif throttle_in > 0.05:
		if fwd_speed_ms < -0.6:
			brake_val = max_brake_force * throttle_in
		else:
			_update_gear(speed_kmh)
			var g_mult: float = float(GEAR_TORQUE_MULT[clampi(gear, 1, 5)])
			# Extra uphill torque assist when climbing steep Himalayan grades
			var pitch_up := clampf(-fwd_dir.y, 0.0, 0.35)  # +Z tilted upward means +fwd_dir.y > 0
			pitch_up = clampf(fwd_dir.y, 0.0, 0.35)
			var hill_assist := 1.0 + pitch_up * 2.1
			if speed_kmh < max_speed_kmh:
				drive_force = max_engine_force * _force_scale * throttle_in * g_mult * hill_assist
	else:
		# Downhill engine braking on steep Darjeeling slopes
		if fwd_speed_ms > 2.0 and fwd_dir.y < -0.04:
			brake_val = 14.0
		elif absf(fwd_speed_ms) > 0.3:
			brake_val = 4.5

	engine_force = drive_force
	brake = brake_val

	# Ensure handbrake strongly locks rear wheels
	for rw in _rear_wheels:
		rw.brake = handbrake_force if hb_in else brake_val * 0.55
	for fw in _front_wheels:
		fw.brake = brake_val * 0.85

	# Update gear label & RPM
	if is_reversing:
		gear = -1
		gear_label = "R"
	elif speed_kmh < 0.8 and throttle_in < 0.05:
		gear = 0
		gear_label = "N"
	else:
		_update_gear(speed_kmh)
		gear_label = str(gear)

	var g_max := float(GEAR_SPEED_THRESH[clampi(absi(gear), 1, 5)])
	var g_min := float(GEAR_SPEED_THRESH[maxi(0, absi(gear) - 1)])
	rpm_norm = clampf(0.18 + ((speed_kmh - g_min) / maxf(8.0, g_max - g_min)) * 0.72 + throttle_in * 0.12, 0.14, 1.0)

	# Blink indicators
	_blink_timer += delta
	if _blink_timer >= 0.42:
		_blink_timer = 0.0
		_blink_state = not _blink_state

	_update_surface_physics()

	# Weight transfer (m/s^2 longitudinal & lateral acceleration) & rollover detection
	var accel_vec := (linear_velocity - _prev_vel_vec) / maxf(delta, 0.001)
	_prev_vel_vec = linear_velocity
	var right_dir := global_transform.basis.x.normalized()
	longitudinal_transfer = lerpf(longitudinal_transfer, clampf(accel_vec.dot(fwd_dir) / 9.81, -1.2, 1.2), clampf(delta * 8.0, 0.0, 1.0))
	lateral_transfer = lerpf(lateral_transfer, clampf(accel_vec.dot(right_dir) / 9.81, -1.2, 1.2), clampf(delta * 8.0, 0.0, 1.0))
	is_rolled_over = global_transform.basis.y.dot(Vector3.UP) < 0.25

	if PhysicsManager != null:
		var buoy := PhysicsManager.compute_buoyancy_force(global_position, 1.8, 1.4, linear_velocity)
		if buoy != Vector3.ZERO:
			apply_central_force(buoy)
		PhysicsManager.update_entity_state("player_vehicle", global_position, linear_velocity, false)

	_prev_speed_ms = linear_velocity.length()
	_update_visuals(brake_in > 0.05 or hb_in, is_reversing)
	AudioManager.set_engine_state(speed_kmh, maxf(throttle_in, brake_in * 0.4 if is_reversing else 0.0))
	AudioManager.set_horn(Input.is_action_pressed("horn"))

	emit_signal("telemetry_updated", speed_kmh, gear_label, rpm_norm)


func _update_gear(spd_kmh: float) -> void:
	if spd_kmh < 16.0:
		gear = 1
	elif spd_kmh < 32.0:
		gear = 2
	elif spd_kmh < 50.0:
		gear = 3
	elif spd_kmh < 72.0:
		gear = 4
	else:
		gear = 5


static func apply_steering_curve(raw_val: float) -> float:
	var mag := absf(raw_val)
	if mag <= 0.001:
		return 0.0
	return signf(raw_val) * pow(minf(mag, 1.0), 1.35)


func apply_wet_grip(is_rain: bool) -> void:
	wet_grip_multiplier = 0.72 if is_rain else 1.0
	_refresh_wheel_friction()


func toggle_headlights() -> void:
	headlights_on = not headlights_on
	_apply_lights(false)


func toggle_indicator_left() -> void:
	indicator_left_on = not indicator_left_on
	if indicator_left_on:
		indicator_right_on = false


func toggle_indicator_right() -> void:
	indicator_right_on = not indicator_right_on
	if indicator_right_on:
		indicator_left_on = false


func set_paint(paint_info: Dictionary) -> void:
	if _visuals != null and _visuals.has_method("apply_paint"):
		_visuals.call("apply_paint", paint_info)


func reset_to_pose(pos: Vector3, yaw_deg: float) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	engine_force = 0.0
	brake = 0.0
	steering = 0.0
	global_position = pos
	global_rotation = Vector3(0.0, deg_to_rad(yaw_deg + 180.0), 0.0)


## Makes this car look and drive like another kind: "taxi" or one of CarMesh.KINDS.
func set_look(kind: String, color: Color) -> void:
	var is_taxi := kind == "taxi"
	for part in _visuals.find_children("*", "GeometryInstance3D", true, false):
		part.visible = is_taxi
	if _other_body == null:
		_other_body = MeshInstance3D.new()
		_other_body.name = "OtherBody"
		add_child(_other_body)
	_other_body.visible = not is_taxi
	if not is_taxi:
		CarMesh.show_on(_other_body, kind, color, false)
	_fit_wheels(kind)
	_force_scale = 1.0 if is_taxi else float(CarMesh.KINDS[kind]["force"])
	max_speed_kmh = 95.0 if is_taxi else float(CarMesh.KINDS[kind]["top_kmh"])


func place_at(at: Transform3D) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = at


## Puts the model's own wheels on the turning ones. A model without separate wheels already shows its own.
func _fit_wheels(kind: String) -> void:
	var id := String(CarMesh.MODELS[kind])
	for w in _wheels:
		var own := w.get_node_or_null("ModelWheel") as MeshInstance3D
		if own == null:
			own = MeshInstance3D.new()
			own.name = "ModelWheel"
			w.add_child(own)
		own.mesh = ModelLibrary.wheel(id, String(w.name).right(2).to_lower())
		for part in w.get_children():
			part.visible = part == own or not ModelLibrary.has(id)


## Parks the car while nobody is driving, so it can't roll down the hill.
func set_parked(parked: bool) -> void:
	freeze = parked
	set_physics_process(not parked)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	touch_throttle = 0.0
	touch_brake = 0.0
	touch_steer = 0.0
	touch_reverse = false
	engine_force = 0.0
	# With no force at all on them, the engine can work out an impossible turn for the wheels of a car
	# stopped while they still roll, and they then stay invisible. This is far too little to move it.
	for w in _wheels:
		w.engine_force = 0.001 if parked else 0.0
	if parked:
		speed_kmh = 0.0
		AudioManager.set_engine_state(0.0, 0.0)


func _apply_lights(braking: bool) -> void:
	for hl in _headlights:
		hl.visible = headlights_on
	if _visuals != null and _visuals.has_method("update_lights"):
		_visuals.call(
			"update_lights",
			headlights_on,
			braking,
			is_reversing,
			indicator_left_on and _blink_state,
			indicator_right_on and _blink_state
		)


func _update_visuals(braking: bool, reversing: bool) -> void:
	if _visuals == null:
		return
	if _visuals.has_method("update_lights"):
		_visuals.call(
			"update_lights",
			headlights_on,
			braking,
			reversing,
			indicator_left_on and _blink_state,
			indicator_right_on and _blink_state
		)
	if _visuals.has_method("set_steering_visual"):
		_visuals.call("set_steering_visual", steering)
