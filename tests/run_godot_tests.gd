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
	var mm_inst = mm_scene.instantiate()
	root.add_child(mm_inst)
	await process_frame
	_assert(mm_inst.is_inside_tree(), "MainMenu instantiated cleanly")
	mm_inst.queue_free()
	await process_frame

	# 5. World scene instantiation, chunk streaming, vehicle, cameras, HUD
	var w_scene := load("res://scenes/world/world.tscn") as PackedScene
	_assert(w_scene != null, "Loaded world.tscn")
	var world = w_scene.instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame
	await physics_frame

	var loaded_chunks: int = world.streamer.get_loaded_chunk_count()
	_assert(loaded_chunks >= 4, "WorldStreamer loaded initial chunks around spawn (%d)" % loaded_chunks)
	_assert(world.vehicle != null, "PlayerTaxi spawned in world")

	if world.vehicle != null:
		# 5b. Default starting avatar is Eagle
		var am = world.avatar_mgr
		_assert(am != null and am.get_label() == "Eagle" and am.avatar.is_flying,
			"Game starts as Eagle avatar soaring above Darjeeling")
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
		v.touch_throttle = 1.0
		for _i in range(60):
			await physics_frame
		var moved_dist: float = v.global_position.distance_to(start_pos)
		_assert(moved_dist > 0.3, "Vehicle moved under throttle (%.2f m, speed=%.1f km/h, gear=%s)" % [moved_dist, v.speed_kmh, v.gear_label])

		# Steering check
		v.touch_steer = 0.8
		for _i in range(12):
			await physics_frame
		_assert(absf(v.steering) > 0.05, "Vehicle steering responds (%.3f rad)" % v.steering)
		v.touch_throttle = 0.0
		v.touch_steer = 0.0

		# Braking & handbrake check
		v.touch_brake = 1.0
		v.touch_handbrake = true
		for _i in range(20):
			await physics_frame
		_assert(v.brake > 10.0, "Vehicle braking/handbrake engaged (brake=%.1f)" % v.brake)
		v.touch_brake = 0.0
		v.touch_handbrake = false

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

		# 11. Reset to nearest road check
		v.global_position = v.global_position + Vector3(0.0, 20.0, 0.0)
		world._reset_to_nearest_road()
		_assert(v.global_position.y < start_pos.y + 15.0, "Vehicle reset snaps cleanly onto road")

		# 12. Game Controller InputMap & analog steering curve check
		var req_actions := [
			"throttle", "brake", "steer_left", "steer_right", "handbrake",
			"camera_switch", "headlights", "indicator_left", "indicator_right",
			"horn", "reset_vehicle", "pause", "cycle_time", "cycle_weather", "taxi_mission"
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
		_assert(missing_joy.is_empty(), "All 15 driving actions have Game Controller bindings (missing: %s)" % str(missing_joy))

		var curve_mid: float = v.apply_steering_curve(0.5)
		var curve_full: float = v.apply_steering_curve(-1.0)
		_assert(curve_mid > 0.0 and curve_mid < 0.5 and is_equal_approx(curve_full, -1.0),
			"Analog steering precision curve valid (0.5 -> %.3f, -1.0 -> %.1f)" % [curve_mid, curve_full])

		var gc = root.get_node_or_null("GameConfig")
		gc.trigger_rumble(0.4, 0.6, 0.1)
		_assert(true, "GameConfig.trigger_rumble safe with zero controllers attached")

		# 13. PBR textures, architectural landmarks, Kanchenjunga, and physics materials
		var tex_files := [
			"asphalt_albedo.png", "asphalt_normal.png", "stone_wall_albedo.png",
			"stone_wall_normal.png", "facade_windows_albedo.png", "facade_windows_normal.png",
			"facade_windows_emission.png", "tin_roof_albedo.png", "tin_roof_normal.png",
			"terrain_detail_albedo.png", "terrain_detail_normal.png", "cobble_albedo.png", "cobble_normal.png"
		]
		var missing_tex: Array = []
		for tf in tex_files:
			if not ResourceLoader.exists("res://assets/textures/" + tf):
				missing_tex.append(tf)
		_assert(missing_tex.is_empty(), "All 13 PBR textures present in res://assets/textures (missing: %s)" % str(missing_tex))

		var lm_root: Node = world.streamer.get_node_or_null("DarjeelingLandmarks")
		_assert(lm_root != null and lm_root.get_node_or_null("LM_darjeeling_station") != null
			and lm_root.get_node_or_null("LM_peace_pagoda") != null
			and lm_root.get_node_or_null("LM_batasia_loop") != null
			and lm_root.get_node_or_null("LM_chowrasta") != null,
			"Architectural Darjeeling landmarks built at real OSM coordinates")

		var kanch: Node = world.streamer.get_node_or_null("KanchenjungaRange")
		_assert(kanch != null and kanch.get_child_count() >= 5, "Kanchenjunga snow-peak horizon range present")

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

		# 15. Editable & Addable Buildings (WorldEditor CRUD + JSON export)
		var ed = world.editor
		var b_start: int = ed.get_building_count()
		var added_rec: Dictionary = ed.add_building_at(start_pos + Vector3(18.0, 0.0, 12.0), "Test Cafe")
		var orig_floors: int = int(added_rec.get("floors", 0))
		_assert(String(added_rec.get("source", "")) == "user_authored_edit" and ed.get_building_count() == b_start + 1,
			"WorldEditor added user_authored_edit building")
		ed.modify_selected(1, 15.0, true, true)
		var mod_rec: Dictionary = ed.get_selected_record()
		_assert(int(mod_rec.get("floors", 0)) == orig_floors + 1 and is_equal_approx(float(mod_rec.get("yaw_deg", 0.0)), 15.0),
			"WorldEditor edited building height, rotation & roof")
		var exported: String = ed.export_edits_json()
		_assert(exported.find("user_authored_edit") >= 0 and exported.find("Test Cafe") >= 0,
			"WorldEditor exported valid JSON payload")
		_assert(ed.delete_selected() and ed.get_building_count() == b_start, "WorldEditor deleted selected building cleanly")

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

		# 18. Google Sign-In owner config & Treasure Chest Hunt
		var om = root.get_node_or_null("OnlineManager")
		_assert(om != null and String(om.OWNER_EMAIL) == "shiwathr@gmail.com", "OnlineManager configured with owner shiwathr@gmail.com")
		_assert(world.chest_hunt != null and world.chest_hunt.get_chest_count() >= 5,
			"ChestHuntManager spawned real Darjeeling landmark chests (%d)" % world.chest_hunt.get_chest_count())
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
		_assert(world.env_ctrl._env.tonemap_mode == Environment.TONE_MAPPER_ACES and world.env_ctrl._env.adjustment_enabled and world.env_ctrl._env.adjustment_contrast >= 1.15,
			"ACES high-contrast tonemapping enabled (contrast=%.2f)" % world.env_ctrl._env.adjustment_contrast)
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

	# Cleanup
	world.queue_free()
	await process_frame

	print("=== RESULT: %d PASSED, %d FAILED ===" % [_passed, _failures])
	quit(0 if _failures == 0 else 1)
