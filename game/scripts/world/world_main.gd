extends Node3D
## Main 3D World Controller for DARJEELING 3D.
## Coordinates streaming Darjeeling terrain, roads, buildings (with verandas/balconies/RoofPhysics),
## landmarks, traffic (cars & motorcycles with riders), wildlife (dog breeds, cats, deer, foxes, wild boars),
## 4 playable exploration characters (Human, Dog, Cat, Eagle), and responsive Phone/Tablet/PC HUD.

const TAXI_SCENE := preload("res://scenes/vehicles/taxi_wagon.tscn")

var streamer: WorldStreamer
var env_ctrl: EnvironmentController
var traffic: TrafficManager
var life_mgr: WorldLifeManager
var place_labels: PlaceLabelsOverlay
var interiors: InteriorManager
var avatar_mgr: AvatarManager
var camera_rig: CameraRig
var hud: GameHUD
var vehicle: VehicleBase

var _loc_timer: float = 0.0
var _spawn_pos: Vector3 = Vector3.ZERO
var _spawn_yaw: float = 0.0
var _mats: MaterialLibrary
var _roof_showcase: Dictionary = {}
var _roof_wetness: float = 0.0
var _roof_snow: float = 0.0
var _outside := Node3D.new()  # Where the player is in town while they are in a room
var _labels_were_on: bool = true


func _ready() -> void:
	GameConfig.apply_ui_scale(false)
	if not WorldDatabase.is_loaded:
		WorldDatabase.load_database()

	var mats := MaterialLibrary.new()
	_mats = mats

	streamer = WorldStreamer.new()
	streamer.name = "WorldStreamer"
	streamer.mats = mats
	add_child(streamer)

	place_labels = PlaceLabelsOverlay.new()
	place_labels.name = "PlaceLabelsOverlay"
	add_child(place_labels)

	env_ctrl = EnvironmentController.new()
	env_ctrl.name = "EnvironmentController"
	add_child(env_ctrl)

	traffic = TrafficManager.new()
	traffic.name = "TrafficManager"
	add_child(traffic)

	life_mgr = WorldLifeManager.new()
	life_mgr.name = "WorldLifeManager"
	add_child(life_mgr)

	avatar_mgr = AvatarManager.new()
	avatar_mgr.name = "AvatarManager"
	add_child(avatar_mgr)

	interiors = InteriorManager.new()
	interiors.name = "InteriorManager"
	add_child(interiors)

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)

	hud = GameHUD.new()
	hud.name = "HUD"
	add_child(hud)

	# Determine spawn pose
	if GameConfig.resume_from_save and SaveManager.has_saved_drive():
		var sp: Array = SaveManager.data.get("player_pos", [0.0, 2.0, 0.0])
		_spawn_pos = Vector3(float(sp[0]), float(sp[1]) + 0.6, float(sp[2]))
		_spawn_yaw = float(SaveManager.data.get("player_yaw_deg", 0.0))
	else:
		var sinfo := WorldDatabase.get_spawn_info()
		var sp: Array = sinfo.get("pos", [0.0, 2.0, 0.0])
		_spawn_pos = Vector3(float(sp[0]), float(sp[1]) + 0.7, float(sp[2]))
		_spawn_yaw = float(sinfo.get("yaw_deg", 0.0))

	streamer.force_load_around(_spawn_pos, 1)

	vehicle = TAXI_SCENE.instantiate() as VehicleBase
	vehicle.name = "PlayerVehicle"
	add_child(vehicle)
	var road_hit := WorldDatabase.get_nearest_road_point(_spawn_pos, true)
	if bool(road_hit.get("found", false)) and float(road_hit["dist"]) < 40.0 and not GameConfig.resume_from_save:
		var rp: Vector3 = road_hit["pos"]
		vehicle.current_road_name = String(road_hit["road_name"])
		vehicle.reset_to_pose(rp + Vector3(0.0, 1.35, 0.0), float(road_hit["yaw_deg"]))
	else:
		vehicle.reset_to_pose(_spawn_pos, _spawn_yaw)

	add_child(_outside)
	avatar_mgr.setup(vehicle)
	interiors.setup(avatar_mgr.avatar)

	var start_char := int(SaveManager.data.get("start_avatar", AvatarManager.AvatarType.MAN))
	if start_char != AvatarManager.AvatarType.CAR:
		avatar_mgr.switch_to(start_char)

	var active_node := avatar_mgr.get_active_node()
	streamer.set_target(active_node)
	env_ctrl.setup(active_node, mats)
	traffic.setup(active_node)
	life_mgr.setup(active_node)

	camera_rig.setup(active_node, CameraRig.Mode.CHASE)
	hud.setup(vehicle, avatar_mgr.avatar, camera_rig)
	hud.set_active_mode(avatar_mgr.current_type == AvatarManager.AvatarType.CAR, avatar_mgr.current_type == AvatarManager.AvatarType.EAGLE)
	hud.set_camera_label(camera_rig.get_mode_label())
	hud.set_atmosphere_labels(GameConfig.get_time_label(), GameConfig.get_weather_label())
	hud.set_labels_active(GameConfig.place_labels_visible)
	GraphicsManager.apply_preset(GameConfig.graphics_preset, env_ctrl.sun, camera_rig.camera, env_ctrl._env)
	hud.set_graphics_refs(env_ctrl.sun, camera_rig.camera, env_ctrl._env)

	# Signals
	camera_rig.mode_changed.connect(func(m: int, lbl: String):
		hud.set_camera_label(lbl)
		place_labels.set_bird_eye_scale(m == CameraRig.Mode.BIRD_EYE)
	)
	env_ctrl.atmosphere_changed.connect(func(tl: String, wl: String): hud.set_atmosphere_labels(tl, wl))
	hud.camera_pressed.connect(_cycle_camera)
	hud.labels_pressed.connect(_toggle_labels)
	hud.time_pressed.connect(func(): env_ctrl.cycle_time())
	hud.weather_pressed.connect(func(): env_ctrl.cycle_weather())
	hud.main_menu_pressed.connect(func():
		_save_viewpoint()
		get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
	)
	hud.avatar_selected.connect(func(kind: int):
		interiors.leave(true)
		avatar_mgr.switch_to(kind)
	)
	hud.enter_vehicle_pressed.connect(_toggle_enter_vehicle)
	hud.location_selected.connect(_on_location_selected)
	hud.roof_lab_pressed.connect(_visit_roof_lab)

	avatar_mgr.avatar_changed.connect(func(kind: int, lbl: String, _skill: String, node: Node3D):
		camera_rig.set_target(node)
		streamer.set_target(node)
		env_ctrl.set_target(node)
		traffic.set_target(node)
		life_mgr.set_target(node)
		var is_car := kind == AvatarManager.AvatarType.CAR
		var is_eagle := kind == AvatarManager.AvatarType.EAGLE
		hud.set_active_mode(is_car, is_eagle, "Exit" if is_car else "Enter Car")
		hud.show_toast("Exploring as %s" % lbl)
	)

	interiors.prompt_changed.connect(func(msg: String):
		if msg.is_empty():
			hud.set_door_prompt("")
		else:
			hud.set_door_prompt(msg, interiors.press_action)
	)
	interiors.entered.connect(func(place: Dictionary):
		_outside.global_position = InteriorManager.outside_of(place)
		_labels_were_on = place_labels.visible
		place_labels.set_labels_visible(false)
		_set_indoors(true)
		hud.show_toast("Inside %s" % String(place.get("name", "Building")))
	)
	interiors.left.connect(func(_place: Dictionary):
		place_labels.set_labels_visible(_labels_were_on)
		hud.hide_choice()
		_set_indoors(false)
	)
	interiors.choice_requested.connect(hud.show_choice)
	hud.choice_made.connect(interiors.choose)
	interiors.said.connect(hud.show_toast)
	interiors.slept.connect(func(time_name: String):
		GameConfig.time_preset = GameConfig.TimePreset[time_name]
		GameConfig.weather_preset = GameConfig.WeatherPreset.CLEAR
		env_ctrl.apply_atmosphere()
		_save_viewpoint()
	)

	# Architectural Roof Showcase Building
	var sc_xz := Vector2(_spawn_pos.x + 14.0, _spawn_pos.z + 10.0)
	var sc_y := WorldDatabase.get_surface_height(sc_xz.x, sc_xz.y)
	_roof_showcase = RoofPhysics.create_showcase_building(
		Vector3(sc_xz.x, sc_y, sc_xz.y),
		10.0, 7.5, 4.2, 26.0,
		RoofPhysics.RoofType.DOUBLE_PITCHED,
		RoofPhysics.RoofMatType.CORRUGATED_METAL,
		mats.roof_weather_shader,
		mats.roof_albedo_tex,
		mats.roof_normal_tex
	)
	add_child(_roof_showcase["root"])

	if SaveManager.data.get("open_map_on_start", false):
		SaveManager.data["open_map_on_start"] = false
		hud.open_map()
	if SaveManager.data.has("start_place"):
		var sp_place: Variant = SaveManager.data["start_place"]
		SaveManager.data.erase("start_place")
		if sp_place is Dictionary:
			_on_location_selected(sp_place)


## The place in town that counts as where the player is, also while they are in a room high above it.
func _town_node() -> Node3D:
	return _outside if interiors.is_inside() else avatar_mgr.get_active_node()


func _set_indoors(on: bool) -> void:
	env_ctrl.indoors = on
	env_ctrl.apply_atmosphere()
	camera_rig.indoors = on
	camera_rig.set_mode(CameraRig.Mode.CHASE)
	camera_rig.set_target(avatar_mgr.avatar, true)
	for part in [streamer, env_ctrl, life_mgr, traffic]:
		part.set_target(_town_node())


func _cycle_camera() -> void:
	if interiors.is_inside():  # There is no room for the far views
		camera_rig.set_mode(CameraRig.Mode.COCKPIT if camera_rig.current_mode == CameraRig.Mode.CHASE else CameraRig.Mode.CHASE)
	else:
		camera_rig.cycle_mode()


func _process(delta: float) -> void:
	var active := _town_node()
	if active == null:
		return

	var is_rain := GameConfig.weather_preset == GameConfig.WeatherPreset.RAIN
	var rain_int := 1.0 if is_rain else 0.0
	var wind_str := clampf(GameConfig.wind_kmh / 28.0, 0.1, 1.8)
	_roof_wetness = move_toward(_roof_wetness, 0.95 if is_rain else 0.0, delta * (0.35 if is_rain else 0.08))
	var elev_now := 2042.0 + active.global_position.y
	var target_snow := 0.85 if (elev_now >= 2220.0 and not is_rain) else 0.0
	_roof_snow = move_toward(_roof_snow, target_snow, delta * 0.12)

	if _mats != null:
		_mats.set_roof_weather(rain_int, _roof_wetness, _roof_snow, wind_str)
	if not _roof_showcase.is_empty():
		var rmat: Variant = _roof_showcase.get("roof_mat")
		if rmat is ShaderMaterial:
			var sm := rmat as ShaderMaterial
			sm.set_shader_parameter("rain_intensity", rain_int)
			sm.set_shader_parameter("wetness", _roof_wetness)
			sm.set_shader_parameter("snow_amount", _roof_snow)
			sm.set_shader_parameter("wind_strength", wind_str)
		for dp in _roof_showcase.get("runoff_particles", []):
			(dp as CPUParticles3D).emitting = is_rain or _roof_wetness > 0.25

	_loc_timer += delta
	if _loc_timer >= 0.35:
		_loc_timer = 0.0
		var p := active.global_position
		var rhit := WorldDatabase.get_nearest_road_point(p, false)
		var rname := String(rhit.get("road_name", "Darjeeling Ridge")) if bool(rhit.get("found", false)) else "Darjeeling Ridge"
		hud.set_location_info(rname, elev_now, GameConfig.get_temperature_c(elev_now))
		hud.update_map_pos(p, active.rotation.y)

		if avatar_mgr.current_type == AvatarManager.AvatarType.MAN and not interiors.is_inside():
			var near_v := traffic.find_nearest_vehicle(p, 6.2)
			if not near_v.is_empty():
				hud.set_nearby_vehicle_prompt("Ride Bike" if String(near_v["kind"]) == "motorcycle" else "Enter Car")
			elif vehicle.global_position.distance_to(p) < 6.2:
				hud.set_nearby_vehicle_prompt("Ride Bike" if vehicle.vehicle_class == "motorcycle" else "Enter Car")
			else:
				hud.set_nearby_vehicle_prompt("")


func _toggle_enter_vehicle() -> void:
	if interiors.is_inside():
		hud.show_toast("Go outside first")
		return
	if avatar_mgr.current_type == AvatarManager.AvatarType.CAR:
		avatar_mgr.switch_to(AvatarManager.AvatarType.MAN)
		return
	var active := avatar_mgr.get_active_node()
	if active == null:
		return
	var near_v := traffic.find_nearest_vehicle(active.global_position, 6.5)
	if not near_v.is_empty():
		var claimed := traffic.claim_vehicle(near_v["node"])
		if not claimed.is_empty():
			var kind := String(claimed["kind"])
			vehicle.apply_vehicle_spec("motorcycle" if kind == "motorcycle" else ("jeep" if kind == "jeep" else "taxi"))
			vehicle.set_look(kind, claimed["color"])
			vehicle.place_at(claimed["transform"])
			avatar_mgr.switch_to(AvatarManager.AvatarType.CAR)
			hud.show_toast("Riding Motorcycle" if kind == "motorcycle" else "Driving %s" % kind.capitalize())
			return
	if vehicle.global_position.distance_to(active.global_position) < 8.0:
		avatar_mgr.switch_to(AvatarManager.AvatarType.CAR)
	else:
		# Bring taxi/vehicle near road if far away
		avatar_mgr.switch_to(AvatarManager.AvatarType.CAR)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_switch"):
		_cycle_camera()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		if avatar_mgr.current_type == AvatarManager.AvatarType.MAN:
			interiors.press_action()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F:
		_toggle_enter_vehicle()


func _toggle_labels() -> void:
	GameConfig.place_labels_visible = not GameConfig.place_labels_visible
	place_labels.set_labels_visible(GameConfig.place_labels_visible)
	hud.set_labels_active(GameConfig.place_labels_visible)


func _on_location_selected(place: Dictionary) -> void:
	interiors.leave(true)
	var wp: Array = place.get("world_pos", [0.0, 2.0, 0.0])
	var target_pos := Vector3(float(wp[0]), float(wp[1]) + 1.2, float(wp[2]))
	streamer.force_load_around(target_pos, 1)
	var surf_y := WorldDatabase.get_surface_height(target_pos.x, target_pos.z)
	var active := avatar_mgr.get_active_node()
	if avatar_mgr.current_type == AvatarManager.AvatarType.CAR:
		vehicle.reset_to_pose(Vector3(target_pos.x, surf_y + 1.2, target_pos.z), 0.0)
	elif active != null:
		active.global_position = Vector3(target_pos.x, surf_y + (22.0 if avatar_mgr.current_type == AvatarManager.AvatarType.EAGLE else 0.7), target_pos.z)
	hud.show_poi_info(place)
	hud.show_toast("Arrived at %s" % String(place.get("name", "Location")))


func _visit_roof_lab() -> void:
	if _roof_showcase.is_empty():
		return
	interiors.leave(true)
	var rnode: Node3D = _roof_showcase["root"]
	var view_pos := rnode.global_position + Vector3(0.0, 2.5, 13.0)
	streamer.force_load_around(view_pos, 1)
	if avatar_mgr.current_type == AvatarManager.AvatarType.CAR:
		avatar_mgr.switch_to(AvatarManager.AvatarType.MAN)
	avatar_mgr.avatar.global_position = view_pos
	var is_rain := GameConfig.weather_preset == GameConfig.WeatherPreset.RAIN
	var runoff := RoofPhysics.compute_runoff_state(
		float(_roof_showcase["area_m2"]),
		float(_roof_showcase["pitch_deg"]),
		int(_roof_showcase["mat_type"]),
		48.0 if is_rain else 0.0,
		4.5,
		_roof_snow * 0.25
	)
	hud.show_poi_info({
		"id": "poi_roof_lab",
		"name": "Architectural Roof Lab",
		"category": "%s · %.0f° Pitch" % [String(runoff["material_label"]), float(_roof_showcase["pitch_deg"])],
		"elevation_m": int(round(2042.0 + rnode.global_position.y)),
		"coords": "26° Sloped Corrugated Metal + Gutters + Downpipes",
		"architecture": "Thickness %.0f mm · Visual Dead Load %.2f kN/m²" % [float(runoff["thickness_m"]) * 1000.0, float(runoff["total_load_kn_m2"])],
		"description": "Runoff: %.2f L/s (%.2f m/s) · Gutter fill: %.0f%%" % [float(runoff["discharge_ls"]), float(runoff["flow_vel_ms"]), float(runoff["gutter_fill"]) * 100.0],
		"world_pos": [view_pos.x, view_pos.y, view_pos.z],
	})


func _save_viewpoint() -> void:
	var active := _town_node()
	if active == null:
		return
	SaveManager.save_drive_state(active.global_position, rad_to_deg(active.rotation.y), "Darjeeling Ridge", camera_rig.current_mode)
