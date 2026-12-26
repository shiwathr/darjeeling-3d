extends Node3D
## Main playable 3D world controller for DARJEELING 3D.

const TAXI_SCENE := preload("res://scenes/vehicles/taxi_wagon.tscn")

var streamer: WorldStreamer
var env_ctrl: EnvironmentController
var traffic: TrafficManager
var missions: MissionManager
var camera_rig: CameraRig
var hud: GameHUD
var vehicle: VehicleBase

var _paused: bool = false
var _loc_timer: float = 0.0
var _spawn_pos: Vector3 = Vector3.ZERO
var _spawn_yaw: float = 0.0


func _ready() -> void:
	if not WorldDatabase.is_loaded:
		WorldDatabase.load_database()

	var mats := MaterialLibrary.new()

	streamer = WorldStreamer.new()
	streamer.name = "WorldStreamer"
	streamer.mats = mats
	add_child(streamer)

	env_ctrl = EnvironmentController.new()
	env_ctrl.name = "EnvironmentController"
	add_child(env_ctrl)

	traffic = TrafficManager.new()
	traffic.name = "TrafficManager"
	add_child(traffic)

	missions = MissionManager.new()
	missions.name = "MissionManager"
	add_child(missions)

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)

	hud = GameHUD.new()
	hud.name = "HUD"
	add_child(hud)

	# Determine spawn pose (saved drive or snapped Hill Cart Road near Railway Station)
	if GameConfig.resume_from_save and SaveManager.has_saved_drive():
		var sp: Array = SaveManager.data.get("player_pos", [0.0, 2.0, 0.0])
		_spawn_pos = Vector3(float(sp[0]), float(sp[1]) + 0.6, float(sp[2]))
		_spawn_yaw = float(SaveManager.data.get("player_yaw_deg", 0.0))
	else:
		var sinfo := WorldDatabase.get_spawn_info()
		var sp: Array = sinfo.get("pos", [0.0, 2.0, 0.0])
		_spawn_pos = Vector3(float(sp[0]), float(sp[1]) + 0.7, float(sp[2]))
		_spawn_yaw = float(sinfo.get("yaw_deg", 0.0))

	# Load immediate surrounding terrain/roads synchronously before vehicle physics ticks
	streamer.force_load_around(_spawn_pos, 1)

	vehicle = TAXI_SCENE.instantiate() as VehicleBase
	vehicle.name = "PlayerTaxi"
	add_child(vehicle)
	vehicle.reset_to_pose(_spawn_pos, _spawn_yaw)
	# Ensure vehicle sits cleanly above the road deck
	var road_hit := WorldDatabase.get_nearest_road_point(_spawn_pos, true)
	if bool(road_hit.get("found", false)) and float(road_hit["dist"]) < 40.0:
		var rp: Vector3 = road_hit["pos"]
		vehicle.current_road_name = String(road_hit["road_name"])
		if not GameConfig.resume_from_save:
			vehicle.reset_to_pose(rp + Vector3(0.0, 1.35, 0.0), float(road_hit["yaw_deg"]))

	streamer.set_target(vehicle)
	env_ctrl.setup(vehicle, mats)
	traffic.setup(vehicle)
	var init_cam := int(SaveManager.data.get("camera_mode", CameraRig.Mode.CHASE)) if GameConfig.resume_from_save else CameraRig.Mode.CHASE
	camera_rig.setup(vehicle, init_cam)
	hud.setup(vehicle)
	hud.set_camera_label(camera_rig.get_mode_label())
	hud.set_atmosphere_labels(GameConfig.get_time_label(), GameConfig.get_weather_label())

	GraphicsManager.apply_preset(GameConfig.graphics_preset, env_ctrl.sun, camera_rig.camera)

	# Wire signals
	camera_rig.mode_changed.connect(func(_m: int, lbl: String): hud.set_camera_label(lbl))
	env_ctrl.atmosphere_changed.connect(func(tl: String, wl: String): hud.set_atmosphere_labels(tl, wl))
	missions.mission_updated.connect(func(t: String, d: String, dm: float): hud.set_mission_info(t, d, dm))
	missions.route_changed.connect(func(pts: PackedVector2Array, dest: Vector2, act: bool): hud.minimap.set_route(pts, dest, act))
	missions.mission_completed.connect(func(msg: String): hud.show_toast(msg))

	hud.camera_pressed.connect(func(): camera_rig.cycle_mode())
	hud.headlights_pressed.connect(func():
		vehicle.toggle_headlights()
		hud.show_toast("Headlights ON" if vehicle.headlights_on else "Headlights OFF")
	)
	hud.ind_left_pressed.connect(func(): vehicle.toggle_indicator_left())
	hud.ind_right_pressed.connect(func(): vehicle.toggle_indicator_right())
	hud.reset_pressed.connect(_reset_to_nearest_road)
	hud.time_pressed.connect(func(): env_ctrl.cycle_time())
	hud.weather_pressed.connect(func(): env_ctrl.cycle_weather())
	hud.taxi_pressed.connect(func(): missions.start_taxi_mission())
	hud.resume_pressed.connect(_toggle_pause)
	hud.save_pressed.connect(func():
		SaveManager.save_drive_state(vehicle.global_position, rad_to_deg(vehicle.global_rotation.y) - 180.0, vehicle.current_road_name, camera_rig.current_mode)
		hud.show_toast("Drive saved!")
	)
	hud.main_menu_pressed.connect(func():
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
	)
	GameConfig.controller_changed.connect(func(connected: bool, pad_name: String):
		hud.set_controller_status(connected, pad_name)
		hud.show_toast("Controller connected: %s" % pad_name if connected else "Controller disconnected")
	)

	missions.setup(vehicle)
	hud.show_toast("Welcome to Darjeeling (%s)" % vehicle.current_road_name)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_toggle_pause()
	elif event.is_action_pressed("camera_switch"):
		camera_rig.cycle_mode()
	elif event.is_action_pressed("headlights"):
		vehicle.toggle_headlights()
		hud.show_toast("Headlights ON" if vehicle.headlights_on else "Headlights OFF")
	elif event.is_action_pressed("indicator_left"):
		vehicle.toggle_indicator_left()
	elif event.is_action_pressed("indicator_right"):
		vehicle.toggle_indicator_right()
	elif event.is_action_pressed("reset_vehicle"):
		_reset_to_nearest_road()
	elif event.is_action_pressed("cycle_time"):
		env_ctrl.cycle_time()
	elif event.is_action_pressed("cycle_weather"):
		env_ctrl.cycle_weather()
	elif event.is_action_pressed("taxi_mission"):
		missions.start_taxi_mission()


func _process(delta: float) -> void:
	if vehicle == null:
		return
	_loc_timer += delta
	if _loc_timer >= 0.45:
		_loc_timer = 0.0
		var nr := WorldDatabase.get_nearest_road_point(vehicle.global_position, true)
		if bool(nr.get("found", false)):
			vehicle.current_road_name = String(nr["road_name"])
		var elev := WorldDatabase.world_to_elevation_m(vehicle.global_position.y)
		var ll := WorldDatabase.world_to_wgs84_approx(vehicle.global_position)
		hud.set_location_info("%s · %s" % [vehicle.current_road_name, vehicle.current_surface_name], elev, ll)


func _reset_to_nearest_road() -> void:
	var nr := WorldDatabase.get_nearest_road_point(vehicle.global_position, true)
	if bool(nr.get("found", false)):
		var rp: Vector3 = nr["pos"]
		vehicle.reset_to_pose(rp + Vector3(0.0, 1.4, 0.0), float(nr["yaw_deg"]))
		hud.show_toast("Reset to %s" % String(nr["road_name"]))
	else:
		vehicle.reset_to_pose(_spawn_pos, _spawn_yaw)
		hud.show_toast("Reset to start")


func _toggle_pause() -> void:
	_paused = not _paused
	hud.set_paused(_paused)
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = _paused
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
