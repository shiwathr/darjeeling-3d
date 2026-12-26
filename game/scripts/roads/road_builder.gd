class_name RoadBuilder
extends RefCounted
## Generates UV-mapped PBR 3D road ribbons, masonry retaining walls, physical guardrails,
## roadside Darjeeling street lamps, and per-surface PhysicsMaterial collision shapes.

const ROAD_DECK_OFFSET_M := 0.35
const PEDESTRIAN_OFFSET_M := 0.14
const SKIRT_DROP_M := 14.0
const GUARDRAIL_H := 0.62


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
	var st_pole := SurfaceTool.new(); st_pole.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bulb := SurfaceTool.new(); st_bulb.begin(Mesh.PRIMITIVE_TRIANGLES)

	var has_main := false
	var has_minor := false
	var has_ped := false
	var has_line := false
	var has_wall := false
	var has_rail := false
	var has_lamps := false

	var col_main := PackedVector3Array()
	var col_minor := PackedVector3Array()
	var col_barrier := PackedVector3Array()

	for road in chunk_data.get("roads", []):
		var pts: Array = road.get("points", [])
		if pts.size() < 2:
			continue
		var drivable := bool(road.get("drivable", false))
		var category := String(road.get("category", "secondary"))
		var half_w := maxf(0.9, float(road.get("width_m", 4.5)) * 0.5)
		var is_main := category == "main" or category == "secondary"
		var y_off := ROAD_DECK_OFFSET_M if drivable else PEDESTRIAN_OFFSET_M

		var cum_dist := 0.0
		var next_lamp_dist := 24.0

		for i in range(pts.size() - 1):
			var pa_raw: Array = pts[i]
			var pb_raw: Array = pts[i + 1]
			var pa := Vector3(float(pa_raw[0]), float(pa_raw[1]) + y_off, float(pa_raw[2]))
			var pb := Vector3(float(pb_raw[0]), float(pb_raw[1]) + y_off, float(pb_raw[2]))
			var seg_vec := pb - pa
			var flat_len := Vector2(seg_vec.x, seg_vec.z).length()
			if flat_len < 0.2:
				continue

			var v0 := cum_dist / 8.0
			var v1 := (cum_dist + flat_len) / 8.0
			cum_dist += flat_len

			var mx := (pa.x + pb.x) * 0.5
			var mz := (pa.z + pb.z) * 0.5
			if mx < x0 or mx >= x1 or mz < z0 or mz >= z1:
				continue

			var right := Vector3(-seg_vec.z / flat_len, 0.0, seg_vec.x / flat_len)
			var fwd := Vector3(seg_vec.x / flat_len, 0.0, seg_vec.z / flat_len) * 0.22

			var a_l := pa - right * half_w - fwd
			var a_r := pa + right * half_w - fwd
			var b_l := pb - right * half_w + fwd
			var b_r := pb + right * half_w + fwd

			if not drivable:
				_add_uv_quad(st_ped, a_l, a_r, b_l, b_r, 0.0, 1.0, v0, v1)
				has_ped = true
			elif is_main:
				_add_uv_quad(st_main, a_l, a_r, b_l, b_r, 0.0, 1.0, v0, v1)
				has_main = true
				col_main.append(a_l); col_main.append(a_r); col_main.append(b_l)
				col_main.append(a_r); col_main.append(b_r); col_main.append(b_l)
				if i % 2 == 0:
					var lw := 0.11
					var lo := Vector3(0.0, 0.03, 0.0)
					_add_uv_quad(st_line, pa - right * lw + lo, pa + right * lw + lo, pb - right * lw + lo, pb + right * lw + lo, 0, 1, 0, 1)
					has_line = true
			else:
				_add_uv_quad(st_minor, a_l, a_r, b_l, b_r, 0.0, 1.0, v0, v1)
				has_minor = true
				col_minor.append(a_l); col_minor.append(a_r); col_minor.append(b_l)
				col_minor.append(a_r); col_minor.append(b_r); col_minor.append(b_l)

			if drivable:
				# Masonry retaining wall skirts dropping deep into steep hillsides
				var drop := Vector3(0.0, -SKIRT_DROP_M, 0.0)
				var wu1 := flat_len / 5.5
				_add_double_uv_quad(st_wall, a_l, b_l, a_l + drop, b_l + drop, 0.0, wu1, 0.0, 3.0)
				_add_double_uv_quad(st_wall, b_r, a_r, b_r + drop, a_r + drop, 0.0, wu1, 0.0, 3.0)
				has_wall = true

				# Physical W-beam guardrails along main mountain roads
				if is_main:
					var r_top := Vector3(0.0, GUARDRAIL_H, 0.0)
					var r_bot := Vector3(0.0, 0.18, 0.0)
					_add_double_uv_quad(st_rail, a_l + r_top, b_l + r_top, a_l + r_bot, b_l + r_bot, 0, 1, 0, 1)
					_add_double_uv_quad(st_rail, b_r + r_top, a_r + r_top, b_r + r_bot, a_r + r_bot, 0, 1, 0, 1)
					has_rail = true

					# Solid barrier collider (slightly taller so fast cars glance off safely instead of climbing over)
					var c_top := Vector3(0.0, 1.05, 0.0)
					_append_double_tri_quad(col_barrier, a_l + c_top, b_l + c_top, a_l, b_l)
					_append_double_tri_quad(col_barrier, b_r + c_top, a_r + c_top, b_r, a_r)

					# Roadside Himalayan colonial street lamps every ~48m on main roads
					if cum_dist >= next_lamp_dist:
						next_lamp_dist = cum_dist + 48.0
						var lamp_side := right if (int(cum_dist / 48.0) % 2 == 0) else -right
						var l_base := pa + lamp_side * (half_w + 0.35)
						_add_lamp(st_pole, st_bulb, l_base, -lamp_side)
						has_lamps = true

	if has_main:
		_commit_mesh(root, "MainRoads", st_main, mats.asphalt_main_mat, true, false)
	if has_minor:
		_commit_mesh(root, "MinorRoads", st_minor, mats.asphalt_minor_mat, true, false)
	if has_ped:
		_commit_mesh(root, "PedestrianPaths", st_ped, mats.pedestrian_mat, true, false)
	if has_line:
		_commit_mesh(root, "LaneMarkings", st_line, mats.lane_line_mat, false, false)
	if has_wall:
		_commit_mesh(root, "RetainingWalls", st_wall, mats.retaining_wall_mat, true, false)
	if has_rail:
		_commit_mesh(root, "Guardrails", st_rail, mats.guardrail_mat, false, false)
	if has_lamps:
		_commit_mesh(root, "StreetLampPoles", st_pole, mats.street_light_pole_mat, false, false)
		_commit_mesh(root, "StreetLampBulbs", st_bulb, mats.street_light_bulb_mat, false, false)

	_add_static_trimesh(root, "MainRoadCollision", col_main, 2, mats.phys_road_main)
	_add_static_trimesh(root, "MinorRoadCollision", col_minor, 2, mats.phys_road_minor)
	_add_static_trimesh(root, "GuardrailCollision", col_barrier, 4, mats.phys_barrier)

	return root


static func _add_lamp(st_pole: SurfaceTool, st_bulb: SurfaceTool, base: Vector3, inward: Vector3) -> void:
	var h := 5.4
	var pw := 0.08
	var top := base + Vector3(0.0, h, 0.0)
	var arm := top + inward.normalized() * 1.15
	# Simple slender 4-sided pole
	var px := Vector3(pw, 0.0, 0.0)
	var pz := Vector3(0.0, 0.0, pw)
	_add_double_uv_quad(st_pole, base - px, base + px, top - px, top + px, 0, 1, 0, 1)
	_add_double_uv_quad(st_pole, base - pz, base + pz, top - pz, top + pz, 0, 1, 0, 1)
	# Lamp arm
	_add_double_uv_quad(st_pole, top - Vector3(0, 0.06, 0), arm - Vector3(0, 0.06, 0), top + Vector3(0, 0.06, 0), arm + Vector3(0, 0.06, 0), 0, 1, 0, 1)
	# Glowing amber lantern head
	var bs := 0.22
	var bp := arm - Vector3(0, 0.18, 0)
	_add_double_uv_quad(st_bulb, bp + Vector3(-bs, bs, -bs), bp + Vector3(bs, bs, -bs), bp + Vector3(-bs, -bs, -bs), bp + Vector3(bs, -bs, -bs), 0, 1, 0, 1)
	_add_double_uv_quad(st_bulb, bp + Vector3(-bs, bs, bs), bp + Vector3(bs, bs, bs), bp + Vector3(-bs, -bs, bs), bp + Vector3(bs, -bs, bs), 0, 1, 0, 1)


static func _add_static_trimesh(parent: Node3D, label: String, faces: PackedVector3Array, layer_bits: int, pmat: PhysicsMaterial) -> void:
	if faces.size() < 3:
		return
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = layer_bits
	body.collision_mask = 0
	body.physics_material_override = pmat
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)


static func _add_uv_quad(st: SurfaceTool, al: Vector3, ar: Vector3, bl: Vector3, br: Vector3, u0: float, u1: float, v0: float, v1: float) -> void:
	st.set_uv(Vector2(u0, v0)); st.add_vertex(al)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(ar)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(bl)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(ar)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(br)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(bl)


static func _add_double_uv_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, u0: float, u1: float, v0: float, v1: float) -> void:
	st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(c)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(d)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(c)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(c)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
	st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(c)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(d)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(b)


static func _append_double_tri_quad(arr: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	arr.append(a); arr.append(b); arr.append(c)
	arr.append(b); arr.append(d); arr.append(c)
	arr.append(c); arr.append(b); arr.append(a)
	arr.append(c); arr.append(d); arr.append(b)


static func _commit_mesh(parent: Node3D, label: String, st: SurfaceTool, mat: Material, with_tangents: bool, cast_shadows: bool) -> void:
	st.generate_normals()
	if with_tangents:
		st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = mat
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
