class_name RoadBuilder
extends RefCounted
## Generates elevation-following 3D road ribbons, markings, retaining walls, guardrails, and collision.
## Keeps road ownership strictly in the chunk containing each segment midpoint to avoid double-drawing.

const ROAD_DECK_OFFSET_M := 0.35
const PEDESTRIAN_OFFSET_M := 0.14
const SKIRT_DROP_M := 14.0


static func build_chunk_roads(chunk_data: Dictionary, mats: MaterialLibrary) -> Node3D:
	var root := Node3D.new()
	var cx := int(chunk_data.get("cx", 0))
	var cz := int(chunk_data.get("cz", 0))
	root.name = "Roads_%d_%d" % [cx, cz]

	var size_m := float(chunk_data.get("size_m", 250.0))
	var x0 := cx * size_m
	var z0 := cz * size_m
	var x1 := x0 + size_m
	var z1 := z0 + size_m

	var st_main := SurfaceTool.new(); st_main.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_minor := SurfaceTool.new(); st_minor.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ped := SurfaceTool.new(); st_ped.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_line := SurfaceTool.new(); st_line.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wall := SurfaceTool.new(); st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rail := SurfaceTool.new(); st_rail.begin(Mesh.PRIMITIVE_TRIANGLES)

	var has_main := false
	var has_minor := false
	var has_ped := false
	var has_line := false
	var has_wall := false
	var has_rail := false

	var col_faces := PackedVector3Array()

	for road in chunk_data.get("roads", []):
		var pts: Array = road.get("points", [])
		if pts.size() < 2:
			continue
		var drivable := bool(road.get("drivable", false))
		var category := String(road.get("category", "secondary"))
		var half_w := maxf(0.9, float(road.get("width_m", 4.5)) * 0.5)
		var is_main := category == "main" or category == "secondary"
		var y_off := ROAD_DECK_OFFSET_M if drivable else PEDESTRIAN_OFFSET_M

		for i in range(pts.size() - 1):
			var pa_raw: Array = pts[i]
			var pb_raw: Array = pts[i + 1]
			var mx := (float(pa_raw[0]) + float(pb_raw[0])) * 0.5
			var mz := (float(pa_raw[2]) + float(pb_raw[2])) * 0.5
			# Assign segment exclusively to its midpoint chunk to eliminate duplicates/z-fighting
			if mx < x0 or mx >= x1 or mz < z0 or mz >= z1:
				continue

			var pa := Vector3(float(pa_raw[0]), float(pa_raw[1]) + y_off, float(pa_raw[2]))
			var pb := Vector3(float(pb_raw[0]), float(pb_raw[1]) + y_off, float(pb_raw[2]))
			var dir := pb - pa
			var flat_len := Vector2(dir.x, dir.z).length()
			if flat_len < 0.2:
				continue
			var right := Vector3(-dir.z / flat_len, 0.0, dir.x / flat_len)

			var a_l := pa - right * half_w
			var a_r := pa + right * half_w
			var b_l := pb - right * half_w
			var b_r := pb + right * half_w

			# Slight overlap to hide hairline cracks across curved joints
			var fwd := Vector3(dir.x / flat_len, 0.0, dir.z / flat_len) * 0.22
			a_l -= fwd; a_r -= fwd
			b_l += fwd; b_r += fwd

			if not drivable:
				_add_quad(st_ped, a_l, a_r, b_l, b_r)
				has_ped = true
			elif is_main:
				_add_quad(st_main, a_l, a_r, b_l, b_r)
				has_main = true
				# Dashed yellow-cream center lane line on main/secondary Darjeeling roads
				if i % 2 == 0:
					var lw := 0.11
					var lo := Vector3(0.0, 0.03, 0.0)
					_add_quad(st_line, pa - right * lw + lo, pa + right * lw + lo, pb - right * lw + lo, pb + right * lw + lo)
					has_line = true
			else:
				_add_quad(st_minor, a_l, a_r, b_l, b_r)
				has_minor = true

			if drivable:
				# Collision faces for smooth vehicle tire rolling
				col_faces.append(a_l); col_faces.append(a_r); col_faces.append(b_l)
				col_faces.append(a_r); col_faces.append(b_r); col_faces.append(b_l)

				# Stone retaining wall skirts dropping deep into steep hillsides so roads never float
				var drop := Vector3(0.0, -SKIRT_DROP_M, 0.0)
				_add_quad_double_sided(st_wall, a_l, b_l, a_l + drop, b_l + drop)
				_add_quad_double_sided(st_wall, b_r, a_r, b_r + drop, a_r + drop)
				has_wall = true

				# Low concrete/steel parapet guardrail along main mountain roads
				if is_main:
					var r_off := Vector3(0.0, 0.55, 0.0)
					var r_base := Vector3(0.0, 0.0, 0.0)
					_add_quad_double_sided(st_rail, a_l + r_off, b_l + r_off, a_l + r_base, b_l + r_base)
					_add_quad_double_sided(st_rail, b_r + r_off, a_r + r_off, b_r + r_base, a_r + r_base)
					has_rail = true

	if has_main:
		_commit_mesh(root, "MainRoads", st_main, mats.asphalt_main_mat, false)
	if has_minor:
		_commit_mesh(root, "MinorRoads", st_minor, mats.asphalt_minor_mat, false)
	if has_ped:
		_commit_mesh(root, "PedestrianPaths", st_ped, mats.pedestrian_mat, false)
	if has_line:
		_commit_mesh(root, "LaneMarkings", st_line, mats.lane_line_mat, false)
	if has_wall:
		_commit_mesh(root, "RetainingWalls", st_wall, mats.retaining_wall_mat, false)
	if has_rail:
		_commit_mesh(root, "Guardrails", st_rail, mats.guardrail_mat, false)

	if col_faces.size() >= 3:
		var body := StaticBody3D.new()
		body.name = "RoadCollision"
		body.collision_layer = 2
		body.collision_mask = 0
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		root.add_child(body)

	return root


static func _add_quad(st: SurfaceTool, al: Vector3, ar: Vector3, bl: Vector3, br: Vector3) -> void:
	st.add_vertex(al); st.add_vertex(ar); st.add_vertex(bl)
	st.add_vertex(ar); st.add_vertex(br); st.add_vertex(bl)


static func _add_quad_double_sided(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(b); st.add_vertex(d); st.add_vertex(c)
	st.add_vertex(c); st.add_vertex(b); st.add_vertex(a)
	st.add_vertex(c); st.add_vertex(d); st.add_vertex(b)


static func _commit_mesh(parent: Node3D, label: String, st: SurfaceTool, mat: Material, cast_shadows: bool) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = mat
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
