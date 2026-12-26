class_name TerrainBuilder
extends RefCounted
## Builds seamless 250m x 250m heightfield terrain chunks with PBR detail UVs,
## slope-based vertex colors, and realistic hillside PhysicsMaterial collision.


static func build_chunk(chunk_data: Dictionary, mats: MaterialLibrary) -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain_%s_%s" % [chunk_data.get("cx", 0), chunk_data.get("cz", 0)]

	var res := int(chunk_data.get("res", 25))
	var size_m := float(chunk_data.get("size_m", 250.0))
	var origin: Array = chunk_data.get("origin_xz", [0.0, 0.0])
	var x0 := float(origin[0])
	var z0 := float(origin[1])
	var heights: Array = chunk_data.get("heights", [])
	if heights.size() < res * res:
		return root

	var step := size_m / float(res - 1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	verts.resize(res * res)
	uvs.resize(res * res)
	colors.resize(res * res)

	for j in range(res):
		for i in range(res):
			var idx := j * res + i
			var px := x0 + float(i) * step
			var pz := z0 + float(j) * step
			var py := float(heights[idx])
			verts[idx] = Vector3(px, py, pz)
			uvs[idx] = Vector2(px / 14.0, pz / 14.0)

	for j in range(res):
		for i in range(res):
			var idx := j * res + i
			var h_c := verts[idx].y
			var h_l := verts[j * res + maxi(i - 1, 0)].y
			var h_r := verts[j * res + mini(i + 1, res - 1)].y
			var h_u := verts[maxi(j - 1, 0) * res + i].y
			var h_d := verts[mini(j + 1, res - 1) * res + i].y
			var sx := absf(h_r - h_l) / (step * 2.0)
			var sz := absf(h_d - h_u) / (step * 2.0)
			var slope := sqrt(sx * sx + sz * sz)

			var grass := Color(0.24, 0.37, 0.20)
			var dark_forest := Color(0.14, 0.26, 0.15)
			var slate_rock := Color(0.36, 0.35, 0.34)
			var tea_olive := Color(0.30, 0.42, 0.19)

			var elev_t := clampf((h_c + 400.0) / 700.0, 0.0, 1.0)
			var base_col := tea_olive.lerp(dark_forest, elev_t)
			var rock_t := clampf((slope - 0.36) / 0.42, 0.0, 1.0)
			var final_col := base_col.lerp(grass, 0.28).lerp(slate_rock, rock_t)
			var noise_v := sin(verts[idx].x * 0.032) * cos(verts[idx].z * 0.028) * 0.04
			colors[idx] = Color(
				clampf(final_col.r + noise_v, 0.05, 0.92),
				clampf(final_col.g + noise_v, 0.05, 0.92),
				clampf(final_col.b + noise_v * 0.7, 0.05, 0.92)
			)

	for j in range(res - 1):
		for i in range(res - 1):
			var i00 := j * res + i
			var i10 := j * res + (i + 1)
			var i01 := (j + 1) * res + i
			var i11 := (j + 1) * res + (i + 1)

			st.set_uv(uvs[i00]); st.set_color(colors[i00]); st.add_vertex(verts[i00])
			st.set_uv(uvs[i10]); st.set_color(colors[i10]); st.add_vertex(verts[i10])
			st.set_uv(uvs[i01]); st.set_color(colors[i01]); st.add_vertex(verts[i01])

			st.set_uv(uvs[i10]); st.set_color(colors[i10]); st.add_vertex(verts[i10])
			st.set_uv(uvs[i11]); st.set_color(colors[i11]); st.add_vertex(verts[i11])
			st.set_uv(uvs[i01]); st.set_color(colors[i01]); st.add_vertex(verts[i01])

	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()

	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	mi.material_override = mats.terrain_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	body.physics_material_override = mats.phys_terrain
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	root.add_child(body)

	return root
