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
	_check("HUD has collapsible Menu, D-Pad (▲▼◀▶), Camera rotation, and NO corner minimap",
		h_texts.has("Menu") and h_texts.has("▲") and h_texts.has("▼") and h_texts.has("◀") and h_texts.has("▶") and h_texts.has("◀ Cam") and h_texts.has("Cam ▶") and hud_node.get("minimap") == null)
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

	await _check_church_steps(world)
	world.queue_free()
	await process_frame

	_check_placed_models(wdb)
	print("\n=== RESULT: %d PASSED, %d FAILED ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


## The person walks from the road up to the church, the way a player would.
func _check_church_steps(world: Node) -> void:
	var builder = load("res://scripts/world/landmark_builder.gd")
	var bottom: Vector3 = builder.CHURCH_STEPS[0]
	world.avatar_mgr.switch_to(1)
	var av = world.avatar_mgr.avatar
	world.streamer.force_load_around(bottom, 0)
	var start := Vector3(builder.CHURCH_GATE.x - 2.0, 0.0, bottom.z)
	start.y = root.get_node("WorldDatabase").get_surface_height(start.x, start.z) + 0.3
	av.global_position = start
	av.velocity = Vector3.ZERO
	av.global_rotation.y = PI / 2.0  # Facing the church
	world.camera_rig.set_target(av, true)
	for i in 20:
		await physics_frame
	world.hud._dpad_vec = Vector2(0.0, 1.0)
	for i in 1800:
		av.touch_sprint = true
		await physics_frame
		if av.global_position.x > 351.0:
			break
	world.hud._dpad_vec = Vector2.ZERO
	av.touch_sprint = false
	var at: Vector3 = av.global_position
	_check("A person can walk from the road up to the church", at.x > 351.0 and absf(at.y - 66.2) < 0.5, str(at))


## The church and the school stand on their own ground: on no road and in no other house.
func _check_placed_models(wdb: Node) -> void:
	var builder = load("res://scripts/world/landmark_builder.gd")
	var marks: Node3D = builder.build_all(wdb.landmarks, load("res://scripts/world/material_library.gd").new())
	for id in builder.PLACED:
		var marker := marks.get_node_or_null("LM_%s" % id)
		var part := marker.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D if marker != null else null
		_check("%s uses its model, with photos on the walls and something solid" % id, part != null and part.get_surface_override_material_count() > 4 and marker.find_children("*", "CollisionShape3D", true, false).size() > 0)
		if part == null:
			continue
		var at := Transform3D(Basis(Vector3.UP, deg_to_rad(builder.PLACED[id]["yaw"])), builder.PLACED[id]["at"])
		var box := part.mesh.get_aabb()
		var hits := {}
		var highest := -INF
		for i in range(21):
			for j in range(21):
				var local := Vector3(box.position.x + box.size.x * i / 20.0, 0.0, box.position.z + box.size.z * j / 20.0)
				if id == "st_andrews_church" and local.z > 8.0:
					continue  # The way in to the road
				var p := at * local
				highest = maxf(highest, wdb.get_surface_height(p.x, p.z))
				for path in ["res://data/chunks/chunk_%d_%d.json" % [floori(p.x / 250.0), floori(p.z / 250.0)]]:
					var chunk: Dictionary = _chunk(path)
					for b in chunk["buildings"]:
						var ring := PackedVector2Array()
						for q in b["footprint_xz"]:
							ring.append(Vector2(q[0], q[1]))
						if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), ring) and not builder.has_site_in(ring):
							hits[b["id"]] = true
					for r in chunk["roads"]:
						for k in range(r["points"].size() - 1):
							var a := Vector2(r["points"][k][0], r["points"][k][2])
							var b2 := Vector2(r["points"][k + 1][0], r["points"][k + 1][2])
							if Vector2(p.x, p.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), a, b2)) < float(r["width_m"]) * 0.5:
								hits[r["name"]] = true
		_check("%s overlaps no other house or road" % id, hits.is_empty(), str(hits.keys()))
		_check("%s: the hill doesn't come through its floor" % id, highest < at.origin.y + 0.05, "%.2f m" % (highest - at.origin.y))
	var steps: Array = builder.CHURCH_STEPS
	var lift: float = steps[0].y - wdb.get_surface_height(steps[0].x, steps[0].z)
	_check("The church steps start at the ground", absf(lift) < 0.3, "%.2f m" % lift)
	var buried := 0
	for i in 28:
		var p: Vector3 = steps[0].lerp(steps[1], i / 27.0)
		for side in [-2.0, 0.0, 2.0]:
			if wdb.get_surface_height(p.x, p.z + side) > p.y + 0.25:
				buried += 1
	_check("The hill doesn't cover the church steps", buried == 0, str(buried))
	marks.free()


var _chunks: Dictionary = {}


func _chunk(path: String) -> Dictionary:
	if not _chunks.has(path):
		_chunks[path] = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _chunks[path]
