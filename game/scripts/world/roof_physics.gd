class_name RoofPhysics
extends RefCounted
## Architectural Roof Geometry, Weather/Rainwater Physics, Drainage, and Structural Visualisation
## for DARJEELING 3D Explore.

enum RoofType {
	FLAT = 0,
	SINGLE_SLOPE = 1,
	DOUBLE_PITCHED = 2,
	HIP = 3,
	GABLE = 4,
	COMPLEX_HERITAGE = 5,
	MULTI_LEVEL = 6,
}

enum RoofMatType {
	CORRUGATED_METAL = 0,
	GALVANISED_IRON = 1,
	SLATE = 2,
	CLAY_TILE = 3,
	CONCRETE = 4,
	WOOD = 5,
	TRADITIONAL = 6,
}

const ROOF_MAT_SPECS := {
	RoofMatType.CORRUGATED_METAL: {
		"label": "Corrugated Metal",
		"tint": Color(0.24, 0.42, 0.34),
		"roughness": 0.42,
		"metallic": 0.72,
		"friction": 0.54,
		"manning_n": 0.013,
		"runoff_c": 0.95,
		"snow_retention": 0.35,
		"dead_load_kn_m2": 0.18,
		"thickness_m": 0.04,
	},
	RoofMatType.GALVANISED_IRON: {
		"label": "Galvanised Iron",
		"tint": Color(0.62, 0.66, 0.70),
		"roughness": 0.38,
		"metallic": 0.85,
		"friction": 0.48,
		"manning_n": 0.012,
		"runoff_c": 0.96,
		"snow_retention": 0.30,
		"dead_load_kn_m2": 0.16,
		"thickness_m": 0.035,
	},
	RoofMatType.SLATE: {
		"label": "Himalayan Slate",
		"tint": Color(0.26, 0.28, 0.32),
		"roughness": 0.78,
		"metallic": 0.05,
		"friction": 0.76,
		"manning_n": 0.018,
		"runoff_c": 0.88,
		"snow_retention": 0.62,
		"dead_load_kn_m2": 0.65,
		"thickness_m": 0.06,
	},
	RoofMatType.CLAY_TILE: {
		"label": "Terracotta Clay Tiles",
		"tint": Color(0.68, 0.31, 0.20),
		"roughness": 0.82,
		"metallic": 0.02,
		"friction": 0.74,
		"manning_n": 0.022,
		"runoff_c": 0.84,
		"snow_retention": 0.58,
		"dead_load_kn_m2": 0.58,
		"thickness_m": 0.07,
	},
	RoofMatType.CONCRETE: {
		"label": "Reinforced Concrete",
		"tint": Color(0.58, 0.59, 0.57),
		"roughness": 0.88,
		"metallic": 0.0,
		"friction": 0.86,
		"manning_n": 0.016,
		"runoff_c": 0.82,
		"snow_retention": 0.95,
		"dead_load_kn_m2": 3.40,
		"thickness_m": 0.18,
	},
	RoofMatType.WOOD: {
		"label": "Timber Shingle",
		"tint": Color(0.42, 0.28, 0.17),
		"roughness": 0.85,
		"metallic": 0.0,
		"friction": 0.72,
		"manning_n": 0.025,
		"runoff_c": 0.76,
		"snow_retention": 0.70,
		"dead_load_kn_m2": 0.32,
		"thickness_m": 0.05,
	},
	RoofMatType.TRADITIONAL: {
		"label": "Traditional Pahadi Wood & Tin",
		"tint": Color(0.54, 0.22, 0.19),
		"roughness": 0.62,
		"metallic": 0.38,
		"friction": 0.62,
		"manning_n": 0.016,
		"runoff_c": 0.90,
		"snow_retention": 0.45,
		"dead_load_kn_m2": 0.28,
		"thickness_m": 0.05,
	},
}


static func get_mat_spec(mat_type: int) -> Dictionary:
	return ROOF_MAT_SPECS.get(mat_type, ROOF_MAT_SPECS[RoofMatType.CORRUGATED_METAL])


static func get_type_label(roof_type: int) -> String:
	match roof_type:
		RoofType.FLAT: return "Flat Terrace"
		RoofType.SINGLE_SLOPE: return "Single-Slope Mono-Pitch"
		RoofType.DOUBLE_PITCHED: return "Double-Pitched"
		RoofType.HIP: return "Hip Roof"
		RoofType.GABLE: return "Gable Roof"
		RoofType.COMPLEX_HERITAGE: return "Complex Heritage"
		RoofType.MULTI_LEVEL: return "Multi-Level Tiered"
	return "Double-Pitched"


## Computes rainwater discharge (L/s), slope runoff speed (m/s), gutter fill ratio,
## and visual/educational dead + snow load (kN/m^2).
static func compute_runoff_state(
	catchment_area_m2: float,
	pitch_deg: float,
	mat_type: int,
	rain_mm_hr: float,
	gutter_capacity_ls: float = 4.5,
	snow_depth_m: float = 0.0
) -> Dictionary:
	var spec := get_mat_spec(mat_type)
	var c := float(spec["runoff_c"])
	var n := float(spec["manning_n"])
	var sin_s := maxf(0.015, sin(deg_to_rad(clampf(pitch_deg, 1.0, 65.0))))
	# Q = C * I * A; 1 mm/hr over 1 m^2 = 1/3600 L/s
	var discharge_ls := c * (maxf(0.0, rain_mm_hr) / 3600.0) * maxf(1.0, catchment_area_m2)
	var flow_vel_ms := (1.0 / n) * pow(0.025, 0.6667) * sqrt(sin_s)
	var gutter_fill := discharge_ls / maxf(0.5, gutter_capacity_ls)
	var snow_retention := float(spec["snow_retention"]) * (1.0 - clampf(pitch_deg / 60.0, 0.0, 0.85))
	var snow_load_kn := maxf(0.0, snow_depth_m) * 1.8 * snow_retention
	return {
		"discharge_ls": discharge_ls,
		"flow_vel_ms": flow_vel_ms,
		"gutter_fill": gutter_fill,
		"is_overflowing": gutter_fill > 1.0,
		"dead_load_kn_m2": float(spec["dead_load_kn_m2"]),
		"snow_load_kn_m2": snow_load_kn,
		"total_load_kn_m2": float(spec["dead_load_kn_m2"]) + snow_load_kn,
		"material_label": String(spec["label"]),
		"thickness_m": float(spec["thickness_m"]),
	}


## Appends procedural roof geometry for any of the 7 roof types into `st` and `col_faces`.
static func add_roof_geometry(
	st: SurfaceTool,
	col_faces: PackedVector3Array,
	center: Vector3,
	width_x: float,
	depth_z: float,
	eave_y: float,
	pitch_deg: float,
	roof_type: int,
	overhang: float = 0.55
) -> float:
	var hw := width_x * 0.5 + overhang
	var hd := depth_z * 0.5 + overhang
	var tan_p := tan(deg_to_rad(clampf(pitch_deg, 2.0, 52.0)))
	var ridge_h := hw * tan_p if width_x <= depth_z else hd * tan_p
	if roof_type == RoofType.FLAT:
		ridge_h = 0.15
	elif roof_type == RoofType.SINGLE_SLOPE:
		ridge_h = (width_x + overhang * 2.0) * tan_p * 0.65

	var p_fl := Vector3(center.x - hw, eave_y, center.z - hd)
	var p_fr := Vector3(center.x + hw, eave_y, center.z - hd)
	var p_br := Vector3(center.x + hw, eave_y, center.z + hd)
	var p_bl := Vector3(center.x - hw, eave_y, center.z + hd)

	match roof_type:
		RoofType.FLAT:
			_add_quad(st, col_faces, p_fl, p_fr, p_br, p_bl)
		RoofType.SINGLE_SLOPE:
			var r_fl := p_fl + Vector3(0.0, ridge_h, 0.0)
			var r_bl := p_bl + Vector3(0.0, ridge_h, 0.0)
			_add_quad(st, col_faces, r_fl, p_fr, p_br, r_bl)
		RoofType.DOUBLE_PITCHED, RoofType.GABLE:
			if width_x <= depth_z:
				var r_f := Vector3(center.x, eave_y + ridge_h, center.z - hd)
				var r_b := Vector3(center.x, eave_y + ridge_h, center.z + hd)
				_add_quad(st, col_faces, p_fl, r_f, r_b, p_bl)
				_add_quad(st, col_faces, r_f, p_fr, p_br, r_b)
				if roof_type == RoofType.GABLE:
					_add_tri(st, col_faces, p_fl, p_fr, r_f)
					_add_tri(st, col_faces, p_br, p_bl, r_b)
			else:
				var r_l := Vector3(center.x - hw, eave_y + ridge_h, center.z)
				var r_r := Vector3(center.x + hw, eave_y + ridge_h, center.z)
				_add_quad(st, col_faces, p_fl, p_fr, r_r, r_l)
				_add_quad(st, col_faces, r_l, r_r, p_br, p_bl)
				if roof_type == RoofType.GABLE:
					_add_tri(st, col_faces, p_bl, p_fl, r_l)
					_add_tri(st, col_faces, p_fr, p_br, r_r)
		RoofType.HIP, RoofType.COMPLEX_HERITAGE:
			var inset := minf(hw, hd) * 0.55
			if hw <= hd:
				var r_f := Vector3(center.x, eave_y + ridge_h, center.z - (hd - inset))
				var r_b := Vector3(center.x, eave_y + ridge_h, center.z + (hd - inset))
				_add_quad(st, col_faces, p_fl, r_f, r_b, p_bl)
				_add_quad(st, col_faces, r_f, p_fr, p_br, r_b)
				_add_tri(st, col_faces, p_fl, p_fr, r_f)
				_add_tri(st, col_faces, p_br, p_bl, r_b)
			else:
				var r_l := Vector3(center.x - (hw - inset), eave_y + ridge_h, center.z)
				var r_r := Vector3(center.x + (hw - inset), eave_y + ridge_h, center.z)
				_add_quad(st, col_faces, p_fl, p_fr, r_r, r_l)
				_add_quad(st, col_faces, r_l, r_r, p_br, p_bl)
				_add_tri(st, col_faces, p_bl, p_fl, r_l)
				_add_tri(st, col_faces, p_fr, p_br, r_r)
			if roof_type == RoofType.COMPLEX_HERITAGE:
				# Upper heritage lantern/clerestory pitched cap
				add_roof_geometry(st, col_faces, center, width_x * 0.42, depth_z * 0.42, eave_y + ridge_h * 0.65, pitch_deg + 4.0, RoofType.HIP, 0.25)
		RoofType.MULTI_LEVEL:
			add_roof_geometry(st, col_faces, center, width_x, depth_z, eave_y, pitch_deg * 0.85, RoofType.HIP, overhang)
			add_roof_geometry(st, col_faces, center + Vector3(width_x * 0.12, 0.0, 0.0), width_x * 0.56, depth_z * 0.56, eave_y + ridge_h * 0.72, pitch_deg, RoofType.GABLE, 0.35)

	return eave_y + ridge_h


static func _add_tri(st: SurfaceTool, col_faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(a.x * 0.25, a.z * 0.25)); st.add_vertex(a)
	st.set_uv(Vector2(b.x * 0.25, b.z * 0.25)); st.add_vertex(b)
	st.set_uv(Vector2(c.x * 0.25, c.z * 0.25)); st.add_vertex(c)
	col_faces.append(a); col_faces.append(b); col_faces.append(c)


static func _add_quad(st: SurfaceTool, col_faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_add_tri(st, col_faces, a, b, c)
	_add_tri(st, col_faces, a, c, d)


## Builds a complete Architectural Roof Test Building with:
## - Sloped corrugated metal roof + instanced corrugation ribs (MultiMeshInstance3D)
## - StaticBody3D collision geometry
## - Gutters & downpipes with CPUParticles3D rain runoff & overflow emitters
## - Toggleable structural truss cutaway (rafters, ridge beam, support columns)
static func create_showcase_building(
	origin: Vector3,
	width_x: float = 10.0,
	depth_z: float = 7.5,
	wall_h: float = 4.2,
	pitch_deg: float = 26.0,
	roof_type: int = RoofType.DOUBLE_PITCHED,
	mat_type: int = RoofMatType.CORRUGATED_METAL,
	weather_shader: Shader = null,
	albedo_tex: Texture2D = null,
	normal_tex: Texture2D = null
) -> Dictionary:
	var root := Node3D.new()
	root.name = "ArchitecturalRoofShowcase"
	root.position = origin

	var col_faces := PackedVector3Array()

	# 1. Support columns & base walls (with cutaway opening for structural inspection)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.76, 0.72, 0.65)
	wall_mat.roughness = 0.85
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(width_x + 0.8, 0.4, depth_z + 0.8)
	floor_mesh.material = wall_mat
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = floor_mesh
	floor_mi.position = Vector3(0.0, 0.2, 0.0)
	root.add_child(floor_mi)

	var col_mat := StandardMaterial3D.new()
	col_mat.albedo_color = Color(0.32, 0.24, 0.18)
	col_mat.roughness = 0.78
	var truss_root := Node3D.new()
	truss_root.name = "StructuralTruss"
	root.add_child(truss_root)

	# 4 corner support columns + perimeter rafters
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var col_m := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(0.28, wall_h, 0.28)
			cm.material = col_mat
			col_m.mesh = cm
			col_m.position = Vector3(sx * (width_x * 0.48), wall_h * 0.5 + 0.2, sz * (depth_z * 0.48))
			root.add_child(col_m)

	# Structural rafters & ridge beam
	var eave_y := wall_h + 0.2
	var tan_p := tan(deg_to_rad(pitch_deg))
	var ridge_h := (width_x * 0.5 + 0.55) * tan_p
	var ridge_beam := MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = Vector3(0.18, 0.24, depth_z + 0.8)
	rbm.material = col_mat
	ridge_beam.mesh = rbm
	ridge_beam.position = Vector3(0.0, eave_y + ridge_h - 0.16, 0.0)
	truss_root.add_child(ridge_beam)

	var rafter_len := sqrt(pow(width_x * 0.5 + 0.55, 2.0) + pow(ridge_h, 2.0))
	for i in range(5):
		var z_off := lerpf(-depth_z * 0.46, depth_z * 0.46, float(i) / 4.0)
		for side in [-1.0, 1.0]:
			var raf := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(rafter_len, 0.14, 0.12)
			rm.material = col_mat
			raf.mesh = rm
			raf.position = Vector3(side * (width_x * 0.25 + 0.25), eave_y + ridge_h * 0.5 - 0.1, z_off)
			raf.rotation.z = -side * deg_to_rad(pitch_deg)
			truss_root.add_child(raf)

	# 2. Main Roof Mesh + Weather PBR Material
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var peak_y := add_roof_geometry(st, col_faces, Vector3.ZERO, width_x, depth_z, eave_y, pitch_deg, roof_type, 0.55)
	st.generate_normals()
	st.generate_tangents()

	var spec := get_mat_spec(mat_type)
	var roof_mat: Material
	if weather_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = weather_shader
		sm.set_shader_parameter("albedo_tex", albedo_tex)
		sm.set_shader_parameter("normal_tex", normal_tex)
		sm.set_shader_parameter("tint_color", spec["tint"])
		sm.set_shader_parameter("base_roughness", float(spec["roughness"]))
		sm.set_shader_parameter("base_metallic", float(spec["metallic"]))
		sm.set_shader_parameter("uv_scale", 2.0)
		roof_mat = sm
	else:
		var std := StandardMaterial3D.new()
		std.albedo_color = spec["tint"]
		std.roughness = float(spec["roughness"])
		std.metallic = float(spec["metallic"])
		roof_mat = std

	var roof_mi := MeshInstance3D.new()
	roof_mi.name = "RoofMesh"
	roof_mi.mesh = st.commit()
	roof_mi.material_override = roof_mat
	root.add_child(roof_mi)

	# 3. Instanced Corrugation Ribs / Tiles (MultiMeshInstance3D)
	if mat_type in [RoofMatType.CORRUGATED_METAL, RoofMatType.GALVANISED_IRON, RoofMatType.CLAY_TILE] and roof_type in [RoofType.DOUBLE_PITCHED, RoofType.GABLE]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var rib := BoxMesh.new()
		rib.size = Vector3(rafter_len, 0.035, 0.08)
		rib.material = roof_mat
		mm.mesh = rib
		var rib_count := 24
		mm.instance_count = rib_count * 2
		for r in range(rib_count):
			var z_pos := lerpf(-depth_z * 0.5 - 0.45, depth_z * 0.5 + 0.45, float(r) / float(rib_count - 1))
			for s_idx in range(2):
				var side := -1.0 if s_idx == 0 else 1.0
				var x_pos := side * (width_x * 0.25 + 0.27)
				var y_pos := eave_y + ridge_h * 0.5 + 0.02
				var basis := Basis(Vector3.FORWARD, side * deg_to_rad(pitch_deg))
				mm.set_instance_transform(r * 2 + s_idx, Transform3D(basis, Vector3(x_pos, y_pos, z_pos)))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "InstancedRoofRibs"
		mmi.multimesh = mm
		mmi.visibility_range_end = 140.0
		root.add_child(mmi)

	# 4. Gutters, Downpipes & Rainwater Runoff Particles
	var gutter_mat := StandardMaterial3D.new()
	gutter_mat.albedo_color = Color(0.24, 0.27, 0.30)
	gutter_mat.metallic = 0.7
	gutter_mat.roughness = 0.38
	var runoff_particles: Array[CPUParticles3D] = []
	var hw := width_x * 0.5 + 0.58
	var hd := depth_z * 0.5 + 0.58
	for side in [-1.0, 1.0]:
		var gut := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.14, 0.12, depth_z + 1.15)
		gm.material = gutter_mat
		gut.mesh = gm
		gut.position = Vector3(side * hw, eave_y - 0.06, 0.0)
		root.add_child(gut)

		var pipe := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.055; pm.bottom_radius = 0.055; pm.height = eave_y
		pm.material = gutter_mat
		pipe.mesh = pm
		pipe.position = Vector3(side * (hw - 0.06), eave_y * 0.5, hd - 0.15)
		root.add_child(pipe)

		var drop := CPUParticles3D.new()
		drop.name = "DownpipeRunoff_%d" % int(side)
		drop.position = Vector3(side * (hw - 0.06), 0.35, hd - 0.05)
		drop.amount = 18
		drop.lifetime = 0.45
		drop.direction = Vector3(side * 0.25, -1.0, 0.35)
		drop.spread = 20.0
		drop.initial_velocity_min = 1.6
		drop.initial_velocity_max = 3.2
		var dm := SphereMesh.new()
		dm.radius = 0.045; dm.height = 0.09; dm.radial_segments = 6; dm.rings = 4
		var dmat := StandardMaterial3D.new()
		dmat.albedo_color = Color(0.68, 0.86, 0.98, 0.72)
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dm.material = dmat
		drop.mesh = dm
		drop.emitting = false
		root.add_child(drop)
		runoff_particles.append(drop)

	# 5. Roof Static Collision Body (slopes, ridges, eaves, overhangs)
	var body := StaticBody3D.new()
	body.name = "RoofCollision"
	body.collision_layer = 4
	body.collision_mask = 0
	var pmat := PhysicsMaterial.new()
	pmat.friction = float(spec["friction"])
	body.physics_material_override = pmat
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(col_faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)

	return {
		"root": root,
		"roof_mat": roof_mat,
		"truss_root": truss_root,
		"runoff_particles": runoff_particles,
		"collision_body": body,
		"area_m2": (width_x + 1.1) * (depth_z + 1.1),
		"pitch_deg": pitch_deg,
		"mat_type": mat_type,
		"roof_type": roof_type,
		"peak_y": peak_y,
	}
