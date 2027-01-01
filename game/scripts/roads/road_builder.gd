class_name RoadBuilder
extends RefCounted
## Generates realistic UV-mapped Himalayan mountain roads with mitered curves,
## compacted gravel shoulders, solid edge lines, terrain-aware sloped embankments
## (eliminating sheer "wall-only" vertical skirts), compact stone breast walls on
## cut slopes, open W-beam guardrails with discrete posts, and Darjeeling street lamps.

const PATH_LAYER := 32  # Footpaths carry people. Cars don't feel their edges
const STONE := 5.0 / BuildingBuilder.STONE_M  # Road lengths are counted in steps of 5 m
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
	var st_embank := SurfaceTool.new(); st_embank.begin(Mesh.PRIMITIVE_TRIANGLES); st_embank.set_smooth_group(-1)
	var st_line := SurfaceTool.new(); st_line.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_edge_line := SurfaceTool.new(); st_edge_line.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wall := SurfaceTool.new(); st_wall.begin(Mesh.PRIMITIVE_TRIANGLES); st_wall.set_smooth_group(-1)
	var st_rail := SurfaceTool.new(); st_rail.begin(Mesh.PRIMITIVE_TRIANGLES); st_rail.set_smooth_group(-1)
	var st_posts := SurfaceTool.new(); st_posts.begin(Mesh.PRIMITIVE_TRIANGLES); st_posts.set_smooth_group(-1)
	var st_pole := SurfaceTool.new(); st_pole.begin(Mesh.PRIMITIVE_TRIANGLES); st_pole.set_smooth_group(-1)
	var st_bulb := SurfaceTool.new(); st_bulb.begin(Mesh.PRIMITIVE_TRIANGLES); st_bulb.set_smooth_group(-1)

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
	var col_path := PackedVector3Array()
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

			var this_id := String(road.get("id", ""))
			var over := _roads_over(a_l, a_r, b_l, b_r, this_id, rank(road), drivable_segs)
			if not drivable:
				_add_deck(st_ped, col_path, [a_l, a_r, b_l, b_r], [0.0, half_w * 0.8, v0 * 3.0, v1 * 3.0], over)
				has_ped = true
				# Neat low stone curb aprons for pedestrian paths (Mall Road / steps), without walls
				var low := Vector3(0.0, -0.18, 0.0)
				for side in [-1.0, 1.0]:
					for part in _open_parts(pa + ra * half_w * side, pb + rb * half_w * side, this_id, drivable_segs):
						var r0: Vector3 = ra.lerp(rb, part.x) * side
						var r1: Vector3 = ra.lerp(rb, part.y) * side
						var i0 := pa.lerp(pb, part.x) + r0 * half_w
						var i1 := pa.lerp(pb, part.y) + r1 * half_w
						var o0 := i0 + r0 * shoulder_w + low
						var o1 := i1 + r1 * shoulder_w + low
						if side < 0.0:
							_add_uv_quad(st_shoulder, o0, i0, o1, i1, 0.0, 0.12, v0, v1)
						else:
							_add_uv_quad(st_shoulder, i0, o0, i1, o1, 0.0, 0.12, v0, v1)
						has_shoulder = true
				continue

			# Where another road joins, neither the gravel nor the white line runs across it
			var sh_drop := Vector3(0.0, -0.09, 0.0)
			for side in [-1.0, 1.0]:
				for part in _open_parts(a_l if side < 0.0 else a_r, b_l if side < 0.0 else b_r, this_id, drivable_segs):
					var p0: Vector3 = pa.lerp(pb, part.x)
					var p1: Vector3 = pa.lerp(pb, part.y)
					var r0: Vector3 = ra.lerp(rb, part.x) * side
					var r1: Vector3 = ra.lerp(rb, part.y) * side
					var g0 := lerpf(v0, v1, part.x) * 2.5
					var g1 := lerpf(v0, v1, part.y) * 2.5
					var i0 := _tuck_under(p0 + r0 * half_w, over)
					var i1 := _tuck_under(p1 + r1 * half_w, over)
					var o0 := _tuck_under(p0 + r0 * (half_w + shoulder_w), over) + sh_drop
					var o1 := _tuck_under(p1 + r1 * (half_w + shoulder_w), over) + sh_drop
					var e0 := _tuck_under(p0 + r0 * (half_w - 0.18), over) + Vector3(0.0, 0.025, 0.0)
					var e1 := _tuck_under(p1 + r1 * (half_w - 0.18), over) + Vector3(0.0, 0.025, 0.0)
					if side < 0.0:
						_add_uv_quad(st_shoulder, o0, i0, o1, i1, 0.0, 0.3, g0, g1)
						if is_main:
							_add_uv_quad(st_edge_line, e0 + r0 * 0.11, e0, e1 + r1 * 0.11, e1, 0, 1, 0, 1)
					else:
						_add_uv_quad(st_shoulder, i0, o0, i1, o1, 0.0, 0.3, g0, g1)
						if is_main:
							_add_uv_quad(st_edge_line, e0, e0 + r0 * 0.11, e1, e1 + r1 * 0.11, 0, 1, 0, 1)
					has_shoulder = true
					has_edge_line = has_edge_line or is_main

			# Subtle center crown on main roads for realistic surface shape & light breakup
			if is_main:
				var crown_a := pa + Vector3(0.0, 0.035, 0.0)
				var crown_b := pb + Vector3(0.0, 0.035, 0.0)
				_add_deck(st_main, col_main, [a_l, crown_a, b_l, crown_b], [0.0, 0.5, v0, v1], over)
				_add_deck(st_main, col_main, [crown_a, a_r, crown_b, b_r], [0.5, 1.0, v0, v1], over)
				has_main = true

				# Dashed golden-yellow center line
				var lo := Vector3(0.0, 0.055, 0.0)
				if i % 2 == 0 and is_nan(_height_over(pa, over)) and is_nan(_height_over(pb, over)):
					var lw := 0.09
					_add_uv_quad(st_line, pa - ra * lw + lo, pa + ra * lw + lo, pb - rb * lw + lo, pb + rb * lw + lo, 0, 1, 0, 1)
					has_line = true
			else:
				_add_deck(st_minor, col_minor, [a_l, a_r, b_l, b_r], [0.0, 1.0, v0, v1], over)
				has_minor = true

			# Compacted gravel/macadam shoulders on both sides
			var sa_l := a_l - ra * shoulder_w + sh_drop
			var sb_l := b_l - rb * shoulder_w + sh_drop
			var sa_r := a_r + ra * shoulder_w + sh_drop
			var sb_r := b_r + rb * shoulder_w + sh_drop
			# Shoulders are solid too, or a wheel off the asphalt drops down the embankment
			var col_road := col_main if is_main else col_minor
			for quad in [[sa_l, a_l, sb_l, b_l], [a_r, sa_r, b_r, sb_r]]:
				_add_deck(null, col_road, quad, [0.0, 0.0, 0.0, 0.0], over)

			# Terrain-aware adaptive edges (battered embankment / short breast wall / flush apron)
			# Sample graded terrain just past each shoulder so roads hug the hillside seamlessly!
			var wu1 := flat_len / 5.0
			var gh_al := _sample_ground(graded_grid, sa_l - ra * 1.6)
			var gh_bl := _sample_ground(graded_grid, sb_l - rb * 1.6)
			var gh_ar := _sample_ground(graded_grid, sa_r + ra * 1.6)
			var gh_br := _sample_ground(graded_grid, sb_r + rb * 1.6)

			# No bank or wall where the edge lies on another road
			for part in _open_parts(sa_l, sb_l, this_id, drivable_segs):
				var res_l := _emit_adaptive_side(st_wall, st_embank, st_shoulder, sa_l.lerp(sb_l, part.x), sa_l.lerp(sb_l, part.y), -ra.lerp(rb, part.x), -ra.lerp(rb, part.y),
					lerpf(gh_al, gh_bl, part.x), lerpf(gh_al, gh_bl, part.y), wu1 * (part.y - part.x), lerpf(v0, v1, part.x), lerpf(v0, v1, part.y))
				has_wall = has_wall or bool(res_l[0])
				has_embank = has_embank or bool(res_l[1])
			for part in _open_parts(sb_r, sa_r, this_id, drivable_segs):
				var res_r := _emit_adaptive_side(st_wall, st_embank, st_shoulder, sb_r.lerp(sa_r, part.x), sb_r.lerp(sa_r, part.y), rb.lerp(ra, part.x), rb.lerp(ra, part.y),
					lerpf(gh_br, gh_ar, part.x), lerpf(gh_br, gh_ar, part.y), wu1 * (part.y - part.x), lerpf(v1, v0, part.x), lerpf(v1, v0, part.y))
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
					if _crosses_other_road(g0, g1, road_id, drivable_segs) or _is_at_door(g0, g1):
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
	_add_static_trimesh(root, "PathCollision", col_path, PATH_LAYER, mats.phys_road_minor)
	_add_static_trimesh(root, "GuardrailCollision", col_barrier, 4, mats.phys_barrier)

	return root


## Where two roads overlap, the one with the higher rank is drawn and the other goes under it.
static func rank(road: Dictionary) -> float:
	if not bool(road.get("drivable", false)):
		return 0.0
	var is_main := String(road.get("category", "secondary")) in ["main", "secondary"]
	# The last part only decides between equal roads, the same way in every map piece
	return (200.0 if is_main else 100.0) + float(road.get("width_m", 4.5)) + float(absi(hash(String(road.get("id", "")))) % 1000) * 0.0001


## The higher-ranked roads that this stretch may lie on.
static func _roads_over(a_l: Vector3, a_r: Vector3, b_l: Vector3, b_r: Vector3, road_id: String, own_rank: float, segs: Array) -> Array:
	var lo := a_l.min(a_r).min(b_l).min(b_r)
	var hi := a_l.max(a_r).max(b_l).max(b_r)
	return segs.filter(func(seg: Dictionary) -> bool:
		var w: float = seg["half_w"] + 4.5
		return seg["rank"] > own_rank and seg["road_id"] != road_id and seg["max_x"] > lo.x - w and seg["min_x"] < hi.x + w and seg["max_z"] > lo.z - w and seg["min_z"] < hi.z + w)


## The height of the road over this point, or NAN. A road on another level of the hill doesn't count.
static func _height_over(p: Vector3, over: Array) -> float:
	var best := NAN
	for seg in over:
		var t: float = ((p.x - seg["ax"]) * seg["dx"] + (p.z - seg["az"]) * seg["dz"]) / seg["lsq"]
		if t < 0.0 or t > 1.0:
			continue  # Past the end of that road there is nothing
		if Vector2(p.x - seg["ax"] - seg["dx"] * t, p.z - seg["az"] - seg["dz"] * t).length() < seg["half_w"]:
			var y := lerpf(seg["ay"], seg["by"], t) + ROAD_DECK_OFFSET_M
			if absf(y - p.y) < 1.0 and (is_nan(best) or y > best):
				best = y
	return best


## Moves a point of a smaller road to just below the bigger one it runs into. The change starts further
## away the more the heights differ, so that cars roll over the join instead of hitting a step.
static func _tuck_under(p: Vector3, over: Array) -> Vector3:
	var most := 0.0
	var y := p.y
	for seg in over:
		var along: float = ((p.x - seg["ax"]) * seg["dx"] + (p.z - seg["az"]) * seg["dz"]) / seg["lsq"]
		var t := clampf(along, 0.0, 1.0)
		var goal := lerpf(seg["ay"], seg["by"], t) + ROAD_DECK_OFFSET_M - 0.03
		var step := absf(goal - p.y)
		if step > 1.3:
			continue  # Another level of the hill
		var gap := Vector2(p.x - seg["ax"] - seg["dx"] * t, p.z - seg["az"] - seg["dz"] * t).length() - float(seg["half_w"]) - 0.9
		var pull := 1.0 - smoothstep(0.0, clampf(step * 6.0, 0.3, 3.5), gap)  # The hill is cut low enough for this much
		pull *= 1.0 - smoothstep(0.7, 1.3, step)
		pull *= 1.0 - smoothstep(0.0, 2.0, absf(along - t) * sqrt(seg["lsq"]))  # Where that road ends, this one carries on
		if pull > most:
			most = pull
			y = lerpf(p.y, goal, pull)
	return Vector3(p.x, y, p.z)


## One stretch of road surface, seen and solid (only solid without st). Corners: left and right at the start, left and right at the
## end. Under a higher-ranked road it is cut into small parts that slip just below that road's surface.
static func _add_deck(st: SurfaceTool, col: PackedVector3Array, c: Array, uv: Array, over: Array) -> void:
	var along := 1
	var across := 1
	if c.any(func(p): return not _tuck_under(p, over).is_equal_approx(p)) or not is_nan(_height_over(((c[0] as Vector3) + c[3]) * 0.5, over)):
		along = maxi(1, int(ceil((c[0] as Vector3).distance_to(c[2]) / 1.2)))
		across = maxi(2, int(ceil((c[0] as Vector3).distance_to(c[1]) / 1.2)))
	var points: Array[Vector3] = []
	var under: Array[bool] = []
	for j in range(along + 1):
		for i in range(across + 1):
			var f := float(i) / across
			var p: Vector3 = (c[0] as Vector3).lerp(c[1], f).lerp((c[2] as Vector3).lerp(c[3], f), float(j) / along)
			under.append(not is_nan(_height_over(p, over)))
			points.append(_tuck_under(p, over))
	for j in range(along):
		for i in range(across):
			var k := j * (across + 1) + i
			var n := k + across + 1
			if under[k] and under[k + 1] and under[n] and under[n + 1]:
				continue
			if st != null:
				_add_uv_quad(st, points[k], points[k + 1], points[n], points[n + 1], lerpf(uv[0], uv[1], float(i) / across), lerpf(uv[0], uv[1], float(i + 1) / across),
					lerpf(uv[2], uv[3], float(j) / along), lerpf(uv[2], uv[3], float(j + 1) / along))
			# Clockwise seen from above: Godot's solid side, so cars drive on the road and not under it
			for corner in [k, n, k + 1, k + 1, n, n + 1]:
				col.append(points[corner])


## The rail leaves room for the steps to a hotel or shop, and for the entrances of Capital Hall and the church.
static func _is_at_door(g0: Vector3, g1: Vector3) -> bool:
	for gate: Vector2 in [LandmarkBuilder.HALL_GATE, LandmarkBuilder.CHURCH_GATE]:
		if gate.distance_to(Geometry2D.get_closest_point_to_segment(gate, Vector2(g0.x, g0.z), Vector2(g1.x, g1.z))) < 3.0:
			return true
	for place in WorldDatabase.doors:
		var at := Vector2(place["road"][0], place["road"][2])
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, Vector2(g0.x, g0.z), Vector2(g1.x, g1.z))) < 2.2:
			return true
	return false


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


## The parts of a road's edge, from 0 to 1 along it, that don't lie on another road.
static func _open_parts(a: Vector3, b: Vector3, road_id: String, drivable_segs: Array) -> Array[Vector2]:
	var steps := maxi(2, int(ceil(a.distance_to(b) / 1.2)))
	var out: Array[Vector2] = []
	for i in range(steps):
		var from := float(i) / steps
		var to := float(i + 1) / steps
		if _on_other_road(a.lerp(b, (from + to) * 0.5), road_id, drivable_segs):
			continue
		if not out.is_empty() and is_equal_approx(out[-1].y, from):
			out[-1].y = to
		else:
			out.append(Vector2(from, to))
	return out


static func _on_other_road(p: Vector3, road_id: String, drivable_segs: Array) -> bool:
	for seg in drivable_segs:
		var w: float = float(seg["half_w"]) + 0.1
		if p.x < seg["min_x"] - w or p.x > seg["max_x"] + w or p.z < seg["min_z"] - w or p.z > seg["max_z"] + w or seg["road_id"] == road_id:
			continue
		var t := clampf(((p.x - float(seg["ax"])) * float(seg["dx"]) + (p.z - float(seg["az"])) * float(seg["dz"])) / float(seg["lsq"]), 0.0, 1.0)
		var off := Vector2(p.x - float(seg["ax"]) - float(seg["dx"]) * t, p.z - float(seg["az"]) - float(seg["dz"]) * t)
		if off.length() < w and absf(lerpf(seg["ay"], seg["by"], t) - p.y) < 1.5:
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
		_add_double_uv_quad(st_wall, ea, eb, la_bot, lb_bot, 0.0, wu1 * STONE, 0.0, lip_h / 5.0 * STONE)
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
		_add_double_uv_quad(st_wall, wa_top, wb_top, ea, eb, 0.0, wu1 * STONE, 0.0, (rise_a + rise_b) / 10.0 * STONE)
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
	_add_bar(st_posts, base, base + Vector3(0.0, height, 0.0), 0.05, 0.05)


## An old iron lamp: a tapering post, an arm that bends over the road and a covered lamp at its end.
static func _add_lamp(st_pole: SurfaceTool, st_bulb: SurfaceTool, base: Vector3, inward: Vector3) -> void:
	var out := inward.normalized()
	var top := base + Vector3(0.0, 4.9, 0.0)
	_add_bar(st_pole, base - Vector3(0.0, 0.4, 0.0), base + Vector3(0.0, 0.7, 0.0), 0.12, 0.10)
	_add_bar(st_pole, base + Vector3(0.0, 0.7, 0.0), top, 0.075, 0.05)
	var elbow := top + out * 0.35 + Vector3(0.0, 0.35, 0.0)
	var end := top + out * 1.15 + Vector3(0.0, 0.42, 0.0)
	_add_bar(st_pole, top, elbow, 0.045, 0.04)
	_add_bar(st_pole, elbow, end, 0.04, 0.035)
	_add_bar(st_pole, end + Vector3(0.0, 0.06, 0.0), end - Vector3(0.0, 0.10, 0.0), 0.06, 0.20)
	_add_bar(st_bulb, end - Vector3(0.0, 0.10, 0.0), end - Vector3(0.0, 0.26, 0.0), 0.13, 0.08)


## A closed four-sided bar that can get thinner towards its end.
static func _add_bar(st: SurfaceTool, from: Vector3, to: Vector3, r0: float, r1: float) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	var other := along.cross(side)
	var ring := [side + other, side - other, -side - other, -side + other]
	for i in range(4):
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		for v in [from + a * r0, to + a * r1, from + b * r0, from + b * r0, to + a * r1, to + b * r1]:
			st.set_uv(Vector2.ZERO)
			st.add_vertex(v)
	for v in [ring[0], ring[1], ring[2], ring[0], ring[2], ring[3]]:
		st.set_uv(Vector2.ZERO)
		st.add_vertex(to + v * r1)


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
