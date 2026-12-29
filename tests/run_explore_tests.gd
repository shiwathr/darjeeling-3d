extends SceneTree
## Automated Verification Suite for DARJEELING 3D Exploration Platform.
## Verifies Explore-only world, Main Menu (Explore/Map/Places/About), 6 Eastern Himalayan regions,
## Search & Bookmarks, Camera Modes (Free/First-Person/Third-Person/Aerial), Terrain/Buildings/Landmarks,
## Graphics Presets, and absence of all gaming-only systems.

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
	print("\n=== DARJEELING 3D EXPLORE PLATFORM TEST SUITE ===")

	# 1. Geographic database & 6 Eastern Himalayan regions
	var wdb := root.get_node_or_null("WorldDatabase")
	_check("WorldDatabase loaded", wdb != null and wdb.is_loaded, "places=%d landmarks=%d" % [wdb.places.size(), wdb.landmarks.size()])

	var cat := load("res://scripts/geography/regions_catalog.gd")
	var regions: Array = cat.get_regions()
	_check("All 6 Eastern Himalayan regions present", regions.size() == 6)
	var reg_ids: Array[String] = []
	for r in regions:
		reg_ids.append(String(r["id"]))
	_check("Regions include Darjeeling, Kalimpong, Kurseong, Mirik, Siliguri, Eastern Himalayas",
		reg_ids.has("darjeeling") and reg_ids.has("kalimpong") and reg_ids.has("kurseong") and reg_ids.has("mirik") and reg_ids.has("siliguri") and reg_ids.has("eastern_himalayas"))

	var search_ch: Array = cat.search_locations("Chowrasta", "")
	_check("Search finds Chowrasta", search_ch.size() >= 1)
	var search_kal: Array = cat.search_locations("", "kalimpong")
	_check("Filter finds Kalimpong POIs", search_kal.size() >= 1)

	# 2. Bookmarking persistence
	var sm := root.get_node_or_null("SaveManager")
	var added: bool = sm.toggle_bookmark("poi_test_chowrasta", {"name": "Chowrasta", "world_pos": [0.0, 2.0, 0.0]})
	_check("Bookmark toggles ON", added and sm.is_bookmarked("poi_test_chowrasta"))
	var removed: bool = sm.toggle_bookmark("poi_test_chowrasta", {"name": "Chowrasta", "world_pos": [0.0, 2.0, 0.0]})
	_check("Bookmark toggles OFF", not removed and not sm.is_bookmarked("poi_test_chowrasta"))

	# 3. Main Menu scene loads with Explore | Map | Places | About
	var menu_scene := load("res://scenes/main/main_menu.tscn") as PackedScene
	var menu := menu_scene.instantiate()
	root.add_child(menu)
	await process_frame
	var btns: Array = menu.find_children("*", "Button", true, false)
	var btn_texts: Array[String] = []
	for b in btns:
		btn_texts.append((b as Button).text)
	_check("Main Menu has Explore, Map, Places, About navigation",
		btn_texts.has("Explore") and btn_texts.has("Map") and btn_texts.has("Places") and btn_texts.has("About"))
	_check("Main Menu has no game modes (Taxi/Story/Zombie/Garage)",
		not btn_texts.has("Garage") and not btn_texts.has("Zombie Defense") and not btn_texts.has("Leaderboard"))
	menu.queue_free()
	await process_frame

	# 4. World scene loads cleanly with Explore systems & zero game systems
	var world_scene := load("res://scenes/world/world.tscn") as PackedScene
	var world := world_scene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	_check("World has Explorer, CameraRig, WorldStreamer, EnvironmentController, HUD",
		world.get("explorer") != null and world.get("camera_rig") != null and world.get("streamer") != null and world.get("env_ctrl") != null and world.get("hud") != null)
	_check("World has NO game nodes (MissionManager/ZombieManager/TrafficManager/Vehicle)",
		world.get_node_or_null("MissionManager") == null and world.get_node_or_null("ZombieManager") == null and world.get_node_or_null("TrafficManager") == null and world.get_node_or_null("PlayerTaxi") == null)

	# 5. Camera mode cycling (Free Camera / First-Person / Third-Person / Aerial)
	var exp_node: Node3D = world.get("explorer")
	world.call("_apply_explore_camera_mode", 0)
	_check("Free Camera activates fly mode", exp_node.get("is_free_cam") == true)
	world.call("_apply_explore_camera_mode", 1)
	_check("First-Person disables fly mode", exp_node.get("is_free_cam") == false)
	world.call("_apply_explore_camera_mode", 3)
	_check("Aerial (Bird's-Eye) mode activates", world.get("camera_rig").current_mode == 3)

	# 6. Location selection & teleportation
	if search_ch.size() > 0:
		world.call("_on_location_selected", search_ch[0])
		_check("Location selection shows POI info card", world.get("hud").get("_poi_card").visible == true)

	# 7. Graphics presets intact
	var gm := root.get_node_or_null("GraphicsManager")
	_check("GraphicsManager has all 5 presets", gm != null and gm.PRESET_SPECS.size() == 5)

	# 8. Architectural Roof Physics
	var rp := load("res://scripts/world/roof_physics.gd")
	_check("All 7 roof materials defined", rp.ROOF_MAT_SPECS.size() == 7)
	for rt in range(7):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var faces := PackedVector3Array()
		rp.add_roof_geometry(st, faces, Vector3.ZERO, 8.0, 6.0, 3.0, 26.0, rt, 0.5)
		_check("RoofType %d (%s) generates geometry & collision" % [rt, rp.get_type_label(rt)], faces.size() >= 6)

	var dry_r: Dictionary = rp.compute_runoff_state(90.0, 26.0, rp.RoofMatType.CORRUGATED_METAL, 0.0, 4.5, 0.0)
	var heavy_r: Dictionary = rp.compute_runoff_state(90.0, 26.0, rp.RoofMatType.CORRUGATED_METAL, 220.0, 4.5, 0.0)
	_check("Rainwater runoff & gutter overflow physics", float(dry_r["discharge_ls"]) == 0.0 and float(heavy_r["discharge_ls"]) > 4.5 and bool(heavy_r["is_overflowing"]))

	var sc: Dictionary = world.get("_roof_showcase")
	var sc_root: Node3D = sc.get("root")
	_check("World spawns ArchitecturalRoofShowcase with collision, ribs, truss & downpipes",
		sc_root != null and sc_root.get_node_or_null("RoofCollision") != null and sc_root.get_node_or_null("InstancedRoofRibs") != null and sc_root.get_node_or_null("StructuralTruss") != null and sc.get("runoff_particles", []).size() == 2)
	world.call("_visit_roof_lab")
	_check("Roof Lab button teleports and opens inspector", String(world.get("hud").get("_poi_title").text) == "Architectural Roof Lab")

	world.queue_free()
	await process_frame

	print("\n=== RESULT: %d PASSED, %d FAILED ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
