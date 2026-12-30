class_name BuildingBuilder
extends RefCounted
## Generates varied, realistic Darjeeling hill-town architecture from real OSM footprints:
## - 4 distinct architectural archetypes (Colonial Brick, Bazaar Shopfront, Himalayan Timber House, Terraced Block)
## - Wooden balconies, half-timber framing, shopfront awnings & colorful signboards, doors, chimneys & water tanks
## - Per-vertex weathering (damp plinth moss & under-eave shadow AO)
## - 3-tier LOD visibility ranges (LOD0 detail 0-190m, LOD1 main 0-560m, LOD2 far silhouette 520-1600m)

const STONE_M := 2.4
const BRICK_M := 2.6
const TIMBER_M := 2.2
const TIN_M := 2.2

enum ArchType {
	COLONIAL = 0,
	SHOPFRONT = 1,
	HIMALAYAN_TIMBER = 2,
	TERRACED_BLOCK = 3,
}


static func build_chunk_buildings(chunk_data: Dictionary, mats: MaterialLibrary, drivable_segs: Array = []) -> Node3D:
	var root := Node3D.new()
	root.name = "Buildings_%s_%s" % [chunk_data.get("cx", 0), chunk_data.get("cz", 0)]

	var buildings: Array = chunk_data.get("buildings", [])
	if buildings.is_empty():
		return root

	var wall_tools: Array[SurfaceTool] = []
	var wall_used: Array[bool] = []
	for _i in range(mats.facade_mats.size()):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(-1)
		wall_tools.append(st); wall_used.append(false)

	var roof_tools: Array[SurfaceTool] = []
	var roof_used: Array[bool] = []
	for _i in range(mats.roof_mats.size()):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(-1)
		roof_tools.append(st); roof_used.append(false)

	var brick_st := SurfaceTool.new(); brick_st.begin(Mesh.PRIMITIVE_TRIANGLES); brick_st.set_smooth_group(-1)
	var has_brick := false

	var plinth_st := SurfaceTool.new(); plinth_st.begin(Mesh.PRIMITIVE_TRIANGLES); plinth_st.set_smooth_group(-1)
	var has_plinth := false

	# LOD0 Architectural Detail Batches (culled cleanly at 190 m)
	var timber_st := SurfaceTool.new(); timber_st.begin(Mesh.PRIMITIVE_TRIANGLES); timber_st.set_smooth_group(-1)
	var has_timber := false

	var shop_st := SurfaceTool.new(); shop_st.begin(Mesh.PRIMITIVE_TRIANGLES); shop_st.set_smooth_group(-1)
	var has_shop := false

	var sign_tools: Array[SurfaceTool] = []
	var sign_used: Array[bool] = []
	for _i in range(mats.sign_board_mats.size()):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(-1)
		sign_tools.append(st); sign_used.append(false)

	var prop_st := SurfaceTool.new(); prop_st.begin(Mesh.PRIMITIVE_TRIANGLES); prop_st.set_smooth_group(-1)
	var has_props := false

	# LOD2 Far Silhouette Batch (520 m .. 1600 m)
	var far_st := SurfaceTool.new(); far_st.begin(Mesh.PRIMITIVE_TRIANGLES); far_st.set_smooth_group(-1)
	var has_far := false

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

		var center_arr: Array = b.get("center", [0.0, base_y, 0.0])
		var cx := float(center_arr[0])
		var cz := float(center_arr[2])
		var center2 := Vector2(cx, cz)

		var osm_id := int(b.get("osm_id", 0))
		var b_seed: int = abs(osm_id ^ int(absf(cx) * 17.0) ^ int(absf(cz) * 31.0))
		var cat := String(b.get("category", "residential")).to_lower()
		var arch := _pick_archetype(cat, h, b_seed)

		# Per-building weathering & age tint (avoids identical flat colors)
		var age_r := 0.91 + float(b_seed % 13) * 0.012
		var age_g := 0.90 + float((b_seed >> 3) % 13) * 0.011
		var age_b := 0.87 + float((b_seed >> 6) % 13) * 0.011
		var col_top := Color(age_r * 0.85, age_g * 0.85, age_b * 0.87)
		var col_bot := Color(age_r * 0.74, age_g * 0.77, age_b * 0.71)  # Damp hill moss/splash

		var use_brick := arch == ArchType.COLONIAL and mats.brick_mat != null
		var wt: SurfaceTool = brick_st if use_brick else wall_tools[f_idx]
		if use_brick:
			has_brick = true
		else:
			wall_used[f_idx] = true

		var rt := roof_tools[r_idx]
		roof_used[r_idx] = true

		# Find longest edge for primary shopfront / balcony / door placement
		var n := poly2d.size()
		var best_edge := 0
		var best_len := 0.0
		for i in range(n):
			var el := poly2d[i].distance_to(poly2d[(i + 1) % n])
			if el > best_len:
				best_len = el
				best_edge = i

		var v_wall_top := h / (BRICK_M if use_brick else 12.8)
		var v_plinth := plinth_drop / STONE_M
		var signed_area := _signed_area(poly2d)
		var winding_sign := 1.0 if signed_area >= 0.0 else -1.0

		for i in range(n):
			var p0 := poly2d[i]
			var p1 := poly2d[(i + 1) % n]
			var edge_vec := p1 - p0
			var edge_len := edge_vec.length()
			if edge_len < 0.25:
				continue
			var edge_dir := edge_vec / edge_len
			# Outward 2D normal in XZ plane
			var out_n := Vector2(edge_dir.y, -edge_dir.x) * winding_sign
			if (p0.lerp(p1, 0.5) + out_n * 0.5).distance_to(center2) < p0.lerp(p1, 0.5).distance_to(center2):
				out_n = -out_n

			var u_len := (edge_len / BRICK_M) if use_brick else (maxf(1.0, round(edge_len / 2.3)) / 6.0)
			var u0 := 0.0 if use_brick else (float((i + f_idx) % 6) / 6.0)
			var down := 0.0 if use_brick else (float(int(absf(cx)) % 4) * 0.25)

			var a := Vector3(p0.x, base_y, p0.y)
			var c := Vector3(p1.x, base_y, p1.y)
			var at := Vector3(p0.x, y_top, p0.y)
			var ct := Vector3(p1.x, y_top, p1.y)
			_add_double_uv_quad_col(wt, at, ct, a, c, u0, u0 + u_len, down, down + v_wall_top, col_top, col_bot)

			# LOD2 far simplified wall quad
			_add_double_uv_quad_col(far_st, at, ct, a, c, 0.0, 1.0, 0.0, 1.0, col_top * 0.9, col_bot * 0.85)
			has_far = true

			var ab := Vector3(p0.x, y_bot, p0.y)
			var cb := Vector3(p1.x, y_bot, p1.y)
			_add_double_uv_quad_col(plinth_st, a, c, ab, cb, 0.0, edge_len / STONE_M, 0.0, v_plinth, Color(0.90, 0.91, 0.88), Color(0.64, 0.67, 0.62))
			has_plinth = true

			col_faces.append(ab); col_faces.append(cb); col_faces.append(at)
			col_faces.append(cb); col_faces.append(ct); col_faces.append(at)

			# --- LOD0 Architectural Details (safe clearance from roads) ---
			if edge_len >= 3.4 and _edge_clear_for_proj(p0, p1, out_n, drivable_segs):
				var mid2 := p0.lerp(p1, 0.5)
				var is_front := (i == best_edge)
				var n3 := Vector3(out_n.x, 0.0, out_n.y)
				var d3 := Vector3(edge_dir.x, 0.0, edge_dir.y)

				# Half-timber framing beams on Traditional Himalayan Houses & Colonial gables
				if arch == ArchType.HIMALAYAN_TIMBER or (arch == ArchType.COLONIAL and is_front):
					var beam_y := base_y + minf(h - 0.3, 3.1)
					_add_beam_along(timber_st, Vector3(p0.x, beam_y, p0.y) + n3 * 0.05, Vector3(p1.x, beam_y, p1.y) + n3 * 0.05, n3, 0.16, 0.16)
					_add_beam_along(timber_st, Vector3(p0.x, y_top - 0.18, p0.y) + n3 * 0.05, Vector3(p1.x, y_top - 0.18, p1.y) + n3 * 0.05, n3, 0.14, 0.18)
					if edge_len >= 4.2:
						var lp := Vector3(p0.x, base_y, p0.y) + d3 * 0.35 + n3 * 0.05
						var rp := Vector3(p1.x, base_y, p1.y) - d3 * 0.35 + n3 * 0.05
						_add_vertical_post(timber_st, lp, h, n3, d3, 0.15)
						_add_vertical_post(timber_st, rp, h, n3, d3, 0.15)
					has_timber = true

				# Bazaar Shopfront (display window + corrugated awning + colorful signboard)
				if arch == ArchType.SHOPFRONT and (is_front or (b_seed % 2 == 0 and i == (best_edge + 1) % n)):
					var sw := clampf(edge_len * 0.62, 2.2, 4.6)
					var s_c := Vector3(mid2.x, base_y + 1.25, mid2.y) + n3 * 0.07
					_add_oriented_box(shop_st, s_c, d3, Vector3.UP, n3, Vector3(sw, 1.95, 0.10), Color.WHITE)
					has_shop = true
					# Timber shop frame & sloped corrugated awning
					_add_oriented_box(timber_st, Vector3(mid2.x, base_y + 2.42, mid2.y) + n3 * 0.08, d3, Vector3.UP, n3, Vector3(sw + 0.35, 0.18, 0.16), Color(0.85, 0.82, 0.78))
					_add_oriented_box(rt, Vector3(mid2.x, base_y + 2.58, mid2.y) + n3 * 0.56, d3, Vector3.UP, n3, Vector3(sw + 0.45, 0.12, 1.05), Color.WHITE, false)
					# Bazaar signboard above awning
					var s_idx := (b_seed + i) % mats.sign_board_mats.size()
					_add_oriented_box(sign_tools[s_idx], Vector3(mid2.x, base_y + 2.98, mid2.y) + n3 * 0.14, d3, Vector3.UP, n3, Vector3(sw * 0.86, 0.42, 0.08), Color.WHITE)
					sign_used[s_idx] = true
				elif is_front:
					# Realistic entrance: stone porch steps, timber door frame & recessed veranda canopy
					var door_c := Vector3(mid2.x, base_y + 1.15, mid2.y) + n3 * 0.06
					_add_oriented_box(timber_st, door_c, d3, Vector3.UP, n3, Vector3(1.22, 2.30, 0.14), Color(0.78, 0.74, 0.70))
					_add_oriented_box(shop_st, Vector3(mid2.x, base_y + 1.65, mid2.y) + n3 * 0.09, d3, Vector3.UP, n3, Vector3(0.72, 0.65, 0.06), Color(0.92, 0.94, 0.98))
					_add_oriented_box(plinth_st, Vector3(mid2.x, base_y + 0.14, mid2.y) + n3 * 0.42, d3, Vector3.UP, n3, Vector3(1.85, 0.28, 0.76), Color(0.86, 0.86, 0.84))
					has_timber = true
					has_shop = true
					has_plinth = true
					if arch == ArchType.COLONIAL or arch == ArchType.HIMALAYAN_TIMBER:
						var vw := clampf(edge_len * 0.52, 2.4, 4.4)
						# Ground-floor covered veranda deck, posts & corrugated canopy
						_add_oriented_box(timber_st, Vector3(mid2.x, base_y + 0.18, mid2.y) + n3 * 0.65, d3, Vector3.UP, n3, Vector3(vw, 0.16, 1.25), Color(0.76, 0.72, 0.68))
						_add_oriented_box(rt, Vector3(mid2.x, base_y + 2.75, mid2.y) + n3 * 0.65, d3, Vector3.UP, n3, Vector3(vw + 0.3, 0.12, 1.35), Color.WHITE, false)
						for px in [-vw * 0.44, vw * 0.44]:
							_add_oriented_box(timber_st, Vector3(mid2.x, base_y + 1.45, mid2.y) + d3 * px + n3 * 1.18, d3, Vector3.UP, n3, Vector3(0.14, 2.55, 0.14), Color(0.82, 0.78, 0.74))

				# Framed glazed windows on side/upper facades
				if edge_len >= 4.0 and not is_front:
					var win_y := base_y + minf(h - 1.4, 2.2)
					for wx_off in [-edge_len * 0.22, edge_len * 0.22]:
						var wc: Vector3 = Vector3(mid2.x, win_y, mid2.y) + d3 * wx_off + n3 * 0.06
						_add_oriented_box(timber_st, wc, d3, Vector3.UP, n3, Vector3(0.96, 1.22, 0.10), Color(0.80, 0.76, 0.72))
						_add_oriented_box(shop_st, wc + n3 * 0.04, d3, Vector3.UP, n3, Vector3(0.76, 1.02, 0.05), Color.WHITE)
					has_timber = true
					has_shop = true

				# Wooden Upper Balcony on Himalayan houses, multi-story shops & hotels
				if h >= 6.4 and ((arch == ArchType.HIMALAYAN_TIMBER and (is_front or i == (best_edge + 2) % n)) or (arch == ArchType.SHOPFRONT and is_front) or (arch == ArchType.TERRACED_BLOCK and is_front and b_seed % 2 == 0)):
					var bw := clampf(edge_len * 0.54, 2.2, 4.2)
					var by := base_y + 3.45
					var bc := Vector3(mid2.x, by, mid2.y)
					# Deck + brackets + front railing + balusters
					_add_oriented_box(timber_st, bc + n3 * 0.48, d3, Vector3.UP, n3, Vector3(bw, 0.12, 0.96), Color(0.92, 0.88, 0.84))
					_add_oriented_box(timber_st, bc + Vector3(0, 0.86, 0) + n3 * 0.92, d3, Vector3.UP, n3, Vector3(bw, 0.08, 0.08), Color(0.92, 0.88, 0.84))
					for bx_off in [-bw * 0.46, 0.0, bw * 0.46]:
						_add_oriented_box(timber_st, bc + d3 * bx_off + Vector3(0, 0.45, 0) + n3 * 0.92, d3, Vector3.UP, n3, Vector3(0.08, 0.82, 0.08), Color(0.88, 0.84, 0.80))
						_add_oriented_box(timber_st, bc + d3 * bx_off + Vector3(0, -0.22, 0) + n3 * 0.36, d3, Vector3.UP, n3, Vector3(0.10, 0.34, 0.64), Color(0.75, 0.72, 0.68))
					has_timber = true

		# Roof with realistic Himalayan rain-shedding overhang eaves (+0.42m)
		if pitched and poly2d.size() <= 10:
			var peak := Vector3(cx, y_top + clampf(h * 0.24, 1.3, 3.1), cz)
			for i in range(n):
				var p0 := poly2d[i]
				var p1 := poly2d[(i + 1) % n]
				var e0 := p0 + (p0 - center2).normalized() * 0.42
				var e1 := p1 + (p1 - center2).normalized() * 0.42
				var v0 := Vector3(e0.x, y_top - 0.12, e0.y)
				var v1 := Vector3(e1.x, y_top - 0.12, e1.y)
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
				col_faces.append(v0); col_faces.append(v1); col_faces.append(peak)
			# Colonial chimney on pitched roofs
			if arch == ArchType.COLONIAL or (arch == ArchType.HIMALAYAN_TIMBER and b_seed % 2 == 0):
				var ch_pos := Vector3(cx + (1.2 if b_seed % 2 == 0 else -1.2), y_top + 1.2, cz)
				_add_oriented_box(prop_st, ch_pos, Vector3.RIGHT, Vector3.UP, Vector3.BACK, Vector3(0.74, 1.85, 0.60), Color(0.68, 0.34, 0.26))
				_add_oriented_box(prop_st, ch_pos + Vector3(0, 0.98, 0), Vector3.RIGHT, Vector3.UP, Vector3.BACK, Vector3(0.88, 0.18, 0.74), Color(0.55, 0.54, 0.50))
				has_props = true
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
				col_faces.append(v0); col_faces.append(v1); col_faces.append(v2)
			# Darjeeling rooftop black water tank on flat terrace roofs
			if arch == ArchType.TERRACED_BLOCK or b_seed % 2 == 1:
				var tk_pos := Vector3(cx, y_top + 0.75, cz)
				_add_oriented_box(prop_st, tk_pos, Vector3.RIGHT, Vector3.UP, Vector3.BACK, Vector3(1.05, 1.35, 1.05), Color(0.14, 0.16, 0.19))
				has_props = true

	for i in range(wall_tools.size()):
		if wall_used[i]:
			_commit_mesh(root, "Walls_%d" % i, wall_tools[i], mats.facade_mats[i], 0.0, 580.0)

	if has_brick and mats.brick_mat != null:
		_commit_mesh(root, "BrickWalls", brick_st, mats.brick_mat, 0.0, 580.0)

	for i in range(roof_tools.size()):
		if roof_used[i]:
			_commit_mesh(root, "Roofs_%d" % i, roof_tools[i], mats.roof_mats[i], 0.0, 1600.0)

	if has_plinth:
		var pmi := _commit_mesh(root, "Plinths", plinth_st, mats.retaining_wall_mat, 0.0, 580.0)
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if has_timber and mats.timber_mat != null:
		_commit_mesh(root, "LOD0_Timber", timber_st, mats.timber_mat, 0.0, 190.0)

	if has_shop and mats.shop_glass_mat != null:
		_commit_mesh(root, "LOD0_ShopGlass", shop_st, mats.shop_glass_mat, 0.0, 190.0)

	for i in range(sign_tools.size()):
		if sign_used[i]:
			_commit_mesh(root, "LOD0_Signs_%d" % i, sign_tools[i], mats.sign_board_mats[i], 0.0, 190.0)

	if has_props:
		var prop_mat := StandardMaterial3D.new()
		prop_mat.vertex_color_use_as_albedo = true
		prop_mat.roughness = 0.78
		_commit_mesh(root, "LOD0_Props", prop_st, prop_mat, 0.0, 190.0)

	if has_far:
		var far_mat := StandardMaterial3D.new()
		far_mat.vertex_color_use_as_albedo = true
		far_mat.roughness = 0.92
		var fmi := _commit_mesh(root, "LOD2_FarSilhouette", far_st, far_mat, 540.0, 1600.0)
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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


static func _commit_mesh(parent: Node3D, node_name: String, st: SurfaceTool, mat: Material, vis_begin: float, vis_end: float) -> MeshInstance3D:
	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.visibility_range_begin = vis_begin
	mi.visibility_range_end = vis_end
	parent.add_child(mi)
	return mi


static func _pick_archetype(cat: String, h: float, b_seed: int) -> int:
	if cat in ["government", "educational", "religious", "public"] or b_seed % 9 == 0:
		return ArchType.COLONIAL
	if cat in ["commercial", "restaurant"] or (b_seed % 5 == 1 and h >= 6.0):
		return ArchType.SHOPFRONT
	if b_seed % 3 == 0:
		return ArchType.HIMALAYAN_TIMBER
	return ArchType.TERRACED_BLOCK


static func _signed_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(poly.size()):
		area += poly[i].cross(poly[(i + 1) % poly.size()]) * 0.5
	return area


static func _edge_clear_for_proj(p0: Vector2, p1: Vector2, out_n: Vector2, drivable_segs: Array) -> bool:
	var mid := p0.lerp(p1, 0.5) + out_n * 1.15
	for seg in drivable_segs:
		var min_d := maxf(2.4, float(seg["half_w"]) + 1.1)
		if mid.x < seg["min_x"] - min_d or mid.x > seg["max_x"] + min_d or mid.y < seg["min_z"] - min_d or mid.y > seg["max_z"] + min_d:
			continue
		var d := Geometry2D.get_closest_point_to_segment(mid, Vector2(seg["ax"], seg["az"]), Vector2(seg["bx"], seg["bz"])).distance_to(mid)
		if d < min_d:
			return false
	return true


static func _add_beam_along(st: SurfaceTool, p0: Vector3, p1: Vector3, n3: Vector3, thick: float, height: float) -> void:
	var d := p1 - p0
	var length := d.length()
	if length < 0.2:
		return
	var d3 := d / length
	_add_oriented_box(st, p0.lerp(p1, 0.5), d3, Vector3.UP, n3, Vector3(length, height, thick), Color(0.84, 0.80, 0.76))


static func _add_vertical_post(st: SurfaceTool, base: Vector3, h: float, n3: Vector3, d3: Vector3, w: float) -> void:
	_add_oriented_box(st, base + Vector3(0.0, h * 0.5, 0.0), d3, Vector3.UP, n3, Vector3(w, h, w), Color(0.82, 0.78, 0.74))


static func _add_oriented_box(st: SurfaceTool, center: Vector3, ax_x: Vector3, ax_y: Vector3, ax_z: Vector3, sz: Vector3, col: Color, use_color: bool = true) -> void:
	var hx := ax_x * (sz.x * 0.5)
	var hy := ax_y * (sz.y * 0.5)
	var hz := ax_z * (sz.z * 0.5)
	# Front (+Z), Back (-Z), Right (+X), Left (-X), Top (+Y)
	var f_tl := center - hx + hy + hz
	var f_tr := center + hx + hy + hz
	var f_bl := center - hx - hy + hz
	var f_br := center + hx - hy + hz
	var b_tl := center - hx + hy - hz
	var b_tr := center + hx + hy - hz
	var b_bl := center - hx - hy - hz
	var b_br := center + hx - hy - hz
	_add_uv_quad_col(st, f_tl, f_tr, f_bl, f_br, 0.0, sz.x / TIMBER_M, 0.0, sz.y / TIMBER_M, col, use_color)
	_add_uv_quad_col(st, b_tr, b_tl, b_br, b_bl, 0.0, sz.x / TIMBER_M, 0.0, sz.y / TIMBER_M, col, use_color)
	_add_uv_quad_col(st, f_tr, b_tr, f_br, b_br, 0.0, sz.z / TIMBER_M, 0.0, sz.y / TIMBER_M, col, use_color)
	_add_uv_quad_col(st, b_tl, f_tl, b_bl, f_bl, 0.0, sz.z / TIMBER_M, 0.0, sz.y / TIMBER_M, col, use_color)
	_add_uv_quad_col(st, b_tl, b_tr, f_tl, f_tr, 0.0, sz.x / TIMBER_M, 0.0, sz.z / TIMBER_M, col, use_color)


static func _add_uv_quad_col(st: SurfaceTool, tl: Vector3, tr: Vector3, bl: Vector3, br: Vector3, u0: float, u1: float, v0: float, v1: float, col: Color, use_color: bool = true) -> void:
	if use_color:
		st.set_color(col)
	st.set_uv(Vector2(u0, v0)); st.add_vertex(tl)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(tr)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(bl)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(tr)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(br)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(bl)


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


static func _add_double_uv_quad_col(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, u0: float, u1: float, v0: float, v1: float, col_top: Color, col_bot: Color) -> void:
	st.set_color(col_top); st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
	st.set_color(col_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
	st.set_color(col_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(c)
	st.set_color(col_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
	st.set_color(col_bot); st.set_uv(Vector2(u1, v1)); st.add_vertex(d)
	st.set_color(col_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(c)
	st.set_color(col_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(c)
	st.set_color(col_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
	st.set_color(col_top); st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
	st.set_color(col_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(c)
	st.set_color(col_bot); st.set_uv(Vector2(u1, v1)); st.add_vertex(d)
	st.set_color(col_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
