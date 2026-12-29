class_name MaterialLibrary
extends RefCounted
## Shared PBR material & PhysicsMaterial library for DARJEELING 3D.
## Loads original tileable albedo/normal/emission maps and reuses them across all chunks.

var terrain_mat: ShaderMaterial
var asphalt_main_mat: StandardMaterial3D
var asphalt_minor_mat: StandardMaterial3D
var pedestrian_mat: StandardMaterial3D
var lane_line_mat: StandardMaterial3D
var edge_line_mat: StandardMaterial3D
var shoulder_mat: StandardMaterial3D
var embankment_mat: StandardMaterial3D
var retaining_wall_mat: StandardMaterial3D
var guardrail_mat: StandardMaterial3D
var guardrail_post_mat: StandardMaterial3D
var street_light_pole_mat: StandardMaterial3D
var street_light_bulb_mat: StandardMaterial3D
var tree_trunk_mat: StandardMaterial3D
var tree_foliage_mat: StandardMaterial3D
var tree_foliage_dark_mat: StandardMaterial3D
var leaves_mat: ShaderMaterial
var window_mat: StandardMaterial3D
var shop_glass_mat: StandardMaterial3D
var brick_mat: StandardMaterial3D
var timber_mat: StandardMaterial3D
var sign_board_mats: Array[StandardMaterial3D] = []
var roof_mats: Array[Material] = []
var roof_albedo_tex: Texture2D
var roof_normal_tex: Texture2D
var roof_weather_shader: Shader
var facade_mats: Array[StandardMaterial3D] = []
var landmark_post_mat: StandardMaterial3D
var landmark_accent_mat: StandardMaterial3D
var landmark_white_mat: StandardMaterial3D
var landmark_gold_mat: StandardMaterial3D
var landmark_timber_mat: StandardMaterial3D
var landmark_green_mat: StandardMaterial3D
var prayer_flag_mats: Array[StandardMaterial3D] = []

## Physical surface materials for realistic mountain tire grip and barrier glances
var phys_road_main: PhysicsMaterial
var phys_road_minor: PhysicsMaterial
var phys_pedestrian: PhysicsMaterial
var phys_terrain: PhysicsMaterial
var phys_barrier: PhysicsMaterial
var phys_building: PhysicsMaterial


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _init() -> void:
	# --- PhysicsMaterials ---
	phys_road_main = PhysicsMaterial.new()
	phys_road_main.friction = 0.94
	phys_road_main.rough = true
	phys_road_main.bounce = 0.01

	phys_road_minor = PhysicsMaterial.new()
	phys_road_minor.friction = 0.80
	phys_road_minor.rough = true
	phys_road_minor.bounce = 0.02

	phys_pedestrian = PhysicsMaterial.new()
	phys_pedestrian.friction = 0.72
	phys_pedestrian.bounce = 0.02

	phys_terrain = PhysicsMaterial.new()
	phys_terrain.friction = 0.62
	phys_terrain.rough = true
	phys_terrain.bounce = 0.05

	phys_barrier = PhysicsMaterial.new()
	phys_barrier.friction = 0.42
	phys_barrier.bounce = 0.16

	phys_building = PhysicsMaterial.new()
	phys_building.friction = 0.55
	phys_building.bounce = 0.10

	# --- Load generated PBR textures ---
	var t_asph_a := _load_tex("res://assets/textures/asphalt_albedo.jpg")
	var t_asph_n := _load_tex("res://assets/textures/asphalt_normal.jpg")
	var t_stone_a := _load_tex("res://assets/textures/stone_wall_albedo.jpg")
	var t_stone_n := _load_tex("res://assets/textures/stone_wall_normal.jpg")
	var t_fac_a := _load_tex("res://assets/textures/facade_windows_albedo.png")
	var t_fac_n := _load_tex("res://assets/textures/facade_windows_normal.png")
	var t_fac_e := _load_tex("res://assets/textures/facade_windows_emission.png")
	var t_roof_a := _load_tex("res://assets/textures/tin_roof_albedo.jpg")
	var t_roof_n := _load_tex("res://assets/textures/tin_roof_normal.jpg")
	var t_terr_a := _load_tex("res://assets/textures/grass_albedo.jpg")
	var t_gravel := _load_tex("res://assets/textures/gravel_albedo.jpg")
	var t_cobb_a := _load_tex("res://assets/textures/paving_albedo.jpg")
	var t_cobb_n := _load_tex("res://assets/textures/paving_normal.jpg")

	# --- Terrain ---
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://shaders/ground.gdshader")
	terrain_mat.set_shader_parameter("grass", t_terr_a)
	terrain_mat.set_shader_parameter("earth", _load_tex("res://assets/textures/earth_albedo.jpg"))

	leaves_mat = ShaderMaterial.new()
	leaves_mat.shader = load("res://shaders/leaves.gdshader")

	# --- Main & Minor Asphalt Roads ---
	asphalt_main_mat = StandardMaterial3D.new()
	asphalt_main_mat.albedo_color = Color(0.80, 0.80, 0.82)
	asphalt_main_mat.albedo_texture = t_asph_a
	asphalt_main_mat.uv1_scale = Vector3(2, 2, 1)  # The photo shows 4 m of road
	asphalt_main_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if t_asph_n != null:
		asphalt_main_mat.normal_enabled = true
		asphalt_main_mat.normal_texture = t_asph_n
		asphalt_main_mat.normal_scale = 0.6
	asphalt_main_mat.roughness = 0.78
	asphalt_main_mat.metallic = 0.05

	asphalt_minor_mat = StandardMaterial3D.new()
	asphalt_minor_mat.albedo_color = Color(0.95, 0.91, 0.85)
	asphalt_minor_mat.albedo_texture = t_asph_a
	asphalt_minor_mat.uv1_scale = Vector3(1, 2, 1)
	asphalt_minor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if t_asph_n != null:
		asphalt_minor_mat.normal_enabled = true
		asphalt_minor_mat.normal_texture = t_asph_n
		asphalt_minor_mat.normal_scale = 0.7
	asphalt_minor_mat.roughness = 0.88
	asphalt_minor_mat.metallic = 0.02

	# --- Compacted Gravel Shoulders ---
	shoulder_mat = StandardMaterial3D.new()
	shoulder_mat.albedo_color = Color(0.60, 0.56, 0.49)
	shoulder_mat.albedo_texture = t_gravel
	shoulder_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	shoulder_mat.roughness = 0.96

	# --- Sloped Mossy-Earth / Slate Embankment Batter ---
	embankment_mat = StandardMaterial3D.new()
	embankment_mat.albedo_color = Color(0.42, 0.42, 0.27)
	embankment_mat.albedo_texture = t_terr_a
	embankment_mat.uv1_scale = Vector3(2, 2, 1)
	embankment_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	embankment_mat.roughness = 0.95

	# --- Mall Road / Pedestrian Flagstones ---
	pedestrian_mat = StandardMaterial3D.new()
	pedestrian_mat.albedo_color = Color(0.96, 0.91, 0.84)
	pedestrian_mat.albedo_texture = t_cobb_a
	pedestrian_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if t_cobb_n != null:
		pedestrian_mat.normal_enabled = true
		pedestrian_mat.normal_texture = t_cobb_n
		pedestrian_mat.normal_scale = 1.10
	pedestrian_mat.roughness = 0.86

	lane_line_mat = StandardMaterial3D.new()
	lane_line_mat.albedo_color = Color(0.78, 0.63, 0.24)
	lane_line_mat.roughness = 0.56

	edge_line_mat = StandardMaterial3D.new()
	edge_line_mat.albedo_color = Color(0.74, 0.74, 0.70)
	edge_line_mat.roughness = 0.60

	# --- Himalayan Stone Breast & Low Retaining Walls ---
	retaining_wall_mat = StandardMaterial3D.new()
	retaining_wall_mat.albedo_color = Color(0.88, 0.86, 0.82)
	retaining_wall_mat.albedo_texture = t_stone_a
	retaining_wall_mat.vertex_color_use_as_albedo = true
	retaining_wall_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if t_stone_n != null:
		retaining_wall_mat.normal_enabled = true
		retaining_wall_mat.normal_texture = t_stone_n
		retaining_wall_mat.normal_scale = 0.9
	retaining_wall_mat.roughness = 0.93

	# --- Colonial Heritage Brick & Aged Himalayan Timber ---
	brick_mat = StandardMaterial3D.new()
	brick_mat.albedo_color = Color(0.95, 0.90, 0.86)
	brick_mat.albedo_texture = _load_tex("res://assets/textures/brick_wall_albedo.jpg")
	brick_mat.vertex_color_use_as_albedo = true
	brick_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var t_brick_n := _load_tex("res://assets/textures/brick_wall_normal.jpg")
	if t_brick_n != null:
		brick_mat.normal_enabled = true
		brick_mat.normal_texture = t_brick_n
		brick_mat.normal_scale = 0.95
	brick_mat.roughness = 0.88

	timber_mat = StandardMaterial3D.new()
	timber_mat.albedo_color = Color(0.92, 0.88, 0.84)
	timber_mat.albedo_texture = _load_tex("res://assets/textures/timber_albedo.jpg")
	timber_mat.vertex_color_use_as_albedo = true
	timber_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var t_timber_n := _load_tex("res://assets/textures/timber_normal.jpg")
	if t_timber_n != null:
		timber_mat.normal_enabled = true
		timber_mat.normal_texture = t_timber_n
		timber_mat.normal_scale = 0.85
	timber_mat.roughness = 0.84

	shop_glass_mat = StandardMaterial3D.new()
	shop_glass_mat.albedo_color = Color(0.24, 0.30, 0.34)
	shop_glass_mat.roughness = 0.10
	shop_glass_mat.metallic = 0.32
	shop_glass_mat.emission_enabled = true
	shop_glass_mat.emission = Color(1.0, 0.82, 0.48)
	shop_glass_mat.emission_energy_multiplier = 0.22

	for sc in [
		Color(0.84, 0.22, 0.18),  # Bazaar crimson
		Color(0.14, 0.44, 0.28),  # Darjeeling tea green
		Color(0.88, 0.68, 0.22),  # Ochre gold
		Color(0.18, 0.36, 0.62),  # Hill blue
	]:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = sc
		sm.roughness = 0.52
		sign_board_mats.append(sm)

	guardrail_mat = StandardMaterial3D.new()
	guardrail_mat.albedo_color = Color(0.60, 0.62, 0.63)
	guardrail_mat.metallic = 0.30
	guardrail_mat.roughness = 0.55

	guardrail_post_mat = StandardMaterial3D.new()
	guardrail_post_mat.albedo_color = Color(0.42, 0.44, 0.46)
	guardrail_post_mat.metallic = 0.45
	guardrail_post_mat.roughness = 0.58

	street_light_pole_mat = StandardMaterial3D.new()
	street_light_pole_mat.albedo_color = Color(0.16, 0.21, 0.20)
	street_light_pole_mat.metallic = 0.65
	street_light_pole_mat.roughness = 0.42

	street_light_bulb_mat = StandardMaterial3D.new()
	street_light_bulb_mat.albedo_color = Color(1.0, 0.88, 0.58)
	street_light_bulb_mat.emission_enabled = true
	street_light_bulb_mat.emission = Color(1.0, 0.78, 0.40)
	street_light_bulb_mat.emission_energy_multiplier = 0.2

	# --- Himalayan Cryptomeria / Deodar Cedar Vegetation ---
	tree_trunk_mat = StandardMaterial3D.new()
	tree_trunk_mat.albedo_color = Color(0.26, 0.17, 0.11)
	tree_trunk_mat.roughness = 0.96

	tree_foliage_mat = StandardMaterial3D.new()
	tree_foliage_mat.albedo_color = Color(0.14, 0.30, 0.16)
	tree_foliage_mat.roughness = 0.86

	tree_foliage_dark_mat = StandardMaterial3D.new()
	tree_foliage_dark_mat.albedo_color = Color(0.09, 0.21, 0.12)
	tree_foliage_dark_mat.roughness = 0.90

	window_mat = StandardMaterial3D.new()
	window_mat.albedo_color = Color(0.16, 0.24, 0.32)
	window_mat.roughness = 0.16
	window_mat.metallic = 0.28

	# --- Darjeeling Multi-Story Painted Facades (with Window PBR + Night Emission + Weathering!) ---
	var facades := [
		Color(0.90, 0.84, 0.72),  # Cream
		Color(0.78, 0.55, 0.45),  # Terracotta plaster
		Color(0.86, 0.75, 0.52),  # Faded ochre
		Color(0.64, 0.74, 0.76),  # Hill blue
		Color(0.88, 0.87, 0.83),  # Off-white
		Color(0.66, 0.72, 0.60),  # Sage green
	]
	for c in facades:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.albedo_texture = t_fac_a
		m.vertex_color_use_as_albedo = true
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if t_fac_n != null:
			m.normal_enabled = true
			m.normal_texture = t_fac_n
			m.normal_scale = 0.8
		if t_fac_e != null:
			m.emission_enabled = false
			m.emission_texture = t_fac_e
			m.emission = Color(1.0, 0.84, 0.52)
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY  # Only the windows glow, not the wall
			m.emission_energy_multiplier = 0.0
		m.roughness = 0.84
		facade_mats.append(m)

	# --- Corrugated GI Tin, Galvanised Iron, Slate & Terracotta Roofs (Weather-Reactive PBR) ---
	roof_albedo_tex = t_roof_a
	roof_normal_tex = t_roof_n
	roof_weather_shader = load("res://shaders/roof_weather.gdshader") as Shader
	var roofs := [
		{"col": Color(0.18, 0.44, 0.28), "rough": 0.44, "metal": 0.65},  # Darjeeling heritage green tin
		{"col": Color(0.62, 0.22, 0.17), "rough": 0.48, "metal": 0.55},  # Oxide red tin
		{"col": Color(0.24, 0.36, 0.48), "rough": 0.72, "metal": 0.10},  # Himalayan slate
		{"col": Color(0.58, 0.61, 0.64), "rough": 0.38, "metal": 0.82},  # Galvanised iron
	]
	for rspec in roofs:
		if roof_weather_shader != null:
			var sm := ShaderMaterial.new()
			sm.shader = roof_weather_shader
			sm.set_shader_parameter("albedo_tex", t_roof_a)
			sm.set_shader_parameter("normal_tex", t_roof_n)
			sm.set_shader_parameter("tint_color", rspec["col"])
			sm.set_shader_parameter("base_roughness", float(rspec["rough"]))
			sm.set_shader_parameter("base_metallic", float(rspec["metal"]))
			sm.set_shader_parameter("uv_scale", 1.0)
			roof_mats.append(sm)
		else:
			var m := StandardMaterial3D.new()
			m.albedo_color = rspec["col"]
			m.albedo_texture = t_roof_a
			m.roughness = float(rspec["rough"])
			m.metallic = float(rspec["metal"])
			roof_mats.append(m)

	# --- Landmark Architectural Materials ---
	landmark_post_mat = StandardMaterial3D.new()
	landmark_post_mat.albedo_color = Color(0.55, 0.14, 0.12)
	landmark_post_mat.roughness = 0.6

	landmark_accent_mat = StandardMaterial3D.new()
	landmark_accent_mat.albedo_color = Color(0.95, 0.78, 0.22)
	landmark_accent_mat.emission_enabled = true
	landmark_accent_mat.emission = Color(0.95, 0.72, 0.18)
	landmark_accent_mat.emission_energy_multiplier = 0.35

	landmark_white_mat = StandardMaterial3D.new()
	landmark_white_mat.albedo_color = Color(0.95, 0.94, 0.91)
	landmark_white_mat.roughness = 0.72

	landmark_gold_mat = StandardMaterial3D.new()
	landmark_gold_mat.albedo_color = Color(0.92, 0.72, 0.18)
	landmark_gold_mat.metallic = 0.88
	landmark_gold_mat.roughness = 0.24

	landmark_timber_mat = StandardMaterial3D.new()
	landmark_timber_mat.albedo_color = Color(0.32, 0.20, 0.12)
	landmark_timber_mat.roughness = 0.86

	landmark_green_mat = StandardMaterial3D.new()
	landmark_green_mat.albedo_color = Color(0.11, 0.33, 0.22)
	landmark_green_mat.roughness = 0.62

	# Traditional Himalayan Lungta Prayer Flag Colors (Blue, White, Red, Green, Yellow)
	for fc in [
		Color(0.14, 0.38, 0.82),
		Color(0.94, 0.94, 0.92),
		Color(0.84, 0.18, 0.16),
		Color(0.16, 0.56, 0.24),
		Color(0.94, 0.78, 0.14),
	]:
		var pm := StandardMaterial3D.new()
		pm.albedo_color = fc
		pm.roughness = 0.82
		pm.cull_mode = BaseMaterial3D.CULL_DISABLED
		prayer_flag_mats.append(pm)


func apply_weather(is_rain: bool, is_night: bool) -> void:
	if is_rain:
		asphalt_main_mat.roughness = 0.18
		asphalt_main_mat.metallic = 0.28
		asphalt_main_mat.clearcoat_enabled = true
		asphalt_main_mat.clearcoat = 0.68
		asphalt_main_mat.clearcoat_roughness = 0.14
		asphalt_minor_mat.roughness = 0.28
		asphalt_minor_mat.metallic = 0.18
		asphalt_minor_mat.clearcoat_enabled = true
		asphalt_minor_mat.clearcoat = 0.45
		asphalt_minor_mat.clearcoat_roughness = 0.20
		pedestrian_mat.roughness = 0.34
		pedestrian_mat.clearcoat_enabled = true
		pedestrian_mat.clearcoat = 0.40
		pedestrian_mat.clearcoat_roughness = 0.22
		terrain_mat.set_shader_parameter("wet", 1.0)
	else:
		asphalt_main_mat.roughness = 0.82
		asphalt_main_mat.metallic = 0.04
		asphalt_main_mat.clearcoat_enabled = false
		asphalt_minor_mat.roughness = 0.90
		asphalt_minor_mat.metallic = 0.02
		asphalt_minor_mat.clearcoat_enabled = false
		pedestrian_mat.roughness = 0.90
		pedestrian_mat.clearcoat_enabled = false
		terrain_mat.set_shader_parameter("wet", 0.0)

	street_light_bulb_mat.emission_energy_multiplier = 4.2 if is_night else 0.15
	shop_glass_mat.emission_energy_multiplier = 1.45 if is_night else 0.18
	window_mat.emission_enabled = is_night
	window_mat.emission = Color(0.98, 0.78, 0.45)
	window_mat.emission_energy_multiplier = 0.65 if is_night else 0.0
	for fm in facade_mats:
		if fm.emission_texture != null:
			fm.emission_enabled = is_night
			fm.emission_energy_multiplier = 1.65 if is_night else 0.0
	set_roof_weather(1.0 if is_rain else 0.0, 0.92 if is_rain else 0.0, 0.0, clampf(GameConfig.wind_kmh / 30.0, 0.1, 1.8))


func set_roof_weather(rain_intensity: float, wetness: float, snow_amount: float, wind_strength: float) -> void:
	for rm in roof_mats:
		if rm is ShaderMaterial:
			var sm := rm as ShaderMaterial
			sm.set_shader_parameter("rain_intensity", rain_intensity)
			sm.set_shader_parameter("wetness", wetness)
			sm.set_shader_parameter("snow_amount", snow_amount)
			sm.set_shader_parameter("wind_strength", wind_strength)
