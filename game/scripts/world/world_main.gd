extends Node3D
## Main playable 3D world & digital twin controller for DARJEELING 3D.
## Coordinates streaming terrain/roads/buildings/landmarks, living crowds & wildlife,
## Car/Man/Dog/Cat/Eagle avatars with skills, Bird's-Eye view, 3D Place Names, and Building Editor.

const TAXI_SCENE := preload("res://scenes/vehicles/taxi_wagon.tscn")

var streamer: WorldStreamer
var env_ctrl: EnvironmentController
var traffic: TrafficManager
var life_mgr: WorldLifeManager
var place_labels: PlaceLabelsOverlay
var editor: WorldEditor
var avatar_mgr: AvatarManager
var missions: MissionManager
var chest_hunt: ChestHuntManager
var zombies: ZombieManager
var camera_rig: CameraRig
var hud: GameHUD
var parked: ParkedCars
var police: PoliceManager
var story: StoryManager
var interiors: InteriorManager
var vehicle: VehicleBase

var _paused: bool = false
var _loc_timer: float = 0.0
var _spawn_pos: Vector3 = Vector3.ZERO
var _spawn_yaw: float = 0.0


func _ready() -> void:
	GameConfig.apply_ui_scale(false)
	if not WorldDatabase.is_loaded:
		WorldDatabase.load_database()

	var mats := MaterialLibrary.new()

	streamer = WorldStreamer.new()
	streamer.name = "WorldStreamer"
	streamer.mats = mats
	add_child(streamer)

	place_labels = PlaceLabelsOverlay.new()
	place_labels.name = "PlaceLabelsOverlay"
	add_child(place_labels)

	editor = WorldEditor.new()
	editor.name = "WorldEditor"
	editor.mats = mats
	add_child(editor)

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

	missions = MissionManager.new()
	missions.name = "MissionManager"
	add_child(missions)

	chest_hunt = ChestHuntManager.new()
	chest_hunt.name = "ChestHuntManager"
	add_child(chest_hunt)

	zombies = ZombieManager.new()
	zombies.name = "ZombieManager"
	add_child(zombies)

	if _is_story():
		parked = ParkedCars.new()
		parked.name = "ParkedCars"
		add_child(parked)
		police = PoliceManager.new()
		police.name = "PoliceManager"
		add_child(police)
		story = StoryManager.new()
		story.name = "StoryManager"
		add_child(story)
		# Story mode is played alone: no shared chests, no position updates
		chest_hunt.process_mode = Node.PROCESS_MODE_DISABLED
		chest_hunt.visible = false

	interiors = InteriorManager.new()
	interiors.name = "InteriorManager"
	add_child(interiors)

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

	streamer.force_load_around(_spawn_pos, 1)

	vehicle = TAXI_SCENE.instantiate() as VehicleBase
	vehicle.name = "PlayerTaxi"
	add_child(vehicle)
	vehicle.reset_to_pose(_spawn_pos, _spawn_yaw)
	var road_hit := WorldDatabase.get_nearest_road_point(_spawn_pos, true)
	if bool(road_hit.get("found", false)) and float(road_hit["dist"]) < 40.0:
		var rp: Vector3 = road_hit["pos"]
		vehicle.current_road_name = String(road_hit["road_name"])
		if not GameConfig.resume_from_save:
			vehicle.reset_to_pose(rp + Vector3(0.0, 1.35, 0.0), float(road_hit["yaw_deg"]))

	avatar_mgr.setup(vehicle)
	interiors.setup(avatar_mgr.avatar)
	editor.setup(camera_rig.camera, mats)
	streamer.set_target(vehicle)
	env_ctrl.setup(vehicle, mats)
	traffic.setup(vehicle)
	life_mgr.setup(vehicle)
	chest_hunt.setup(vehicle, avatar_mgr.get_label())

	var init_cam := int(SaveManager.data.get("camera_mode", CameraRig.Mode.CHASE)) if GameConfig.resume_from_save else CameraRig.Mode.CHASE
	camera_rig.setup(vehicle, init_cam)
	hud.setup(vehicle, avatar_mgr.avatar, editor)
	hud.set_camera_label(camera_rig.get_mode_label())
	hud.set_atmosphere_labels(GameConfig.get_time_label(), GameConfig.get_weather_label())
	hud.update_editor_selection(editor.get_selected_record(), editor.get_building_count())
	hud.update_chests_panel()
	GraphicsManager.apply_preset(GameConfig.graphics_preset, env_ctrl.sun, camera_rig.camera, env_ctrl._env)
	if hud.has_method("set_graphics_refs"):
		hud.set_graphics_refs(env_ctrl.sun, camera_rig.camera, env_ctrl._env)

	# Signals
	camera_rig.mode_changed.connect(func(m: int, lbl: String):
		hud.set_camera_label(lbl)
		place_labels.set_bird_eye_scale(m == CameraRig.Mode.BIRD_EYE)
	)
	env_ctrl.atmosphere_changed.connect(func(tl: String, wl: String): hud.set_atmosphere_labels(tl, wl))
	missions.mission_updated.connect(func(t: String, d: String, dm: float): hud.set_mission_info(t, d, dm))
	missions.route_changed.connect(func(pts: PackedVector2Array, dest: Vector2, act: bool): hud.minimap.set_route(pts, dest, act))
	missions.mission_completed.connect(func(msg: String): hud.show_toast(msg))
	missions.taxi_place_requested.connect(_place_taxi)
	missions.passenger_spoke.connect(func(who: String, en: String, ne: String): hud.show_dialogue(who, en, ne))
	missions.comfort_changed.connect(func(_pct: float, reason: String):
		if reason != "":
			hud.show_toast(reason)
	)
	missions.trip_finished.connect(func(index: int, result: Dictionary): hud.show_trip_result(index, result))
	hud.next_trip_pressed.connect(func(): missions.start_next_trip())
	hud.restart_trip_pressed.connect(_restart_trip)
	_connect_interiors()
	if _is_story():
		_connect_story()

	chest_hunt.chest_found.connect(func(cname: String, pts: int):
		hud.show_toast("Found %s! +%d points" % [cname, pts])
		hud.update_chests_panel()
	)
	OnlineManager.auth_changed.connect(func(s_in: bool, nm: String, is_own: bool):
		hud.update_chests_panel()
		if s_in:
			hud.show_toast("Signed in: %s%s" % [nm, " (owner)" if is_own else ""])
		else:
			hud.show_toast("Signed out")
	)
	OnlineManager.world_synced.connect(func(): hud.update_chests_panel())
	OnlineManager.error_reported.connect(func(msg: String): hud.show_toast(msg.left(90)))

	avatar_mgr.avatar_changed.connect(func(kind: int, lbl: String, skill_lbl: String, active_node: Node3D):
		camera_rig.set_target(active_node)
		streamer.set_target(active_node)
		env_ctrl.set_target(active_node)
		life_mgr.set_target(active_node)
		chest_hunt.set_active_player(active_node, lbl)
		zombies.set_player_node(active_node)
		traffic.set_target(active_node)
		if _is_story():
			parked.set_target(active_node)
			police.set_target(active_node)
			hud.set_active_avatar(kind, lbl, skill_lbl, active_node)
			hud.set_story_layout()
			return
		if kind != AvatarManager.AvatarType.CAR:
			missions.cancel_trip()
			hud.set_taxi_layout(false)
			place_labels.set_labels_visible(true)
		hud.set_active_avatar(kind, lbl, skill_lbl, active_node)
		hud.show_toast("%s  ·  Skill: %s [X]" % [lbl, skill_lbl])
	)
	avatar_mgr.avatar.skill_triggered.connect(func(lbl: String, skill_lbl: String):
		hud.show_toast("%s used %s!" % [lbl, skill_lbl])
	)
	avatar_mgr.avatar.action_triggered.connect(func(lbl: String, act_lbl: String):
		if zombies != null and zombies.active:
			zombies.trigger_attack(avatar_mgr.get_active_node())
		else:
			hud.show_toast("%s: %s" % [lbl, act_lbl])
	)
	avatar_mgr.avatar.bark_pulse.connect(func(_pos: Vector3):
		place_labels.set_labels_visible(true)
	)

	editor.selection_changed.connect(func(rec: Dictionary): hud.update_editor_selection(rec, editor.get_building_count()))
	editor.edits_updated.connect(func(cnt: int): hud.update_editor_selection(editor.get_selected_record(), cnt))

	hud.camera_pressed.connect(_cycle_camera)
	hud.bird_eye_pressed.connect(_toggle_bird_eye)
	hud.labels_pressed.connect(_toggle_labels)
	hud.build_mode_pressed.connect(_toggle_build_mode)
	hud.chests_pressed.connect(_toggle_chests_panel)
	hud.google_auth_pressed.connect(func():
		if OnlineManager.is_signed_in:
			OnlineManager.sign_out()
		else:
			OnlineManager.sign_in_google()
	)
	hud.owner_spawn_chest_pressed.connect(func(cn: String, ch: String, pts: int):
		var active := avatar_mgr.get_active_node()
		var created := OnlineManager.owner_spawn_chest(cn, ch, active.global_position + Vector3(3.0, 0.0, 3.0), pts)
		hud.show_toast("Chest hidden: %s" % String(created["name"]))
		hud.update_chests_panel()
	)
	hud.owner_seed_chests_pressed.connect(func():
		OnlineManager.owner_seed_default_chests()
		hud.show_toast("6 chests added")
		hud.update_chests_panel()
	)
	hud.avatar_selected.connect(func(kind: int):
		interiors.leave(true)
		avatar_mgr.switch_to(kind)
	)
	hud.skill_pressed.connect(func(): avatar_mgr.trigger_active_skill())
	hud.punch_pressed.connect(_punch)
	hud.car_fire_pressed.connect(func(): _on_fire_pressed(true))
	hud.weapon_pressed.connect(_cycle_zombie_weapon)
	hud.custom_action_triggered.connect(func(aid: String, pressed: bool):
		if pressed and aid == "avatar_cycle":
			interiors.leave(true)
			avatar_mgr.cycle_avatar()
	)
	hud.headlights_pressed.connect(func():
		vehicle.toggle_headlights()
		hud.show_toast("Headlights on" if vehicle.headlights_on else "Headlights off")
	)
	hud.ind_left_pressed.connect(func(): vehicle.toggle_indicator_left())
	hud.ind_right_pressed.connect(func(): vehicle.toggle_indicator_right())
	hud.reset_pressed.connect(_reset_to_nearest_road)
	hud.time_pressed.connect(func(): env_ctrl.cycle_time())
	hud.weather_pressed.connect(func(): env_ctrl.cycle_weather())
	hud.taxi_pressed.connect(_start_taxi)
	hud.resume_pressed.connect(_toggle_pause)
	hud.save_pressed.connect(func():
		_save_place()
		editor.save_edits()
		hud.show_toast("Saved")
	)
	hud.main_menu_pressed.connect(func():
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
	)
	hud.editor_save_pressed.connect(func():
		var ok := editor.save_edits()
		hud.show_toast("Buildings saved" if ok else "The buildings could not be saved")
	)
	hud.editor_export_pressed.connect(func():
		var js := editor.export_edits_json()
		DisplayServer.clipboard_set(js)
		hud.show_toast("Buildings copied to the clipboard")
	)
	hud.editor_action.connect(_on_editor_action)

	GameConfig.controller_changed.connect(func(connected: bool, pad_name: String):
		hud.set_controller_status(connected, pad_name)
		hud.show_toast("Controller connected: %s" % pad_name if connected else "Controller disconnected")
	)

	missions.setup(vehicle)
	_connect_zombies()
	if _is_story():
		parked.set_target(vehicle)
		police.set_target(vehicle)
		hud.set_story_layout()
		place_labels.set_labels_visible(false)
		story.setup(self)
	elif GameConfig.current_mode == GameConfig.GameMode.ZOMBIE_DEFENSE:
		_start_zombie_defense(1)
	elif GameConfig.current_mode == GameConfig.GameMode.FREE_DRIVE:
		avatar_mgr.switch_to(AvatarManager.AvatarType.EAGLE)
		camera_rig.set_target(avatar_mgr.get_active_node(), true)
		hud.show_toast(("You are an eagle over %s" if GameConfig.is_phone else "You are an eagle over %s. Space: flap, F: climb, Q: dive") % vehicle.current_road_name)
	elif GameConfig.current_mode != GameConfig.GameMode.TAXI:
		hud.show_toast("Welcome to Darjeeling (%s)" % vehicle.current_road_name)


var _story_prompt: String = ""
var _car_prompt: String = ""
var _outside := Node3D.new()  # Stands at the door while the player is inside, so the town goes on around it
var _labels_were_on: bool = false


## A door or a thing in a room comes before the story's own button.
func _show_prompt() -> void:
	hud.set_action(interiors.prompt if interiors.prompt != "" or interiors.is_inside() else (_story_prompt if _is_story() else _car_prompt))


func _press_action() -> void:
	if interiors.prompt != "" or interiors.is_inside():
		interiors.press_action()
	elif _is_story():
		story.press_action()
	else:
		_use_car()


## Outside the story: the same button gets in and out of the player's own car.
func _use_car() -> void:
	if avatar_mgr.entry.is_busy() or _find_car_prompt() == "":
		return
	if avatar_mgr.current_type == AvatarManager.AvatarType.CAR:
		avatar_mgr.exit_vehicle(true)
	else:
		avatar_mgr.entry.get_in(vehicle, avatar_mgr.enter_vehicle)


func _find_car_prompt() -> String:
	if avatar_mgr.entry.is_busy() or missions.is_trip_active() or interiors.is_inside():
		return ""
	if avatar_mgr.current_type == AvatarManager.AvatarType.CAR:
		return "GET OUT\n[E]" if avatar_mgr.entry.can_get_out() and vehicle.linear_velocity.length() * 3.6 < StoryManager.GET_OUT_BELOW_KMH else ""
	if avatar_mgr.current_type != AvatarManager.AvatarType.MAN:
		return ""
	return "GET IN\nYour car [E]" if avatar_mgr.avatar.global_position.distance_to(vehicle.global_position) < avatar_mgr.entry.reach_m else ""


func _update_car_prompt() -> void:
	var prompt := _find_car_prompt()
	if prompt != _car_prompt:
		_car_prompt = prompt
		_show_prompt()


func _cycle_camera() -> void:
	if interiors.is_inside():
		camera_rig.set_mode(CameraRig.Mode.COCKPIT if camera_rig.current_mode == CameraRig.Mode.CHASE else CameraRig.Mode.CHASE)
	else:
		camera_rig.cycle_mode()


## The place in town that counts as where the player is, also while they are in a room.
func _town_node() -> Node3D:
	return _outside if interiors.is_inside() else avatar_mgr.get_active_node()


func _connect_interiors() -> void:
	add_child(_outside)
	hud.action_pressed.connect(_press_action)
	hud.choice_made.connect(interiors.choose)
	interiors.prompt_changed.connect(func(_t: String): _show_prompt())
	interiors.choice_requested.connect(hud.show_choice)
	interiors.said.connect(hud.show_toast)
	interiors.refusal = func() -> String:
		if missions.is_trip_active() or (_is_story() and not story.is_free()):
			return "-"
		if police != null and police.stars > 0:
			return "Nobody lets you in while the police are after you"
		return ""
	interiors.entered.connect(func(place: Dictionary):
		_outside.global_position = InteriorManager.outside_of(place)
		_labels_were_on = place_labels.visible
		place_labels.set_labels_visible(false)
		_set_indoors(true)
		hud.show_toast(String(place["name"]))
	)
	interiors.left.connect(func(_place: Dictionary):
		place_labels.set_labels_visible(_labels_were_on)
		_set_indoors(false)
		_show_prompt()
	)
	interiors.slept.connect(func(time_name: String):
		_set_atmosphere(GameConfig.TimePreset[time_name], GameConfig.WeatherPreset.CLEAR)
		_save_place()
	)


func _set_indoors(on: bool) -> void:
	env_ctrl.indoors = on
	env_ctrl.apply_atmosphere()
	camera_rig.indoors = on
	camera_rig.set_mode(CameraRig.Mode.CHASE)
	camera_rig.set_target(avatar_mgr.avatar, true)
	for part in [streamer, env_ctrl, life_mgr, traffic, parked, police]:
		if part != null:
			part.set_target(_town_node())
	chest_hunt.set_active_player(_town_node(), avatar_mgr.get_label())


func _is_story() -> bool:
	return GameConfig.current_mode == GameConfig.GameMode.STORY


func _connect_story() -> void:
	story.objective_changed.connect(func(t: String, d: String): hud.set_mission_info(t, d, 0.0))
	story.dialogue_line.connect(func(who: String, en: String, ne: String): hud.show_dialogue(who, en, ne))
	story.prompt_changed.connect(func(text: String):
		_story_prompt = text
		_show_prompt()
	)
	story.guide.route_changed.connect(func(pts: PackedVector2Array, dest: Vector2, act: bool): hud.minimap.set_route(pts, dest, act))
	story.title_card.connect(hud.show_title_card)
	story.choice_requested.connect(hud.show_choice)
	story.photo_taken.connect(hud.flash_photo)
	hud.choice_made.connect(story.choose)
	hud.switch_pressed.connect(func():
		interiors.leave(true)
		story.switch_lead()
	)
	story.mission_finished.connect(func(index: int, reward: int):
		var over := StoryMissions.finished() >= StoryMissions.count()
		var next := StoryMissions.get_mission(StoryMissions.next_index())
		var actions := [["Next: %s (%s)" % [String(next["title"]), String(StoryMissions.character(String(next["hero"]))["name"])], hud.next_mission_pressed]] if not over else []
		actions.append_array([["Free roam", hud.free_roam_pressed], ["Play again", hud.restart_mission_pressed]])
		hud.show_story_result("To be continued" if over else "Mission complete", "%s\nEarned ₹%d  ·  Wallet ₹%d" % [String(StoryMissions.get_mission(index)["title"]), reward, SaveManager.get_wallet_inr()], actions)
	)
	story.mission_failed.connect(func(_index: int, reason: String):
		hud.show_story_result("Mission failed", reason, [["Try again", hud.restart_mission_pressed], ["Free roam", hud.free_roam_pressed], ["Main menu", hud.main_menu_pressed]])
	)
	police.wanted_changed.connect(hud.set_wanted)
	police.caught_progress.connect(hud.set_caught)
	police.crime_reported.connect(hud.show_toast)
	hud.next_mission_pressed.connect(func(): _begin_story(StoryMissions.next_index()))
	hud.restart_mission_pressed.connect(func(): _begin_story(story.mission_index))
	hud.free_roam_pressed.connect(func():
		hud.hide_trip_result()
		missions.cancel_trip()
		hud.set_story_layout()
		story.enter_free_roam()
	)


func _begin_story(index: int) -> void:
	interiors.leave(true)
	hud.hide_trip_result()
	story.start_mission(index)


func set_story_atmosphere(time_name: String, weather_name: String) -> void:
	_set_atmosphere(GameConfig.TimePreset[time_name], GameConfig.WeatherPreset[weather_name])


func _start_taxi() -> void:
	if _is_story() and story.current_step_type() != "":
		hud.show_toast("Finish the mission first")
		return
	if _is_story() and police.stars > 0:
		hud.show_toast("Lose the police first")
		return
	if missions.is_trip_active():
		hud.show_toast("Finish this trip first, or restart it from Pause")
	else:
		missions.start_next_trip()


func _restart_trip() -> void:
	if _paused:
		_toggle_pause()
	if _is_story() and not missions.is_trip_active() and not hud.is_trip_result_open():
		_begin_story(story.mission_index)
	else:
		missions.restart_trip()


## Puts the taxi on the road for a trip, with that trip's time of day and weather.
func _place_taxi(pos: Vector3, yaw_deg: float) -> void:
	interiors.leave(true)
	if _is_story():
		story.pause_for_taxi()
	hud.set_taxi_layout(true)
	hud.hide_trip_result()
	place_labels.set_labels_visible(false)
	streamer.force_load_around(pos, 1)
	avatar_mgr.switch_to(AvatarManager.AvatarType.CAR)
	vehicle.reset_to_pose(pos + Vector3(0.0, 1.35, 0.0), yaw_deg)
	camera_rig.set_mode(CameraRig.Mode.CHASE)
	camera_rig.set_target(vehicle, true)
	var trip := TaxiTrips.get_trip(GameConfig.taxi_trip_index)
	_set_atmosphere(GameConfig.TimePreset[String(trip["time"])], GameConfig.WeatherPreset[String(trip["weather"])])


func _set_atmosphere(time_preset: int, weather_preset: int) -> void:
	env_ctrl.set_atmosphere(time_preset, weather_preset)
	var needs_lights := time_preset == GameConfig.TimePreset.NIGHT or weather_preset == GameConfig.WeatherPreset.HEAVY_FOG
	if vehicle.headlights_on != needs_lights:
		vehicle.toggle_headlights()


const LEAST_SCALE := 0.5
const FPS_WINDOW_SEC := 5.0
var _fps_time: float = -FPS_WINDOW_SEC  # Ignore the first seconds while the world loads
var _fps_frames: int = 0


## Makes the picture simpler on devices that can't keep up. A level the player picked stays, only less sharp.
func _watch_frame_rate(delta: float) -> void:
	if _paused or DisplayServer.get_name() == "headless":
		return
	_fps_time += delta
	if _fps_time < 0.0:
		return
	_fps_frames += 1
	if _fps_time < FPS_WINDOW_SEC:
		return
	var fps := _fps_frames / _fps_time
	_fps_time = 0.0
	_fps_frames = 0
	if fps >= GraphicsManager.slow_fps() or not bool(SaveManager.data.get("auto_adaptive_graphics", true)):
		return
	if GameConfig.graphics_preset > GameConfig.GraphicsPreset.LOW and not bool(SaveManager.data["graphics_chosen"]):
		GraphicsManager.apply_preset((GameConfig.graphics_preset - 1) as GameConfig.GraphicsPreset, env_ctrl.sun, camera_rig.camera, env_ctrl._env)
	elif get_viewport().scaling_3d_scale > LEAST_SCALE:
		get_viewport().scaling_3d_scale = maxf(LEAST_SCALE, get_viewport().scaling_3d_scale - 0.1)


func _toggle_bird_eye() -> void:
	if interiors.is_inside():
		return
	if camera_rig.current_mode == CameraRig.Mode.BIRD_EYE:
		camera_rig.set_mode(CameraRig.Mode.CHASE)
	else:
		camera_rig.set_mode(CameraRig.Mode.BIRD_EYE)
		hud.show_toast("Bird's-eye view. Drag to move, pinch or scroll to zoom")


func _toggle_labels() -> void:
	var vis := not place_labels.visible
	place_labels.set_labels_visible(vis)
	hud.show_toast("Place names on" if vis else "Place names off")


func _toggle_build_mode() -> void:
	var on := not editor.edit_mode
	editor.set_edit_mode(on)
	hud.set_editor_visible(on)
	if on and camera_rig.current_mode != CameraRig.Mode.BIRD_EYE:
		camera_rig.set_mode(CameraRig.Mode.BIRD_EYE)
	hud.show_toast("Build mode on. Tap the ground to add a building" if on else "Build mode off")


var _chests_open: bool = false


func _toggle_chests_panel() -> void:
	_chests_open = not _chests_open
	hud.set_chests_visible(_chests_open)


func _on_editor_action(act: String) -> void:
	match act:
		"rotate": editor.modify_selected(0, 15.0)
		"color": editor.modify_selected(0, 0.0, false, true)
		"roof": editor.modify_selected(0, 0.0, true)
		"floor_up": editor.modify_selected(1)
		"floor_down": editor.modify_selected(-1)
		"delete":
			if editor.delete_selected():
				hud.show_toast("Building deleted")


func _unhandled_input(event: InputEvent) -> void:
	var fo := get_viewport().gui_get_focus_owner()
	if fo is LineEdit or fo is TextEdit:
		return
	# Tap/click placement & selection while in Build/Edit Mode
	if editor.edit_mode:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var res := editor.handle_screen_tap(event.position)
			if res.has("action"):
				hud.show_toast("%s: %s" % [String(res["action"]).capitalize(), String(res["record"].get("name", ""))])
			return
		elif event is InputEventScreenTouch and event.pressed:
			var res := editor.handle_screen_tap(event.position)
			if res.has("action"):
				hud.show_toast("%s: %s" % [String(res["action"]).capitalize(), String(res["record"].get("name", ""))])
			return

	if _is_story():
		var pad_a: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A
		if pad_a or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E):
			_press_action()
			return
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
			interiors.leave(true)
			story.switch_lead()
			return
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_K:
		_toggle_chests_panel()
	elif not _is_story():
		if (interiors.prompt != "" or _car_prompt != "") and (event.is_action_pressed("avatar_climb") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A)):
			_press_action()
			return
		if event.is_action_pressed("bird_eye"):
			_toggle_bird_eye()
		elif event.is_action_pressed("toggle_labels"):
			_toggle_labels()
		elif event.is_action_pressed("toggle_build"):
			_toggle_build_mode()
		elif event.is_action_pressed("avatar_cycle"):
			interiors.leave(true)
			avatar_mgr.cycle_avatar()
		elif event.is_action_pressed("avatar_skill"):
			avatar_mgr.trigger_active_skill()
		elif event.is_action_pressed("avatar_sit"):
			if avatar_mgr.current_type != AvatarManager.AvatarType.CAR:
				avatar_mgr.avatar.toggle_sit()
		elif event.is_action_pressed("avatar_fire"):
			_on_fire_pressed(avatar_mgr.current_type == AvatarManager.AvatarType.CAR)
		elif event.is_action_pressed("cycle_weapon"):
			_cycle_zombie_weapon()

	if event.is_action_pressed("pause"):
		if hud.is_map_open():
			hud.close_map()
		else:
			_toggle_pause()
	elif event.is_action_pressed("camera_switch"):
		_cycle_camera()
	elif event.is_action_pressed("headlights"):
		vehicle.toggle_headlights()
		hud.show_toast("Headlights on" if vehicle.headlights_on else "Headlights off")
	elif event.is_action_pressed("indicator_left"):
		vehicle.toggle_indicator_left()
	elif event.is_action_pressed("indicator_right"):
		vehicle.toggle_indicator_right()
	elif event.is_action_pressed("reset_vehicle"):
		_reset_to_nearest_road()
	elif event.is_action_pressed("cycle_time") and not _is_story():
		env_ctrl.cycle_time()
	elif event.is_action_pressed("cycle_weather") and not _is_story():
		env_ctrl.cycle_weather()
	elif event.is_action_pressed("taxi_mission"):
		_start_taxi()
	elif event.is_action_pressed("toggle_bgm"):
		hud.toggle_bgm_panel()


func _connect_zombies() -> void:
	zombies.status_updated.connect(func(wave: int, alive: int, kills: int, zone_name: String, zone_hp: float, wpn_lbl: String):
		hud.set_zombie_mode(true, wpn_lbl)
		hud.set_mission_info(
			"Wave %d · Protect %s" % [wave, zone_name],
			"Zombies left: %d · Kills: %d · Zone HP: %.0f%% · Weapon: %s [1]" % [alive, kills, zone_hp, wpn_lbl],
			clampf(zone_hp / 100.0, 0.0, 1.0)
		)
	)
	zombies.wave_cleared.connect(func(wave: int, kills: int, zone_name: String):
		hud.show_zombie_result(true, wave, kills, zone_name)
	)
	zombies.defense_failed.connect(func(wave: int, kills: int, zone_name: String):
		hud.show_zombie_result(false, wave, kills, zone_name)
	)
	zombies.zombie_killed.connect(func(_total: int, method: String):
		if method == "car":
			GameConfig.trigger_rumble(0.35, 0.45, 0.14)
	)
	hud.next_mission_pressed.connect(func():
		if GameConfig.current_mode == GameConfig.GameMode.ZOMBIE_DEFENSE:
			hud.hide_trip_result()
			_start_zombie_defense(zombies.wave + 1)
	)
	hud.restart_mission_pressed.connect(func():
		if GameConfig.current_mode == GameConfig.GameMode.ZOMBIE_DEFENSE:
			hud.hide_trip_result()
			_start_zombie_defense(1)
	)
	hud.free_roam_pressed.connect(func():
		if GameConfig.current_mode == GameConfig.GameMode.ZOMBIE_DEFENSE:
			hud.hide_trip_result()
			zombies.stop_defense()
			hud.set_zombie_mode(false)
			hud.minimap.set_zombie_radar([], Vector2.ZERO, false)
			GameConfig.current_mode = GameConfig.GameMode.FREE_DRIVE
			hud.show_toast("Free Roam in Darjeeling")
	)


func _start_zombie_defense(wave: int) -> void:
	hud.set_zombie_mode(true, zombies.get_weapon_label())
	zombies.start_defense(avatar_mgr.get_active_node(), wave)
	hud.show_toast("Wave %d: Find & eliminate zombies! Ram with Car or shoot/slash [Space/1]" % wave)


func _cycle_zombie_weapon() -> void:
	if zombies == null or not zombies.active:
		return
	zombies.cycle_weapon()
	var wpn := zombies.get_weapon_label()
	hud.set_zombie_mode(true, wpn)
	hud.show_toast("Weapon: %s" % wpn)


func _on_fire_pressed(is_car: bool) -> void:
	if zombies != null and zombies.active:
		zombies.trigger_attack(avatar_mgr.get_active_node())
		return
	if is_car:
		_trigger_car_flare()
	elif avatar_mgr != null and avatar_mgr.avatar != null:
		avatar_mgr.avatar.trigger_fire()


func _trigger_car_flare() -> void:
	if vehicle == null:
		return
	AudioManager.play_character_sound("car", "flare")
	var fwd := vehicle.global_transform.basis.z.normalized()
	var flare := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25; sm.height = 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.48, 0.16)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.12)
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	flare.mesh = sm
	flare.position = vehicle.global_position + Vector3(0.0, 1.85, 0.0) + fwd * 1.4
	add_child(flare)
	var tw := create_tween()
	tw.tween_property(flare, "position", flare.position + fwd * 36.0 + Vector3(0.0, 6.0, 0.0), 0.95)
	tw.tween_callback(flare.queue_free)
	AudioManager.set_horn(true)
	get_tree().create_timer(0.14).timeout.connect(func(): AudioManager.set_horn(false))
	GameConfig.trigger_rumble(0.22, 0.32, 0.10)
	hud.show_toast("Signal flare fired!")


func _process(delta: float) -> void:
	_watch_frame_rate(delta)
	if _is_story():
		hud.minimap.police_positions = police.jeep_positions()
		hud.minimap.own_car_pos = story.own_car_position()
		hud.set_switch_visible(story.state == StoryManager.State.FREE)
	elif zombies != null and zombies.active:
		hud.minimap.set_zombie_radar(zombies.get_zombie_markers(), zombies.get_zone_marker(), true)
	var active := _town_node()
	if active == null:
		return
	if not _is_story():
		_update_car_prompt()
	_loc_timer += delta
	if _loc_timer >= 0.45:
		_loc_timer = 0.0
		var nr := WorldDatabase.get_nearest_road_point(active.global_position, true)
		if bool(nr.get("found", false)):
			vehicle.current_road_name = String(nr["road_name"])
		var elev := WorldDatabase.world_to_elevation_m(active.global_position.y)
		var temp_c := GameConfig.get_temperature_c(elev)
		var ll := WorldDatabase.world_to_wgs84_approx(active.global_position)
		var extra := vehicle.current_surface_name if avatar_mgr.current_type == AvatarManager.AvatarType.CAR else ("On foot" if _is_story() else avatar_mgr.get_label())
		if env_ctrl != null and env_ctrl.is_snowing:
			extra += " · SNOW"
		if interiors.is_inside():
			extra = String(interiors.inside["name"])
		hud.set_location_info("%s · %s" % [vehicle.current_road_name, extra], elev, ll, temp_c, GameConfig.wind_kmh)


func _reset_to_nearest_road() -> void:
	interiors.leave(true)
	var active := avatar_mgr.get_active_node()
	var nr := WorldDatabase.get_nearest_road_point(active.global_position, true)
	var rp := (nr["pos"] as Vector3) if bool(nr.get("found", false)) else _spawn_pos
	var yaw := float(nr["yaw_deg"]) if bool(nr.get("found", false)) else _spawn_yaw
	if avatar_mgr.current_type == AvatarManager.AvatarType.CAR:
		vehicle.reset_to_pose(rp + Vector3(0.0, 1.4, 0.0), yaw)
		missions.on_vehicle_reset()
	else:
		avatar_mgr.entry.settle(false)
		active.global_position = rp + Vector3(0.0, 12.0 if avatar_mgr.current_type == AvatarManager.AvatarType.EAGLE else 1.1, 0.0)
	hud.show_toast("Reset to %s" % (String(nr["road_name"]) if bool(nr.get("found", false)) else "start"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:  # Android's back button or swipe
		if hud == null or hud.close_top_window():
			return
		var ev := InputEventAction.new()
		ev.action = "pause"
		ev.pressed = true
		Input.parse_input_event(ev)
	elif what == NOTIFICATION_APPLICATION_PAUSED and hud != null:  # A phone call, or another app on top
		hud.let_go()
		if GameConfig.current_mode == GameConfig.GameMode.FREE_DRIVE:
			_save_place()  # Android may close the game while it is out of sight
		if not get_tree().paused:
			_toggle_pause()


func _punch() -> void:
	var av := avatar_mgr.avatar
	if not av.punch():
		return
	var at := av.global_position
	if not life_mgr.knock_down(at, av.global_transform.basis.z):
		return
	AudioManager.play_sound("punch")
	GameConfig.trigger_rumble(0.3, 0.5, 0.1)
	# The person who was hit doesn't count as a witness
	if police != null and life_mgr.count_people_within(at, StoryManager.WITNESS_RADIUS_M) > 1:
		police.add_star("Someone saw you hit them!")


func _save_place() -> void:
	var active := _town_node()
	SaveManager.save_drive_state(active.global_position, rad_to_deg(active.global_rotation.y) - 180.0, vehicle.current_road_name, camera_rig.current_mode)


func _toggle_pause() -> void:
	_paused = not _paused
	hud.set_paused(_paused)
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = _paused
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
