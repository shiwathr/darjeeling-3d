class_name EnvironmentController
extends Node3D
## Dynamic Himalayan atmosphere controller: Sunrise, Day, Sunset, Night, Darjeeling fog, and Rain.

signal atmosphere_changed(time_label: String, weather_label: String)

const SNOWLINE_M := 2220.0  # Real winter snowfall line across upper Darjeeling ridges (Ghoom / Jalapahar / high Eagle flight)

const LOOKS := {
	GameConfig.TimePreset.DAY: {
		"sun_at": Vector3(-46.0, -35.0, 0.0), "sun": Color(1.0, 0.95, 0.86), "sun_power": 1.45, "ambient": 1.15,
		"top": Color(0.20, 0.40, 0.68), "horizon": Color(0.70, 0.79, 0.86), "fog": Color(0.66, 0.74, 0.81),
		"cloud": Color(0.98, 0.98, 0.98), "cloud_shade": Color(0.66, 0.71, 0.78), "snow": Color(1.0, 0.99, 0.97), "snow_shade": Color(0.50, 0.61, 0.76),
	},
	GameConfig.TimePreset.SUNRISE: {
		"sun_at": Vector3(-14.0, 68.0, 0.0), "sun": Color(1.0, 0.76, 0.52), "sun_power": 1.35, "ambient": 1.05,
		"top": Color(0.26, 0.38, 0.62), "horizon": Color(0.93, 0.74, 0.60), "fog": Color(0.80, 0.70, 0.66),
		"cloud": Color(1.0, 0.86, 0.74), "cloud_shade": Color(0.60, 0.56, 0.66), "snow": Color(1.0, 0.80, 0.62), "snow_shade": Color(0.46, 0.50, 0.68),
	},
	GameConfig.TimePreset.SUNSET: {
		"sun_at": Vector3(-12.0, -108.0, 0.0), "sun": Color(1.0, 0.70, 0.44), "sun_power": 1.30, "ambient": 1.10,
		"top": Color(0.25, 0.32, 0.54), "horizon": Color(0.92, 0.66, 0.48), "fog": Color(0.70, 0.58, 0.55),
		"cloud": Color(1.0, 0.74, 0.56), "cloud_shade": Color(0.50, 0.44, 0.56), "snow": Color(1.0, 0.68, 0.50), "snow_shade": Color(0.42, 0.42, 0.60),
	},
	GameConfig.TimePreset.NIGHT: {
		"sun_at": Vector3(-42.0, 125.0, 0.0), "sun": Color(0.74, 0.80, 0.94), "sun_power": 0.32, "ambient": 0.26,
		"top": Color(0.05, 0.08, 0.16), "horizon": Color(0.14, 0.19, 0.29), "fog": Color(0.12, 0.16, 0.24),
		"cloud": Color(0.20, 0.25, 0.35), "cloud_shade": Color(0.10, 0.13, 0.20), "snow": Color(0.42, 0.50, 0.66), "snow_shade": Color(0.13, 0.18, 0.29),
	},
}

var indoors: bool = false  # No rain inside, only its sound on the roof
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var is_snowing: bool = false
var _env: Environment
var _sky_mat: ShaderMaterial
var _rain_particles: CPUParticles3D
var _snow_particles: CPUParticles3D
var _target: Node3D
var _mats: MaterialLibrary


func _ready() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/hill_sky.gdshader")
	_sky_mat.set_shader_parameter("clouds", load("res://assets/textures/clouds.png"))
	_sky_mat.set_shader_parameter("snow_range", load("res://assets/textures/snow_range.png"))
	sky.radiance_size = Sky.RADIANCE_SIZE_64 if OS.has_feature("web") else int(GraphicsManager.get_spec().get("radiance_size", Sky.RADIANCE_SIZE_64))
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.sky_material = _sky_mat
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.48
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.02
	_env.tonemap_white = 2.6
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.10
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_aerial_perspective = 0.42
	GraphicsManager.apply_env_quality(_env, sky)

	world_env = WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "SunLight"
	var spec := GraphicsManager.get_spec()
	sun.shadow_enabled = bool(spec["shadows_enabled"])
	sun.directional_shadow_max_distance = float(spec["shadow_distance"])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(spec.get("shadow_splits", 4)) >= 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.24
	sun.directional_shadow_split_3 = 0.56
	sun.directional_shadow_blend_splits = int(spec.get("shadow_splits", 4)) >= 4
	sun.directional_shadow_pancake_size = 24.0
	sun.shadow_bias = 0.035
	sun.light_cull_mask &= ~RoomBuilder.LAYER
	sun.shadow_normal_bias = 1.10
	add_child(sun)
	GraphicsManager.preset_applied.connect(func(_p: int): GraphicsManager.apply_env_quality(_env, _env.sky))

	# Lightweight rain emitter following player camera (CPU particles work cleanly on Mobile/Android)
	_rain_particles = CPUParticles3D.new()
	_rain_particles.name = "RainParticles"
	_rain_particles.amount = 220
	_rain_particles.lifetime = 0.85
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(22.0, 2.0, 22.0)
	_rain_particles.direction = Vector3(0.08, -1.0, 0.05)
	_rain_particles.spread = 4.0
	_rain_particles.initial_velocity_min = 24.0
	_rain_particles.initial_velocity_max = 30.0
	var drop := BoxMesh.new()
	drop.size = Vector3(0.012, 0.55, 0.012)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.78, 0.84, 0.90, 0.35)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = dmat
	_rain_particles.mesh = drop
	_rain_particles.emitting = false
	add_child(_rain_particles)

	# High-altitude Himalayan snowfall emitter active above SNOWLINE_M (2220m)
	_snow_particles = CPUParticles3D.new()
	_snow_particles.name = "SnowParticles"
	_snow_particles.amount = 340
	_snow_particles.lifetime = 4.2
	_snow_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow_particles.emission_box_extents = Vector3(32.0, 6.0, 32.0)
	_snow_particles.direction = Vector3(0.18, -1.0, 0.08)
	_snow_particles.spread = 22.0
	_snow_particles.gravity = Vector3(0.15, -0.35, 0.05)
	_snow_particles.initial_velocity_min = 1.8
	_snow_particles.initial_velocity_max = 3.4
	var flake := SphereMesh.new()
	flake.radius = 0.035
	flake.height = 0.07
	flake.radial_segments = 5
	flake.rings = 2
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.96, 0.98, 1.0, 0.92)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake.material = smat
	_snow_particles.mesh = flake
	_snow_particles.emitting = false
	add_child(_snow_particles)

	apply_atmosphere()


func setup(target_node: Node3D, mats: MaterialLibrary) -> void:
	_target = target_node
	_mats = mats
	apply_atmosphere()


func set_target(target_node: Node3D) -> void:
	_target = target_node


func _process(_delta: float) -> void:
	if _target != null:
		if _rain_particles != null:
			_rain_particles.global_position = _target.global_position + Vector3(0.0, 14.0, 0.0)
		var elev_m := WorldDatabase.world_to_elevation_m(_target.global_position.y)
		if _snow_particles != null:
			_snow_particles.global_position = _target.global_position + Vector3(0.0, 10.0, 0.0)
			var should_snow := elev_m >= SNOWLINE_M
			if should_snow != is_snowing:
				is_snowing = should_snow
				_snow_particles.emitting = is_snowing
				if is_snowing and GameConfig.weather_preset == GameConfig.WeatherPreset.RAIN and _rain_particles != null:
					_rain_particles.emitting = false
				elif not is_snowing and GameConfig.weather_preset == GameConfig.WeatherPreset.RAIN and _rain_particles != null:
					_rain_particles.emitting = true
		var spd_kmh := 0.0
		if _target is VehicleBody3D:
			spd_kmh = (_target as VehicleBody3D).linear_velocity.length() * 3.6
		elif _target is CharacterBody3D:
			spd_kmh = (_target as CharacterBody3D).velocity.length() * 3.6
		var is_night := GameConfig.time_preset == GameConfig.TimePreset.NIGHT
		var is_foggy := GameConfig.weather_preset == GameConfig.WeatherPreset.MISTY_FOG or GameConfig.weather_preset == GameConfig.WeatherPreset.HEAVY_FOG
		var is_rain := GameConfig.weather_preset == GameConfig.WeatherPreset.RAIN
		AudioManager.set_environment_state(elev_m, is_night, is_foggy, is_rain, is_snowing, spd_kmh)


func set_atmosphere(time_preset: GameConfig.TimePreset, weather_preset: GameConfig.WeatherPreset) -> void:
	GameConfig.time_preset = time_preset
	GameConfig.weather_preset = weather_preset
	apply_atmosphere()


func cycle_time() -> void:
	GameConfig.time_preset = ((int(GameConfig.time_preset) + 1) % 4) as GameConfig.TimePreset
	apply_atmosphere()


func cycle_weather() -> void:
	GameConfig.weather_preset = ((int(GameConfig.weather_preset) + 1) % 4) as GameConfig.WeatherPreset
	apply_atmosphere()


func apply_atmosphere() -> void:
	var tp := GameConfig.time_preset
	var wp := GameConfig.weather_preset
	var is_night := tp == GameConfig.TimePreset.NIGHT
	var is_rain := wp == GameConfig.WeatherPreset.RAIN

	# The night sky is too dark to light people, so moonlight has its own colour
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if is_night else Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_color = Color(0.62, 0.70, 0.86)
	var look: Dictionary = LOOKS[tp]
	sun.rotation_degrees = look["sun_at"]
	sun.light_color = look["sun"]
	# Cloud takes the sun away and makes the whole sky grey
	var grey: float = {GameConfig.WeatherPreset.CLEAR: 0.0, GameConfig.WeatherPreset.MISTY_FOG: 0.12, GameConfig.WeatherPreset.HEAVY_FOG: 0.85, GameConfig.WeatherPreset.RAIN: 0.8}[wp]
	sun.light_energy = float(look["sun_power"]) * lerpf(1.0, 0.35, grey)
	_env.ambient_light_energy = float(look["ambient"]) * lerpf(1.0, 1.25, grey)
	var horizon: Color = look["horizon"]
	var dull := Color.from_hsv(horizon.h, horizon.s * 0.35, horizon.v * 0.86)
	horizon = horizon.lerp(dull, grey)
	_sky_mat.set_shader_parameter("horizon_color", horizon)
	_sky_mat.set_shader_parameter("top_color", (look["top"] as Color).lerp(dull * 0.92, grey))
	_sky_mat.set_shader_parameter("ground_color", (look["fog"] as Color) * 0.55)
	_sky_mat.set_shader_parameter("cloud_color", (look["cloud"] as Color).lerp(dull, grey))
	_sky_mat.set_shader_parameter("cloud_shade", (look["cloud_shade"] as Color).lerp(dull * 0.85, grey))
	_sky_mat.set_shader_parameter("snow_lit", look["snow"])
	_sky_mat.set_shader_parameter("snow_shade", look["snow_shade"])
	_sky_mat.set_shader_parameter("sun_color", look["sun"])
	_sky_mat.set_shader_parameter("sun_glow", (0.25 if is_night else 1.0) * (1.0 - grey))
	_sky_mat.set_shader_parameter("cloud_amount", 0.85)
	_sky_mat.set_shader_parameter("stars", 0.8 * (1.0 - grey) if is_night else 0.0)
	_sky_mat.set_shader_parameter("mountain_haze", lerpf(0.12, 1.0, clampf(grey * 1.4, 0.0, 1.0)))
	_env.fog_light_color = (look["fog"] as Color).lerp(dull, grey)

	_env.fog_density = {GameConfig.WeatherPreset.CLEAR: 0.00035, GameConfig.WeatherPreset.MISTY_FOG: 0.0009, GameConfig.WeatherPreset.HEAVY_FOG: 0.0072, GameConfig.WeatherPreset.RAIN: 0.0030}[wp]
	_env.fog_sky_affect = grey  # Thick fog hides the sky too
	_rain_particles.visible = not indoors
	_rain_particles.emitting = is_rain and not is_snowing
	AudioManager.set_rain_level(((0.35 if is_snowing else 0.85) if is_rain else 0.0) * (0.3 if indoors else 1.0))

	if _mats != null:
		_mats.apply_weather(is_rain, is_night)

	if _target != null and _target.has_method("apply_wet_grip"):
		_target.call("apply_wet_grip", is_rain)

	emit_signal("atmosphere_changed", GameConfig.get_time_label(), GameConfig.get_weather_label())
