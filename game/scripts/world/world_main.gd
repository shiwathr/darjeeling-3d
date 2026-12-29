extends Node3D
## Main 3D Geographical & Cultural Exploration World Controller for DARJEELING 3D.
## Coordinates streaming terrain, roads, buildings, landmarks, weather/time lighting,
## 3D place labels, interior architecture, and First-Person / Third-Person / Free / Aerial exploration.

var streamer: WorldStreamer
var env_ctrl: EnvironmentController
var life_mgr: WorldLifeManager
var place_labels: PlaceLabelsOverlay
var interiors: InteriorManager
var explorer: ExplorerController
var camera_rig: CameraRig
var hud: GameHUD

var _cam_cycle_idx: int = 2  # 0=Free Camera, 1=First-Person, 2=Third-Person, 3=Aerial
var _loc_timer: float = 0.0
var _spawn_pos: Vector3 = Vector3.ZERO
var _spawn_yaw: float = 0.0
var _mats: MaterialLibrary
var _roof_showcase: Dictionary = {}
var _roof_wetness: float = 0.0
var _roof_snow: float = 0.0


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

	life_mgr = WorldLifeManager.new()
	life_mgr.name = "WorldLifeManager"
	add_child(life_mgr)

	explorer = ExplorerController.new()
	explorer.name = "Explorer"
	add_child(explorer)

	interiors = InteriorManager.new()
	interiors.name = "InteriorManager"
	add_child(interiors)
	interiors.setup(explorer)

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)

	hud = GameHUD.new()
	hud.name = "HUD"
	add_child(hud)

	# Determine initial exploration viewpoint
	if GameConfig.resume_from_save and SaveManager.has_saved_drive():
		var sp: Array = SaveManager.data.get("player_pos", [0.0, 2.0, 0.0])
		_spawn_pos = Vector3(float(sp[0]), float(sp[1]) + 0.5, float(sp[2]))
		_spawn_yaw = float(SaveManager.data.get("player_yaw_deg", 0.0))
	else:
		var sinfo := WorldDatabase.get_spawn_info()
		var sp: Array = sinfo.get("pos", [0.0, 2.0, 0.0])
		_spawn_pos = Vector3(float(sp[0]), float(sp[1]) + 0.5, float(sp[2]))
		_spawn_yaw = float(sinfo.get("yaw_deg", 0.0))

	streamer.force_load_around(_spawn_pos, 1)
	explorer.teleport_to(_spawn_pos, _spawn_yaw)

	streamer.set_target(explorer)
	env_ctrl.setup(explorer, mats)
	life_mgr.setup(explorer)

	camera_rig.setup(explorer, CameraRig.Mode.CHASE)
	hud.setup(explorer)
	_apply_explore_camera_mode(2)
	hud.set_atmosphere_labels(GameConfig.get_time_label(), GameConfig.get_weather_label())
	hud.set_labels_active(GameConfig.place_labels_visible)
	GraphicsManager.apply_preset(GameConfig.graphics_preset, env_ctrl.sun, camera_rig.camera, env_ctrl._env)
	hud.set_graphics_refs(env_ctrl.sun, camera_rig.camera, env_ctrl._env)

	# Signals
	env_ctrl.atmosphere_changed.connect(func(tl: String, wl: String): hud.set_atmosphere_labels(tl, wl))
	hud.camera_mode_requested.connect(func(_m: String): _cycle_explore_camera())
	hud.labels_pressed.connect(_toggle_labels)
	hud.time_pressed.connect(func(): env_ctrl.cycle_time())
	hud.weather_pressed.connect(func(): env_ctrl.cycle_weather())
	hud.main_menu_pressed.connect(func():
		_save_viewpoint()
		get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
	)
	hud.location_selected.connect(_on_location_selected)
	hud.roof_lab_pressed.connect(_visit_roof_lab)

	# Build Architectural Roof Physics Test Building (sloped corrugated metal, collision, gutters, downpipes, truss cutaway)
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

	interiors.prompt_changed.connect(func(msg: String):
		if msg.is_empty():
			hud.set_door_prompt("")
		else:
			hud.set_door_prompt(msg, func(): interiors.use())
	)
	interiors.entered.connect(func(place: Dictionary):
		camera_rig.indoors = true
		hud.show_toast("Exploring %s" % String(place.get("name", "Building")))
	)
	interiors.left.connect(func():
		camera_rig.indoors = false
	)

	if SaveManager.data.get("open_map_on_start", false):
		SaveManager.data["open_map_on_start"] = false
		hud.open_map()

	# If user selected a specific region from the landing page, show its info card
	if GameConfig.active_region_id != "" and GameConfig.active_region_id != "darjeeling":
		var reg := RegionsCatalog.get_region(GameConfig.active_region_id)
		_on_location_selected({
			"id": "reg_" + String(reg["id"]),
			"name": String(reg["name"]),
			"region": String(reg["id"]),
			"category": "Eastern Himalayan Region",
			"elevation_m": int(reg["elevation_m"]),
			"coords": String(reg["coords"]),
			"architecture": String(reg.get("bearing_note", "")),
			"description": String(reg["summary"]),
			"world_pos": [float(reg["world_xz"][0]), 40.0, float(reg["world_xz"][1])],
		})


func _process(delta: float) -> void:
	var is_rain := GameConfig.weather_preset == GameConfig.WeatherPreset.RAIN
	var rain_int := 1.0 if is_rain else 0.0
	var wind_str := clampf(GameConfig.wind_kmh / 28.0, 0.1, 1.8)
	_roof_wetness = move_toward(_roof_wetness, 0.95 if is_rain else 0.0, delta * (0.35 if is_rain else 0.08))
	var elev_now := 2042.0 + explorer.global_position.y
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
	if _loc_timer >= 0.4:
		_loc_timer = 0.0
		var p := explorer.global_position
		var road_hit := WorldDatabase.get_nearest_road_point(p, false)
		var road_name := String(road_hit.get("road_name", "Darjeeling Ridge")) if bool(road_hit.get("found", false)) else "Darjeeling Ridge"
		var elev_m := 2042.0 + p.y
		hud.set_location_info(road_name, elev_m, GameConfig.get_temperature_c(elev_m))
		hud.minimap.update_state(p, explorer.rotation.y)


func _visit_roof_lab() -> void:
	if _roof_showcase.is_empty():
		return
	var rnode: Node3D = _roof_showcase["root"]
	var view_pos := rnode.global_position + Vector3(0.0, 2.5, 13.0)
	streamer.force_load_around(view_pos, 1)
	explorer.teleport_to(view_pos, 0.0)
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
		"architecture": "Thickness %.0f mm · Visual Dead Load %.2f kN/m² (educational estimate)" % [float(runoff["thickness_m"]) * 1000.0, float(runoff["total_load_kn_m2"])],
		"description": "Runoff: %.2f L/s (%.2f m/s) · Gutter fill: %.0f%%%s" % [
			float(runoff["discharge_ls"]),
			float(runoff["flow_vel_ms"]),
			float(runoff["gutter_fill"]) * 100.0,
			" [OVERFLOW]" if bool(runoff["is_overflowing"]) else "",
		],
		"world_pos": [view_pos.x, view_pos.y, view_pos.z],
	})
	hud.show_toast("Inspecting Architectural Roof Showcase (toggle Weather to Rain for runoff)")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_switch"):
		_cycle_explore_camera()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		if not explorer.is_free_cam:
			interiors.use()


func _cycle_explore_camera() -> void:
	_cam_cycle_idx = (_cam_cycle_idx + 1) % 4
	_apply_explore_camera_mode(_cam_cycle_idx)


func _apply_explore_camera_mode(idx: int) -> void:
	_cam_cycle_idx = clampi(idx, 0, 3)
	match _cam_cycle_idx:
		0:
			explorer.set_free_camera(true)
			camera_rig.set_mode(CameraRig.Mode.COCKPIT)
			hud.set_camera_label("Free Camera")
			place_labels.set_bird_eye_scale(false)
		1:
			explorer.set_free_camera(false)
			camera_rig.set_mode(CameraRig.Mode.COCKPIT)
			hud.set_camera_label("First-Person")
			place_labels.set_bird_eye_scale(false)
		2:
			explorer.set_free_camera(false)
			camera_rig.set_mode(CameraRig.Mode.CHASE)
			hud.set_camera_label("Third-Person")
			place_labels.set_bird_eye_scale(false)
		3:
			explorer.set_free_camera(false)
			camera_rig.set_mode(CameraRig.Mode.BIRD_EYE)
			hud.set_camera_label("Aerial")
			place_labels.set_bird_eye_scale(true)


func _toggle_labels() -> void:
	GameConfig.place_labels_visible = not GameConfig.place_labels_visible
	place_labels.set_labels_visible(GameConfig.place_labels_visible)
	hud.set_labels_active(GameConfig.place_labels_visible)


func _on_location_selected(place: Dictionary) -> void:
	interiors.leave(true)
	var wp: Array = place.get("world_pos", [0.0, 2.0, 0.0])
	var target_pos := Vector3(float(wp[0]), float(wp[1]) + 1.2, float(wp[2]))
	var reg := String(place.get("region", "darjeeling"))
	if reg != "darjeeling":
		# Regional overview outside local Darjeeling Town DEM: orient Aerial/Free view toward that bearing
		_apply_explore_camera_mode(0)
		var vista := Vector3(0.0, 95.0, 0.0)
		var yaw := rad_to_deg(atan2(target_pos.x, target_pos.z))
		streamer.force_load_around(vista, 1)
		explorer.teleport_to(vista, yaw)
		hud.show_toast("Viewing %s bearing (%s)" % [String(place.get("name", "")), String(place.get("coords", ""))])
	else:
		streamer.force_load_around(target_pos, 1)
		var surf_y := WorldDatabase.get_surface_height(target_pos.x, target_pos.z)
		explorer.teleport_to(Vector3(target_pos.x, surf_y + (12.0 if explorer.is_free_cam else 0.6), target_pos.z), 0.0)
		hud.show_toast("Arrived at %s" % String(place.get("name", "Location")))
	hud.show_poi_info(place)


func _save_viewpoint() -> void:
	if explorer == null:
		return
	var p := explorer.global_position
	SaveManager.save_drive_state(p, rad_to_deg(explorer.rotation.y), "Darjeeling Ridge", camera_rig.current_mode)
