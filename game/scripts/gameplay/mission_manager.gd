class_name MissionManager
extends Node3D
## Runs the taxi trips (pick up, drive, drop off, get paid), plus Challenges and Parking.

signal mission_updated(title: String, detail: String, distance_m: float)
signal route_changed(points: PackedVector2Array, dest_xz: Vector2, active: bool)
signal mission_completed(summary: String)
signal taxi_place_requested(pos: Vector3, yaw_deg: float)
signal passenger_spoke(passenger: String, text_en: String, text_ne: String)
signal comfort_changed(percent: float, reason: String)
signal trip_finished(trip_index: int, result: Dictionary)

enum TaxiPhase { IDLE, TO_PICKUP, TO_DROPOFF }

var _vehicle: VehicleBase
var _phase: int = TaxiPhase.IDLE
var _target_pos: Vector3 = Vector3.ZERO
var _target_name: String = ""
var _trip_index: int = 0
var _trip: Dictionary = {}
var _trip_seconds: float = 0.0
var _trip_target_sec: float = 0.0
var _comfort: float = 100.0
var _stop_hold: float = 0.0
var _bump_cooldown: float = 0.0
var _speeding_sec: float = 0.0
var _route: PackedVector3Array = PackedVector3Array()
var _route_i: int = 0
var _route_timer: float = 0.0
var _passenger: Node3D
var _arrows: MultiMeshInstance3D
var _challenge_timer: float = 0.0
var _challenge_active: bool = false
var _parking_hold: float = 0.0
var _parking_active: bool = false

## How close to the stop, and how slow, to pick up or drop off
const STOP_RADIUS_M := 16.0
const STOP_SPEED_KMH := 5.0
const STOP_HOLD_SEC := 0.6
const SPEEDING_KMH := 55.0
const ROUGH_RIDE_PCT := 60.0
const OFF_ROUTE_M := 45.0
const ARROW_COUNT := 9
const ARROW_SPACING_M := 14.0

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

	# Pausing keeps the world processing; trip timers must still stop
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_build_arrows()
	_build_passenger()


func setup(vehicle: VehicleBase) -> void:
	_vehicle = vehicle
	_vehicle.bumped.connect(_on_bumped)
	match GameConfig.current_mode:
		GameConfig.GameMode.FREE_DRIVE:
			emit_signal("mission_updated", "Free Drive", "Explore Darjeeling freely. Press T to drive a taxi trip.", 0.0)
			emit_signal("route_changed", PackedVector2Array(), Vector2.ZERO, false)
		GameConfig.GameMode.TAXI:
			start_trip(GameConfig.taxi_trip_index)
		GameConfig.GameMode.CHALLENGE:
			start_challenge()
		GameConfig.GameMode.PARKING:
			start_parking_drill()


func is_trip_active() -> bool:
	return _phase != TaxiPhase.IDLE


func start_next_trip() -> void:
	start_trip(TaxiTrips.next_index())


func restart_trip() -> void:
	start_trip(_trip_index)


func start_trip(index: int) -> void:
	if _vehicle == null or TaxiTrips.count() == 0:
		return
	cancel_trip()
	_trip_index = clampi(index, 0, TaxiTrips.count() - 1)
	_trip = TaxiTrips.get_trip(_trip_index)
	GameConfig.taxi_trip_index = _trip_index
	_challenge_active = false
	_parking_active = false
	_comfort = 100.0
	_trip_seconds = 0.0

	var pickup := TaxiTrips.stop_pos(String(_trip["from"]))
	var pose := RoutePlanner.get_approach_pose(pickup, TaxiTrips.stop_pos(String(_trip["to"])))
	emit_signal("taxi_place_requested", pose["pos"], pose["yaw_deg"])

	_phase = TaxiPhase.TO_PICKUP
	_set_target(String(_trip["from"]), Color(0.98, 0.78, 0.16))
	_place_passenger()
	emit_signal("comfort_changed", _comfort, "")
	emit_signal("mission_completed", "Trip %d: %s" % [_trip_index + 1, String(_trip["title"])])


func cancel_trip() -> void:
	if _phase == TaxiPhase.IDLE:
		return
	_phase = TaxiPhase.IDLE
	_clear_target()
	_passenger.visible = false
	emit_signal("mission_updated", "Free Drive", "Press T to drive a taxi trip.", 0.0)


## Called when the player snaps back to the road: it shakes the passenger, so it can't be a free shortcut.
func on_vehicle_reset() -> void:
	if _phase == TaxiPhase.TO_DROPOFF:
		_lose_comfort(15.0, "Reset to road")


func start_challenge() -> void:
	if _vehicle == null or WorldDatabase.landmarks.is_empty():
		return
	_target_pos = TaxiTrips.stop_pos("chowrasta")
	_target_name = TaxiTrips.stop_name("chowrasta")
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
			emit_signal("mission_updated", "Finished!", "Time: %.1f s — Press T for a taxi trip" % _challenge_timer, 0.0)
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
		_process_trip(delta)


func _process_trip(delta: float) -> void:
	_bump_cooldown = maxf(0.0, _bump_cooldown - delta)
	_route_timer += delta
	if _route_timer >= 0.2:
		_route_timer = 0.0
		_update_route_progress()

	var remaining := _remaining_distance()
	var here := _vehicle.global_position
	var at_stop := Vector2(here.x - _target_pos.x, here.z - _target_pos.z).length() < STOP_RADIUS_M

	if _phase == TaxiPhase.TO_DROPOFF:
		_trip_seconds += delta
		if _vehicle.speed_kmh > SPEEDING_KMH:
			_speeding_sec += delta
			if _speeding_sec >= 1.0:
				_speeding_sec = 0.0
				_lose_comfort(4.0, "Too fast!")
		else:
			_speeding_sec = 0.0

	var where := "Stop here" if at_stop else ("%.0f m" % remaining if remaining < 1000.0 else "%.1f km" % (remaining / 1000.0))
	if _phase == TaxiPhase.TO_PICKUP:
		emit_signal("mission_updated", "Pick up %s · %s" % [String(_trip["passenger"]), where], _target_name, remaining)
	else:
		var left := _trip_target_sec - _trip_seconds
		var clock := "%d:%02d left" % [int(left) / 60, int(left) % 60] if left > 0.0 else "Running late"
		emit_signal("mission_updated", "To %s · %s" % [_target_name, where], "%s  ·  Comfort %.0f%%" % [clock, _comfort], remaining)

	if at_stop and _vehicle.speed_kmh < STOP_SPEED_KMH:
		_stop_hold += delta
		if _stop_hold >= STOP_HOLD_SEC:
			_stop_hold = 0.0
			if _phase == TaxiPhase.TO_PICKUP:
				_board_passenger()
			else:
				_finish_trip()
	else:
		_stop_hold = 0.0


func _board_passenger() -> void:
	_phase = TaxiPhase.TO_DROPOFF
	_passenger.visible = false
	_trip_seconds = 0.0
	_speeding_sec = 0.0
	_set_target(String(_trip["to"]), Color(0.18, 0.88, 0.45))
	_trip_target_sec = TaxiTrips.target_seconds(_remaining_distance())
	emit_signal("passenger_spoke", String(_trip["passenger"]), String(_trip["pickup_en"]), String(_trip["pickup_ne"]))


func _finish_trip() -> void:
	_phase = TaxiPhase.IDLE
	_clear_target()
	_place_passenger()
	var result := TaxiTrips.rate(_trip, _comfort, _trip_seconds, _trip_target_sec)
	SaveManager.record_taxi_trip(String(_trip["id"]), result)
	OnlineManager.submit_taxi_score()
	emit_signal("mission_updated", "Trip complete", "%s · ₹%d" % [String(_trip["title"]), int(result["total"])], 0.0)
	if _comfort >= ROUGH_RIDE_PCT:
		emit_signal("passenger_spoke", String(_trip["passenger"]), String(_trip["dropoff_en"]), String(_trip["dropoff_ne"]))
	else:
		emit_signal("passenger_spoke", String(_trip["passenger"]), "That was a bumpy ride. Go gently next time!", "गाडी धेरै हल्लियो। अर्को पटक बिस्तारै चलाउनुहोस् है!")
	emit_signal("trip_finished", _trip_index, result)


func _on_bumped(speed_change_ms: float) -> void:
	if _phase == TaxiPhase.TO_DROPOFF and _bump_cooldown <= 0.0:
		_bump_cooldown = 1.0
		_lose_comfort(clampf(speed_change_ms * 3.0, 6.0, 25.0), "Ouch! Bump")


func _lose_comfort(amount: float, reason: String) -> void:
	_comfort = maxf(0.0, _comfort - amount)
	emit_signal("comfort_changed", _comfort, reason)


func _set_target(stop_id: String, color: Color) -> void:
	_target_pos = TaxiTrips.stop_pos(stop_id)
	_target_name = TaxiTrips.stop_name(stop_id)
	_set_beacon(_target_pos, color)
	_plan_route()


func _clear_target() -> void:
	_beacon.visible = false
	_ring.visible = false
	_arrows.visible = false
	_route = PackedVector3Array()
	emit_signal("route_changed", PackedVector2Array(), Vector2.ZERO, false)


func _plan_route() -> void:
	_route = RoutePlanner.find_route(_vehicle.global_position, _target_pos)["points"]
	_route_i = 0
	var poly := PackedVector2Array()
	for p in _route:
		poly.append(Vector2(p.x, p.z))
	emit_signal("route_changed", poly, Vector2(_target_pos.x, _target_pos.z), true)
	_update_arrows()


## Follow progress along the route and plan a new one after leaving it.
func _update_route_progress() -> void:
	var here := Vector2(_vehicle.global_position.x, _vehicle.global_position.z)
	var best := 1e18
	for i in range(_route_i, mini(_route_i + 12, _route.size())):
		var d := here.distance_to(Vector2(_route[i].x, _route[i].z))
		if d < best:
			best = d
			_route_i = i
	if best > OFF_ROUTE_M:
		_plan_route()
	else:
		_update_arrows()


func _remaining_distance() -> float:
	return RoutePlanner.path_length(_route.slice(_route_i)) if _route.size() > 1 else 0.0


func _build_arrows() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A flat chevron pointing along -Z
	for tri in [[Vector3(0, 0, -1.1), Vector3(1.0, 0, 0.5), Vector3(0, 0, -0.2)], [Vector3(0, 0, -1.1), Vector3(0, 0, -0.2), Vector3(-1.0, 0, 0.5)]]:
		for v in tri:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 1.0, 0.55, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = ARROW_COUNT
	_arrows = MultiMeshInstance3D.new()
	_arrows.name = "RouteArrows"
	_arrows.multimesh = mm
	_arrows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrows.visible = false
	add_child(_arrows)


func _update_arrows() -> void:
	var shown := 0
	var next_at := ARROW_SPACING_M
	var walked := 0.0
	for i in range(_route_i, _route.size() - 1):
		var a := _route[i]
		var b := _route[i + 1]
		var seg := a.distance_to(b)
		while shown < ARROW_COUNT and seg > 0.1 and next_at <= walked + seg:
			var pos := a.lerp(b, (next_at - walked) / seg) + Vector3(0.0, RoadBuilder.ROAD_DECK_OFFSET_M + 0.12, 0.0)
			_arrows.multimesh.set_instance_transform(shown, Transform3D(Basis.looking_at(b - a, Vector3.UP), pos))
			shown += 1
			next_at += ARROW_SPACING_M
		walked += seg
		if shown >= ARROW_COUNT:
			break
	_arrows.multimesh.visible_instance_count = shown
	_arrows.visible = shown > 0


func _build_passenger() -> void:
	_passenger = Node3D.new()
	_passenger.name = "Passenger"
	for part in [[Vector3(0.46, 0.75, 0.30), 1.10, Color(0.80, 0.24, 0.22)], [Vector3(0.40, 0.75, 0.26), 0.38, Color(0.18, 0.22, 0.32)], [Vector3(0.27, 0.29, 0.27), 1.65, Color(0.82, 0.62, 0.48)]]:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		mesh.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position.y = part[1]
		_passenger.add_child(mi)
	_passenger.visible = false
	add_child(_passenger)


## Stand the passenger at the roadside next to the current stop.
func _place_passenger() -> void:
	var road := WorldDatabase.get_nearest_road_point(_target_pos, true)
	var side := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(float(road["yaw_deg"])))
	var pos := _target_pos + side * 3.6
	pos.y = maxf(WorldDatabase.get_ground_height(pos.x, pos.z), _target_pos.y) + 0.2
	_passenger.global_position = pos
	_passenger.visible = true


## Route guidance for the hill climb challenge.
func _update_route(title: String, detail: String) -> float:
	var res := RoutePlanner.find_route(_vehicle.global_position, _target_pos)
	var poly := PackedVector2Array()
	for p in res["points"]:
		poly.append(Vector2(p.x, p.z))
	emit_signal("route_changed", poly, Vector2(_target_pos.x, _target_pos.z), true)
	emit_signal("mission_updated", title, detail, float(res["distance_m"]))
	return float(res["distance_m"])


func _set_beacon(pos: Vector3, color: Color) -> void:
	_beacon_mat.albedo_color = Color(color.r, color.g, color.b, 0.65)
	_beacon_mat.emission = color
	_beacon.global_position = pos + Vector3(0.0, 9.0, 0.0)
	_ring.global_position = pos + Vector3(0.0, 0.6, 0.0)
	_beacon.visible = true
	_ring.visible = true
