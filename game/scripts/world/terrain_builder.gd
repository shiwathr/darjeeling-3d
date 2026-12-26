class_name TerrainBuilder
extends RefCounted
## Builds seamless 250m x 250m heightfield terrain chunks upsampled to 41x41 (6.25m)
## with real road-corridor cut-and-fill grading so Darjeeling hills never overlap roads,
## richer slope-based vertex colors, PBR detail UVs, and hillside PhysicsMaterial collision.

const TARGET_RES := 41  # 6.25m vertex spacing (down from 10.4m) for crisp road benches


static func build_chunk(chunk_data: Dictionary, mats: MaterialLibrary, road_segs: Array = [], origin_elev_m: float = 2080.66) -> Node3D:
	return build_chunk_graded(chunk_data, mats, road_segs, origin_elev_m)["node"]


static func build_chunk_graded(chunk_data: Dictionary, mats: MaterialLibrary, road_segs: Array = [], origin_elev_m: float = 2080.66) -> Dictionary:
	var root := Node3D.new()
	root.name = "Terrain_%s_%s" % [chunk_data.get("cx", 0), chunk_data.get("cz", 0)]

	var src_res := int(chunk_data.get("res", 25))
	var size_m := float(chunk_data.get("size_m", 250.0))
	var origin: Array = chunk_data.get("origin_xz", [0.0, 0.0])
	var x0 := float(origin[0])
	var z0 := float(origin[1])
	var src_heights: Array = chunk_data.get("heights", [])
	if src_heights.size() < src_res * src_res:
		return {"node": root, "heights": PackedFloat32Array(), "res": 0, "origin_xz": Vector2(x0, z0), "size_m": size_m}

	var res := TARGET_RES
	var step := size_m / float(res - 1)
	var graded := PackedFloat32Array()
	graded.resize(res * res)
	var road_mask := PackedFloat32Array()
	road_mask.resize(res * res)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	verts.resize(res * res)
	uvs.resize(res * res)
	colors.resize(res * res)

	for j in range(res):
		var v_norm := float(j) / float(res - 1)
		var pz := z0 + float(j) * step
		for i in range(res):
			var u_norm := float(i) / float(res - 1)
			var px := x0 + float(i) * step
			var idx := j * res + i

			var base_h := _bilinear_sample_array(src_heights, src_res, u_norm, v_norm)
			var final_h := base_h
			var mask_val := 0.0

			if not road_segs.is_empty():
				var g := _grade_height_for_roads(px, pz, base_h, road_segs)
				final_h = float(g[0])
				mask_val = float(g[1])

			graded[idx] = final_h
			road_mask[idx] = mask_val
			verts[idx] = Vector3(px, final_h, pz)
			uvs[idx] = Vector2(px / 11.0, pz / 11.0)

	# Higher-contrast Himalayan slope, tea-garden, forest, rock & roadside cut-bank vertex colors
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

			var grass := Color(0.20, 0.36, 0.16)
			var dark_forest := Color(0.09, 0.21, 0.11)
			var slate_rock := Color(0.32, 0.31, 0.30)
			var tea_olive := Color(0.28, 0.43, 0.15)
			var road_cut_soil := Color(0.37, 0.31, 0.24)

			var elev_t := clampf((h_c + 380.0) / 680.0, 0.0, 1.0)
			var base_col := tea_olive.lerp(dark_forest, elev_t)
			var rock_t := clampf((slope - 0.30) / 0.38, 0.0, 1.0)
			var final_col := base_col.lerp(grass, 0.26).lerp(slate_rock, rock_t)

			# Blend warm soil/slate along cut-and-fill road banks for natural transitions
			var rm := road_mask[idx]
			if rm > 0.01:
				var bank_tint := road_cut_soil.lerp(slate_rock, clampf(slope * 0.85, 0.0, 0.7))
				final_col = final_col.lerp(bank_tint, clampf(rm * 0.78, 0.0, 0.78))

			# Real-world Darjeeling winter frost & snow dusting above 2240m (Ghoom / Jalapahar / Senchal crests)
			var real_elev := origin_elev_m + h_c
			if real_elev > 2240.0 and rm < 0.5:
				var snow_t := clampf((real_elev - 2240.0) / 110.0, 0.0, 0.82) * (1.0 - clampf((slope - 0.55) / 0.45, 0.0, 0.65))
				final_col = final_col.lerp(Color(0.92, 0.95, 0.98), snow_t)

			var noise_v := sin(verts[idx].x * 0.036) * cos(verts[idx].z * 0.031) * 0.05
			colors[idx] = Color(
				clampf(final_col.r + noise_v, 0.04, 0.96),
				clampf(final_col.g + noise_v, 0.04, 0.96),
				clampf(final_col.b + noise_v * 0.7, 0.04, 0.98)
			)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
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

	return {
		"node": root,
		"heights": graded,
		"res": res,
		"origin_xz": Vector2(x0, z0),
		"size_m": size_m,
	}


static func sample_graded_height(grid: Dictionary, x: float, z: float, fallback_h: float = 0.0) -> float:
	if grid.is_empty():
		return fallback_h
	var heights: PackedFloat32Array = grid["heights"]
	var res := int(grid["res"])
	if res < 2 or heights.size() < res * res:
		return fallback_h
	var origin: Vector2 = grid["origin_xz"]
	var size_m := float(grid["size_m"])
	var u := clampf((x - origin.x) / size_m, 0.0, 1.0) * float(res - 1)
	var v := clampf((z - origin.y) / size_m, 0.0, 1.0) * float(res - 1)
	var i0 := mini(int(floor(u)), res - 2)
	var j0 := mini(int(floor(v)), res - 2)
	var fu := u - float(i0)
	var fv := v - float(j0)
	var h00 := heights[j0 * res + i0]
	var h10 := heights[j0 * res + i0 + 1]
	var h01 := heights[(j0 + 1) * res + i0]
	var h11 := heights[(j0 + 1) * res + i0 + 1]
	return lerpf(lerpf(h00, h10, fu), lerpf(h01, h11, fu), fv)


static func _bilinear_sample_array(arr: Array, res: int, u_norm: float, v_norm: float) -> float:
	var u := clampf(u_norm, 0.0, 1.0) * float(res - 1)
	var v := clampf(v_norm, 0.0, 1.0) * float(res - 1)
	var i0 := mini(int(floor(u)), res - 2)
	var j0 := mini(int(floor(v)), res - 2)
	var fu := u - float(i0)
	var fv := v - float(j0)
	var h00 := float(arr[j0 * res + i0])
	var h10 := float(arr[j0 * res + i0 + 1])
	var h01 := float(arr[(j0 + 1) * res + i0])
	var h11 := float(arr[(j0 + 1) * res + i0 + 1])
	return lerpf(lerpf(h00, h10, fu), lerpf(h01, h11, fu), fv)


static func _grade_height_for_roads(px: float, pz: float, base_h: float, road_segs: Array) -> Vector2:
	## Returns Vector2(graded_height, roadside_mask_0_to_1).
	## Flat cut-and-fill bench clears the entire road + shoulder + 3.8m buffer so coarse
	## triangles can NEVER poke through uphill road edges, then blends smoothly into the hill.
	var in_flat := false
	var flat_min_y := 1e9
	var best_w := 0.0
	var best_blend_y := base_h

	for seg in road_segs:
		var drivable := bool(seg["drivable"])
		var half_w := float(seg["half_w"])
		var shoulder_w := float(seg["shoulder_w"])
		var flat_r := half_w + shoulder_w + (3.6 if drivable else 1.5)
		var blend_r := flat_r + (13.0 if drivable else 5.5)

		if px < float(seg["min_x"]) - blend_r or px > float(seg["max_x"]) + blend_r:
			continue
		if pz < float(seg["min_z"]) - blend_r or pz > float(seg["max_z"]) + blend_r:
			continue

		var t := clampf(((px - float(seg["ax"])) * float(seg["dx"]) + (pz - float(seg["az"])) * float(seg["dz"])) / float(seg["lsq"]), 0.0, 1.0)
		var cx := float(seg["ax"]) + float(seg["dx"]) * t
		var cz := float(seg["az"]) + float(seg["dz"]) * t
		var dx := px - cx
		var dz := pz - cz
		var d_sq := dx * dx + dz * dz
		if d_sq >= blend_r * blend_r:
			continue

		var d := sqrt(d_sq)
		var road_y := lerpf(float(seg["ay"]), float(seg["by"]), t)
		# Keep graded roadbed strictly below road deck (drivable deck=+0.34, pedestrian=+0.14)
		var target_y := road_y - (0.20 if drivable else 0.12)
		# Safety clamp so extreme stacked switchbacks don't excavate an unnatural chasm
		target_y = clampf(target_y, base_h - 15.0, base_h + 12.0)

		if d <= flat_r:
			in_flat = true
			if target_y < flat_min_y:
				flat_min_y = target_y
			best_w = 1.0
		else:
			var u := (d - flat_r) / maxf(0.1, blend_r - flat_r)
			var w := 1.0 - (u * u * (3.0 - 2.0 * u))  # smoothstep falloff
			if w > best_w:
				best_w = w
				best_blend_y = target_y

	if in_flat:
		return Vector2(flat_min_y, 1.0)
	if best_w > 0.0:
		return Vector2(lerpf(base_h, best_blend_y, best_w), best_w * 0.85)
	return Vector2(base_h, 0.0)
