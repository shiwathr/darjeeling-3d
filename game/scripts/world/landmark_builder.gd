class_name LandmarkBuilder
extends RefCounted
## Constructs recognizable architectural 3D models at real OSM-verified Darjeeling landmark coordinates.
## A model in assets/models/landmarks/ is used instead. Its file has the landmark's id, except for these:

const MODEL_NAMES := {"observatory_hill": "observatory_hill_gate", "ghoom": "ghum_station"}
const MODEL_SEEN_M := 1500.0

## Landmarks with a building of their own. The plain house that the map has there is left out.
const OWN_BUILDING := ["darjeeling_station", "ghoom", "peace_pagoda", "darjeeling_municipality"]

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

		# Readable floating label above landmark
		var lbl := PlaceLabelsOverlay.make_name("%s\n%.0f m" % [nm, elev], Vector3(0.0, 17.5 if lid == "peace_pagoda" else 13.5, 0.0), 1, Color(1.0, 0.94, 0.78))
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
	var solid := model.find_children("*", "StaticBody3D", true, false)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = MODEL_SEEN_M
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
	# Flagstone promenade terrace
	_cyl(parent, 12.5, 13.0, 4.0, Vector3(0.0, -1.7, 0.0), mats.pedestrian_mat, 16)
	# Octagonal Victorian bandstand pavilion
	_cyl(parent, 4.6, 4.8, 0.9, Vector3(0.0, 0.7, 0.0), mats.landmark_white_mat, 8)
	for i in range(8):
		var a := float(i) * TAU / 8.0
		_cyl(parent, 0.14, 0.16, 3.6, Vector3(cos(a) * 3.8, 2.9, sin(a) * 3.8), mats.landmark_green_mat, 6)
	var dome := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.2; cm.bottom_radius = 5.4; cm.height = 2.6; cm.radial_segments = 8
	dome.mesh = cm
	dome.position = Vector3(0.0, 5.9, 0.0)
	dome.material_override = mats.landmark_green_mat
	parent.add_child(dome)
	_cyl(parent, 0.08, 0.12, 1.4, Vector3(0.0, 7.6, 0.0), mats.landmark_gold_mat, 6)
	# Prayer flag strings leading away
	_add_prayer_flag_line(parent, Vector3(-11.0, 5.0, 4.0), Vector3(11.0, 5.0, 4.0), mats)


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
	_box(parent, Vector3(15.0, 6.0, 10.0), Vector3(0.0, -2.5, 0.0), mats.retaining_wall_mat, true, mats.phys_building)
	_box(parent, Vector3(13.5, 7.2, 8.2), Vector3(0.0, 4.1, 0.0), mats.facade_mats[0], true, mats.phys_building, Vector3.ZERO, Vector2(13.8, 12.8))
	_prism_roof(parent, 14.8, 9.6, 3.0, Vector3(0.0, 7.7, 0.0), mats.landmark_green_mat)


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
