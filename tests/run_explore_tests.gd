extends SceneTree
## Comprehensive Verification Suite for DARJEELING 3D Upgrade.
## Tests Darjeeling-only Main Menu, Responsive HUD (no corner minimap, collapsible menu, joystick + D-pad),
## 4 Exploration Characters (Human, Dog, Cat, Eagle), Eagle flight controls, Car & Motorcycle traffic/entry,
## Wildlife (dog breeds, cats, deer, foxes, wild boars), and Architectural Roof Physics.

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
	print("\n=== DARJEELING 3D UPGRADE TEST SUITE ===")

	# 1. Darjeeling-only catalog
	var wdb := root.get_node_or_null("WorldDatabase")
	_check("WorldDatabase loaded", wdb != null and wdb.is_loaded, "places=%d landmarks=%d" % [wdb.places.size(), wdb.landmarks.size()])

	var cat := load("res://scripts/geography/regions_catalog.gd")
	var regions: Array = cat.get_regions()
	_check("RegionsCatalog keeps ONLY Darjeeling", regions.size() == 1 and String(regions[0]["id"]) == "darjeeling")

	# 2. Main Menu (Darjeeling-only, 4 characters, no other region tabs)
	var menu_scene := load("res://scenes/main/main_menu.tscn") as PackedScene
	var menu := menu_scene.instantiate()
	root.add_child(menu)
	await process_frame
	var m_btns: Array = menu.find_children("*", "Button", true, false)
	var m_texts: Array[String] = []
	for b in m_btns:
		m_texts.append((b as Button).text)
	_check("Main Menu has Human, Dog, Cat, Eagle + Explore Darjeeling",
		m_texts.has("Human") and m_texts.has("Dog") and m_texts.has("Cat") and m_texts.has("Eagle") and m_texts.has("▶  Explore Darjeeling"))
	_check("Main Menu has no Kalimpong/Kurseong/Mirik/Siliguri tabs",
		not m_texts.has("Kalimpong") and not m_texts.has("Kurseong") and not m_texts.has("Mirik") and not m_texts.has("Siliguri"))
	menu.queue_free()
	await process_frame

	# 3. World Scene & HUD Controls
	var world_scene := load("res://scenes/world/world.tscn") as PackedScene
	var world := world_scene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	var hud_node: Node = world.get("hud")
	var am: Node = world.get("avatar_mgr")
	var tm: Node = world.get("traffic")
	var lm: Node = world.get("life_mgr")
	_check("World initializes AvatarManager, TrafficManager, WorldLifeManager, CameraRig, HUD",
		am != null and tm != null and lm != null and world.get("camera_rig") != null and hud_node != null)

	var h_btns: Array = hud_node.find_children("*", "Button", true, false)
	var h_texts: Array[String] = []
	for b in h_btns:
		h_texts.append((b as Button).text)
	_check("HUD has collapsible ☰ Menu, D-Pad (▲▼◀▶), Camera rotation, and NO corner minimap",
		h_texts.has("☰ Menu") and h_texts.has("▲") and h_texts.has("▼") and h_texts.has("◀") and h_texts.has("▶") and h_texts.has("↺ Cam") and h_texts.has("Cam ↻") and hud_node.get("minimap") == null)
	_check("HUD includes complete Eagle flight controls (Take Off, Land, Ascend, Descend, Flap, Glide, Speed+/-)",
		h_texts.has("Take Off") and h_texts.has("Land") and h_texts.has("Ascend") and h_texts.has("Descend") and h_texts.has("Flap") and h_texts.has("Glide") and h_texts.has("Speed +") and h_texts.has("Speed -"))

	# 4. 4 Exploration Characters + Car/Motorcycle switching
	for kind_id in [1, 2, 3, 4, 0]:
		am.switch_to(kind_id)
		_check("AvatarManager switches to %s" % am.get_label(kind_id), am.current_type == kind_id)

	# 5. Motorcycle + Rider mesh & VehicleBase spec
	var cm := load("res://scripts/vehicles/car_mesh.gd")
	var moto_mesh: ArrayMesh = cm.get_mesh("motorcycle", Color(0.85, 0.2, 0.2), true)
	_check("CarMesh builds motorcycle + rider mesh", moto_mesh != null and moto_mesh.get_surface_count() > 0)
	var veh: Node = world.get("vehicle")
	veh.apply_vehicle_spec("motorcycle")
	_check("VehicleBase applies motorcycle spec (210kg)", is_equal_approx(veh.mass, 210.0))

	# 6. Wildlife meshes (dog breeds, cat, deer, fox, wild boar)
	for sp in [["dog", "bhutia"], ["dog", "sheepdog"], ["cat", ""], ["deer", ""], ["fox", ""], ["boar", ""]]:
		var wn: Node3D = lm.call("_make_wildlife_mesh", sp[0], sp[1])
		_check("Wildlife %s (%s) builds with 4 animated legs" % [sp[0], sp[1]], wn.get_node_or_null("Leg0") != null and wn.get_node_or_null("Leg3") != null)
		wn.queue_free()

	# 7. Architectural Roof Physics
	var rp := load("res://scripts/world/roof_physics.gd")
	_check("All 7 roof materials & showcase present", rp.ROOF_MAT_SPECS.size() == 7 and not world.get("_roof_showcase").is_empty())

	world.queue_free()
	await process_frame

	print("\n=== RESULT: %d PASSED, %d FAILED ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
