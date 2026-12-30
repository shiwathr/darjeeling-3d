class_name TaxiVisuals
extends Node3D
## Procedural 3D model for the Wagon R-inspired Darjeeling tall-boy hatchback taxi.
## Original design — zero manufacturer logos or proprietary meshes.
## Forward direction is +Z (aligned with Godot VehicleBody3D).

var _body_mat: StandardMaterial3D
var _roof_mat: StandardMaterial3D
var _headlight_mat: StandardMaterial3D
var _brake_mat: StandardMaterial3D
var _reverse_mat: StandardMaterial3D
var _ind_l_mat: StandardMaterial3D
var _ind_r_mat: StandardMaterial3D
var _steering_wheel: Node3D


func build_taxi_meshes(paint: Dictionary, with_wheels: bool = false) -> void:
	for c in get_children():
		c.queue_free()
	var model := ModelLibrary.scene(CarMesh.MODELS["taxi"])
	if model != null:
		_use_model(model, with_wheels)
		apply_paint(paint)
		return
	if with_wheels:
		var wheels := MeshInstance3D.new()
		wheels.mesh = CarMesh.get_wheels()
		add_child(wheels)

	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = paint.get("body", Color(0.08, 0.28, 0.62))
	_body_mat.metallic = 0.42
	_body_mat.roughness = 0.22
	_body_mat.clearcoat_enabled = true
	_body_mat.clearcoat = 0.85
	_body_mat.clearcoat_roughness = 0.14

	_roof_mat = StandardMaterial3D.new()
	_roof_mat.albedo_color = paint.get("roof", Color(0.95, 0.91, 0.78))
	_roof_mat.metallic = 0.16
	_roof_mat.roughness = 0.30
	_roof_mat.clearcoat_enabled = true
	_roof_mat.clearcoat = 0.65

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.08, 0.09, 0.10)
	trim_mat.roughness = 0.72

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.16, 0.25, 0.32, 0.42)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.08
	glass_mat.metallic = 0.25

	var dash_mat := StandardMaterial3D.new()
	dash_mat.albedo_color = Color(0.14, 0.15, 0.17)
	dash_mat.roughness = 0.85

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.84, 0.86, 0.88)
	chrome_mat.metallic = 0.90
	chrome_mat.roughness = 0.18

	_headlight_mat = _emissive_mat(Color(0.96, 0.95, 0.86), Color(1.0, 0.96, 0.82), 0.2)
	_brake_mat = _emissive_mat(Color(0.55, 0.08, 0.08), Color(1.0, 0.12, 0.08), 0.1)
	_reverse_mat = _emissive_mat(Color(0.82, 0.82, 0.84), Color(1.0, 1.0, 1.0), 0.0)
	_ind_l_mat = _emissive_mat(Color(0.75, 0.46, 0.06), Color(1.0, 0.58, 0.0), 0.0)
	_ind_r_mat = _emissive_mat(Color(0.75, 0.46, 0.06), Color(1.0, 0.58, 0.0), 0.0)

	var shell := RoundMesh.start()
	CarMesh.add_body(shell, Color.WHITE, 0.92)
	_add_shell("Body", shell, _body_mat)
	var roof := RoundMesh.start()
	CarMesh.add_roof(roof, -1.50, 0.70, 1.50, 1.66, 0.70, Color.WHITE)
	_add_shell("Roof", roof, _roof_mat)
	for sx in [-0.785, 0.785]:
		_add_box("Stripe", Vector3(0.012, 0.05, 1.5), Vector3(sx, 0.66, 0.0), _roof_mat)

	# Classic Darjeeling hill-taxi chrome roof luggage carrier rack
	for rx in [-0.56, 0.56]:
		_add_box("RackRail", Vector3(0.04, 0.05, 1.38), Vector3(rx, 1.74, -0.62), chrome_mat)
		for rz in [-1.18, -0.62, -0.06]:
			_add_box("RackPost", Vector3(0.04, 0.11, 0.04), Vector3(rx, 1.69, rz), trim_mat)
	for rz in [-1.24, -0.92, -0.60, -0.28, 0.02]:
		_add_box("RackCross", Vector3(1.12, 0.03, 0.04), Vector3(0.0, 1.72, rz), chrome_mat)

	# Cabin pillars (A, B, C) leaving open windscreen for first-person cockpit view
	for sx in [-0.67, 0.67]:
		_add_box("PillarA", Vector3(0.09, 0.68, 0.10), Vector3(sx, 1.25, 0.78), _roof_mat, Vector3(-0.32, 0.0, 0.0))
		_add_box("PillarB", Vector3(0.09, 0.68, 0.11), Vector3(sx, 1.26, -0.20), trim_mat)
		_add_box("PillarC", Vector3(0.11, 0.68, 0.22), Vector3(sx, 1.26, -1.32), _roof_mat)
		# Door handles & mudflaps
		_add_box("MudflapF", Vector3(0.22, 0.20, 0.03), Vector3(sx * 1.04, 0.24, 0.85), trim_mat)
		_add_box("MudflapR", Vector3(0.22, 0.22, 0.03), Vector3(sx * 1.04, 0.24, -1.52), trim_mat)

	# Windshield wipers
	_add_box("WiperL", Vector3(0.46, 0.03, 0.03), Vector3(-0.26, 0.99, 0.88), trim_mat, Vector3(0.0, 0.0, 0.12))
	_add_box("WiperR", Vector3(0.46, 0.03, 0.03), Vector3(0.26, 0.99, 0.88), trim_mat, Vector3(0.0, 0.0, 0.12))

	# Exhaust tailpipe
	var exhaust := MeshInstance3D.new()
	var em := CylinderMesh.new()
	em.top_radius = 0.04; em.bottom_radius = 0.04; em.height = 0.26; em.radial_segments = 10
	exhaust.mesh = em
	exhaust.position = Vector3(-0.46, 0.26, -1.84)
	exhaust.rotation.x = PI * 0.5
	exhaust.material_override = chrome_mat
	add_child(exhaust)

	# Tinted windscreen & side/rear windows
	_add_box("Windscreen", Vector3(1.28, 0.60, 0.04), Vector3(0.0, 1.25, 0.76), glass_mat, Vector3(-0.32, 0.0, 0.0))
	_add_box("RearWindow", Vector3(1.26, 0.54, 0.04), Vector3(0.0, 1.26, -1.42), glass_mat)
	_add_box("SideGlassL", Vector3(0.03, 0.52, 1.98), Vector3(-0.68, 1.26, -0.26), glass_mat)
	_add_box("SideGlassR", Vector3(0.03, 0.52, 1.98), Vector3(0.68, 1.26, -0.26), glass_mat)

	# Front & rear bumpers, grille, fog lamps & side mirrors
	_add_box("FogL", Vector3(0.16, 0.10, 0.05), Vector3(0.56, 0.44, 1.87), _ind_l_mat)
	_add_box("FogR", Vector3(0.16, 0.10, 0.05), Vector3(-0.56, 0.44, 1.87), _ind_r_mat)
	_add_box("MirrorL", Vector3(0.18, 0.11, 0.09), Vector3(-0.84, 1.04, 0.64), trim_mat)
	_add_box("MirrorR", Vector3(0.18, 0.11, 0.09), Vector3(0.84, 1.04, 0.64), trim_mat)

	# Yellow commercial licence plate block (generic, no real plate number)
	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color(0.95, 0.78, 0.12)
	plate_mat.roughness = 0.5
	_add_box("PlateFront", Vector3(0.46, 0.11, 0.03), Vector3(0.0, 0.44, 1.89), plate_mat)
	_add_box("PlateRear", Vector3(0.46, 0.11, 0.03), Vector3(0.0, 0.58, -1.80), plate_mat)

	# Roof TAXI sign box
	var taxi_sign_mat := _emissive_mat(Color(0.98, 0.80, 0.18), Color(1.0, 0.78, 0.12), 0.7)
	_add_box("TaxiSign", Vector3(0.46, 0.13, 0.18), Vector3(0.0, 1.72, 0.28), taxi_sign_mat)
	var sign_lbl := Label3D.new()
	sign_lbl.text = "TAXI"
	sign_lbl.font_size = 56
	sign_lbl.pixel_size = 0.0021
	sign_lbl.outline_size = 0
	sign_lbl.modulate = Color(0.08, 0.08, 0.08)
	sign_lbl.position = Vector3(0.0, 1.72, 0.375)
	add_child(sign_lbl)
	var sign_lbl_b := Label3D.new()
	sign_lbl_b.text = "TAXI"
	sign_lbl_b.font_size = 56
	sign_lbl_b.pixel_size = 0.0021
	sign_lbl_b.outline_size = 0
	sign_lbl_b.modulate = Color(0.08, 0.08, 0.08)
	sign_lbl_b.position = Vector3(0.0, 1.72, 0.185)
	sign_lbl_b.rotation.y = PI
	add_child(sign_lbl_b)

	# Headlights + SpotLight3D beams
	for side_idx in range(2):
		var sx := -0.56 if side_idx == 0 else 0.56
		var lamp := RoundMesh.start()
		RoundMesh.ball(lamp, Vector3(sx, 0.70, 1.735), Vector3(0.13, 0.085, 0.07), Color.WHITE, 10)
		_add_shell("Headlight_%d" % side_idx, lamp, _headlight_mat)
		_add_beam(side_idx, sx)

	# Rear brake lights & reverse lights & indicators
	_add_box("BrakeL", Vector3(0.20, 0.22, 0.05), Vector3(-0.60, 0.80, -1.78), _brake_mat)
	_add_box("BrakeR", Vector3(0.20, 0.22, 0.05), Vector3(0.60, 0.80, -1.78), _brake_mat)
	_add_box("ReverseL", Vector3(0.14, 0.09, 0.05), Vector3(-0.46, 0.72, -1.78), _reverse_mat)
	_add_box("ReverseR", Vector3(0.14, 0.09, 0.05), Vector3(0.46, 0.72, -1.78), _reverse_mat)
	_add_box("IndFL", Vector3(0.11, 0.12, 0.06), Vector3(0.71, 0.74, 1.76), _ind_l_mat)
	_add_box("IndFR", Vector3(0.11, 0.12, 0.06), Vector3(-0.71, 0.74, 1.76), _ind_r_mat)
	_add_box("IndRL", Vector3(0.11, 0.12, 0.06), Vector3(0.71, 0.78, -1.77), _ind_l_mat)
	_add_box("IndRR", Vector3(0.11, 0.12, 0.06), Vector3(-0.71, 0.78, -1.77), _ind_r_mat)

	# The driver sits on the right, as in India. The front is +Z, so right is -X.
	_add_box("Dashboard", Vector3(1.30, 0.24, 0.42), Vector3(0.0, 0.94, 0.60), dash_mat)
	_add_box("GaugeHood", Vector3(0.34, 0.12, 0.22), Vector3(-0.34, 1.07, 0.56), dash_mat)
	_add_box("RearViewMirror", Vector3(0.22, 0.06, 0.04), Vector3(0.0, 1.44, 0.54), trim_mat)

	_steering_wheel = Node3D.new()
	_steering_wheel.name = "SteeringWheel"
	_steering_wheel.position = Vector3(-0.34, 1.04, 0.34)
	_steering_wheel.rotation.x = -0.35
	var torus := TorusMesh.new()
	torus.inner_radius = 0.13
	torus.outer_radius = 0.17
	var sw_mesh := MeshInstance3D.new()
	sw_mesh.mesh = torus
	sw_mesh.rotation.x = PI * 0.5
	sw_mesh.material_override = trim_mat
	_steering_wheel.add_child(sw_mesh)
	var spoke := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(0.28, 0.04, 0.03)
	spoke.mesh = sb
	spoke.material_override = trim_mat
	_steering_wheel.add_child(spoke)
	add_child(_steering_wheel)


## The real taxi model. Materials with these names change with the paint and the lights:
## paint, roof, headlight, brake, reverse, indicator_left, indicator_right. A part named steering_wheel turns.
func _use_model(model: Node3D, with_wheels: bool) -> void:
	add_child(model)
	for node in ModelLibrary.wheel_nodes(model):
		if not with_wheels:
			node.free()
	var own: Dictionary = {}  # The file's material -> this taxi's copy
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in range(part.mesh.get_surface_count()):
			var mat := part.get_active_material(i) as StandardMaterial3D
			if mat == null:
				continue
			if not own.has(mat):
				own[mat] = mat.duplicate()
			part.set_surface_override_material(i, own[mat])
	for mat: StandardMaterial3D in own.values():
		match mat.resource_name.to_lower():
			"paint": _body_mat = mat
			"roof": _roof_mat = mat
			"headlight": _headlight_mat = _make_glow(mat, Color(1.0, 0.96, 0.82))
			"brake": _brake_mat = _make_glow(mat, Color(1.0, 0.12, 0.08))
			"reverse": _reverse_mat = _make_glow(mat, Color.WHITE)
			"indicator_left": _ind_l_mat = _make_glow(mat, Color(1.0, 0.58, 0.0))
			"indicator_right": _ind_r_mat = _make_glow(mat, Color(1.0, 0.58, 0.0))
	_steering_wheel = model.find_child("steering_wheel", true, false) as Node3D
	_add_beam(0, -0.56)
	_add_beam(1, 0.56)


func _make_glow(mat: StandardMaterial3D, color: Color) -> StandardMaterial3D:
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.0
	return mat


func _add_beam(index: int, x: float) -> void:
	var spot := SpotLight3D.new()
	spot.name = "HeadlightBeam_%d" % index
	spot.position = Vector3(x, 0.74, 1.85)
	spot.rotation.y = PI  # A spot light shines along -Z
	spot.light_energy = 5.2
	spot.spot_range = 48.0
	spot.spot_angle = 32.0
	spot.light_color = Color(1.0, 0.94, 0.78)
	spot.visible = false
	add_child(spot)


func apply_paint(paint: Dictionary) -> void:
	if _body_mat != null:
		_body_mat.albedo_color = paint.get("body", Color(0.08, 0.28, 0.62))
	if _roof_mat != null:
		_roof_mat.albedo_color = paint.get("roof", Color(0.95, 0.91, 0.78))


func update_lights(head: bool, brake_on: bool, rev_on: bool, ind_l: bool, ind_r: bool) -> void:
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = 4.5 if head else 0.15
	if _brake_mat != null:
		_brake_mat.emission_energy_multiplier = 4.2 if brake_on else (0.7 if head else 0.05)
	if _reverse_mat != null:
		_reverse_mat.emission_energy_multiplier = 3.2 if rev_on else 0.0
	if _ind_l_mat != null:
		_ind_l_mat.emission_energy_multiplier = 3.8 if ind_l else 0.0
	if _ind_r_mat != null:
		_ind_r_mat.emission_energy_multiplier = 3.8 if ind_r else 0.0


func set_steering_visual(steer_rad: float) -> void:
	if _steering_wheel != null:
		_steering_wheel.rotation.z = -steer_rad * 2.6


func _add_shell(label: String, st: SurfaceTool, mat: StandardMaterial3D) -> void:
	mat.vertex_color_use_as_albedo = true  # The dark bumpers and wheel arches are part of the mesh
	mat.vertex_color_is_srgb = true
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)


func _add_box(label: String, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = label
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	add_child(mi)
	return mi


func _emissive_mat(albedo: Color, emissive: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.emission_enabled = true
	m.emission = emissive
	m.emission_energy_multiplier = energy
	m.roughness = 0.25
	return m
