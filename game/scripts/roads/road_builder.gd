class_name RoadBuilder
extends RefCounted
## Generates realistic UV-mapped Himalayan mountain roads with mitered curves,
## compacted gravel shoulders, solid edge lines, terrain-aware sloped embankments
## (eliminating sheer "wall-only" vertical skirts), compact stone breast walls on
## cut slopes, open W-beam guardrails with discrete posts, and Darjeeling street lamps.

const ROAD_DECK_OFFSET_M := 0.34
const PEDESTRIAN_OFFSET_M := 0.14
const GUARDRAIL_POST_H := 0.72
const GUARDRAIL_BOT_H := 0.44
const GUARDRAIL_TOP_H := 0.64
## Too small to see from far away, so phones skip them there. Measured to the middle of a 250 m piece.
const SMALL_PARTS := ["LaneMarkings", "EdgeMarkings", "Guardrails", "GuardrailPosts", "StreetLampPoles", "StreetLampBulbs"]
const SMALL_PARTS_FAR_M := 380.0


static func build_chunk_roads(chunk_data: Dictionary, mats: MaterialLibrary, graded_grid: Dictionary = {}, drivable_segs: Array = []) -> Node3D:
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
	var st_shoulder := SurfaceTool.new(); st_shoulder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_embank := SurfaceTool.new(); st_embank.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_line := SurfaceTool.new(); st_line.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_edge_line := SurfaceTool.new(); st_edge_line.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wall := SurfaceTool.new(); st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rail := SurfaceTool.new(); st_rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_posts := SurfaceTool.new(); st_posts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_pole := SurfaceTool.new(); st_pole.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bulb := SurfaceTool.new(); st_bulb.begin(Mesh.PRIMITIVE_TRIANGLES)

	var has_main := false
	var has_minor := false
	var has_ped := false
	var has_shoulder := false
	var has_embank := false
	var has_line := false
	var has_edge_line := false
	var has_wall := false
	var has_rail := false
	var has_posts := false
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
		var shoulder_w := (0.85 if is_main else 0.50) if drivable else 0.30
		var y_off := ROAD_DECK_OFFSET_M if drivable else PEDESTRIAN_OFFSET_M

		# Build mitered per-vertex lateral vectors so hairpins & curves connect cleanly
		var vpts := PackedVector3Array()
		vpts.resize(pts.size())
		for i in range(pts.size()):
			var pr: Array = pts[i]
			vpts[i] = Vector3(float(pr[0]), float(pr[1]) + y_off, float(pr[2]))

		var rights := PackedVector3Array()
		rights.resize(pts.size())
		for i in range(pts.size()):
			var dir_prev := Vector2.ZERO
			var dir_next := Vector2.ZERO
			if i > 0:
				var dp := vpts[i] - vpts[i - 1]
				var lp := Vector2(dp.x, dp.z).length()
				if lp > 0.05:
					dir_prev = Vector2(dp.x / lp, dp.z / lp)
			if i < pts.size() - 1:
				var dn := vpts[i + 1] - vpts[i]
				var ln := Vector2(dn.x, dn.z).length()
				if ln > 0.05:
					dir_next = Vector2(dn.x / ln, dn.z / ln)
			var avg := dir_prev + dir_next
			if avg.length_squared() < 0.001:
				avg = dir_next if dir_next.length_squared() > 0.0 else dir_prev
			if avg.length_squared() < 0.001:
				rights[i] = Vector3(1.0, 0.0, 0.0)
			else:
				var tang := avg.normalized()
				var miter := Vector2(-tang.y, tang.x)
				var ref_n := Vector2(-dir_next.y, dir_next.x) if dir_next.length_squared() > 0.0 else miter
				var denom := miter.dot(ref_n)
				var miter_scale := 1.0 if absf(denom) < 0.45 else clampf(1.0 / denom, 0.85, 1.55)
				rights[i] = Vector3(miter.x * miter_scale, 0.0, miter.y * miter_scale)

		var cum_dist := 0.0
		var next_lamp_dist := 24.0
		var next_post_dist := 0.0

		for i in range(vpts.size() - 1):
			var pa := vpts[i]
			var pb := vpts[i + 1]
			var seg_vec := pb - pa
			var flat_len := Vector2(seg_vec.x, seg_vec.z).length()
			if flat_len < 0.2:
				continue

			var v0 := cum_dist / 7.5
			var v1 := (cum_dist + flat_len) / 7.5
			cum_dist += flat_len

			var mx := (pa.x + pb.x) * 0.5
			var mz := (pa.z + pb.z) * 0.5
			if mx < x0 or mx >= x1 or mz < z0 or mz >= z1:
				continue

			var ra := rights[i]
			var rb := rights[i + 1]

			var a_l := pa - ra * half_w
			var a_r := pa + ra * half_w
			var b_l := pb - rb * half_w
			var b_r := pb + rb * half_w

			if not drivable:
				_add_uv_quad(st_ped, a_l, a_r, b_l, b_r, 0.0, 1.0, v0, v1)
				has_ped = true
				# Neat low stone curb aprons for pedestrian paths (Mall Road / steps) — NO walls
				var pa_sl := a_l - ra * shoulder_w + Vector3(0.0, -0.18, 0.0)
				var pb_sl := b_l - rb * shoulder_w + Vector3(0.0, -0.18, 0.0)
				var pa_sr := a_r + ra * shoulder_w + Vector3(0.0, -0.18, 0.0)
				var pb_sr := b_r + rb * shoulder_w + Vector3(0.0, -0.18, 0.0)
				_add_uv_quad(st_shoulder, pa_sl, a_l, pb_sl, b_l, 0.0, 0.3, v0, v1)
				_add_uv_quad(st_shoulder, a_r, pa_sr, b_r, pb_sr, 0.0, 0.3, v0, v1)
				has_shoulder = true
				continue

			# Subtle center crown on main roads for realistic surface shape & light breakup
			if is_main:
				var crown_a := pa + Vector3(0.0, 0.035, 0.0)
				var crown_b := pb + Vector3(0.0, 0.035, 0.0)
				_add_uv_quad(st_main, a_l, crown_a, b_l, crown_b, 0.0, 0.5, v0, v1)
				_add_uv_quad(st_main, crown_a, a_r, crown_b, b_r, 0.5, 1.0, v0, v1)
				has_main = true
				# Clockwise seen from above: Godot's solid side, so cars drive on the road and not under it
				col_main.append(a_l); col_main.append(b_l); col_main.append(crown_a)
				col_main.append(crown_a); col_main.append(b_l); col_main.append(crown_b)
				col_main.append(crown_a); col_main.append(crown_b); col_main.append(a_r)
				col_main.append(a_r); col_main.append(crown_b); col_main.append(b_r)

				# Dashed golden-yellow center line
				var lo := Vector3(0.0, 0.055, 0.0)
				if i % 2 == 0:
					var lw := 0.09
					_add_uv_quad(st_line, pa - ra * lw + lo, pa + ra * lw + lo, pb - rb * lw + lo, pb + rb * lw + lo, 0, 1, 0, 1)
					has_line = true

				# Solid crisp white/cream edge lines along both sides
				var eo := Vector3(0.0, 0.025, 0.0)
				var ew := 0.11
				var e_off := half_w - 0.18
				_add_uv_quad(st_edge_line, pa - ra * (e_off + ew) + eo, pa - ra * e_off + eo, pb - rb * (e_off + ew) + eo, pb - rb * e_off + eo, 0, 1, v0, v1)
				_add_uv_quad(st_edge_line, pa + ra * e_off + eo, pa + ra * (e_off + ew) + eo, pb + rb * e_off + eo, pb + rb * (e_off + ew) + eo, 0, 1, v0, v1)
				has_edge_line = true
			else:
				_add_uv_quad(st_minor, a_l, a_r, b_l, b_r, 0.0, 1.0, v0, v1)
				has_minor = true
				col_minor.append(a_l); col_minor.append(b_l); col_minor.append(a_r)
				col_minor.append(a_r); col_minor.append(b_l); col_minor.append(b_r)

			# Compacted gravel/macadam shoulders on both sides
			var sh_drop := Vector3(0.0, -0.09, 0.0)
			var sa_l := a_l - ra * shoulder_w + sh_drop
			var sb_l := b_l - rb * shoulder_w + sh_drop
			var sa_r := a_r + ra * shoulder_w + sh_drop
			var sb_r := b_r + rb * shoulder_w + sh_drop
			_add_uv_quad(st_shoulder, sa_l, a_l, sb_l, b_l, 0.0, 0.5, v0, v1)
			_add_uv_quad(st_shoulder, a_r, sa_r, b_r, sb_r, 0.0, 0.5, v0, v1)
			has_shoulder = true
			# Shoulders are solid too, or a wheel off the asphalt drops down the embankment
			var col_road := col_main if is_main else col_minor
			for quad in [[sa_l, a_l, sb_l, b_l], [a_r, sa_r, b_r, sb_r]]:
				col_road.append(quad[0]); col_road.append(quad[2]); col_road.append(quad[1])
				col_road.append(quad[1]); col_road.append(quad[2]); col_road.append(quad[3])

			# Terrain-aware adaptive edges (battered embankment / short breast wall / flush apron)
			# Sample graded terrain just past each shoulder so roads hug the hillside seamlessly!
			var wu1 := flat_len / 5.0
			var gh_al := _sample_ground(graded_grid, sa_l - ra * 1.6)
			var gh_bl := _sample_ground(graded_grid, sb_l - rb * 1.6)
			var gh_ar := _sample_ground(graded_grid, sa_r + ra * 1.6)
			var gh_br := _sample_ground(graded_grid, sb_r + rb * 1.6)

			var res_l := _emit_adaptive_side(st_wall, st_embank, st_shoulder, sa_l, sb_l, -ra, -rb, gh_al, gh_bl, wu1, v0, v1)
			has_wall = has_wall or bool(res_l[0])
			has_embank = has_embank or bool(res_l[1])

			var res_r := _emit_adaptive_side(st_wall, st_embank, st_shoulder, sb_r, sa_r, rb, ra, gh_br, gh_ar, wu1, v1, v0)
			has_wall = has_wall or bool(res_r[0])
			has_embank = has_embank or bool(res_r[1])

			# Open Himalayan W-beam guardrails with discrete posts on main roads
			if is_main:
				var r_top := Vector3(0.0, GUARDRAIL_TOP_H, 0.0)
				var r_bot := Vector3(0.0, GUARDRAIL_BOT_H, 0.0)
				var g_inset_a := ra * (shoulder_w * 0.65)
				var g_inset_b := rb * (shoulder_w * 0.65)
				var gal := a_l - g_inset_a
				var gbl := b_l - g_inset_b
				var gar := a_r + g_inset_a
				var gbr := b_r + g_inset_b

				# Leave the rail open wherever another road joins or crosses
				var road_id := String(road.get("id", ""))
				var post_here := cum_dist >= next_post_dist
				if post_here:
					next_post_dist = cum_dist + 4.5
				var c_top := Vector3(0.0, 1.05, 0.0)
				for side in [[gal, gbl], [gbr, gar]]:
					var g0: Vector3 = side[0]
					var g1: Vector3 = side[1]
					if _crosses_other_road(g0, g1, road_id, drivable_segs):
						continue
					_add_double_uv_quad(st_rail, g0 + r_top, g1 + r_top, g0 + r_bot, g1 + r_bot, 0, 1, 0, 1)
					has_rail = true
					# Discrete guardrail posts every ~4.5m so valley scenery is visible under the rail
					if post_here:
						_add_guardrail_post(st_posts, (gal if side[0] == gal else gar) + Vector3(0.0, -0.10, 0.0), GUARDRAIL_POST_H)
						has_posts = true
					# Solid invisible barrier collider keeps fast vehicles safely on mountain curves
					_append_double_tri_quad(col_barrier, g0 + c_top, g1 + c_top, g0, g1)

				# Roadside Himalayan colonial street lamps every ~48m on main roads
				if cum_dist >= next_lamp_dist:
					next_lamp_dist = cum_dist + 48.0
					var lamp_side := ra.normalized() if (int(cum_dist / 48.0) % 2 == 0) else -ra.normalized()
					var l_base := pa + lamp_side * (half_w + shoulder_w + 0.15)
					_add_lamp(st_pole, st_bulb, l_base, -lamp_side)
					has_lamps = true

	if has_main:
		_commit_mesh(root, "MainRoads", st_main, mats.asphalt_main_mat, true, false)
	if has_minor:
		_commit_mesh(root, "MinorRoads", st_minor, mats.asphalt_minor_mat, true, false)
	if has_ped:
		_commit_mesh(root, "PedestrianPaths", st_ped, mats.pedestrian_mat, true, false)
	if has_shoulder:
		_commit_mesh(root, "RoadShoulders", st_shoulder, mats.shoulder_mat, true, false)
	if has_embank:
		_commit_mesh(root, "RoadEmbankments", st_embank, mats.embankment_mat, true, false)
	if has_line:
		_commit_mesh(root, "LaneMarkings", st_line, mats.lane_line_mat, false, false)
	if has_edge_line:
		_commit_mesh(root, "EdgeMarkings", st_edge_line, mats.edge_line_mat, false, false)
	if has_wall:
		_commit_mesh(root, "RetainingWalls", st_wall, mats.retaining_wall_mat, true, true)
	if has_rail:
		_commit_mesh(root, "Guardrails", st_rail, mats.guardrail_mat, false, false)
	if has_posts:
		_commit_mesh(root, "GuardrailPosts", st_posts, mats.guardrail_post_mat, false, false)
	if has_lamps:
		_commit_mesh(root, "StreetLampPoles", st_pole, mats.street_light_pole_mat, false, false)
		_commit_mesh(root, "StreetLampBulbs", st_bulb, mats.street_light_bulb_mat, false, false)

	_add_static_trimesh(root, "MainRoadCollision", col_main, 2, mats.phys_road_main)
	_add_static_trimesh(root, "MinorRoadCollision", col_minor, 2, mats.phys_road_minor)
	_add_static_trimesh(root, "GuardrailCollision", col_barrier, 4, mats.phys_barrier)

	return root


static func _crosses_other_road(g0: Vector3, g1: Vector3, road_id: String, drivable_segs: Array) -> bool:
	var a := Vector2(g0.x, g0.z)
	var b := Vector2(g1.x, g1.z)
	var lo := a.min(b)
	var hi := a.max(b)
	var dir := (b - a).normalized()
	for seg in drivable_segs:
		# A road that comes through the rail line needs room to turn in. One that ends short of it
		# (the far side of a T-junction) or simply continues alongside keeps the rail.
		var p := Vector2(seg["ax"], seg["az"])
		var q := Vector2(seg["bx"], seg["bz"])
		var comes_through := dir.cross(p - a) * dir.cross(q - a) < 0.0
		var at_angle := absf(dir.dot((q - p).normalized())) < 0.94
		var reach := float(seg["half_w"]) + (1.8 if comes_through and at_angle else 0.4)
		if seg["max_x"] < lo.x - reach or seg["min_x"] > hi.x + reach or seg["max_z"] < lo.y - reach or seg["min_z"] > hi.y + reach:
			continue
		# A road on another level of the hill still needs its rail
		if seg["road_id"] == road_id or absf((float(seg["ay"]) + float(seg["by"])) * 0.5 - g0.y) > 3.5:
			continue
		var near := Geometry2D.get_closest_points_between_segments(a, b, p, q)
		if near[0].distance_to(near[1]) < reach:
			return true
	return false


static func _sample_ground(grid: Dictionary, p: Vector3) -> float:
	if not grid.is_empty():
		return TerrainBuilder.sample_graded_height(grid, p.x, p.z)
	return WorldDatabase.get_ground_height(p.x, p.z)


static func _emit_adaptive_side(
	st_wall: SurfaceTool,
	st_embank: SurfaceTool,
	st_shoulder: SurfaceTool,
	ea: Vector3,
	eb: Vector3,
	out_a: Vector3,
	out_b: Vector3,
	gh_a: float,
	gh_b: float,
	wu1: float,
	v0: float,
	v1: float
) -> Array:
	## Adaptive hillside road edge:
	## - Flush: gentle gravel apron tapering into terrain (NO wall)
	## - Fill (valley drop): low stone edge lip + sloped grassy-slate embankment batter
	## - Cut (uphill): short battered stone breast wall meeting the carved hillside
	var da := ea.y - gh_a
	var db := eb.y - gh_b
	var avg_diff := (da + db) * 0.5
	var n_out_a := out_a.normalized()
	var n_out_b := out_b.normalized()
	var used_wall := false
	var used_embank := false

	if avg_diff > 0.65:
		# VALLEY / FILL SIDE: compact stone edge lip (0.55m), then sloped earthen embankment!
		var lip_h := minf(avg_diff, 0.58)
		var drop_a := clampf(da + 0.55, 0.85, 6.2)
		var drop_b := clampf(db + 0.55, 0.85, 6.2)
		var la_bot := ea + n_out_a * 0.24 - Vector3(0.0, lip_h, 0.0)
		var lb_bot := eb + n_out_b * 0.24 - Vector3(0.0, lip_h, 0.0)
		_add_double_uv_quad(st_wall, ea, eb, la_bot, lb_bot, 0.0, wu1, 0.0, 0.45)
		used_wall = true

		if maxf(drop_a, drop_b) > lip_h + 0.15:
			var flare_a := minf((drop_a - lip_h) * 0.90 + 0.5, 4.8)
			var flare_b := minf((drop_b - lip_h) * 0.90 + 0.5, 4.8)
			var fa_bot := ea + n_out_a * flare_a - Vector3(0.0, drop_a, 0.0)
			var fb_bot := eb + n_out_b * flare_b - Vector3(0.0, drop_b, 0.0)
			_add_double_uv_quad(st_embank, la_bot, lb_bot, fa_bot, fb_bot, 0.0, wu1 * 0.8, 0.0, 1.2)
			used_embank = true
	elif avg_diff < -0.55:
		# UPHILL / CUT SIDE: compact battered stone breast wall up to the carved bank + stone coping cap
		var rise_a := clampf(-da + 0.35, 0.65, 2.4)
		var rise_b := clampf(-db + 0.35, 0.65, 2.4)
		var wa_top := ea + n_out_a * 0.35 + Vector3(0.0, rise_a, 0.0)
		var wb_top := eb + n_out_b * 0.35 + Vector3(0.0, rise_b, 0.0)
		_add_double_uv_quad(st_wall, wa_top, wb_top, ea, eb, 0.0, wu1, 0.0, 0.85)
		# Small coping shelf tying into hillside
		var ca_back := wa_top + n_out_a * 1.15 - Vector3(0.0, 0.10, 0.0)
		var cb_back := wb_top + n_out_b * 1.15 - Vector3(0.0, 0.10, 0.0)
		_add_double_uv_quad(st_embank, ca_back, cb_back, wa_top, wb_top, 0.0, wu1 * 0.8, 0.0, 0.5)
		used_wall = true
		used_embank = true
	else:
		# FLUSH SIDE: clean tapered gravel/earth shoulder apron — ZERO wall!
		var ap_a := ea + n_out_a * 1.15 - Vector3(0.0, 0.55, 0.0)
		var ap_b := eb + n_out_b * 1.15 - Vector3(0.0, 0.55, 0.0)
		_add_double_uv_quad(st_shoulder, ea, eb, ap_a, ap_b, 0.0, wu1 * 0.7, v0, v1)

	return [used_wall, used_embank]


static func _add_guardrail_post(st_posts: SurfaceTool, base: Vector3, height: float) -> void:
	var pw := 0.055
	var top := base + Vector3(0.0, height, 0.0)
	var px := Vector3(pw, 0.0, 0.0)
	var pz := Vector3(0.0, 0.0, pw)
	_add_double_uv_quad(st_posts, base - px, base + px, top - px, top + px, 0, 1, 0, 1)
	_add_double_uv_quad(st_posts, base - pz, base + pz, top - pz, top + pz, 0, 1, 0, 1)


static func _add_lamp(st_pole: SurfaceTool, st_bulb: SurfaceTool, base: Vector3, inward: Vector3) -> void:
	var h := 5.4
	var pw := 0.08
	var top := base + Vector3(0.0, h, 0.0)
	var arm := top + inward.normalized() * 1.15
	var px := Vector3(pw, 0.0, 0.0)
	var pz := Vector3(0.0, 0.0, pw)
	_add_double_uv_quad(st_pole, base - px, base + px, top - px, top + px, 0, 1, 0, 1)
	_add_double_uv_quad(st_pole, base - pz, base + pz, top - pz, top + pz, 0, 1, 0, 1)
	_add_double_uv_quad(st_pole, top - Vector3(0, 0.06, 0), arm - Vector3(0, 0.06, 0), top + Vector3(0, 0.06, 0), arm + Vector3(0, 0.06, 0), 0, 1, 0, 1)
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


## A flat surface seen from above. Vertices run clockwise from above, which is the side Godot draws.
static func _add_uv_quad(st: SurfaceTool, al: Vector3, ar: Vector3, bl: Vector3, br: Vector3, u0: float, u1: float, v0: float, v1: float) -> void:
	st.set_uv(Vector2(u0, v0)); st.add_vertex(al)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(bl)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(ar)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(ar)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(bl)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(br)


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
	if GameConfig.is_phone and label in SMALL_PARTS:
		mi.visibility_range_end = SMALL_PARTS_FAR_M
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
