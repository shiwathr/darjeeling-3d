class_name BuildingBuilder
extends RefCounted
## Generates realistic Himalayan hill-town architecture from real OSM footprints:
## world-scale multi-story windowed facade UVs, night-lit emission windows, overhanging
## corrugated GI tin roofs, stone masonry plinths, and building collision PhysicsMaterials.

const STONE_M := 2.4  # How much wall the stone picture shows
const TIN_M := 2.2


static func build_chunk_buildings(chunk_data: Dictionary, mats: MaterialLibrary, drivable_segs: Array = []) -> Node3D:
	var root := Node3D.new()
	root.name = "Buildings_%s_%s" % [chunk_data.get("cx", 0), chunk_data.get("cz", 0)]

	var buildings: Array = chunk_data.get("buildings", [])
	if buildings.is_empty():
		return root

	var wall_tools: Array[SurfaceTool] = []
	var wall_used: Array[bool] = []
	for _i in range(mats.facade_mats.size()):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(-1)  # Flat sides
		wall_tools.append(st); wall_used.append(false)

	var roof_tools: Array[SurfaceTool] = []
	var roof_used: Array[bool] = []
	for _i in range(mats.roof_mats.size()):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(-1)  # Flat sides
		roof_tools.append(st); roof_used.append(false)

	var plinth_st := SurfaceTool.new(); plinth_st.begin(Mesh.PRIMITIVE_TRIANGLES); plinth_st.set_smooth_group(-1)  # Flat sides
	var has_plinth := false
	var col_faces := PackedVector3Array()

	for b in buildings:
		var poly2d := footprint(b, drivable_segs)
		if poly2d.is_empty() or LandmarkBuilder.has_site_in(poly2d):
			continue
		var tris := Geometry2D.triangulate_polygon(poly2d)
		if tris.size() < 3:
			continue

		var base_y := float(b.get("base_y", 0.0))
		var h := maxf(3.2, float(b.get("height_m", 7.5)))
		var plinth_drop := clampf(float(b.get("plinth_drop_m", 4.0)), 1.5, 18.0)
		var y_bot := base_y - plinth_drop
		var y_top := base_y + h
		var f_idx := clampi(int(b.get("color_idx", 0)) % mats.facade_mats.size(), 0, mats.facade_mats.size() - 1)
		var r_idx := clampi(int(b.get("color_idx", 0)) % mats.roof_mats.size(), 0, mats.roof_mats.size() - 1)
		var pitched := String(b.get("roof_style", "pitched")) == "pitched"

		var wt := wall_tools[f_idx]
		var rt := roof_tools[r_idx]
		wall_used[f_idx] = true
		roof_used[r_idx] = true

		var center_arr: Array = b.get("center", [0.0, base_y, 0.0])
		var cx := float(center_arr[0])
		var cz := float(center_arr[2])
		var center2 := Vector2(cx, cz)

		# Perimeter multi-story windowed walls + stone masonry retaining plinth
		var n := poly2d.size()
		var v_wall_top := h / 12.8  # The picture holds 4 storeys
		var v_plinth := plinth_drop / STONE_M
		for i in range(n):
			var p0 := poly2d[i]
			var p1 := poly2d[(i + 1) % n]
			var edge_len := p0.distance_to(p1)
			var u_len := maxf(1.0, round(edge_len / 2.3)) / 6.0  # and 6 windows. No wall cuts a window in half

			var u0 := float((i + f_idx) % 6) / 6.0  # Not every wall starts with the same window
			var down := float(int(absf(cx)) % 4) * 0.25
			var a := Vector3(p0.x, base_y, p0.y)
			var c := Vector3(p1.x, base_y, p1.y)
			var at := Vector3(p0.x, y_top, p0.y)
			var ct := Vector3(p1.x, y_top, p1.y)
			_add_double_uv_quad(wt, at, ct, a, c, u0, u0 + u_len, down, down + v_wall_top)

			var ab := Vector3(p0.x, y_bot, p0.y)
			var cb := Vector3(p1.x, y_bot, p1.y)
			_add_double_uv_quad(plinth_st, a, c, ab, cb, 0.0, edge_len / STONE_M, 0.0, v_plinth)
			has_plinth = true

			col_faces.append(ab); col_faces.append(cb); col_faces.append(at)
			col_faces.append(cb); col_faces.append(ct); col_faces.append(at)

		# Roof with realistic Himalayan rain-shedding overhang eaves (+0.38m)
		if pitched and poly2d.size() <= 10:
			var peak := Vector3(cx, y_top + clampf(h * 0.24, 1.3, 3.1), cz)
			for i in range(n):
				var p0 := poly2d[i]
				var p1 := poly2d[(i + 1) % n]
				var e0 := p0 + (p0 - center2).normalized() * 0.38
				var e1 := p1 + (p1 - center2).normalized() * 0.38
				var v0 := Vector3(e0.x, y_top - 0.12, e0.y)
				var v1 := Vector3(e1.x, y_top - 0.12, e1.y)
				# The sheets run straight down the slope, whatever the shape of the house
				var along := (e1 - e0).normalized()
				var ru := e0.distance_to(e1) / TIN_M
				var pu := (center2 - e0).dot(along) / TIN_M
				var pv := Vector2(absf((center2 - e0).cross(along)), peak.y - v0.y).length() / TIN_M
				rt.set_uv(Vector2(0.0, 0.0)); rt.add_vertex(v0)
				rt.set_uv(Vector2(ru, 0.0)); rt.add_vertex(v1)
				rt.set_uv(Vector2(pu, pv)); rt.add_vertex(peak)
				rt.set_uv(Vector2(ru, 0.0)); rt.add_vertex(v1)
				rt.set_uv(Vector2(0.0, 0.0)); rt.add_vertex(v0)
				rt.set_uv(Vector2(pu, pv)); rt.add_vertex(peak)
		else:
			for t in range(0, tris.size(), 3):
				var p0 := poly2d[tris[t]]
				var p1 := poly2d[tris[t + 1]]
				var p2 := poly2d[tris[t + 2]]
				var v0 := Vector3(p0.x, y_top, p0.y)
				var v1 := Vector3(p1.x, y_top, p1.y)
				var v2 := Vector3(p2.x, y_top, p2.y)
				rt.set_uv(Vector2(p0.x / 4.0, p0.y / 4.0)); rt.add_vertex(v0)
				rt.set_uv(Vector2(p1.x / 4.0, p1.y / 4.0)); rt.add_vertex(v1)
				rt.set_uv(Vector2(p2.x / 4.0, p2.y / 4.0)); rt.add_vertex(v2)
				rt.set_uv(Vector2(p2.x / 4.0, p2.y / 4.0)); rt.add_vertex(v2)
				rt.set_uv(Vector2(p1.x / 4.0, p1.y / 4.0)); rt.add_vertex(v1)
				rt.set_uv(Vector2(p0.x / 4.0, p0.y / 4.0)); rt.add_vertex(v0)

	for i in range(wall_tools.size()):
		if wall_used[i]:
			wall_tools[i].generate_normals()
			wall_tools[i].generate_tangents()
			var mi := MeshInstance3D.new()
			mi.name = "Walls_%d" % i
			mi.mesh = wall_tools[i].commit()
			mi.material_override = mats.facade_mats[i]
			root.add_child(mi)

	for i in range(roof_tools.size()):
		if roof_used[i]:
			roof_tools[i].generate_normals()
			roof_tools[i].generate_tangents()
			var mi := MeshInstance3D.new()
			mi.name = "Roofs_%d" % i
			mi.mesh = roof_tools[i].commit()
			mi.material_override = mats.roof_mats[i]
			root.add_child(mi)

	if has_plinth:
		plinth_st.generate_normals()
		plinth_st.generate_tangents()
		var pmi := MeshInstance3D.new()
		pmi.name = "Plinths"
		pmi.mesh = plinth_st.commit()
		pmi.material_override = mats.retaining_wall_mat
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pmi)

	if col_faces.size() >= 3:
		var body := StaticBody3D.new()
		body.name = "BuildingCollision"
		body.collision_layer = 4
		body.collision_mask = 0
		body.physics_material_override = mats.phys_building
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		root.add_child(body)

	return root


## Where a building stands. Some mapped outlines overlap our estimated road widths: those are cut back
## behind the roadside. Empty when nothing useful is left.
static func footprint(b: Dictionary, drivable_segs: Array) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for pt in b.get("footprint_xz", []):
		poly.append(Vector2(float(pt[0]), float(pt[1])))
	if poly.size() < 3 or not _blocks_road(poly, drivable_segs):
		return poly if poly.size() >= 3 else PackedVector2Array()
	var pieces: Array[PackedVector2Array] = [poly]
	for seg in drivable_segs:
		var lane := PackedVector2Array([Vector2(seg["ax"], seg["az"]), Vector2(seg["bx"], seg["bz"])])
		var road := Geometry2D.offset_polyline(lane, maxf(2.6, float(seg["half_w"]) + 1.3), Geometry2D.JOIN_SQUARE, Geometry2D.END_SQUARE)
		var left: Array[PackedVector2Array] = []
		for piece in pieces:
			for part in Geometry2D.clip_polygons(piece, road[0]):
				if Geometry2D.is_polygon_clockwise(part) and not Geometry2D.is_polygon_clockwise(piece):
					return PackedVector2Array()  # The road runs through a courtyard
				left.append(part)
		pieces = left
	var best := PackedVector2Array()
	var best_area := 7.0
	for piece in pieces:
		var area := 0.0
		for core in Geometry2D.offset_polygon(piece, -1.4):  # Leaves out thin strips
			for i in range(core.size()):
				area += core[i].cross(core[(i + 1) % core.size()]) * 0.5
		var tidy := PackedVector2Array()
		for p in piece:
			if tidy.is_empty() or (tidy[-1].distance_to(p) > 0.3 and tidy[0].distance_to(p) > 0.3):
				tidy.append(p)
		if absf(area) > best_area and tidy.size() >= 3 and not _blocks_road(tidy, drivable_segs):
			best_area = absf(area)
			best = tidy
	return best


static func _blocks_road(poly: PackedVector2Array, drivable_segs: Array) -> bool:
	const CLEAR_M := 2.4
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		box = box.expand(p)
	box = box.grow(CLEAR_M)
	for seg in drivable_segs:
		if seg["max_x"] < box.position.x or seg["min_x"] > box.end.x or seg["max_z"] < box.position.y or seg["min_z"] > box.end.y:
			continue
		var a := Vector2(seg["ax"], seg["az"])
		var b := Vector2(seg["bx"], seg["bz"])
		if Geometry2D.is_point_in_polygon(a, poly):
			return true
		for i in range(poly.size()):
			var near := Geometry2D.get_closest_points_between_segments(a, b, poly[i], poly[(i + 1) % poly.size()])
			if near[0].distance_to(near[1]) < CLEAR_M:
				return true
	return false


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
