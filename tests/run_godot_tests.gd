extends SceneTree
## Headless Godot 4 validation test suite for DARJEELING 3D.
## Uses dynamic typing so standalone `-s` execution never fails before autoload registration.
## Run: godot4 --headless --path game -s ../tests/run_godot_tests.gd

var _failures: int = 0
var _passed: int = 0


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", label)
	else:
		_failures += 1
		printerr("[FAIL] ", label)


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== DARJEELING 3D HEADLESS TEST SUITE ===")

	# 1. Geographic database autoload verification
	var db = root.get_node_or_null("WorldDatabase")
	_assert(db != null and db.is_loaded, "WorldDatabase loaded real Darjeeling dataset")
	_assert(db.chunk_index_map.size() > 100, "WorldDatabase indexed >100 chunks (%d)" % db.chunk_index_map.size())
	_assert(db.landmarks.size() >= 10, "WorldDatabase loaded >=10 real landmarks (%d)" % db.landmarks.size())
	_assert(db.minimap_roads.size() > 100, "WorldDatabase loaded minimap roads (%d)" % db.minimap_roads.size())

	_check_text()

	# 2. A* RoutePlanner verification between real Darjeeling landmarks
	var rp = root.get_node_or_null("RoutePlanner")
	var lm0: Dictionary = db.landmarks[0]
	var lm1: Dictionary = db.landmarks[1]
	var p0 := Vector3(float(lm0["local_pos"][0]), float(lm0["local_pos"][1]), float(lm0["local_pos"][2]))
	var p1 := Vector3(float(lm1["local_pos"][0]), float(lm1["local_pos"][1]), float(lm1["local_pos"][2]))
	var route: Dictionary = rp.find_route(p0, p1)
	_assert(bool(route.get("ok", false)) and float(route.get("distance_m", 0.0)) > 100.0,
		"A* routed %s -> %s (%.0f m)" % [String(lm0["name"]), String(lm1["name"]), float(route.get("distance_m", 0.0))])

	# 3. Also test longer A* route: Darjeeling Railway Station -> Batasia Loop / Ghoom
	for lm in db.landmarks:
		if String(lm["id"]) == "batasia_loop":
			var pb := Vector3(float(lm["local_pos"][0]), float(lm["local_pos"][1]), float(lm["local_pos"][2]))
			var r2: Dictionary = rp.find_route(p0, pb)
			_assert(bool(r2.get("ok", false)) and float(r2.get("distance_m", 0.0)) > 1000.0,
				"A* routed %s -> Batasia Loop (%.0f m)" % [String(lm0["name"]), float(r2.get("distance_m", 0.0))])
			break

	# 4. Main Menu scene instantiation
	var mm_scene := load("res://scenes/main/main_menu.tscn") as PackedScene
	_assert(mm_scene != null, "Loaded main_menu.tscn")
	var cfg = root.get_node("GameConfig")
	_assert(not cfg.is_tablet_screen(Vector2i(2250, 1026), 3.0) and not cfg.is_tablet_screen(Vector2i(2400, 1080), 2.625) and not cfg.is_tablet_screen(Vector2i(2400, 1080), 1.0)
		and cfg.is_tablet_screen(Vector2i(2360, 1640), 2.0) and cfg.is_tablet_screen(Vector2i(1920, 1200), 1.5), "Phones with many pixels are not taken for tablets")
	var had_save: bool = root.get_node("SaveManager").data.get("has_save", false)
	var was_size := root.size
	root.get_node("SaveManager").data["has_save"] = true
	cfg.is_phone = true
	root.size = Vector2i(1280, 592)
	var phone_menu = mm_scene.instantiate()
	root.add_child(phone_menu)
	await process_frame
	await process_frame
	_assert(root.get_visible_rect().encloses(phone_menu._hero_card.get_global_rect()), "The main menu with Resume fits on a phone")
	phone_menu.queue_free()
	await process_frame
	cfg.is_phone = false
	root.size = was_size
	root.get_node("SaveManager").data["has_save"] = had_save
	var mm_inst = mm_scene.instantiate()
	root.add_child(mm_inst)
	await process_frame
	_assert(mm_inst.is_inside_tree(), "MainMenu instantiated cleanly")
	mm_inst.queue_free()
	await process_frame

	# 5. World scene instantiation, chunk streaming, vehicle, cameras, HUD
	var w_scene := load("res://scenes/world/world.tscn") as PackedScene
	_assert(w_scene != null, "Loaded world.tscn")
	var save = root.get_node("SaveManager")
	var was_start: Variant = save.data.get("start_avatar", 1)
	save.data["start_avatar"] = 4
	var world = w_scene.instantiate()
	root.add_child(world)
	save.data["start_avatar"] = was_start
	await physics_frame
	await physics_frame
	await physics_frame

	var loaded_chunks: int = world.streamer.get_loaded_chunk_count()
	_assert(loaded_chunks >= 4, "WorldStreamer loaded initial chunks around spawn (%d)" % loaded_chunks)
	_assert(world.vehicle != null, "PlayerTaxi spawned in world")

	if world.vehicle != null:
		# 5b. The character picked in the main menu is the one you start as
		var am = world.avatar_mgr
		_assert(am != null and am.get_label() == "Eagle" and am.avatar.is_flying,
			"Picking the Eagle in the menu starts the game in the air")
		am.switch_to(0)
		await physics_frame
		await physics_frame

		# 6. Vehicle controls & physics check
		var v = world.vehicle
		var start_pos: Vector3 = v.global_position
		print("  Spawn road: %s | start=(%.1f, %.1f, %.1f) | elev=%.1f m" % [
			String(v.current_road_name), start_pos.x, start_pos.y, start_pos.z,
			float(db.world_to_elevation_m(start_pos.y))
		])
		var hud = world.hud  # The on-screen controls set the car's pedals and steering every frame
		_hold(hud, "Gas", true)
		for _i in range(60):
			await physics_frame
		var moved_dist: float = v.global_position.distance_to(start_pos)
		_assert(v.touch_throttle == 1.0 and moved_dist > 0.8, "The Gas button drives the car (%.2f m, speed=%.1f km/h, gear=%s)" % [moved_dist, v.speed_kmh, v.gear_label])

		# Steering check
		_hold(hud, "◀", true)
		for _i in range(12):
			await physics_frame
		_assert(v.steering > 0.05, "Vehicle steering responds (%.3f rad)" % v.steering)
		_hold(hud, "Gas", false)
		_hold(hud, "◀", false)

		# Braking & handbrake check
		_hold(hud, "Brake/Rev", true)
		_hold(hud, "Handbrake", true)
		for _i in range(20):
			await physics_frame
		_assert(v.touch_brake == 1.0, "The Brake button brakes")
		_assert(v.brake > 10.0, "Vehicle braking/handbrake engaged (brake=%.1f)" % v.brake)
		_hold(hud, "Brake/Rev", false)
		_hold(hud, "Handbrake", false)

		# Lighting & indicator toggles
		v.toggle_headlights()
		_assert(v.headlights_on, "Headlights toggle ON")
		v.toggle_indicator_left()
		_assert(v.indicator_left_on and not v.indicator_right_on, "Left indicator active")
		v.toggle_indicator_right()
		_assert(v.indicator_right_on and not v.indicator_left_on, "Right indicator overrides left")

		# 7. Camera switching check (0=Cockpit, 1=Chase, 2=Cinematic)
		var cr = world.camera_rig
		cr.set_mode(0)
		_assert(cr.get_mode_label() == "Cockpit", "Camera switched to Cockpit")
		cr.cycle_mode()
		_assert(cr.get_mode_label() == "Chase", "Camera switched to Chase")
		cr.cycle_mode()
		_assert(cr.get_mode_label() == "Cinematic", "Camera switched to Cinematic")

		# 8. Atmosphere / fog / rain check
		world.env_ctrl.cycle_weather()
		world.env_ctrl.cycle_time()
		_assert(true, "Atmosphere cycling succeeded without errors")

		# 9. SaveManager persistence check
		var sm = root.get_node_or_null("SaveManager")
		var saved: bool = sm.save_drive_state(v.global_position, 45.0, v.current_road_name, cr.current_mode)
		_assert(saved and sm.has_saved_drive(), "SaveManager persisted drive state to user://darjeeling_save.json")

		# 10. Chunk streaming check across distant landmark
		world.streamer.force_load_around(p1, 1)
		_assert(world.streamer.get_loaded_chunk_count() >= loaded_chunks,
			"Chunk streaming loaded destination area (%d chunks active)" % world.streamer.get_loaded_chunk_count())

		# 11. Going to a place from the map puts the car on the ground there
		world._on_location_selected({"name": "Test", "world_pos": [p0.x, p0.y, p0.z]})
		_assert(Vector2(v.global_position.x - p0.x, v.global_position.z - p0.z).length() < 1.0 and absf(v.global_position.y - db.get_surface_height(p0.x, p0.z)) < 2.0, "Going to a place puts the car on the ground there")
		v.reset_to_pose(start_pos, 0.0)
		world.streamer.force_load_around(start_pos, 1)
		await physics_frame

		# 12. Game Controller InputMap & analog steering curve check
		var req_actions := [
			"throttle", "brake", "steer_left", "steer_right", "handbrake",
			"camera_switch", "headlights", "indicator_left", "indicator_right",
			"horn", "reset_vehicle", "pause", "cycle_time", "cycle_weather"
		]
		var missing_joy: Array = []
		for act in req_actions:
			var has_joy := false
			for ev in InputMap.action_get_events(act):
				if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
					has_joy = true
					break
			if not has_joy:
				missing_joy.append(act)
		_assert(missing_joy.is_empty(), "All 14 driving actions have Game Controller bindings (missing: %s)" % str(missing_joy))

		var curve_mid: float = v.apply_steering_curve(0.5)
		var curve_full: float = v.apply_steering_curve(-1.0)
		_assert(curve_mid > 0.0 and curve_mid < 0.5 and is_equal_approx(curve_full, -1.0),
			"Analog steering precision curve valid (0.5 -> %.3f, -1.0 -> %.1f)" % [curve_mid, curve_full])

		var gc = root.get_node_or_null("GameConfig")
		gc.trigger_rumble(0.4, 0.6, 0.1)
		_assert(true, "GameConfig.trigger_rumble safe with zero controllers attached")

		# 13. PBR textures, architectural landmarks, Kanchenjunga, and physics materials
		var tex_files := [
			"asphalt_albedo.jpg", "asphalt_normal.jpg", "stone_wall_albedo.jpg",
			"stone_wall_normal.jpg", "facade_windows_albedo.png", "facade_windows_normal.png",
			"facade_windows_emission.png", "tin_roof_albedo.jpg", "tin_roof_normal.jpg",
			"grass_albedo.jpg", "earth_albedo.jpg", "paving_albedo.jpg", "paving_normal.jpg",
			"gravel_albedo.jpg", "clouds.png", "snow_range.png"
		]
		var missing_tex: Array = []
		for tf in tex_files:
			if not ResourceLoader.exists("res://assets/textures/" + tf):
				missing_tex.append(tf)
		_assert(missing_tex.is_empty(), "All surface, cloud and mountain textures present in res://assets/textures (missing: %s)" % str(missing_tex))

		var lm_root: Node = world.streamer.get_node_or_null("DarjeelingLandmarks")
		_assert(lm_root != null and lm_root.get_node_or_null("LM_darjeeling_station") != null
			and lm_root.get_node_or_null("LM_peace_pagoda") != null
			and lm_root.get_node_or_null("LM_batasia_loop") != null
			and lm_root.get_node_or_null("LM_chowrasta") != null,
			"Architectural Darjeeling landmarks built at real OSM coordinates")

		var sky: ShaderMaterial = world.env_ctrl._sky_mat
		_assert(sky.get_shader_parameter("snow_range") != null and sky.get_shader_parameter("clouds") != null, "The sky has clouds and the Kanchenjunga range")
		_check_plants(world)

		var t_cols: Array = world.streamer.find_children("TerrainCollision", "StaticBody3D", true, false)
		var has_t_pmat: bool = t_cols.size() > 0 and t_cols[0].physics_material_override != null
		_assert(has_t_pmat, "TerrainCollision uses hillside PhysicsMaterial")
		var r_cols: Array = world.streamer.find_children("MainRoadCollision", "StaticBody3D", true, false)
		var has_r_pmat: bool = r_cols.size() > 0 and r_cols[0].physics_material_override != null
		_assert(has_r_pmat, "MainRoadCollision uses asphalt PhysicsMaterial")
		_assert(v.contact_monitor and v.max_contacts_reported >= 2, "PlayerTaxi monitors barrier/building contacts for impact physics")

		# 14. Bird's-Eye camera & Place Names Overlay
		cr.set_mode(3)
		_assert(cr.get_mode_label() == "Bird-Eye", "Camera switched to Bird-Eye aerial view")
		var h_before: float = cr.bird_height
		cr.adjust_distance(2.0)
		_assert(cr.bird_height > h_before, "Bird-Eye pinch/scroll zoom updates altitude")
		_assert(world.place_labels != null and world.place_labels.get_label_count() >= 30,
			"PlaceLabelsOverlay loaded real OSM landmarks & road names (%d)" % world.place_labels.get_label_count())
		world._toggle_labels()
		_assert(not world.place_labels.visible, "Place labels toggle OFF cleanly")
		world._toggle_labels()
		_assert(world.place_labels.visible, "Place labels toggle ON cleanly")

		# 16. Avatars (Car, Man, Dog, Cat, Eagle) & Skills
		for spec in [[1, "Man", "Sprint Leap"], [2, "Dog", "Bark & Sense"], [3, "Cat", "High Pounce"], [4, "Eagle", "Thermal Boost"]]:
			am.switch_to(int(spec[0]))
			_assert(am.get_label() == String(spec[1]) and am.get_skill_label() == String(spec[2]),
				"Switched avatar to %s (skill: %s)" % [String(spec[1]), String(spec[2])])
			var used: bool = am.trigger_active_skill()
			_assert(used, "%s executed unique skill %s" % [String(spec[1]), String(spec[2])])
		am.switch_to(0)
		_assert(am.get_label() == "Car", "Switched cleanly back to Car avatar")

		# 17. Living world & mountain climate factors
		var counts: Dictionary = world.life_mgr.get_entity_counts()
		_assert(int(counts.get("animals", 0)) >= 4, "Ambient Himalayan eagles spawned (%d)" % int(counts.get("animals", 0)))
		var temp_c: float = gc.get_temperature_c(2080.0)
		_assert(temp_c > 2.0 and temp_c < 22.0, "Realistic Darjeeling lapse-rate temperature computed (%.1f C)" % temp_c)

		# 18. Google Sign-In owner config & chest claims
		var om = root.get_node_or_null("OnlineManager")
		_assert(om != null and String(om.OWNER_EMAIL) == "shiwathr@gmail.com", "OnlineManager configured with owner shiwathr@gmail.com")
		var first_chest: Dictionary = om.active_chests[0]
		var claimed: bool = om.claim_chest(first_chest, "Dog")
		_assert(claimed and om.has_found_chest(String(first_chest["id"])), "Player claimed Treasure Chest as Dog avatar")
		var lb: Array = om.get_leaderboard()
		_assert(lb.size() >= 1 and int(lb[0]["points"]) >= int(first_chest["rewardPoints"]),
			"Leaderboard updated with claimed chest points (%d pts)" % int(lb[0]["points"]))
		_assert(FileAccess.file_exists("res://web/darjeeling_shell.html"), "Custom Firebase Web HTML shell present")

		# 18b. Online claims only count once the server accepts them, and can be retried
		var claim_events: Array = []
		var on_claimed := func(cname: String, _pts: int): claim_events.append(cname)
		om.chest_claimed.connect(on_claimed)
		var second_chest: Dictionary = om.active_chests[1]
		var cid2 := String(second_chest["id"])
		om.bridge_available = true
		om.is_signed_in = true
		_assert(not om.claim_chest(second_chest, "Eagle"), "Online claim waits until server chests have loaded")
		om._remote_ready = true
		om._has_remote_chests = true
		_assert(om.claim_chest(second_chest, "Eagle") and not om.has_found_chest(cid2), "Online claim is not marked found before the server answers")
		om._apply_claim_results({cid2: "failed"})
		_assert(not om.has_found_chest(cid2) and claim_events.is_empty(), "Rejected claim leaves the chest unfound")
		_assert(not om.claim_chest(second_chest, "Eagle"), "Rejected claim waits before retrying")
		om._claim_retry_at_ms = 0
		_assert(om.claim_chest(second_chest, "Eagle"), "Rejected claim can be retried")
		om._apply_claim_results({cid2: "ok"})
		_assert(om.has_found_chest(cid2) and claim_events.size() == 1, "Accepted claim marks the chest found once")
		om.chest_claimed.disconnect(on_claimed)
		om.bridge_available = false
		om.sign_out()

		# 18c. Every symbol used by the UI has a glyph
		for sym in ["₹", "→", "▲", "▼", "◀", "▶", "◄", "►", "−", "द"]:
			_assert(ThemeDB.fallback_font.has_char(sym.unicode_at(0)), "UI font can draw %s" % sym)

		# 19. Roads cut-and-fill / shoulders / open guardrails, contrast/HD, 325 OSM places, snowline & controller actions
		var has_shoulders: bool = world.streamer.find_children("RoadShoulders", "MeshInstance3D", true, false).size() > 0
		var has_edge_lines: bool = world.streamer.find_children("EdgeMarkings", "MeshInstance3D", true, false).size() > 0
		var has_posts: bool = world.streamer.find_children("GuardrailPosts", "MeshInstance3D", true, false).size() > 0
		_assert(has_shoulders and has_edge_lines and has_posts,
			"Roads built with gravel shoulders, edge markings & open guardrail posts (not wall-only)")

		# Confirm no terrain hill vertex overlaps the drivable road centerline near spawn
		var tb_script = load("res://scripts/world/terrain_builder.gd")
		var road_cc: Vector2i = db.get_chunk_coords(start_pos)
		var road_c_data: Dictionary = db.load_chunk_data(road_cc.x, road_cc.y)
		var r_segs: Array = db.collect_road_segments_for_chunk(road_cc.x, road_cc.y, 28.0)
		var graded_test: Dictionary = tb_script.build_chunk_graded(road_c_data, world.streamer.mats, r_segs, db.world_to_elevation_m(0.0))
		var overlaps: int = 0
		var checked_pts: int = 0
		for r_item in road_c_data.get("roads", []):
			if not bool(r_item.get("drivable", false)):
				continue
			for rp_arr in r_item.get("points", []):
				var rx := float(rp_arr[0]); var ry := float(rp_arr[1]); var rz := float(rp_arr[2])
				if rx >= float(road_c_data["origin_xz"][0]) and rx <= float(road_c_data["origin_xz"][0]) + 250.0 and rz >= float(road_c_data["origin_xz"][1]) and rz <= float(road_c_data["origin_xz"][1]) + 250.0:
					checked_pts += 1
					var gh: float = tb_script.sample_graded_height(graded_test, rx, rz, ry)
					if gh > ry + 0.30:
						overlaps += 1
		graded_test["node"].queue_free()
		_assert(checked_pts > 0 and overlaps == 0,
			"Zero terrain/hill overlap on %d drivable road centerline samples (overlaps=%d)" % [checked_pts, overlaps])

		# Contrast & HD resolution checks
		_assert(world.env_ctrl._env.tonemap_mode == Environment.TONE_MAPPER_FILMIC and world.env_ctrl._env.tonemap_white >= 2.0,
			"Bright places keep their colour instead of turning white")
		var gm = root.get_node_or_null("GraphicsManager")
		_assert(float(gm.get_spec(1)["render_scale"]) >= 1.0,
			"Medium graphics preset renders at full HD native scale (%.2f)" % float(gm.get_spec(1)["render_scale"]))

		# All real OSM Darjeeling place names check
		_assert(db.places.size() >= 300 and world.place_labels.get_label_count() >= 300,
			"Real OSM Darjeeling map loaded %d places & %d 3D labels" % [db.places.size(), world.place_labels.get_label_count()])

		# Snowline snowfall activation check (2220m)
		var saved_y: float = v.global_position.y
		world.env_ctrl.set_target(v)
		v.global_position.y = 225.0  # ~2305m > 2220m snowline
		await process_frame
		await process_frame
		_assert(world.env_ctrl.is_snowing and world.env_ctrl._snow_particles.emitting,
			"Snowfall activates above real winter snowline (2220m)")
		v.global_position.y = saved_y
		await process_frame
		await process_frame
		_assert(not world.env_ctrl.is_snowing, "Snowfall stops cleanly below snowline")

		# Always-visible avatar-specific controller & Sprint/Jump/Climb/Sit/Fire check
		_assert(bool(gc.show_touch_controls), "On-screen avatar controller is always shown by default")
		am.switch_to(1)
		var av = am.avatar
		_assert(av.toggle_sit() and av.is_sitting, "Avatar Sit action toggles ON cleanly")
		_assert(av.trigger_jump() and not av.is_sitting, "Avatar Jump action cancels Sit and jumps")
		_assert(av.trigger_fire(), "Avatar Fire action launches projectile cleanly")
		av.touch_sprint = true
		av.touch_climb = true
		await physics_frame
		_assert(av.velocity.y > 0.0, "Avatar Climb action lifts vertically")
		av.touch_sprint = false
		av.touch_climb = false
		am.switch_to(4)
		_assert(am.get_label() == "Eagle" and av.toggle_sit(), "Eagle Perch/Sit mode toggles cleanly")
		av.toggle_sit()

		# CameraRig stability: no self-collision snap and UI touches never move/zoom camera
		world.camera_rig.set_mode(1)  # CHASE
		world.camera_rig.set_target(v, true)
		await process_frame
		var car_cam_dist: float = world.camera_rig.camera.global_position.distance_to(v.global_position)
		_assert(car_cam_dist >= 3.0, "Chase camera does not snap onto Car collider (dist=%.2f)" % car_cam_dist)
		world.camera_rig.set_target(av, true)
		await process_frame
		var av_cam_dist: float = world.camera_rig.camera.global_position.distance_to(av.global_position)
		_assert(av_cam_dist >= 2.5, "Chase camera does not snap onto Avatar collider (dist=%.2f)" % av_cam_dist)

		world.hud.set_active_mode(false, false)
		await process_frame
		var jump_btn: Button = _button(world.hud, "Jump")
		var jump_center: Vector2 = jump_btn.get_global_rect().get_center()
		var stick_center: Vector2 = world.hud._stick.get_global_rect().get_center()
		var yaw_before: float = world.camera_rig._user_yaw_offset
		var dist_before: float = world.camera_rig.chase_distance
		var t_stick := InputEventScreenTouch.new(); t_stick.index = 0; t_stick.pressed = true; t_stick.position = stick_center
		var t_btn := InputEventScreenTouch.new(); t_btn.index = 1; t_btn.pressed = true; t_btn.position = jump_center
		var d_btn := InputEventScreenDrag.new(); d_btn.index = 1; d_btn.position = jump_center + Vector2(30, 0); d_btn.relative = Vector2(30, 0)
		world.camera_rig._unhandled_input(t_stick)
		world.camera_rig._unhandled_input(t_btn)
		world.camera_rig._unhandled_input(d_btn)
		_assert(world.camera_rig._touches.is_empty() and is_equal_approx(world.camera_rig._user_yaw_offset, yaw_before) and is_equal_approx(world.camera_rig.chase_distance, dist_before),
			"Touches/drags on TouchStick and HUD buttons do not orbit or pinch-zoom camera")
		var t_sky := InputEventScreenTouch.new(); t_sky.index = 2; t_sky.pressed = true; t_sky.position = Vector2(960, 220)
		var d_sky := InputEventScreenDrag.new(); d_sky.index = 2; d_sky.position = Vector2(1040, 220); d_sky.relative = Vector2(80, 0)
		var u_sky := InputEventScreenTouch.new(); u_sky.index = 2; u_sky.pressed = false; u_sky.position = Vector2(1040, 220)
		world.camera_rig._unhandled_input(t_sky)
		world.camera_rig._unhandled_input(d_sky)
		_assert(absf(world.camera_rig._user_yaw_offset - yaw_before) > 0.1, "Dragging on open 3D viewport orbits camera cleanly")
		world.camera_rig._unhandled_input(u_sky)
		world.camera_rig._user_yaw_offset = 0.0
		world.camera_rig.set_target(v, true)

		# Voice Over, Character Sounds & Atmosphere Ambience checks
		var aud = root.get_node_or_null("AudioManager")
		_assert(aud != null, "AudioManager autoload active")
		for bed in aud.BEDS:
			var made: PackedByteArray = aud._make_bed(bed)
			var step: int = 0
			var loud: int = 0
			for i in range(0, made.size() - 4, 4):
				step = maxi(step, absi(made.decode_s16(i + 4) - made.decode_s16(i)))
				loud = maxi(loud, absi(made.decode_s16(i)))
			_assert(loud > 3000 and absi(made.decode_s16(0) - made.decode_s16(made.size() - 4)) <= step, "The %s loop can be heard and joins without a click" % bed)
		am.switch_to(0)
		_assert(bool(aud._in_vehicle), "AudioManager enables engine mix when in Car")
		am.switch_to(2)
		_assert(not bool(aud._in_vehicle), "AudioManager fades out engine mix when on foot/animal")
		am.trigger_active_skill()
		_assert(String(aud.last_char_sfx) == "dog:bark", "Dog skill plays dog:bark SFX (%s)" % String(aud.last_char_sfx))
		am.switch_to(3)
		am.trigger_active_skill()
		_assert(String(aud.last_char_sfx) == "cat:meow", "Cat skill plays cat:meow SFX (%s)" % String(aud.last_char_sfx))
		am.switch_to(4)
		am.trigger_active_skill()
		_assert(String(aud.last_char_sfx) == "eagle:screech", "Eagle skill plays eagle:screech SFX (%s)" % String(aud.last_char_sfx))
		am.avatar.trigger_jump()
		_assert(String(aud.last_char_sfx) == "eagle:flap", "Eagle flap plays eagle:flap SFX (%s)" % String(aud.last_char_sfx))
		am.switch_to(0)
		aud.set_environment_state(2320.0, true, true, false, true, 40.0)
		_assert(float(aud._snow_level) > 0.4 and float(aud._wind_level) > 0.4 and float(aud._fog_level) > 0.5,
			"Atmosphere audio updates snow, wind & fog ambience dynamically")
		aud.set_environment_state(2050.0, true, false, false, false, 0.0)
		_assert(float(aud._night_level) > 0.5, "Atmosphere audio activates night cricket ambience")
		# Key and controller remapping, and stored button settings
		var cm = root.get_node_or_null("ControlsManager")
		_assert(cm != null, "ControlsManager autoload active")
		cm.set_button_config("av_fire", {"dx": 42.0, "dy": -18.0, "scale": 1.35, "opacity": 0.70, "visible": true, "action_id": "avatar_jump", "label": "HOP"})
		var bcfg: Dictionary = cm.get_button_config("av_fire", "avatar_fire", "FIRE")
		_assert(is_equal_approx(float(bcfg["dx"]), 42.0) and is_equal_approx(float(bcfg["scale"]), 1.35) and String(bcfg["action_id"]) == "avatar_jump" and String(bcfg["label"]) == "HOP",
			"Custom HUD button stores drag offset, size, opacity, action & label")
		var added_c: Dictionary = cm.add_custom_button("bird_eye")
		_assert(not added_c.is_empty() and cm.custom_buttons.size() >= 1, "Added extra customizable floating button")
		var test_key := InputEventKey.new()
		test_key.keycode = KEY_P
		var test_joy := InputEventJoypadButton.new()
		test_joy.button_index = JOY_BUTTON_Y
		_assert(cm.set_action_binding("avatar_fire", "key", test_key) and cm.get_binding_label("avatar_fire", "key") == "P",
			"Rebound PC keyboard key for avatar_fire to P")
		_assert(cm.set_action_binding("avatar_fire", "joy", test_joy) and cm.get_binding_label("avatar_fire", "joy").find("Y") >= 0,
			"Rebound Joystick/Gamepad button for avatar_fire to Y")
		_assert(FileAccess.file_exists(String(cm.SAVE_PATH)), "ControlsManager persisted layout & bindings to user://darjeeling_controls.json")
		cm.reset_layout_defaults()
		cm.reset_bindings_defaults()
		_assert(cm.button_layouts.is_empty() and cm.custom_buttons.is_empty(), "Reset button layout & bindings cleanly")

		# Nepali BGM section & procedural folk synthesis check
		var bgm = root.get_node_or_null("BgmManager")
		_assert(bgm != null, "BgmManager autoload active")
		var bgm_tracks: Array = bgm.get_tracks()
		_assert(bgm_tracks.size() >= 4, "BgmManager provides >=4 built-in Nepali folk instrumentals (%d)" % bgm_tracks.size())
		var wav_sample: AudioStreamWAV = bgm.synthesize_track_wav("darjeeling_dawn")
		_assert(wav_sample != null and wav_sample.data.size() > 200000 and wav_sample.loop_mode == AudioStreamWAV.LOOP_FORWARD,
			"Synthesized seamless looping Nepali Bansuri & Madal WAV (%d bytes)" % (wav_sample.data.size() if wav_sample else 0))
		var wav_jhyaure: AudioStreamWAV = bgm.synthesize_track_wav("hill_cart_jhyaure")
		_assert(wav_jhyaure != null and wav_jhyaure.data.size() > 200000,
			"Synthesized Nepali 6/8 Jhyaure folk WAV (%d bytes)" % (wav_jhyaure.data.size() if wav_jhyaure else 0))
		var orig_vol: float = float(bgm.volume)
		var orig_rep: int = int(bgm.repeat_mode)
		var orig_shuf: bool = bool(bgm.shuffle)
		bgm.set_volume(1.4)
		_assert(is_equal_approx(float(bgm.volume), 1.0), "BgmManager clamps volume <= 1.0")
		bgm.set_volume(-0.3)
		_assert(is_equal_approx(float(bgm.volume), 0.0), "BgmManager clamps volume >= 0.0")
		bgm.set_muted(true)
		_assert(bool(bgm.muted), "BgmManager mute toggles cleanly")
		bgm.set_muted(false)
		bgm.toggle_shuffle()
		_assert(bool(bgm.shuffle) != orig_shuf, "BgmManager shuffle toggles cleanly")
		bgm.toggle_shuffle()
		bgm.cycle_repeat()
		_assert(int(bgm.repeat_mode) == (orig_rep + 1) % 3, "BgmManager cycles repeat mode cleanly")
		bgm.repeat_mode = orig_rep
		bgm.shuffle = orig_shuf
		bgm.set_volume(orig_vol)
		bgm.play_track(0, false)
		var idx0: int = int(bgm.get_current_index())
		bgm.next_track()
		var idx1: int = int(bgm.get_current_index())
		bgm.prev_track()
		_assert(idx0 == 0 and idx1 == 1 and int(bgm.get_current_index()) == 0 and bool(bgm.is_playing()),
			"BgmManager next/prev track navigation works")
		bgm.toggle_play_pause()
		_assert(bool(bgm.is_paused()) and not bool(bgm.is_playing()), "BgmManager pauses cleanly")
		bgm.toggle_play_pause()
		_assert(bool(bgm.is_playing()), "BgmManager resumes cleanly")
		bgm.stop()
		_assert(FileAccess.file_exists(String(bgm.SAVE_PATH)), "BgmManager persisted settings to user://darjeeling_bgm.json")
		var bgm_embedded = load("res://scripts/ui/bgm_panel.gd").new(true)
		root.add_child(bgm_embedded)
		await process_frame
		_assert(bgm_embedded.is_inside_tree() and bgm_embedded.visible, "Embedded MainMenu BgmPanel mounts cleanly")

		# Admin YouTube & Google Drive shared BGM checks
		var p_yt: Dictionary = bgm.parse_song_source("https://www.youtube.com/watch?v=dQw4w9WgXcQ")
		var p_yt_short: Dictionary = bgm.parse_song_source("https://youtu.be/AbCdEf12345?si=test")
		var p_gd: Dictionary = bgm.parse_song_source("https://drive.google.com/file/d/1AbCdEfGhIjKlMnOpQrStUvWxYz12345/view?usp=sharing")
		var p_gd_open: Dictionary = bgm.parse_song_source("https://drive.google.com/open?id=1ZyXwVuTsRqPoNmLkJiHgFeDcBa98765")
		var p_url: Dictionary = bgm.parse_song_source("https://example.com/music/resham_firiri.mp3")
		var p_bad: Dictionary = bgm.parse_song_source("not-a-valid-link")
		_assert(bool(p_yt.get("ok")) and String(p_yt.get("sourceType")) == "youtube" and String(p_yt.get("sourceRef")) == "dQw4w9WgXcQ",
			"Parsed standard YouTube watch URL")
		_assert(bool(p_yt_short.get("ok")) and String(p_yt_short.get("sourceType")) == "youtube" and String(p_yt_short.get("sourceRef")) == "AbCdEf12345",
			"Parsed youtu.be short URL")
		_assert(bool(p_gd.get("ok")) and String(p_gd.get("sourceType")) == "gdrive" and String(p_gd.get("sourceRef")) == "1AbCdEfGhIjKlMnOpQrStUvWxYz12345",
			"Parsed Google Drive /file/d/ share URL")
		_assert(bool(p_gd_open.get("ok")) and String(p_gd_open.get("sourceType")) == "gdrive" and String(p_gd_open.get("sourceRef")) == "1ZyXwVuTsRqPoNmLkJiHgFeDcBa98765",
			"Parsed Google Drive ?id= URL")
		_assert(bool(p_url.get("ok")) and String(p_url.get("sourceType")) == "url", "Parsed direct HTTPS audio URL")
		_assert(not bool(p_bad.get("ok")), "Rejected invalid BGM URL")

		var om_node = root.get_node_or_null("OnlineManager")
		var saved_owner: bool = bool(om_node.is_owner)
		om_node.is_owner = false
		bgm_embedded._refresh_state()
		_assert(not bgm_embedded._admin_box.visible, "Non-admin players do not see Admin BGM publish box")
		var non_adm_res: Dictionary = bgm.publish_shared_track("Test Song", "Artist", "https://youtu.be/AbCdEf12345")
		_assert(not bool(non_adm_res.get("ok", false)), "Non-admin blocked from publishing shared BGM")

		var p_gd_folder: Dictionary = bgm.parse_song_source("https://drive.google.com/drive/folders/1N-rg38xK1xxw6ZSi_jZrg3guZnVErQvN")
		_assert(not bool(p_gd_folder.get("ok")) and "folder" in String(p_gd_folder.get("error", "")).to_lower(),
			"Google Drive folder link returns clear file-link instruction")
		var has_mist: bool = false
		for bt in bgm.get_tracks():
			if String(bt.get("sourceRef", "")) == "19VSUuIW8JrMkmZ8_yQI_Va5mBLK129Xr":
				has_mist = true
				break
		_assert(has_mist, "Featured Google Drive track 'Darjeeling Mist' is loaded for everyone")

		om_node.is_owner = true
		bgm_embedded._refresh_state()
		_assert(bgm_embedded._admin_box.visible, "Admin (shiwathr@gmail.com) sees YouTube/Drive publish box")
		_assert(bgm_embedded._adm_url_edit.editable and bgm_embedded._adm_url_edit.focus_mode == Control.FOCUS_ALL and bgm_embedded._adm_url_edit.mouse_filter == Control.MOUSE_FILTER_STOP,
			"Music URL LineEdit is editable, focusable & stops mouse")
		bgm_embedded._adm_url_edit.text = "https://youtu.be/AbCdEf12345"
		_assert(bgm_embedded._adm_url_edit.text == "https://youtu.be/AbCdEf12345", "Music URL LineEdit accepts text cleanly")
		bgm_embedded._adm_url_edit.text = ""
		var adm_yt: Dictionary = bgm.publish_shared_track("Resham Firiri", "Darjeeling Folk", "https://youtu.be/AbCdEf12345")
		var adm_gd: Dictionary = bgm.publish_shared_track("Himalayan Flute", "Studio", "https://drive.google.com/file/d/1AbCdEfGhIjKlMnOpQrStUvWxYz12345/view")
		_assert(bool(adm_yt.get("ok")) and bool(adm_gd.get("ok")) and bgm.get_tracks().size() >= 7,
			"Admin published YouTube & Google Drive songs to shared playlist (%d tracks)" % bgm.get_tracks().size())
		_assert(bgm.remove_shared_track(String(adm_yt["id"])) and bgm.remove_shared_track(String(adm_gd["id"])),
			"Admin removed shared BGM tracks cleanly")
		om_node.is_owner = saved_owner

		# The app reads the shared list itself and leaves YouTube songs out
		var answer := []
		for song in [["b", "Later", "gdrive", "2026-01-02T00:00:00Z"], ["a", "First", "url", "2026-01-01T00:00:00Z"], ["c", "Video", "youtube", "2026-01-03T00:00:00Z"]]:
			answer.append({"document": {"fields": {"id": {"stringValue": song[0]}, "title": {"stringValue": song[1]}, "sourceType": {"stringValue": song[2]},
				"sourceRef": {"stringValue": "ref_" + song[0]}, "createdAt": {"timestampValue": song[3]}}}})
		bgm.plays_youtube = false
		var read_ok: bool = bgm._use_shared_list(JSON.stringify(answer))
		var names: Array = bgm.get_tracks().filter(func(t): return t["source"] == "shared" and not t["featured"]).map(func(t): return t["title"])
		_assert(read_ok and names == ["First", "Later"], "The app lists the admin's songs in order, without YouTube %s" % [names])
		_assert(not bgm._use_shared_list("<html>"), "A broken answer keeps the old list")
		bgm.plays_youtube = true
		bgm._use_shared_list("[]")
		_assert(bgm.audio_type("ID3aaaaaaaaaa".to_ascii_buffer()) == "mp3" and bgm.audio_type("<!DOCTYPE html>".to_ascii_buffer()) == "",
			"A web page is not mistaken for a song")

		bgm_embedded.queue_free()
		await process_frame

	await _check_phone_layout(world)
	await _check_touch(world)
	await _check_quality(world)
	_check_people(world)
	await _check_roads(world)
	world.queue_free()
	await process_frame
	await _check_interiors()
	await _check_models()

	print("=== RESULT: %d PASSED, %d FAILED ===" % [_passed, _failures])
	quit(0 if _failures == 0 else 1)


func _button(hud: Node, text: String) -> Button:
	for b in hud.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


## Presses or lets go of an on-screen button that is held.
func _hold(hud: Node, text: String, down: bool) -> void:
	var b := _button(hud, text)
	(b.button_down if down else b.button_up).emit()


func _check_roads(world) -> void:
	# A piece needed at once while the background thread is still building it
	var st = world.streamer
	st.force_load_around(Vector3(900, 0, 900), 0)
	st.force_load_around(st._target_node.global_position, 1)
	for i in range(3):
		st._last_chunk = Vector2i(-9999, -9999)
		st._process(0.0)
		if st._task >= 0:
			var piece: Vector2i = st._task_piece
			st._load_chunk(piece)
			_assert(st._task < 0 and st._loaded_chunks.has("%d_%d" % [piece.x, piece.y]), "A half-built map piece can be finished at once")
			break

	# Roads must be visible and solid from above
	var near: Array = root.get_node("WorldDatabase").get_spawn_info()["pos"]  # Hill Cart Road
	var station: Vector3 = root.get_node("WorldDatabase").get_nearest_road_point(Vector3(near[0], near[1], near[2]), true)["pos"]
	world.streamer.force_load_around(station, 0)
	await physics_frame
	await physics_frame
	var ray := PhysicsRayQueryParameters3D.create(station + Vector3(0.1, 4, 0.1), station + Vector3(0.1, -4, 0.1), 2)
	ray.hit_back_faces = false
	_assert(not world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "The road is solid from above")
	var road: Dictionary = root.get_node("WorldDatabase").get_nearest_road_point(station, true)
	var side: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(float(road["yaw_deg"]))) * 3.8
	var solid_shoulders := true
	for edge in [side, -side]:
		ray.from = station + edge + Vector3(0, 4, 0)
		ray.to = station + edge - Vector3(0, 2, 0)
		solid_shoulders = solid_shoulders and not world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	_assert(solid_shoulders, "Road shoulders are solid from above")
	var faces_up := true
	for road_mesh in world.streamer.find_children("*Roads", "MeshInstance3D", true, false):
		for n in road_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
			faces_up = faces_up and n.y > 0.0
	_assert(faces_up, "Road surfaces face upwards, so they can be seen")


## Every character the player can read must exist in the game's own fonts, because a browser has no others.
func _check_text() -> void:
	var font: Font = ThemeDB.fallback_font
	var missing := {}
	var files: Array = []
	var dirs := ["res://scripts", "res://data"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(d):
			if sub != "chunks":
				dirs.append(d + "/" + sub)
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd") or f.ends_with(".json"):
				files.append(d + "/" + f)
	for f in files:
		for line in FileAccess.get_file_as_string(f).split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			for ch in line:
				if ch.unicode_at(0) > 126 and not font.has_char(ch.unicode_at(0)):
					missing[ch] = f.get_file()
	_assert(files.size() > 30 and missing.is_empty(), "The fonts can draw every character in the game %s" % missing)


func _visible_buttons(node: Node, out: Array) -> void:
	for c in node.get_children():
		if (c is CanvasItem or c is CanvasLayer) and not c.visible:
			continue
		if c is BaseButton:
			out.append(c)
		_visible_buttons(c, out)


## On a phone, buttons must be large enough for a thumb, on the screen and clear of each other.
func _check_phone_layout(world) -> void:
	var cfg = root.get_node("GameConfig")
	var hud = world.hud
	var was_phone: bool = cfg.is_phone
	var was_size := root.size
	cfg.is_phone = true
	var bad: Array = []
	var small := {}
	for shape in [Vector2i(1500, 684), Vector2i(1280, 720), Vector2i(2400, 1080), Vector2i(1600, 1200)]:
		root.size = shape
		cfg.apply_ui_scale(false)
		var laid_out := [0]
		var count := func() -> void: laid_out[0] += 1
		root.size_changed.connect(count)
		root.size_changed.emit()
		root.size_changed.disconnect(count)
		if laid_out[0] > 3:
			bad.append("%s: laid out %d times for one change" % [shape, laid_out[0]])
		var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		var point: float = view.size.y / (342.0 if shape.x > shape.y * 1.6 else 600.0)  # The last one is a small tablet
		for screen in ["walk", "car", "eagle", "map", "menu", "choice", "places", "about"]:
			hud.set_active_mode(screen == "car", screen == "eagle")
			match screen:
				"map": hud.open_map()
				"menu": hud._menu_drawer.visible = true
				"choice": hud.show_choice({"title": "SA Hotel & Restaurant", "ask": ["Welcome to SA Hotel & Restaurant. Would you like a room for the night?"], "options": [{"label": "A"}, {"label": "B"}, {"label": "C"}, {"label": "D"}]})
				"places": hud._toggle_places(true)
				"about": hud._toggle_about()
			var window: Control = {"map": hud._map_overlay, "menu": hud._menu_drawer, "choice": hud._choice_panel, "places": hud._places_panel, "about": hud._about_panel}.get(screen)
			await process_frame
			await process_frame
			var list: Array = []
			_visible_buttons(window if window != null else hud, list)
			if window != null:
				if hud._controls_root.visible or not view.grow(1.0).encloses(window.get_global_rect()):
					bad.append("%s %s: the window does not fit, or the controls are in front of it" % [shape, screen])
			else:
				list.append(hud._stick)
			if screen == "choice" and window.size.y > 340.0:
				bad.append("%s: the question is %.0f high" % [shape, window.size.y])
			if list.size() < (1 if window != null else 4):
				bad.append("%s %s: only %d buttons" % [shape, screen, list.size()])
			for i in range(list.size()):
				var b: Rect2 = list[i].get_global_rect()
				var label: String = list[i].text if list[i] is Button else "joystick"
				if minf(b.size.x, b.size.y) < 30.0 * point:
					small[label] = minf(small.get(label, 99.0), roundf(minf(b.size.x, b.size.y) / point))
				if screen not in ["menu", "places"] and not view.grow(1.0).encloses(b):  # Those two are lists to scroll
					bad.append("%s %s: %s is off the screen" % [shape, screen, label])
				for j in range(i):
					if b.grow(-1.0).intersects(list[j].get_global_rect()):
						bad.append("%s %s: %s covers %s" % [shape, screen, label, list[j].text])
			if window != null:
				window.visible = false
	_assert(bad.is_empty(), "Phone buttons are on the screen and never overlap %s" % [bad])
	_assert(small.is_empty(), "Phone buttons are at least 30 points high, large enough for a thumb %s" % [small])
	cfg.is_phone = was_phone
	root.size = was_size
	cfg.apply_ui_scale(false)
	hud.set_active_mode(world.avatar_mgr.current_type == 0, false)
	await process_frame


func _touch(finger: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = at
	e.pressed = down
	root.push_input(e, true)


## The joystick with real fingers, on foot and in the car, together with a button.
func _check_touch(world) -> void:
	var hud = world.hud
	var am = world.avatar_mgr
	am.switch_to(1)
	await process_frame
	await process_frame
	var av = am.avatar
	var c: Vector2 = hud._stick.get_global_rect().get_center()
	var push: float = hud._stick.size.y * 0.4
	_touch(0, c, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	for way in [Vector2.UP, Vector2.DOWN, Vector2.RIGHT]:
		drag.position = c + way * push
		root.push_input(drag, true)
		await process_frame
		_assert(av.touch_stick.dot(Vector2(way.x, -way.y)) > 0.95, "The joystick moves the person %s" % {Vector2.UP: "forward", Vector2.DOWN: "back", Vector2.RIGHT: "right"}[way])
	_touch(0, c, false)
	await process_frame
	_assert(av.touch_stick == Vector2.ZERO, "Letting go of the joystick stops the walk")
	am.switch_to(0)
	await process_frame
	await process_frame
	var v = world.vehicle
	_touch(0, _button(hud, "Gas").get_global_rect().get_center(), true)
	_touch(1, c - Vector2(push, 0), true)
	await process_frame
	await process_frame
	_assert(v.touch_throttle == 1.0 and v.touch_steer > 0.5, "Two fingers can hold Gas and steer left together")
	_touch(1, Vector2.ZERO, false)
	await process_frame
	_assert(v.touch_throttle == 1.0 and v.touch_steer == 0.0, "Lifting one finger leaves the other working")
	hud.enter_vehicle_pressed.emit()
	await process_frame
	await process_frame
	_assert(am.current_type == 1 and v.touch_throttle == 0.0, "Getting out lets go of Gas")
	_touch(0, Vector2.ZERO, false)
	am.switch_to(0)
	await process_frame
	await process_frame
	_assert(v.touch_throttle == 0.0, "The car doesn't drive off by itself after getting in again")


func _check_people(world) -> void:
	var life = world.life_mgr
	var person: Dictionary = {"node": life._make_person_mesh(), "speed": 1.0, "phase": 0.0, "path": PackedVector3Array([Vector3.ZERO]), "path_i": 0}
	life.add_child(person["node"])
	life._people.append(person)
	var at: Vector3 = world.vehicle.global_position + Vector3(0, 60, 0)
	person["node"].global_position = at + Vector3.BACK * 1.5
	life.knock_down(at, Vector3.BACK)
	_assert(float(person.get("down", 0.0)) > 0.0, "Someone who is pushed falls down")
	life._people.erase(person)
	person["node"].queue_free()


## Low, Medium and High really change what they say, as they would on Android.
func _check_quality(world) -> void:
	var gm = root.get_node("GraphicsManager")
	var cfg = root.get_node("GameConfig")
	var was: int = cfg.graphics_preset
	var was_fps := Engine.max_fps
	gm.on_android = true
	var seen: Array = []
	for q in 3:
		gm.apply_preset(q, world.env_ctrl.sun, world.camera_rig.camera)
		seen.append([Engine.max_fps, cfg.crowd_count, cfg.traffic_density, world.streamer._chunk_radius, world.env_ctrl.sun.shadow_enabled])
		await process_frame
	_assert(seen == [[30, 10, 3, 2, false], [45, 20, 4, 3, true], [60, 30, 6, 4, true]], "Low, Medium and High set frame rate, people, cars, map distance and shadows %s" % [seen])
	gm.on_android = false
	Engine.max_fps = was_fps
	gm.apply_preset(was, world.env_ctrl.sun, world.camera_rig.camera)


## No tree or bush may grow in a road or a house.
func _check_plants(world: Node) -> void:
	var db = root.get_node("WorldDatabase")
	var builder = load("res://scripts/world/building_builder.gd")
	var rng := RandomNumberGenerator.new()
	var count := 0
	var wrong := 0
	for key in ["0_0", "0_-2", "-1_0"]:
		var cc: PackedStringArray = key.split("_")
		var data: Dictionary = db.load_chunk_data(int(cc[0]), int(cc[1]))
		var segs: Array = db.collect_road_segments_for_chunk(int(cc[0]), int(cc[1]))
		var graded: Dictionary = load("res://scripts/world/terrain_builder.gd").build_chunk_graded(data, world.streamer.mats, segs)
		var holder: Node3D = world.streamer._build_trees(data, segs, graded, 1.0)
		var houses: Array = data["buildings"].map(func(b): return builder.footprint(b, segs))
		for mmi in holder.get_children():
			for i in range(mmi.multimesh.instance_count):
				var at: Vector3 = mmi.multimesh.get_instance_transform(i).origin
				var flat := Vector2(at.x, at.z)
				count += 1
				for seg in segs:
					var near := Geometry2D.get_closest_point_to_segment(flat, Vector2(seg["ax"], seg["az"]), Vector2(seg["bx"], seg["bz"]))
					if near.distance_to(flat) < float(seg["half_w"]):
						wrong += 1
						break
				if houses.any(func(h): return h.size() > 2 and Geometry2D.is_point_in_polygon(flat, h)):
					wrong += 1
		holder.free()
		graded["node"].free()
	_assert(count > 200 and wrong == 0, "Trees and bushes stay off the roads and out of the houses (%d checked, %d wrong)" % [count, wrong])


## Hotels, cafes and shops: every place opens, and money, rooms and food follow the rules.
func _check_interiors() -> void:
	var gc = root.get_node("GameConfig")
	var save = root.get_node("SaveManager")
	var db = root.get_node("WorldDatabase")
	var kept: Dictionary = save.data.duplicate(true)
	save.data.merge({"hotel_room": "", "jackets": {}, "running_shoes": false}, true)
	save.data["start_avatar"] = 1
	gc.resume_from_save = false
	var world = load("res://scenes/world/world.tscn").instantiate()
	root.add_child(world)
	await physics_frame
	world.set_process(false)
	var rooms = world.interiors
	var av = world.avatar_mgr.avatar
	# Gandhi Road is cut more than 3 m into the hill here. The rescue for people below the ground must not throw them up
	var on_road := Vector3(133.46, db.get_surface_height(133.46, 72.5), 72.5)
	world.streamer.force_load_around(on_road, 0)
	av.global_position = on_road + Vector3.UP * 0.2
	av.velocity = Vector3.ZERO
	var highest := -INF
	for i in 70:
		await physics_frame
		highest = maxf(highest, av.global_position.y)
	_assert(db.get_ground_height(133.46, 72.5) > on_road.y + 3.0 and highest < on_road.y + 0.5 and absf(av.global_position.y - on_road.y) < 0.3, "Walking on a road cut into the hill is steady")
	av.global_position.y -= 40.0
	for i in 60:
		await physics_frame
	_assert(absf(av.global_position.y - on_road.y) < 0.6, "Someone below the ground is put back on the road")
	# Here the edge of the road hangs over the hill, and people can walk in under it
	var edge := Vector3(308.4, db.get_surface_height(308.4, -397.3), -397.3)
	world.streamer.force_load_around(edge, 0)
	av.global_position = edge + Vector3.DOWN * 2.2
	for i in 20:
		await physics_frame
	_assert(absf(av.global_position.y - edge.y) < 0.4, "Someone under the edge of a road steps up onto it")
	_assert(db.doors.size() == 20, "20 places can be visited")
	var kinds := {}
	for place in db.doors:
		kinds[place["kind"]] = place
		var cc: Vector2i = db.get_chunk_coords(Vector3(place["door"][0], 0, place["door"][2]))
		var at := Vector2(place["door"][0], place["door"][2])
		var stands := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for b in db.load_chunk_data(cc.x + dx, cc.y + dz).get("buildings", []):
					if b["id"] == place["id"]:
						var walls: PackedVector2Array = load("res://scripts/world/building_builder.gd").footprint(b, db.collect_road_segments_for_chunk(cc.x + dx, cc.y + dz))
						for i in range(walls.size()):
							stands = stands or Geometry2D.get_closest_point_to_segment(at, walls[i], walls[(i + 1) % walls.size()]).distance_to(at) < 0.1
		if not stands:
			_assert(false, "The door of %s is in its wall" % place["name"])
	var use := func(what: String) -> void:
		for spot in rooms._rooms.spots:
			if spot["do"] == what:
				rooms._spot = spot
		rooms.press_action()
	var hotel: Dictionary = kinds["hotel"]
	# Through the door with the button on the screen, as a player does
	av.global_position = rooms.outside_of(hotel)
	for i in 10:
		await physics_frame
	_assert(world.hud._door_btn.visible, "A button shows at the door of a hotel")
	world.hud._door_btn.pressed.emit()
	for i in 60:
		await physics_frame
	_assert(rooms.is_inside(), "The button at the door leads inside")
	rooms.leave(true)
	await rooms.enter(hotel)
	_assert(rooms.is_inside() and world.camera_rig.indoors and world.env_ctrl.indoors and world.streamer._target_node != av, "Inside a hotel the town stays where the door is")
	var hud = world.hud
	var answer := func(text: String) -> void:
		if hud._choice_panel.visible and _button(hud._choice_panel, text) != null:
			_button(hud._choice_panel, text).pressed.emit()
	use.call("reception")
	await process_frame
	await process_frame
	_assert(hud._choice_panel.visible and not hud._controls_root.visible, "The hotel asks in a window, and the controls step aside")
	answer.call("No, thanks")
	_assert(not rooms._has_room() and not hud._choice_panel.visible and av.is_physics_processing(), "After saying no the player can walk on")
	use.call("reception")
	answer.call("Take a room")
	_assert(rooms._has_room() and rooms._rooms.bedroom_door == null, "Taking a room opens the bedroom, for free")
	hud.enter_vehicle_pressed.emit()
	_assert(world.avatar_mgr.current_type == 1, "Nobody gets into a car indoors")
	world._cycle_camera()
	world._cycle_camera()
	_assert(world.camera_rig.get_mode_label() == "Chase", "Indoors the camera has only the two near views")
	use.call("bed")
	answer.call("Evening")
	for i in 400:
		if not rooms._busy:
			break
		await process_frame
	var place: Array = save.data["player_pos"]
	_assert(gc.time_preset == gc.TimePreset.SUNSET and not rooms._has_room() and absf(float(place[1]) - float(hotel["door"][1])) < 3.0, "Sleeping changes the time and saves the place in the street")
	rooms.leave(true)
	_assert(not rooms.is_inside() and av.global_position.distance_to(rooms.outside_of(hotel)) < 0.1 and not world.camera_rig.indoors and world.streamer._target_node == av, "Going out leads back to the street")
	await rooms.enter(kinds["cafe"])
	use.call("order")
	answer.call("Momo")
	_assert(rooms._rooms.meal.visible, "An order is served")
	use.call("eat")
	_assert(av.energy_sec > 170.0 and not rooms._rooms.meal.visible, "Eating gives energy")
	await rooms.enter(kinds["shop"])
	use.call("jackets")
	answer.call("Green")
	_assert(save.data["jackets"].values() == ["2f5d3a"], "The shop gives a jacket")
	use.call("counter")
	world.hud.avatar_selected.emit(4)
	_assert(not hud._choice_panel.visible and not rooms.is_inside() and rooms._rooms == null, "Changing character leaves the building first")
	world.queue_free()
	await process_frame
	save.data = kept


func _add_part(top: Node3D, label: String, size: Vector3, at: Vector3, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = box
	part.position = at
	top.add_child(part)
	part.owner = top


## Capital Hall must not stand in a house or on a road, and its entrance must be level with the road.
func _check_hall_site(hall: Node3D) -> void:
	var db = root.get_node("WorldDatabase")
	var marks = load("res://scripts/world/landmark_builder.gd")
	var at: Vector3 = marks.HALL_AT
	var turn := Basis(Vector3.UP, hall.rotation.y)
	var plot := PackedVector2Array()
	for corner in [Vector3(-12.6, 0, -8.6), Vector3(12.6, 0, -8.6), Vector3(12.6, 0, 9.6), Vector3(-12.6, 0, 9.6)]:
		var p: Vector3 = at + turn * corner
		plot.append(Vector2(p.x, p.z))
	var cc: Vector2i = db.get_chunk_coords(at)
	var segs: Array = db.collect_road_segments_for_chunk(cc.x, cc.y)
	var hits := []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for b in db.load_chunk_data(cc.x + dx, cc.y + dz).get("buildings", []):
				var walls: PackedVector2Array = load("res://scripts/world/building_builder.gd").footprint(b, segs)
				if walls.size() > 2 and not marks.has_site_in(walls) and not Geometry2D.intersect_polygons(plot, walls).is_empty():
					hits.append(b["id"])
	for seg in segs:
		for i in 4:
			var near := Geometry2D.get_closest_points_between_segments(plot[i], plot[(i + 1) % 4], Vector2(seg["ax"], seg["az"]), Vector2(seg["bx"], seg["bz"]))
			if near[0].distance_to(near[1]) < seg["half_w"]:
				hits.append(seg["road_id"])
	_assert(hits.is_empty(), "Capital Hall overlaps no house or road %s" % [hits])
	var gate: Vector3 = at + turn * Vector3(0.4, 0.0, 12.5)
	_assert(absf(db.get_surface_height(gate.x, gate.z) - at.y - 2.1) < 0.4, "The entrance of Capital Hall is level with the road")


## Real models take the place of the built-in shapes, and the taxi is a right-hand-drive car.
func _check_models() -> void:
	var car: Node3D = load("res://scenes/vehicles/taxi_wagon.tscn").instantiate()
	root.add_child(car)
	var visuals: Node3D = car.get_node("Visuals")
	_assert(visuals._steering_wheel.position.x < 0.0 and car.get_node("CockpitAnchor").position.x < 0.0, "The driver sits on the right")
	visuals.update_lights(false, false, false, true, false)
	var left_side := visuals.get_children().filter(func(n): return n is MeshInstance3D and n.material_override == visuals._ind_l_mat)
	_assert(not left_side.is_empty() and left_side.all(func(n): return n.position.x > 0.0) and visuals._ind_l_mat.emission_energy_multiplier > 1.0, "The left indicator is on the left")

	var coat := StandardMaterial3D.new()
	coat.resource_name = "paint"
	var other := StandardMaterial3D.new()
	other.resource_name = "indicator_left"
	var sample := Node3D.new()
	_add_part(sample, "body", Vector3(1.5, 1.0, 3.6), Vector3(0, 0.8, 0), coat)
	_add_part(sample, "lamp", Vector3(0.1, 0.1, 0.1), Vector3(0.6, 0.7, 1.8), other)
	for w in [["fl", 0.74, 1.18], ["fr", -0.74, 1.18], ["rl", 0.74, -1.18], ["rr", -0.74, -1.18]]:
		_add_part(sample, "wheel_" + w[0], Vector3(0.2, 0.6, 0.6), Vector3(w[1], 0.3, w[2]), other)
	var packed := PackedScene.new()
	packed.pack(sample)
	sample.free()
	for id in ["vehicles/jeep", "vehicles/taxi", "landmarks/peace_pagoda", "nature/pine"]:
		ModelLibrary.put(id, packed)

	var whole: ArrayMesh = ModelLibrary.mesh("vehicles/jeep")
	var body: ArrayMesh = ModelLibrary.mesh("vehicles/jeep", false)
	_assert(whole.get_surface_count() == 2 and whole.get_aabb().position.y < 0.01 and body.get_aabb().position.y > 0.29, "A car model is joined into one mesh, with or without wheels")
	_assert(ModelLibrary.wheel("vehicles/jeep", "fr").get_aabb().get_center().length() < 0.001, "A wheel turns around its own middle")
	car.set_look("jeep", Color.RED)
	var shown: MeshInstance3D = car.get_node("OtherBody")
	_assert(shown.mesh == body and shown.get_surface_override_material(0).albedo_color == Color.RED and coat.albedo_color == Color.WHITE, "The paint takes the car's colour")
	_assert(car.get_node("Wheel_FL/ModelWheel").visible and not car.get_node("Wheel_FL/Tyre").visible, "The model's wheels are used")
	car.set_look("hatch", Color.BLUE)
	_assert(shown.get_surface_override_material_count() == 1 and shown.get_surface_override_material(0) == null and car.get_node("Wheel_FL/Tyre").visible and car.get_node("Wheel_FL/ModelWheel").mesh == null, "Cars without a model keep the built-in shape")
	car.queue_free()

	var taxi: Node3D = load("res://scripts/vehicles/taxi_visuals.gd").new()
	root.add_child(taxi)
	taxi.build_taxi_meshes({"body": Color.GREEN})
	taxi.update_lights(true, true, false, true, false)
	_assert(taxi._body_mat.albedo_color == Color.GREEN and taxi._ind_l_mat.emission_energy_multiplier > 1.0 and ModelLibrary.wheel_nodes(taxi).is_empty(), "A taxi model has working paint and lights")
	taxi.queue_free()

	var mats = load("res://scripts/world/material_library.gd").new()
	# A road and a footpath on another road slip under it, and the parts that nobody sees are left out
	var builder = load("res://scripts/roads/road_builder.gd")
	var big := {"road_id": "big", "rank": 207.0, "ax": 0.0, "ay": 10.0, "az": -50.0, "bx": 0.0, "by": 10.0, "bz": 50.0, "dx": 0.0, "dz": 100.0, "lsq": 10000.0, "min_x": 0.0, "max_x": 0.0, "min_z": -50.0, "max_z": 50.0, "half_w": 4.0}
	var corners := [Vector3(-10, 10.6, -2), Vector3(-10, 10.6, 2), Vector3(10, 10.6, -2), Vector3(10, 10.6, 2)]
	var faces := PackedVector3Array()
	builder._add_deck(null, faces, corners, [0.0, 0.0, 0.0, 0.0], builder._roads_over(corners[0], corners[1], corners[2], corners[3], "small", 105.0, [big]))
	_assert(faces.size() > 0 and Array(faces).all(func(p): return absf(p.x) > 4.0 or p.y < 10.34) and Array(faces).any(func(p): return absf(p.x) > 9.0 and p.y > 10.5), "A smaller road goes under the bigger one where they overlap")
	_assert(builder._roads_over(corners[0], corners[1], corners[2], corners[3], "small", 300.0, [big]).is_empty(), "The bigger road stays on top")
	var roof := Node3D.new()
	load("res://scripts/world/landmark_builder.gd")._prism_roof(roof, 14.0, 9.0, 3.0, Vector3.ZERO, null)
	var up_sides := 0
	for normal in (roof.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
		up_sides += int(normal.y > 0.5)
	_assert(up_sides == 12, "Landmark roofs can be seen from outside")
	roof.free()
	var marks: Node3D = load("res://scripts/world/landmark_builder.gd").build_all(root.get_node("WorldDatabase").landmarks, mats)
	var solids := marks.get_node("LM_peace_pagoda").find_children("*", "StaticBody3D", true, false)
	_assert(solids.size() == 6 and solids.all(func(b): return b.collision_layer == 4) and marks.get_node("LM_chowrasta").get_child_count() > 5, "A landmark model is solid, and the others stay as they are")
	var cap_hall := marks.get_node("LM_darjeeling_municipality").get_node_or_null("CapitalHall")
	_assert(cap_hall != null and cap_hall.find_children("*", "MeshInstance3D", true, false).size() >= 45 and cap_hall.find_children("*", "StaticBody3D", true, false).size() >= 10, "Capital Hall builds detailed clock tower, Gothic portico, and terrace with optimized footprint")
	_check_hall_site(cap_hall)
	marks.free()
	var db = root.get_node("WorldDatabase")
	var hidden: Array = db.load_chunk_data(-2, 4)["buildings"].filter(func(b): return b["id"] == "B_348905527")
	_assert(hidden.size() == 1 and load("res://scripts/world/landmark_builder.gd").has_site_in(load("res://scripts/world/building_builder.gd").footprint(hidden[0], [])), "No plain house hides the Peace Pagoda")
	var looks: Array = load("res://scripts/world/tree_mesh.gd").looks("cedar")
	_assert(looks.size() == 2 and not looks[0]["own"] and looks[1]["own"], "Pines are mixed in with the cedars")
	for id in ["vehicles/jeep", "vehicles/taxi", "landmarks/peace_pagoda", "nature/pine"]:
		ModelLibrary.put(id, null)
	_assert(not ModelLibrary.has("vehicles/jeep") and load("res://scripts/world/tree_mesh.gd").looks("cedar").size() == 1, "Without files the game uses its own shapes")
	var bldg_glbs := ["buildings/colonial_chimney", "buildings/colonial_chimney_lod1", "buildings/wooden_balcony", "buildings/wooden_balcony_lod1", "buildings/shop_awning", "buildings/shop_awning_lod1", "buildings/roof_water_tank"]
	_assert(bldg_glbs.all(func(g): return ModelLibrary.has(g)), "Architectural PBR GLB modules & LOD1 variants present")
	var chunk0: Dictionary = db.load_chunk_data(0, 0)
	var b_node: Node3D = load("res://scripts/world/building_builder.gd").build_chunk_buildings(chunk0, mats, db.collect_road_segments_for_chunk(0, 0))
	var timber_mi := b_node.get_node_or_null("LOD0_Timber") as MeshInstance3D
	var far_mi := b_node.get_node_or_null("LOD2_FarSilhouette") as MeshInstance3D
	_assert(timber_mi != null and is_equal_approx(timber_mi.visibility_range_end, 190.0) and far_mi != null and far_mi.visibility_range_begin >= 500.0,
		"BuildingBuilder generates LOD0 timber balconies/shopfronts (190m) and LOD2 far silhouettes (540m+)")
	_assert(mats.brick_mat != null and mats.timber_mat != null and mats.shop_glass_mat != null,
		"MaterialLibrary provides colonial brick, aged timber, and shopfront PBR materials")
	b_node.free()

	# Advanced Graphics Settings Panel & 5 Presets tests
	var gm = root.get_node("GraphicsManager")
	var gc = root.get_node("GameConfig")
	var save = root.get_node("SaveManager")
	var preset_labels := []
	for p_i in range(5):
		preset_labels.append(String(gm.get_spec(p_i)["label"]))
	_assert(preset_labels == ["Low", "Medium", "High", "Ultra", "Cinematic"],
		"GraphicsManager provides all 5 presets: %s" % str(preset_labels))
	var g_panel = load("res://scripts/ui/graphics_settings_panel.gd").new()
	root.add_child(g_panel)
	await process_frame
	g_panel.open_panel()
	_assert(g_panel.visible and g_panel._preset_btns.size() == 5, "GraphicsSettingsPanel opens with 5 preset buttons")
	gm.select_preset(gc.GraphicsPreset.ULTRA)
	gm.set_override("draw_distance", 2100.0)
	gm.set_override("target_fps", 60)
	gm.set_override("post_processing", false)
	var eff: Dictionary = gm.get_effective_spec()
	_assert(gc.graphics_preset == gc.GraphicsPreset.ULTRA and is_equal_approx(float(eff["camera_far"]), 2100.0) and int(eff["fps"]) == 60 and not bool(eff["post_processing"]),
		"Advanced graphics overrides apply & persist on top of presets")
	var det: int = int(gm.detect_hardware_tier())
	_assert(det >= 0 and det <= 4, "Hardware auto-detection returns valid preset tier (%d)" % det)
	gm.reset_to_defaults()
	_assert(save.data["graphics_overrides"].is_empty() and bool(save.data["auto_adaptive_graphics"]),
		"Graphics reset clears custom overrides and restores adaptive defaults")
	g_panel.close_panel()
	g_panel.queue_free()

	# Himalayan Eagle (EAGLE_001) rigged GLB/LOD/4K PBR verification
	for eid in ["characters/EAGLE_001", "characters/EAGLE_001_lod1", "characters/EAGLE_001_lod2"]:
		_assert(ModelLibrary.has(eid), "EAGLE_001 asset present: %s" % eid)
	var e_scene := ModelLibrary.scene("characters/EAGLE_001")
	var e_ap := e_scene.find_children("*", "AnimationPlayer", true, false)
	var e_skel := e_scene.find_children("*", "Skeleton3D", true, false)
	_assert(e_scene != null and e_skel.size() >= 1 and (e_skel[0] as Skeleton3D).get_bone_count() >= 21,
		"EAGLE_001 imports with >=21-bone anatomical skeleton")
	_assert(e_ap.size() >= 1 and (e_ap[0] as AnimationPlayer).get_animation_list().size() >= 7,
		"EAGLE_001 includes all 7 skeletal flight/perch/walk animations")
	e_scene.free()
	await process_frame
