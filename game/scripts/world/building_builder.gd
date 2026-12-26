class_name BuildingBuilder
extends RefCounted
## Generates Himalayan hill-town buildings from real OSM footprints with retaining plinths,
## pitched corrugated roofs, flat terrace roofs, and batched per-color meshes for Android speed.


static func build_chunk_buildings(chunk_data: Dictionary, mats: MaterialLibrary) -> Node3D:
	var root := Node3D.new()
	root.name = "Buildings_%s_%s" % [chunk_data.get("cx", 0), chunk_data.get("cz", 0)]

	var buildings: Array = chunk_data.get("buildings", [])
	if buildings.is_empty():
		return root

	var wall_tools: Array[SurfaceTool] = []
	var wall_used: Array[bool] = []
	for _i in range(mats.facade_mats.size()):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		wall_tools.append(st); wall_used.append(false)

	var roof_tools: Array[SurfaceTool] = []
	var roof_used: Array[bool] = []
	for _i in range(mats.roof_mats.size()):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		roof_tools.append(st); roof_used.append(false)

	var plinth_st := SurfaceTool.new(); plinth_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_plinth := false
	var col_faces := PackedVector3Array()

	for b in buildings:
		var ring_raw: Array = b.get("footprint_xz", [])
		if ring_raw.size() < 3:
			continue
		var poly2d := PackedVector2Array()
		for pt in ring_raw:
			poly2d.append(Vector2(float(pt[0]), float(pt[1])))
		var tris := Geometry2D.triangulate_polygon(poly2d)
		if tris.size() < 3:
			continue

		var base_y := float(b.get("base_y", 0.0))
		var h := maxf(3.0, float(b.get("height_m", 7.5)))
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

		# Perimeter walls + downhill retaining plinth
		var n := poly2d.size()
		for i in range(n):
			var p0 := poly2d[i]
			var p1 := poly2d[(i + 1) % n]
			# Facade wall (base_y -> y_top)
			var a := Vector3(p0.x, base_y, p0.y)
			var c := Vector3(p1.x, base_y, p1.y)
			var at := Vector3(p0.x, y_top, p0.y)
			var ct := Vector3(p1.x, y_top, p1.y)
			_add_double_quad(wt, a, c, at, ct)

			# Foundation/plinth skirt (y_bot -> base_y)
			var ab := Vector3(p0.x, y_bot, p0.y)
			var cb := Vector3(p1.x, y_bot, p1.y)
			_add_double_quad(plinth_st, ab, cb, a, c)
			has_plinth = true

			# Simplified perimeter wall collision
			col_faces.append(ab); col_faces.append(cb); col_faces.append(at)
			col_faces.append(cb); col_faces.append(ct); col_faces.append(at)

		# Roof geometry (pitched hip roof peak or flat terrace)
		var center_arr: Array = b.get("center", [0.0, base_y, 0.0])
		var cx := float(center_arr[0])
		var cz := float(center_arr[2])
		if pitched and poly2d.size() <= 10:
			var peak := Vector3(cx, y_top + clampf(h * 0.22, 1.1, 2.8), cz)
			for i in range(n):
				var p0 := poly2d[i]
				var p1 := poly2d[(i + 1) % n]
				var v0 := Vector3(p0.x, y_top, p0.y)
				var v1 := Vector3(p1.x, y_top, p1.y)
				rt.add_vertex(v0); rt.add_vertex(v1); rt.add_vertex(peak)
				rt.add_vertex(v1); rt.add_vertex(v0); rt.add_vertex(peak)
		else:
			for t in range(0, tris.size(), 3):
				var p0 := poly2d[tris[t]]
				var p1 := poly2d[tris[t + 1]]
				var p2 := poly2d[tris[t + 2]]
				var v0 := Vector3(p0.x, y_top, p0.y)
				var v1 := Vector3(p1.x, y_top, p1.y)
				var v2 := Vector3(p2.x, y_top, p2.y)
				rt.add_vertex(v0); rt.add_vertex(v1); rt.add_vertex(v2)
				rt.add_vertex(v2); rt.add_vertex(v1); rt.add_vertex(v0)

	for i in range(wall_tools.size()):
		if wall_used[i]:
			wall_tools[i].generate_normals()
			var mi := MeshInstance3D.new()
			mi.name = "Walls_%d" % i
			mi.mesh = wall_tools[i].commit()
			mi.material_override = mats.facade_mats[i]
			root.add_child(mi)

	for i in range(roof_tools.size()):
		if roof_used[i]:
			roof_tools[i].generate_normals()
			var mi := MeshInstance3D.new()
			mi.name = "Roofs_%d" % i
			mi.mesh = roof_tools[i].commit()
			mi.material_override = mats.roof_mats[i]
			root.add_child(mi)

	if has_plinth:
		plinth_st.generate_normals()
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
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		root.add_child(body)

	return root


static func _add_double_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(b); st.add_vertex(d); st.add_vertex(c)
	st.add_vertex(c); st.add_vertex(b); st.add_vertex(a)
	st.add_vertex(c); st.add_vertex(d); st.add_vertex(b)
