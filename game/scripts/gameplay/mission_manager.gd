class_name MissionManager
extends Node3D
## Modular gameplay manager supporting Free Drive, Taxi Mode (A* routing), Challenges, and Parking.

signal mission_updated(title: String, detail: String, distance_m: float)
signal route_changed(points: PackedVector2Array, dest_xz: Vector2, active: bool)
signal mission_completed(summary: String)

enum TaxiPhase { IDLE, TO_PICKUP, TO_DROPOFF }

var _vehicle: VehicleBase
var _phase: int = TaxiPhase.IDLE
var _target_pos: Vector3 = Vector3.ZERO
var _target_name: String = ""
var _trip_fare_inr: int = 0
var _challenge_timer: float = 0.0
var _challenge_active: bool = false
var _parking_hold: float = 0.0
var _parking_active: bool = false

var _beacon: MeshInstance3D
var _ring: MeshInstance3D
var _beacon_mat: StandardMaterial3D


func _ready() -> void:
	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.albedo_color = Color(0.18, 0.88, 0.45, 0.72)
	_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = Color(0.18, 0.92, 0.46)
	_beacon_mat.emission_energy_multiplier = 2.0

	_beacon = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.35; cm.bottom_radius = 0.35; cm.height = 18.0
	_beacon.mesh = cm
	_beacon.material_override = _beacon_mat
	_beacon.visible = false
	add_child(_beacon)

	_ring = MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 3.2; rm.outer_radius = 3.8
	_ring.mesh = rm
	_ring.material_override = _beacon_mat
	_ring.visible = false
	add_child(_ring)


func setup(vehicle: VehicleBase) -> void:
	_vehicle = vehicle
	match GameConfig.current_mode:
		GameConfig.GameMode.FREE_DRIVE:
			emit_signal("mission_updated", "Free Drive", "Explore Darjeeling freely. Press T for a Taxi pickup.", 0.0)
			emit_signal("route_changed", PackedVector2Array(), Vector2.ZERO, false)
		GameConfig.GameMode.TAXI:
			start_taxi_mission()
		GameConfig.GameMode.CHALLENGE:
			start_challenge()
		GameConfig.GameMode.PARKING:
			start_parking_drill()


func start_taxi_mission() -> void:
	if _vehicle == null or WorldDatabase.landmarks.size() < 2:
		return
	var lms := WorldDatabase.landmarks
	var pick_idx := randi() % mini(8, lms.size())
	var lm: Dictionary = lms[pick_idx]
	var p: Array = lm["local_pos"]
	_target_pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
	_target_name = String(lm["name"])
	_phase = TaxiPhase.TO_PICKUP
	_challenge_active = false
	_parking_active = false
	_set_beacon(_target_pos, Color(0.98, 0.78, 0.16))
	_update_route("Taxi Pickup", "Drive to %s" % _target_name)


func start_challenge() -> void:
	if _vehicle == null or WorldDatabase.landmarks.is_empty():
		return
	var dest_lm: Dictionary = WorldDatabase.landmarks[mini(1, WorldDatabase.landmarks.size() - 1)]
	var p: Array = dest_lm["local_pos"]
	_target_pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
	_target_name = String(dest_lm["name"])
	_phase = TaxiPhase.IDLE
	_challenge_active = true
	_challenge_timer = 0.0
	_parking_active = false
	_set_beacon(_target_pos, Color(0.95, 0.28, 0.22))
	_update_route("Hill Climb Trial", "Reach %s as fast as possible!" % _target_name)


func start_parking_drill() -> void:
	if _vehicle == null:
		return
	var fwd := _vehicle.global_transform.basis.z.normalized()
	_target_pos = _vehicle.global_position + fwd * 28.0
	_target_pos.y = WorldDatabase.get_ground_height(_target_pos.x, _target_pos.z) + 0.4
	_target_name = "Designated Taxi Bay"
	_parking_active = true
	_parking_hold = 0.0
	_challenge_active = false
	_phase = TaxiPhase.IDLE
	_set_beacon(_target_pos, Color(0.22, 0.76, 0.98))
	emit_signal("mission_updated", "Parking Drill", "Stop smoothly inside the blue zone with Handbrake (Space).", _vehicle.global_position.distance_to(_target_pos))
	emit_signal("route_changed", PackedVector2Array(), Vector2(_target_pos.x, _target_pos.z), true)


func _process(delta: float) -> void:
	if _vehicle == null:
		return

	if _challenge_active:
		_challenge_timer += delta
		var dist := Vector2(_vehicle.global_position.x - _target_pos.x, _vehicle.global_position.z - _target_pos.z).length()
		emit_signal("mission_updated", "Hill Climb (%.1fs)" % _challenge_timer, "Destination: %s" % _target_name, dist)
		if dist < 24.0:
			_challenge_active = false
			SaveManager.record_challenge_time(_challenge_timer)
			_beacon.visible = false; _ring.visible = false
			emit_signal("route_changed", PackedVector2Array(), Vector2.ZERO, false)
			emit_signal("mission_completed", "Challenge Complete in %.1f s!" % _challenge_timer)
			emit_signal("mission_updated", "Finished!", "Time: %.1f s — Press T for Taxi Mode" % _challenge_timer, 0.0)
	elif _parking_active:
		var dist := Vector2(_vehicle.global_position.x - _target_pos.x, _vehicle.global_position.z - _target_pos.z).length()
		if dist < 5.0 and _vehicle.speed_kmh < 2.0:
			_parking_hold += delta
			emit_signal("mission_updated", "Hold Handbrake", "Parking confirmed in %.1f s" % maxf(0.0, 1.5 - _parking_hold), dist)
			if _parking_hold >= 1.5:
				_parking_active = false
				SaveManager.data["parking_completed"] = int(SaveManager.data.get("parking_completed", 0)) + 1
				_beacon.visible = false; _ring.visible = false
				emit_signal("mission_completed", "Perfect Parking!")
				emit_signal("mission_updated", "Parked!", "Clean stop inside Darjeeling Taxi Bay.", 0.0)
		else:
			_parking_hold = 0.0
			emit_signal("mission_updated", "Parking Drill", "Stop inside the marked bay (%.0f m)" % dist, dist)
	elif _phase != TaxiPhase.IDLE:
		var dist := Vector2(_vehicle.global_position.x - _target_pos.x, _vehicle.global_position.z - _target_pos.z).length()
		var title := "Taxi Pickup" if _phase == TaxiPhase.TO_PICKUP else "Passenger Drop-off"
		emit_signal("mission_updated", title, "%s (%.0f m)" % [_target_name, dist], dist)
		if dist < 24.0:
			if _phase == TaxiPhase.TO_PICKUP:
				_assign_dropoff()
			else:
				SaveManager.record_trip(_trip_fare_inr)
				emit_signal("mission_completed", "Trip Complete! Fare: ₹%d" % _trip_fare_inr)
				start_taxi_mission()


func _assign_dropoff() -> void:
	var lms := WorldDatabase.landmarks
	var dest_lm: Dictionary = lms[randi() % mini(8, lms.size())]
	var tries := 0
	while String(dest_lm["name"]) == _target_name and tries < 6:
		dest_lm = lms[randi() % mini(8, lms.size())]
		tries += 1
	var p: Array = dest_lm["local_pos"]
	_target_pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
	_target_name = String(dest_lm["name"])
	_phase = TaxiPhase.TO_DROPOFF
	_set_beacon(_target_pos, Color(0.18, 0.88, 0.45))
	var dist := _update_route("Passenger Drop-off", "Deliver passenger to %s" % _target_name)
	_trip_fare_inr = maxi(80, int(round(60.0 + dist * 0.06)))


func _update_route(title: String, detail: String) -> float:
	var res := RoutePlanner.find_route(_vehicle.global_position, _target_pos)
	var poly := PackedVector2Array()
	var dist := _vehicle.global_position.distance_to(_target_pos)
	if bool(res.get("ok", false)):
		for wp in res["points"]:
			var v: Vector3 = wp
			poly.append(Vector2(v.x, v.z))
		dist = float(res["distance_m"])
	emit_signal("route_changed", poly, Vector2(_target_pos.x, _target_pos.z), true)
	emit_signal("mission_updated", title, detail, dist)
	return dist


func _set_beacon(pos: Vector3, color: Color) -> void:
	_beacon_mat.albedo_color = Color(color.r, color.g, color.b, 0.65)
	_beacon_mat.emission = color
	_beacon.global_position = pos + Vector3(0.0, 9.0, 0.0)
	_ring.global_position = pos + Vector3(0.0, 0.6, 0.0)
	_beacon.visible = true
	_ring.visible = true
