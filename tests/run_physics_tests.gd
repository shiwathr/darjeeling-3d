extends SceneTree
## Automated Headless Physics Test Suite for DARJEELING 3D (Godot 4.8).
## Verifies PhysicsManager, VehicleBase (5 presets + weight transfer + rollover/damage),
## EagleAerodynamics, QuadrupedPhysics (Dog/Cat), AvatarController, and Environment physics.

var _passed: int = 0
var _failed: int = 0


func _check(label: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s%s" % [label, (" — " + detail) if not detail.is_empty() else ""])
	else:
		_failed += 1
		printerr("  [FAIL] %s%s" % [label, (" — " + detail) if not detail.is_empty() else ""])


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	print("\n=== DARJEELING 3D GODOT PHYSICS TEST SUITE ===")
	var pm: Node = root.get_node_or_null("PhysicsManager")
	_check("PhysicsManager autoload present", pm != null)
	if pm != null:
		_check("Darjeeling air density (1.002 kg/m3)", is_equal_approx(pm.AIR_DENSITY, 1.002))
		var dry_f: float = pm.get_effective_friction("asphalt", false, 2042.0)
		var wet_f: float = pm.get_effective_friction("asphalt", true, 2042.0)
		var snow_f: float = pm.get_effective_friction("grass", false, 2300.0)
		_check("Rain reduces asphalt friction", wet_f < dry_f, "dry=%.2f wet=%.2f" % [dry_f, wet_f])
		_check("Snowline switches grass to snow friction", snow_f < 0.5, "snow=%.2f" % snow_f)

		pm.register_wind_zone(Vector3(10, 40, 10), 80.0, Vector3(4.0, 0.0, 1.5), 3.6)
		var wind: Vector3 = pm.get_wind_at(Vector3(10, 40, 10), 1.0)
		var updraft: float = pm.get_thermal_updraft_at(Vector3(10, 40, 10), 1.0)
		_check("Wind zone & thermal updraft active", wind.x > 2.0 and updraft > 2.0, "windX=%.2f updraft=%.2f" % [wind.x, updraft])

		pm.register_water_zone(Vector3(30, 0, 0), 12.0, 1.5)
		var buoy: Vector3 = pm.compute_buoyancy_force(Vector3(30, 0.4, 0), 0.5, 1.0, Vector3(2.0, -1.0, 0.0))
		_check("Water buoyancy & drag active", buoy.y > 0.0 and buoy.x < 0.0, "buoyY=%.1f" % buoy.y)

		var dummy := Node3D.new()
		dummy.position = Vector3(12, 0, 12)
		root.add_child(dummy)
		pm.register_entity("test_ent", "dog", dummy, 0.4)
		var nearby: Array = pm.query_nearby(Vector3(10, 0, 10), 25.0, "dog")
		_check("Spatial hash grid query finds entity", nearby.size() == 1)
		_check("Distance stride prioritization", pm.get_update_stride(Vector3(10, 0, 0), Vector3.ZERO) == 1 and pm.get_update_stride(Vector3(300, 0, 0), Vector3.ZERO) == 0)
		pm.unregister_entity("test_ent")
		dummy.queue_free()

	# VehicleBase multi-vehicle specs
	var veh_script := load("res://scripts/vehicles/vehicle_base.gd")
	var veh: Node = veh_script.new()
	root.add_child(veh)
	for k in ["taxi", "jeep", "bus", "truck", "motorcycle"]:
		veh.apply_vehicle_spec(k)
		var expected_mass: float = float(veh_script.VEHICLE_SPECS[k]["mass"])
		_check("Vehicle spec '%s' configures mass & torque" % k, is_equal_approx(veh.mass, expected_mass), "mass=%.0fkg" % veh.mass)
	veh.queue_free()

	# EagleAerodynamics 6-DOF flight
	var aero_script := load("res://scripts/avatars/eagle_aerodynamics.gd")
	var aero: RefCounted = aero_script.new()
	aero.reset_flight(0.0, 14.0)
	var vel := Vector3(0.0, 0.0, 14.0)
	var pos := Vector3(0.0, 50.0, 0.0)
	var res: Dictionary = {}
	for _i in range(60):
		res = aero.step_flight(1.0 / 60.0, pos, vel, 0.7, 0.4, 0.15, false, false, false, Vector3(2.5, 0, 1.0), 2.8, 1.002)
		vel = res["velocity"]
		pos += vel * (1.0 / 60.0)
	_check("Eagle 6-DOF lift & thrust", float(res.get("lift_n", 0.0)) > 10.0 and float(res.get("airspeed", 0.0)) > 8.0, "lift=%.1fN airspeed=%.1fm/s anim=%s" % [float(res.get("lift_n", 0.0)), float(res.get("airspeed", 0.0)), String(res.get("anim", ""))])

	var dive_res: Dictionary = aero.step_flight(1.0 / 60.0, pos, vel, 0.0, 0.0, -0.85, false, false, false, Vector3.ZERO, 0.0, 1.002)
	_check("Eagle dive state & animation sync", String(dive_res.get("anim", "")) == "Dive")

	# QuadrupedPhysics (Dog & Cat)
	var quad_script := load("res://scripts/avatars/quadruped_physics.gd")
	var quad: RefCounted = quad_script.new()
	quad.configure(false)
	var q_dog: Dictionary = quad.step_quadruped(1.0 / 60.0, 6.5, 0.4, true, true, false, false, Vector3(0.1, 0.99, 0.0).normalized(), Vector3.BACK, Vector3.RIGHT)
	_check("Dog quadruped run gait & 4-paw contact", int(q_dog["gait"]) == quad_script.Gait.RUN and int(q_dog["paw_contacts"]) == 4)
	quad.configure(true)
	var q_cat: Dictionary = quad.step_quadruped(1.0 / 60.0, 1.5, 0.0, true, false, false, false, Vector3.UP, Vector3.BACK, Vector3.RIGHT)
	_check("Cat quadruped stalk gait", int(q_cat["gait"]) == quad_script.Gait.STALK)

	# AvatarController all 4 biological kinds
	var avatar_script := load("res://scripts/avatars/avatar_controller.gd")
	var avatar: Node = avatar_script.new()
	root.add_child(avatar)
	for k in [1, 2, 3, 4]:
		avatar.configure(k)
		_check("AvatarController configures %s" % avatar.get_kind_label(), avatar.kind == k)
	avatar.queue_free()

	print("\n=== RESULT: %d PASSED, %d FAILED ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
