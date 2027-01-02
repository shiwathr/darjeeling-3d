class_name LandmarkBuilder
extends RefCounted
## Constructs recognizable architectural 3D models at real OSM-verified Darjeeling landmark coordinates.
## A model in assets/models/landmarks/ is used instead. Its file has the landmark's id, except for these:

const MODEL_NAMES := {"observatory_hill": "observatory_hill_gate", "ghoom": "ghum_station", "darjeeling_municipality": "capital_clock_tower"}
const MODEL_SEEN_M := 1500.0

## Landmarks with a building of their own. The plain house that the map has there is left out.
const OWN_BUILDING := ["darjeeling_station", "ghoom", "peace_pagoda", "darjeeling_municipality"]

## Capital Hall stands beside Gandhi Road and faces it, with its terrace as high as the road. The map has it
## twice as a plain house too, and its marker is behind it, further down the hill.
const HALL_AT := Vector3(278.3, 44.8, -311.0)
const HALL_YAW_DEG := 80.0
const HALL_PLAIN_HOUSE := Vector2(280.0, -322.0)
const HALL_GATE := Vector2(290.2, -309.0)  # Where the road's rail is open

## Models that stand beside the landmark's point on the map, with the plain house they replace. "half" is half
## the width of the ground they take up.
const PLACED := {
	"st_andrews_church": {"at": Vector3(361.0, 66.50, -1135.5), "yaw": -75.0, "half": 14.0, "label": 17.5, "house": Vector2(364.0, -1134.0)},
	"st_pauls_school": {"at": Vector3(112.0, 182.6, 573.0), "yaw": 0.0, "half": 30.0, "label": 15.5, "house": Vector2(100.0, 585.0)},
	"st_josephs_school": {"at": Vector3(-1255.0, -82.4, -2383.0), "yaw": 22.0, "half": 38.0, "label": 16.5, "house": Vector2(-1247.5, -2384.0)},
}
## The steps from the road up to the church: the middle of the bottom and of the top edge
const CHURCH_STEPS: Array[Vector3] = [Vector3(322.0, 52.2, -1134.5), Vector3(349.1, 66.20, -1134.5)]
const CHURCH_STEPS_WIDTH := 4.0
const CHURCH_GATE := Vector2(318.4, -1134.5)
## The photo for each material name in a landmark model, and how many metres of wall it covers
const MODEL_PHOTOS := {"Stone": ["stone_wall", 3.0], "Roof": ["tin_roof", 2.0], "Paving": ["paving", 2.0], "Lawn": ["grass", 3.0]}

static var _sites := PackedVector2Array()


static func has_site_in(footprint: PackedVector2Array) -> bool:
	for at in _sites:
		if Geometry2D.is_point_in_polygon(at, footprint):
			return true
	return false


static func build_all(landmarks: Array, mats: MaterialLibrary) -> Node3D:
	var root := Node3D.new()
	root.name = "DarjeelingLandmarks"
	var sites := PackedVector2Array()

	for lm in landmarks:
		var lid := String(lm.get("id", "poi"))
		var p: Array = lm.get("local_pos", [0.0, 0.0, 0.0])
		var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		var elev := float(lm.get("elevation_m", 0.0))
		var nm := String(lm.get("name", "Landmark"))

		var marker := Node3D.new()
		marker.name = "LM_%s" % lid
		marker.position = pos
		var is_model := _use_model(marker, lid, mats)
		if is_model or lid in OWN_BUILDING:
			sites.append(Vector2(pos.x, pos.z))
		var placed: Dictionary = PLACED.get(lid, {})
		if placed.has("house"):
			sites.append(placed["house"])
		if lid == "darjeeling_municipality":
			sites.append(HALL_PLAIN_HOUSE)

		match lid if not is_model else "model":
			"model":
				pass
			"darjeeling_station":
				_build_station(marker, mats, "DARJEELING STATION · DHR", Color(0.11, 0.35, 0.22), 14.0)
			"ghoom":
				_build_station(marker, mats, "GHUM STATION · 2,258 m", Color(0.16, 0.34, 0.56), 11.5)
			"chowrasta":
				_build_chowrasta(marker, mats)
			"batasia_loop":
				_build_batasia_loop(marker, mats)
			"peace_pagoda":
				_build_peace_pagoda(marker, mats)
			"observatory_hill":
				_build_observatory_gate(marker, mats)
			"hmi", "zoo":
				_build_himalayan_arch(marker, mats)
			"darjeeling_municipality":
				_build_heritage_hall(marker, mats)
			_:
				_build_sign_pillar(marker, mats)

		if is_model and lid == "st_andrews_church":
			_build_steps(marker, CHURCH_STEPS[0] - pos, CHURCH_STEPS[1] - pos, CHURCH_STEPS_WIDTH, mats)
			var land := MeshInstance3D.new()
			land.mesh = _box_with_picture(Vector3(5.0, 1.0, CHURCH_STEPS_WIDTH), Vector2.ONE * BuildingBuilder.STONE_M)
			land.position = CHURCH_STEPS[1] - pos + Vector3(2.4, -0.5, 0.0)
			land.material_override = mats.pedestrian_mat
			var lbody := StaticBody3D.new()
			lbody.collision_layer = 4; lbody.collision_mask = 0; lbody.physics_material_override = mats.phys_building
			var lshape := CollisionShape3D.new()
			var lbox := BoxShape3D.new(); lbox.size = Vector3(5.0, 1.0, CHURCH_STEPS_WIDTH)
			lshape.shape = lbox; lbody.add_child(lshape); land.add_child(lbody)
			marker.add_child(land)

		# Readable floating label above landmark
		var lbl_y: float = 29.5 if lid == "darjeeling_municipality" else (17.5 if lid == "peace_pagoda" else float(placed.get("label", 13.5)))
		var lbl := PlaceLabelsOverlay.make_name("%s\n%.0f m" % [nm, elev], Vector3(0.0, lbl_y, 0.0), 1, Color(1.0, 0.94, 0.78))
		if lid == "darjeeling_municipality":
			lbl.position += HALL_AT - pos
		elif not placed.is_empty():
			lbl.position += placed["at"] - pos
		marker.add_child(lbl)

		root.add_child(marker)

	_sites = sites
	return root


## Everything in the model is solid, unless it brings its own simpler shapes (parts named with -col).
static func _use_model(marker: Node3D, lid: String, mats: MaterialLibrary) -> bool:
	var model := ModelLibrary.scene("landmarks/" + String(MODEL_NAMES.get(lid, lid)))
	if model == null:
		return false
	marker.add_child(model)
	if PLACED.has(lid):
		model.position = PLACED[lid]["at"] - marker.position
		model.rotation.y = deg_to_rad(PLACED[lid]["yaw"])
	elif lid == "darjeeling_municipality":
		model.position = HALL_AT - marker.position
		model.rotation.y = deg_to_rad(HALL_YAW_DEG)
	var solid := model.find_children("*", "StaticBody3D", true, false)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = MODEL_SEEN_M
		_add_photos(part)
		if solid.is_empty() and part.mesh != null:
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = part.mesh.create_trimesh_shape()
			body.add_child(shape)
			part.add_child(body)
	for body: StaticBody3D in model.find_children("*", "StaticBody3D", true, false):
		body.collision_layer = 4
		body.collision_mask = 0
		body.physics_material_override = mats.phys_building
	return true


## A model without pictures of its own gets the game's photos, by the names of its materials.
static func _add_photos(part: MeshInstance3D) -> void:
	for i in range(part.mesh.get_surface_count() if part.mesh != null else 0):
		var mat := part.mesh.surface_get_material(i) as BaseMaterial3D
		if mat == null or mat.albedo_texture != null:
			continue
		for key in MODEL_PHOTOS:
			if mat.resource_name.contains(key):
				var dressed := mat.duplicate() as BaseMaterial3D
				dressed.albedo_texture = load("res://assets/textures/%s_albedo.jpg" % MODEL_PHOTOS[key][0])
				dressed.albedo_color = (mat.albedo_color * 1.25).clamp()
				dressed.uv1_scale = Vector3.ONE / float(MODEL_PHOTOS[key][1])
				dressed.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				part.set_surface_override_material(i, dressed)
				break


## Stone steps in a straight line, with a low wall on each side. What people walk on is a smooth slope.
static func _build_steps(parent: Node3D, bottom: Vector3, top: Vector3, width: float, mats: MaterialLibrary) -> void:
	var run := Vector2(top.x - bottom.x, top.z - bottom.z).length()
	var count := ceili((top.y - bottom.y) / 0.17)
	var rise := (top.y - bottom.y) / count
	var tread := run / count
	var stairs := Node3D.new()
	stairs.name = "Steps"
	stairs.position = bottom
	stairs.rotation.y = atan2(-(top.x - bottom.x), -(top.z - bottom.z))  # Up is towards -Z
	parent.add_child(stairs)

	var paving := SurfaceTool.new()
	paving.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := width * 0.5
	for i in count:
		var y := rise * (i + 1)
		var z := -tread * i
		_add_quad(st, Vector3(-half, y, z), Vector3(half, y, z), Vector3(half, y - rise, z), Vector3(-half, y - rise, z))
		_add_quad(paving, Vector3(-half, y, z - tread), Vector3(half, y, z - tread), Vector3(half, y, z), Vector3(-half, y, z))
	var high := top.y - bottom.y
	for side: float in [-1.0, 1.0]:
		var outer := side * (half + 0.35)
		var inner := side * half
		var a := minf(outer, inner)
		var b := maxf(outer, inner)
		var up := 0.55  # Above the steps
		var deep := -4.0  # Down into the hill
		_add_quad(st, Vector3(a, high + up, -run), Vector3(b, high + up, -run), Vector3(b, up, 0.0), Vector3(a, up, 0.0))
		_add_quad(st, Vector3(a, up, 0.0), Vector3(b, up, 0.0), Vector3(b, deep, 0.0), Vector3(a, deep, 0.0))
		_add_quad(st, Vector3(b, high + up, -run), Vector3(a, high + up, -run), Vector3(a, deep, -run), Vector3(b, deep, -run))
		_add_quad(st, Vector3(a, high + up, -run), Vector3(a, up, 0.0), Vector3(a, deep, 0.0), Vector3(a, deep, -run))
		_add_quad(st, Vector3(b, up, 0.0), Vector3(b, high + up, -run), Vector3(b, deep, -run), Vector3(b, deep, 0.0))
	st.generate_tangents()
	paving.generate_tangents()
	var steps := MeshInstance3D.new()
	steps.mesh = paving.commit(st.commit())
	steps.set_surface_override_material(0, mats.retaining_wall_mat)
	steps.set_surface_override_material(1, mats.pedestrian_mat)
	steps.visibility_range_end = MODEL_SEEN_M
	stairs.add_child(steps)

	var body := StaticBody3D.new()
	var length := Vector2(run, high).length()
	for part: Array in [[0.0, width, 0.0], [-half - 0.175, 0.35, 0.55], [half + 0.175, 0.35, 0.55]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(part[1], 1.0, length)
		shape.shape = box
		shape.rotation.x = atan2(high, run)
		shape.position = Vector3(part[0], high * 0.5 + float(part[2]), -run * 0.5) - shape.basis.y * 0.5
		body.add_child(shape)
	stairs.add_child(body)


## Corners in order around the face, seen from outside: top left, top right, bottom right, bottom left.
static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var flat := absf(normal.y) > 0.5
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(normal)
		st.set_uv((Vector2(p.x, p.z) if flat else Vector2(p.x + p.z, -p.y)) / BuildingBuilder.STONE_M)
		st.add_vertex(p)


static func _build_station(parent: Node3D, mats: MaterialLibrary, board_txt: String, trim_col: Color, length: float) -> void:
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = trim_col
	trim_mat.roughness = 0.58

	# Raised stone platform plinth (extends down into hillside so never floats)
	_box(parent, Vector3(length + 4.0, 6.0, 8.5), Vector3(0.0, -2.5, 0.0), mats.retaining_wall_mat, true, mats.phys_building)
	# Heritage cream station building
	_box(parent, Vector3(length, 4.4, 5.2), Vector3(0.0, 2.7, -1.2), mats.landmark_white_mat, true, mats.phys_building)
	# Pitched overhanging station roof
	_prism_roof(parent, length + 1.4, 6.8, 2.6, Vector3(0.0, 4.9, -1.2), trim_mat)
	# Platform canopy overhang & green pillars
	_box(parent, Vector3(length + 2.0, 0.25, 3.6), Vector3(0.0, 3.6, 2.2), trim_mat)
	for sx in [-length * 0.42, 0.0, length * 0.42]:
		_cyl(parent, 0.14, 0.16, 3.2, Vector3(sx, 2.0, 3.5), trim_mat)
	# Narrow-gauge DHR track rails alongside platform
	var steel := mats.guardrail_mat
	for rz in [5.0, 5.62]:
		_box(parent, Vector3(length + 14.0, 0.12, 0.08), Vector3(0.0, 0.52, rz), steel)
	# Yellow heritage station nameboard
	var ymat := StandardMaterial3D.new()
	ymat.albedo_color = Color(0.95, 0.78, 0.18)
	_box(parent, Vector3(5.6, 0.9, 0.18), Vector3(0.0, 4.2, 4.0), ymat)
	var b_lbl := Label3D.new()
	b_lbl.text = board_txt
	b_lbl.font_size = 44
	b_lbl.pixel_size = 0.009
	b_lbl.outline_size = 0  # A black outline on black letters makes them unreadable
	b_lbl.modulate = Color(0.08, 0.08, 0.08)
	b_lbl.position = Vector3(0.0, 4.2, 4.12)
	parent.add_child(b_lbl)


static func _build_chowrasta(parent: Node3D, mats: MaterialLibrary) -> void:
	# 1. Wide grey cobblestone promenade plaza (32 m x 42 m, anchored into hillside)
	_box(parent, Vector3(32.0, 4.2, 42.0), Vector3(0.0, -1.9, 0.0), mats.pedestrian_mat, true, mats.phys_building, Vector3.ZERO, Vector2(16.0, 21.0))

	var cream_mat := StandardMaterial3D.new()
	cream_mat.albedo_color = Color(0.90, 0.87, 0.81)
	cream_mat.roughness = 0.78

	var teal_roof_mat := StandardMaterial3D.new()
	teal_roof_mat.albedo_color = Color(0.14, 0.44, 0.46)
	teal_roof_mat.roughness = 0.55

	var blue_roof_mat := StandardMaterial3D.new()
	blue_roof_mat.albedo_color = Color(0.14, 0.52, 0.78)
	blue_roof_mat.roughness = 0.50

	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.18, 0.52, 0.70)
	water_mat.roughness = 0.16

	var crimson_mat := StandardMaterial3D.new()
	crimson_mat.albedo_color = Color(0.76, 0.14, 0.14)
	crimson_mat.roughness = 0.65

	var pedestal_mat := StandardMaterial3D.new()
	pedestal_mat.albedo_color = Color(0.45, 0.18, 0.16)
	pedestal_mat.roughness = 0.78

	var warm_cafe_mat := StandardMaterial3D.new()
	warm_cafe_mat.albedo_color = Color(0.98, 0.72, 0.34)
	warm_cafe_mat.emission_enabled = true
	warm_cafe_mat.emission = Color(0.95, 0.62, 0.22)
	warm_cafe_mat.emission_energy_multiplier = 0.85

	# 2. South Entrance: Octagonal Stone Tiered Fountain & Seating Wall
	var f_pos := Vector3(0.0, 0.20, 14.5)
	_cyl(parent, 5.2, 5.4, 0.65, f_pos + Vector3(0.0, 0.32, 0.0), mats.retaining_wall_mat, 8)
	_cyl(parent, 4.3, 4.4, 0.72, f_pos + Vector3(0.0, 0.34, 0.0), water_mat, 16)
	_cyl(parent, 1.5, 1.7, 0.90, f_pos + Vector3(0.0, 0.65, 0.0), mats.landmark_white_mat, 12)
	_cyl(parent, 0.38, 0.52, 1.65, f_pos + Vector3(0.0, 1.35, 0.0), mats.landmark_white_mat, 10)
	_cyl(parent, 1.15, 0.55, 0.32, f_pos + Vector3(0.0, 2.05, 0.0), mats.landmark_white_mat, 12)
	_cyl(parent, 0.18, 0.28, 0.85, f_pos + Vector3(0.0, 2.55, 0.0), mats.landmark_white_mat, 8)

	# 3. North End: Curved Stone Amphitheatre Steps, Colorful Stage Arch & LED Screen
	for s in range(6):
		var step_w := 24.0 - float(s) * 0.6
		var step_z := -13.5 - float(s) * 1.1
		var step_h := 0.35 * float(s + 1)
		_box(parent, Vector3(step_w, step_h, 1.2), Vector3(0.0, step_h * 0.5 + 0.15, step_z), mats.retaining_wall_mat, true, mats.phys_building)

	# Retaining wall & colorful Tibetan/Himalayan stage arch above the steps
	_box(parent, Vector3(26.0, 3.8, 2.0), Vector3(0.0, 2.4, -21.2), mats.retaining_wall_mat, true, mats.phys_building)
	_box(parent, Vector3(6.8, 4.6, 1.4), Vector3(-1.8, 4.2, -19.8), crimson_mat, true, mats.phys_building)
	_box(parent, Vector3(5.2, 3.6, 0.4), Vector3(-1.8, 4.0, -19.0), water_mat)
	_box(parent, Vector3(7.4, 0.55, 1.6), Vector3(-1.8, 6.6, -19.8), mats.landmark_gold_mat)
	# Outdoor LED display screen beside the stage
	_box(parent, Vector3(4.8, 3.1, 0.4), Vector3(5.4, 4.3, -19.6), mats.guardrail_post_mat, true, mats.phys_building)
	_box(parent, Vector3(4.4, 2.6, 0.15), Vector3(5.4, 4.3, -19.35), warm_cafe_mat)

	# Windamere Hotel above the retaining wall behind the stage
	_box(parent, Vector3(11.5, 5.8, 6.8), Vector3(-2.5, 6.9, -24.8), mats.retaining_wall_mat, true, mats.phys_building)
	_prism_roof(parent, 12.2, 7.6, 2.6, Vector3(-2.5, 9.8, -24.8), teal_roof_mat)
	for bx in [-5.2, 0.2]:
		_box(parent, Vector3(2.4, 4.2, 1.2), Vector3(bx, 6.8, -21.1), mats.landmark_green_mat)
		_box(parent, Vector3(1.8, 1.4, 0.2), Vector3(bx, 7.6, -20.45), mats.window_mat)

	# 4. Golden Statue of Bhanubhakta Acharya on North-East Terrace
	var st_pos := Vector3(10.2, 0.20, -12.0)
	_box(parent, Vector3(2.4, 1.9, 2.4), st_pos + Vector3(0.0, 0.95, 0.0), pedestal_mat, true, mats.phys_building)
	_cyl(parent, 0.38, 0.45, 2.1, st_pos + Vector3(0.0, 2.95, 0.0), mats.landmark_gold_mat, 10)
	_cyl(parent, 0.24, 0.24, 0.45, st_pos + Vector3(0.0, 4.25, 0.0), mats.landmark_gold_mat, 10)

	# 5. West Edge: Curved Fiesta Cream Heritage Cafe & Shopfront Building
	for seg in range(3):
		var seg_z := 7.0 - float(seg) * 5.8
		var seg_x := -15.6 - (0.9 if seg == 1 else 0.0)
		var rot := Vector3(0.0, deg_to_rad(-10.0 + float(seg) * 10.0), 0.0)
		_box(parent, Vector3(5.4, 8.6, 5.6), Vector3(seg_x, 4.5, seg_z), cream_mat, true, mats.phys_building, rot)
		_box(parent, Vector3(5.8, 0.35, 5.8), Vector3(seg_x, 8.95, seg_z), mats.landmark_white_mat, false, null, rot)
		_box(parent, Vector3(0.25, 2.2, 4.4), Vector3(seg_x + 2.75, 1.6, seg_z), warm_cafe_mat, false, null, rot)
		_box(parent, Vector3(0.20, 1.6, 4.2), Vector3(seg_x + 2.75, 6.2, seg_z), mats.window_mat, false, null, rot)
		# Lamp posts along the cafe iron railing
		_cyl(parent, 0.07, 0.11, 2.6, Vector3(seg_x + 3.6, 1.5, seg_z), mats.guardrail_post_mat, 6)
		_box(parent, Vector3(0.30, 0.36, 0.30), Vector3(seg_x + 3.6, 2.95, seg_z), mats.street_light_bulb_mat)

	# 6. East Edge: Green-Gabled Heritage Shops (Oxford Bookshop), Golden Tips & Blue Kiosk
	_box(parent, Vector3(5.4, 6.8, 12.0), Vector3(15.6, 3.6, 1.5), mats.landmark_green_mat, true, mats.phys_building)
	var ox_roof := Node3D.new()
	ox_roof.position = Vector3(15.6, 7.0, 1.5)
	ox_roof.rotation.y = PI * 0.5
	parent.add_child(ox_roof)
	_prism_roof(ox_roof, 12.4, 6.0, 2.4, Vector3.ZERO, teal_roof_mat)
	for gz in [-2.8, 1.5, 5.8]:
		_box(parent, Vector3(0.2, 1.5, 2.4), Vector3(12.85, 5.2, gz), mats.window_mat)
		_box(parent, Vector3(0.8, 0.2, 2.8), Vector3(12.5, 3.3, gz), mats.landmark_white_mat)
	# White 3-storey Golden Tips shop building beside Oxford Bookshop
	_box(parent, Vector3(5.6, 8.2, 7.4), Vector3(15.6, 4.3, 11.8), mats.landmark_white_mat, true, mats.phys_building)
	_box(parent, Vector3(0.2, 1.3, 6.0), Vector3(12.75, 2.1, 11.8), mats.landmark_gold_mat)
	_box(parent, Vector3(0.2, 1.5, 5.8), Vector3(12.75, 5.6, 11.8), mats.window_mat)
	# Blue-roofed viewpoint kiosk on North-East edge
	_box(parent, Vector3(3.6, 2.8, 4.6), Vector3(14.8, 1.6, -7.2), mats.landmark_white_mat, true, mats.phys_building)
	_prism_roof(parent, 4.2, 5.2, 1.4, Vector3(14.8, 3.0, -7.2), blue_roof_mat)

	# 7. Prayer flag strings leading across the promenade
	_add_prayer_flag_line(parent, Vector3(-11.5, 6.2, -14.0), Vector3(11.5, 6.2, -14.0), mats)


static func _build_batasia_loop(parent: Node3D, mats: MaterialLibrary) -> void:
	# Circular landscaped memorial garden terrace
	_cyl(parent, 16.0, 17.5, 5.0, Vector3(0.0, -2.1, 0.0), mats.retaining_wall_mat, 20)
	_cyl(parent, 14.8, 14.8, 0.4, Vector3(0.0, 0.55, 0.0), mats.tree_foliage_mat, 20)
	# Looping narrow-gauge DHR track ring
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 12.6; tm.outer_radius = 13.3; tm.rings = 28; tm.ring_segments = 8
	ring.mesh = tm
	ring.position = Vector3(0.0, 0.65, 0.0)
	ring.material_override = mats.guardrail_mat
	parent.add_child(ring)
	# Central Gorkha War Memorial obelisk
	_box(parent, Vector3(4.2, 1.4, 4.2), Vector3(0.0, 1.3, 0.0), mats.landmark_white_mat, true, mats.phys_building)
	var spire := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.25; sm.bottom_radius = 1.05; sm.height = 9.2; sm.radial_segments = 4
	spire.mesh = sm
	spire.position = Vector3(0.0, 6.4, 0.0)
	spire.material_override = mats.landmark_white_mat
	parent.add_child(spire)
	_cyl(parent, 0.25, 0.25, 1.2, Vector3(0.0, 11.4, 0.0), mats.landmark_gold_mat, 8)


static func _build_peace_pagoda(parent: Node3D, mats: MaterialLibrary) -> void:
	# Iconic white Vishwa Shanti Stupa overlooking Darjeeling
	_cyl(parent, 9.5, 10.5, 5.0, Vector3(0.0, -1.8, 0.0), mats.retaining_wall_mat, 18)
	_cyl(parent, 7.6, 8.2, 2.2, Vector3(0.0, 1.8, 0.0), mats.landmark_white_mat, 18)
	_cyl(parent, 6.0, 6.6, 1.8, Vector3(0.0, 3.8, 0.0), mats.landmark_white_mat, 18)
	# Hemispherical white dome
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 5.4; sm.height = 8.4; sm.radial_segments = 20; sm.rings = 10
	dome.mesh = sm
	dome.position = Vector3(0.0, 6.8, 0.0)
	dome.material_override = mats.landmark_white_mat
	parent.add_child(dome)
	# Golden spire (chattravali)
	_box(parent, Vector3(2.2, 1.6, 2.2), Vector3(0.0, 11.2, 0.0), mats.landmark_gold_mat)
	_cyl(parent, 0.14, 0.72, 4.6, Vector3(0.0, 14.2, 0.0), mats.landmark_gold_mat, 10)
	# Four golden cardinal niches
	for a_deg in [0.0, 90.0, 180.0, 270.0]:
		var a := deg_to_rad(a_deg)
		_box(parent, Vector3(1.5, 2.2, 0.8), Vector3(sin(a) * 5.3, 6.4, cos(a) * 5.3), mats.landmark_gold_mat, false, null, Vector3(0, a, 0))


static func _build_observatory_gate(parent: Node3D, mats: MaterialLibrary) -> void:
	# Traditional Himalayan hilltop archway with colorful prayer flags
	for sx in [-3.4, 3.4]:
		_box(parent, Vector3(0.75, 5.8, 0.75), Vector3(sx, 2.9, 0.0), mats.landmark_post_mat, true, mats.phys_building)
	_box(parent, Vector3(8.6, 0.9, 1.2), Vector3(0.0, 5.6, 0.0), mats.landmark_timber_mat)
	_prism_roof(parent, 9.4, 2.2, 1.4, Vector3(0.0, 6.05, 0.0), mats.landmark_gold_mat)
	_add_prayer_flag_line(parent, Vector3(-9.0, 4.8, 2.2), Vector3(9.0, 4.8, 2.2), mats)
	_add_prayer_flag_line(parent, Vector3(-8.0, 4.2, -3.2), Vector3(8.0, 4.2, -3.2), mats)


static func _build_himalayan_arch(parent: Node3D, mats: MaterialLibrary) -> void:
	for sx in [-4.5, 4.5]:
		_box(parent, Vector3(1.3, 5.4, 1.3), Vector3(sx, 2.4, 0.0), mats.retaining_wall_mat, true, mats.phys_building)
	_box(parent, Vector3(11.0, 1.1, 1.5), Vector3(0.0, 5.3, 0.0), mats.landmark_green_mat)
	_prism_roof(parent, 12.2, 2.6, 1.5, Vector3(0.0, 5.85, 0.0), mats.landmark_timber_mat)


static func _build_heritage_hall(parent: Node3D, mats: MaterialLibrary) -> void:
	# Capital Hall (Darjeeling Municipality Town Hall & Clock Tower)
	var hall := Node3D.new()
	hall.name = "CapitalHall"
	hall.position = HALL_AT - parent.position
	hall.rotation.y = deg_to_rad(HALL_YAW_DEG)
	parent.add_child(hall)

	var stone_mat := mats.retaining_wall_mat
	var pale_stone := (stone_mat.duplicate() as StandardMaterial3D) if stone_mat is StandardMaterial3D else StandardMaterial3D.new()
	pale_stone.albedo_color = Color(1.06, 1.03, 0.98)

	var slate_mat: Material
	if mats.roof_mats.size() > 1 and mats.roof_mats[1] is ShaderMaterial:
		var sm := mats.roof_mats[1].duplicate() as ShaderMaterial
		sm.set_shader_parameter("tint_color", Color(0.34, 0.33, 0.31))
		sm.set_shader_parameter("base_roughness", 0.72)
		slate_mat = sm
	else:
		var std := StandardMaterial3D.new()
		std.albedo_color = Color(0.34, 0.33, 0.31)
		std.roughness = 0.72
		slate_mat = std

	var copper_mat: Material
	if not mats.roof_mats.is_empty() and mats.roof_mats[0] is ShaderMaterial:
		var cm := mats.roof_mats[0].duplicate() as ShaderMaterial
		cm.set_shader_parameter("tint_color", Color(0.58, 0.23, 0.16))
		cm.set_shader_parameter("base_roughness", 0.54)
		copper_mat = cm
	else:
		var cstd := StandardMaterial3D.new()
		cstd.albedo_color = Color(0.58, 0.23, 0.16)
		cstd.roughness = 0.54
		copper_mat = cstd

	var iron_mat := mats.guardrail_post_mat
	var trim_mat := mats.landmark_white_mat
	var glass_mat := mats.window_mat
	var brass_mat := mats.landmark_gold_mat

	var clock_mat := StandardMaterial3D.new()
	clock_mat.albedo_color = Color(0.95, 0.91, 0.78)
	clock_mat.roughness = 0.42
	clock_mat.emission_enabled = true
	clock_mat.emission = Color(0.45, 0.40, 0.24)
	clock_mat.emission_energy_multiplier = 0.45

	var planter_mat := StandardMaterial3D.new()
	planter_mat.albedo_color = Color(0.64, 0.31, 0.18)
	planter_mat.roughness = 0.78

	var flower_mat := StandardMaterial3D.new()
	flower_mat.albedo_color = Color(0.92, 0.46, 0.62)
	flower_mat.roughness = 0.85

	# 1. Retaining stone terrace plinth (anchored deep into hillside, plaza floor at y = 2.0)
	_box(hall, Vector3(25.0, 17.0, 18.0), Vector3(0.0, -6.5, 0.5), stone_mat, true, mats.phys_building)
	_box(hall, Vector3(25.2, 0.18, 18.2), Vector3(0.0, 2.05, 0.5), mats.pedestrian_mat, true, mats.phys_building, Vector3.ZERO, Vector2(6.0, 6.0))

	# Paved way from the road to the entrance
	_box(hall, Vector3(7.6, 0.5, 2.1), Vector3(0.4, 1.89, 10.3), mats.pedestrian_mat, true, mats.phys_building, Vector3.ZERO, Vector2(6.0, 6.0))

	# Left retaining terrace wall with wrought-iron fence + right low stone parapet & vintage street lamp
	_box(hall, Vector3(2.2, 2.4, 15.0), Vector3(-11.4, 3.2, 0.5), stone_mat, true, mats.phys_building)
	_box(hall, Vector3(0.08, 1.0, 14.4), Vector3(-10.5, 4.9, 0.5), iron_mat)
	_box(hall, Vector3(3.6, 1.3, 0.55), Vector3(11.0, 2.7, 7.8), stone_mat, true, mats.phys_building)
	_box(hall, Vector3(0.55, 1.3, 6.0), Vector3(12.2, 2.7, 5.0), stone_mat, true, mats.phys_building)
	# Vintage street lamp on right parapet
	_cyl(hall, 0.08, 0.14, 3.0, Vector3(11.2, 3.6, 7.6), iron_mat, 8)
	_box(hall, Vector3(0.36, 0.44, 0.36), Vector3(11.2, 5.25, 7.6), mats.street_light_bulb_mat)
	_cyl(hall, 0.03, 0.26, 0.22, Vector3(11.2, 5.58, 7.6), iron_mat, 4)

	# Potted flower planters along the front stone plaza
	for px in [-7.6, -4.6, 4.4, 8.6]:
		_cyl(hall, 0.34, 0.24, 0.44, Vector3(px, 2.36, 7.5), planter_mat, 8)
		_box(hall, Vector3(0.62, 0.44, 0.62), Vector3(px, 2.74, 7.5), mats.tree_foliage_mat)
		if absf(px) < 8.0:
			_box(hall, Vector3(0.46, 0.28, 0.46), Vector3(px, 2.94, 7.5), flower_mat)

	# 2. Main Hall Block + Hipped Corrugated Slate Roof + Roof Cupola
	_box(hall, Vector3(19.2, 7.6, 11.4), Vector3(-0.6, 5.9, -1.6), stone_mat, true, mats.phys_building)
	_prism_roof(hall, 20.0, 12.6, 3.8, Vector3(-0.6, 9.7, -1.6), slate_mat)
	_cyl(hall, 0.68, 0.68, 1.35, Vector3(-0.8, 13.8, -1.6), slate_mat, 10)
	_cyl(hall, 0.12, 0.78, 0.45, Vector3(-0.8, 14.65, -1.6), iron_mat, 10)

	# 3. Left Gabled Wing & Crenellated Stone Bay Window
	_box(hall, Vector3(6.8, 7.6, 4.2), Vector3(-6.6, 5.9, 4.6), stone_mat, true, mats.phys_building)
	var wing := Node3D.new()  # Its gable faces the road
	wing.position = Vector3(-6.6, 9.7, 4.4)
	wing.rotation.y = PI * 0.5
	hall.add_child(wing)
	_prism_roof(wing, 5.0, 7.2, 3.5, Vector3.ZERO, slate_mat)
	_box(hall, Vector3(0.35, 0.9, 0.15), Vector3(-6.6, 10.9, 6.92), glass_mat)
	# Projecting crenellated bay window on 3 corbels
	_box(hall, Vector3(3.8, 3.1, 1.35), Vector3(-6.6, 6.2, 7.2), stone_mat, true, mats.phys_building)
	for cx in [-8.0, -6.6, -5.2]:
		_box(hall, Vector3(0.45, 0.6, 0.9), Vector3(cx, 4.4, 7.0), stone_mat)
	for bx in [-8.1, -7.1, -6.1, -5.1]:
		_box(hall, Vector3(0.65, 0.55, 0.45), Vector3(bx, 8.0, 7.65), stone_mat)
	# Multi-pane sash windows on bay & ground floor
	_box(hall, Vector3(3.1, 1.85, 0.14), Vector3(-6.6, 6.3, 7.88), glass_mat)
	for mx in [-7.6, -6.6, -5.6]:
		_box(hall, Vector3(0.12, 1.9, 0.18), Vector3(mx, 6.3, 7.90), trim_mat)
	_box(hall, Vector3(3.2, 0.12, 0.18), Vector3(-6.6, 6.3, 7.90), trim_mat)
	for gx in [-7.4, -5.8]:
		_box(hall, Vector3(0.85, 1.35, 0.14), Vector3(gx, 3.45, 6.72), glass_mat)
		_box(hall, Vector3(0.95, 0.10, 0.16), Vector3(gx, 3.45, 6.74), trim_mat)

	# 4. Central Recessed Facade & Terracotta-Red Awning Roof with White Valence Trim
	_box(hall, Vector3(7.4, 7.2, 2.6), Vector3(0.4, 5.7, 3.5), pale_stone, true, mats.phys_building)
	_box(hall, Vector3(4.6, 2.5, 0.14), Vector3(0.4, 6.6, 4.82), glass_mat)
	for wx in [-1.4, -0.2, 1.0, 2.2]:
		_box(hall, Vector3(0.10, 2.55, 0.18), Vector3(wx, 6.6, 4.84), trim_mat)
	for wy in [5.8, 6.6, 7.4]:
		_box(hall, Vector3(4.65, 0.10, 0.18), Vector3(0.4, wy, 4.84), trim_mat)
	# Sloped terracotta-red awning + white scalloped eave trim
	_box(hall, Vector3(7.6, 0.22, 3.2), Vector3(0.4, 8.2, 5.15), copper_mat, false, null, Vector3(deg_to_rad(24.0), 0.0, 0.0))
	_box(hall, Vector3(7.6, 0.26, 0.10), Vector3(0.4, 7.45, 6.62), trim_mat)

	# 5. Gothic Double-Arch Stone Portico (front entrance porch)
	_box(hall, Vector3(7.6, 0.45, 3.6), Vector3(0.4, 1.94, 6.7), stone_mat, true, mats.phys_building)
	for px in [-3.05, 0.4, 3.85]:
		_box(hall, Vector3(0.78, 3.7, 3.4), Vector3(px, 4.2, 6.7), stone_mat, true, mats.phys_building)
	_box(hall, Vector3(7.6, 1.15, 3.6), Vector3(0.4, 5.75, 6.7), stone_mat, true, mats.phys_building)
	# Pointed Gothic arch spandrels & warm interior doorway
	for ax in [-1.32, 2.12]:
		_box(hall, Vector3(1.55, 0.42, 0.55), Vector3(ax - 0.55, 4.75, 8.22), stone_mat, false, null, Vector3(0.0, 0.0, deg_to_rad(36.0)))
		_box(hall, Vector3(1.55, 0.42, 0.55), Vector3(ax + 0.55, 4.75, 8.22), stone_mat, false, null, Vector3(0.0, 0.0, deg_to_rad(-36.0)))
		_box(hall, Vector3(1.6, 2.4, 0.2), Vector3(ax, 3.4, 5.05), mats.landmark_timber_mat)
		_box(hall, Vector3(0.4, 0.4, 0.4), Vector3(ax, 4.85, 6.2), mats.street_light_bulb_mat)
	# Portico crenellated battlements
	for bx in [-2.95, -1.6, -0.25, 1.1, 2.45, 3.8]:
		_box(hall, Vector3(0.72, 0.62, 0.52), Vector3(bx, 6.62, 8.24), stone_mat)

	# 6. Iconic Square Clock Tower (Right side, rising to 28.5 m spire)
	_box(hall, Vector3(6.2, 3.6, 6.2), Vector3(6.6, 3.9, 4.8), stone_mat, true, mats.phys_building)
	_box(hall, Vector3(5.6, 13.8, 5.6), Vector3(6.6, 11.4, 4.8), stone_mat, true, mats.phys_building)
	# Lower twin sash windows + mid twin Gothic pointed windows + upper lancet slits
	for gx in [5.95, 7.25]:
		_box(hall, Vector3(0.85, 1.45, 0.14), Vector3(gx, 3.6, 7.92), glass_mat)
		_box(hall, Vector3(0.95, 0.10, 0.16), Vector3(gx, 3.6, 7.94), trim_mat)
		_box(hall, Vector3(0.92, 2.35, 0.16), Vector3(gx, 7.2, 7.62), glass_mat)
		_box(hall, Vector3(1.02, 0.10, 0.18), Vector3(gx, 7.1, 7.64), trim_mat)
		_box(hall, Vector3(0.32, 0.95, 0.14), Vector3(gx, 10.6, 7.62), iron_mat)
	# Corbelled machicolation frieze & projecting belfry cornice
	for mx in [4.3, 5.2, 6.1, 7.0, 7.9, 8.8]:
		_box(hall, Vector3(0.42, 0.55, 0.35), Vector3(mx, 17.7, 7.65), stone_mat)
	_box(hall, Vector3(6.4, 0.58, 6.4), Vector3(6.6, 18.4, 4.8), stone_mat, true, mats.phys_building)

	# Clock Belfry Stage + 4 Corner Pinnacles + 4 Circular Clocks + Gabled Pediments
	_box(hall, Vector3(5.3, 3.3, 5.3), Vector3(6.6, 20.3, 4.8), stone_mat, true, mats.phys_building)
	for cx in [4.0, 9.2]:
		for cz in [2.2, 7.4]:
			_box(hall, Vector3(0.58, 2.5, 0.58), Vector3(cx, 20.8, cz), stone_mat)
			_cyl(hall, 0.04, 0.38, 1.15, Vector3(cx, 22.6, cz), stone_mat, 4)

	# Four clock faces (Front +Z, Back -Z, Right +X, Left -X)
	var face_dirs := [
		[Vector3(6.6, 20.6, 7.52), Vector3(PI * 0.5, 0.0, 0.0), Vector3(6.6, 21.8, 7.35), Vector3(0.0, 0.0, 0.0)],
		[Vector3(6.6, 20.6, 2.08), Vector3(PI * 0.5, 0.0, 0.0), Vector3(6.6, 21.8, 2.25), Vector3(0.0, PI, 0.0)],
		[Vector3(9.32, 20.6, 4.8), Vector3(0.0, 0.0, PI * 0.5), Vector3(9.15, 21.8, 4.8), Vector3(0.0, PI * 0.5, 0.0)],
		[Vector3(3.88, 20.6, 4.8), Vector3(0.0, 0.0, PI * 0.5), Vector3(4.05, 21.8, 4.8), Vector3(0.0, -PI * 0.5, 0.0)],
	]
	for fd in face_dirs:
		var dial := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = 1.05; dm.bottom_radius = 1.05; dm.height = 0.14; dm.radial_segments = 18
		dial.mesh = dm
		dial.position = fd[0]
		dial.rotation = fd[1]
		dial.material_override = clock_mat
		hall.add_child(dial)
		var rim := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 1.14; rm.bottom_radius = 1.14; rm.height = 0.08; rm.radial_segments = 18
		rim.mesh = rm
		rim.position = fd[0]
		rim.rotation = fd[1]
		rim.material_override = iron_mat
		hall.add_child(rim)
		# Gabled pediment trim above each clock face
		_box(hall, Vector3(2.8, 0.24, 0.45), fd[2], trim_mat, false, null, fd[3])

	# Pyramidal terracotta-red spire roof + ornate wrought-iron cresting + tall brass flagpole
	var spire := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 1.35; sm.bottom_radius = 3.55; sm.height = 2.9; sm.radial_segments = 4
	spire.mesh = sm
	spire.position = Vector3(6.6, 23.35, 4.8)
	spire.rotation.y = PI * 0.25
	spire.material_override = copper_mat
	hall.add_child(spire)
	_box(hall, Vector3(2.15, 0.65, 2.15), Vector3(6.6, 25.05, 4.8), iron_mat)
	_cyl(hall, 0.04, 0.08, 3.6, Vector3(6.6, 26.85, 4.8), brass_mat, 8)


static func _build_sign_pillar(parent: Node3D, mats: MaterialLibrary) -> void:
	_cyl(parent, 0.22, 0.28, 9.5, Vector3(0.0, 4.75, 0.0), mats.landmark_post_mat, 8)
	var orb := MeshInstance3D.new()
	var om := SphereMesh.new()
	om.radius = 0.72; om.height = 1.44
	orb.mesh = om
	orb.position = Vector3(0.0, 10.0, 0.0)
	orb.material_override = mats.landmark_accent_mat
	parent.add_child(orb)


static func _add_prayer_flag_line(parent: Node3D, p0: Vector3, p1: Vector3, mats: MaterialLibrary) -> void:
	var count := 15
	for i in range(count):
		var t := (float(i) + 0.5) / float(count)
		var pos := p0.lerp(p1, t)
		# Gentle catenary sag
		pos.y -= sin(t * PI) * 0.9
		var flag := MeshInstance3D.new()
		var qm := BoxMesh.new()
		qm.size = Vector3(0.45, 0.55, 0.03)
		flag.mesh = qm
		flag.position = pos
		flag.rotation.z = sin(float(i) * 1.3) * 0.14
		flag.material_override = mats.prayer_flag_mats[i % mats.prayer_flag_mats.size()]
		parent.add_child(flag)


static func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, with_col: bool = false, pmat: PhysicsMaterial = null, rot: Vector3 = Vector3.ZERO, picture_m: Vector2 = Vector2.ONE * BuildingBuilder.STONE_M) -> void:
	var mi := MeshInstance3D.new()
	if mat is StandardMaterial3D and mat.albedo_texture != null:
		mi.mesh = _box_with_picture(sz, picture_m)
	else:
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	if with_col:
		var sb := StaticBody3D.new()
		sb.position = pos
		sb.rotation = rot
		sb.collision_layer = 4
		sb.collision_mask = 0
		if pmat != null:
			sb.physics_material_override = pmat
		var cs := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = sz
		cs.shape = bshape
		sb.add_child(cs)
		parent.add_child(sb)


## A box whose picture keeps its real size on every side. picture_m is how many metres the picture shows.
static func _box_with_picture(sz: Vector3, picture_m: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := sz * 0.5
	for out in [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.UP]:
		var up := Vector3.UP if out != Vector3.UP else Vector3.FORWARD
		var right: Vector3 = up.cross(out)
		var size := Vector2(absf(right.dot(sz)), absf(up.dot(sz)))
		var whole := size / picture_m
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(out)
			st.set_uv(corner * whole)
			st.add_vertex(out * absf(out.dot(half)) + right * (corner.x - 0.5) * size.x - up * (corner.y - 0.5) * size.y)
	st.generate_tangents()
	return st.commit()


static func _cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs: int = 10) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r; cm.bottom_radius = bot_r; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	if mat is StandardMaterial3D and mat.albedo_texture != null:
		# Real size: the side's picture goes around once, and the top shows a quarter of it
		cm.cap_top = false
		var side := mat.duplicate() as StandardMaterial3D
		side.uv1_scale = Vector3(roundf(TAU * bot_r / BuildingBuilder.STONE_M), h * 2.0 / BuildingBuilder.STONE_M, 1.0)
		mi.material_override = side
		var lid := CylinderMesh.new()
		lid.top_radius = top_r; lid.bottom_radius = top_r; lid.height = 0.02; lid.radial_segments = segs
		var top := MeshInstance3D.new()
		top.mesh = lid
		top.position = pos + Vector3.UP * (h * 0.5 - 0.01)
		top.material_override = mat.duplicate()
		top.material_override.uv1_scale = Vector3.ONE * top_r * 4.0 / BuildingBuilder.STONE_M
		parent.add_child(top)


static func _prism_roof(parent: Node3D, w: float, d: float, h: float, pos: Vector3, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5
	var hd := d * 0.5
	var l_f := Vector3(-hw, 0, hd); var r_f := Vector3(hw, 0, hd)
	var l_b := Vector3(-hw, 0, -hd); var r_b := Vector3(hw, 0, -hd)
	var p_l := Vector3(-hw, h, 0); var p_r := Vector3(hw, h, 0)
	st.set_smooth_group(-1)  # Flat sides with sharp edges
	# Each side is listed clockwise as seen from outside, or it would be invisible from there
	for corner in [
		l_f, p_r, r_f, l_f, p_l, p_r,  # Front slope
		r_b, p_l, l_b, r_b, p_r, p_l,  # Back slope
		l_b, p_l, l_f, r_f, p_r, r_b,  # Gable ends
	]:
		st.add_vertex(corner)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
