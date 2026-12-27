class_name EnvironmentController
extends Node3D
## Dynamic Himalayan atmosphere controller: Sunrise, Day, Sunset, Night, Darjeeling fog, and Rain.

signal atmosphere_changed(time_label: String, weather_label: String)

const SNOWLINE_M := 2220.0  # Real winter snowfall line across upper Darjeeling ridges (Ghoom / Jalapahar / high Eagle flight)

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var is_snowing: bool = false
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _rain_particles: CPUParticles3D
var _snow_particles: CPUParticles3D
var _target: Node3D
var _mats: MaterialLibrary


func _ready() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = _sky_mat
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.48
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.04
	_env.tonemap_white = 1.15
	_env.adjustment_enabled = true
	_env.adjustment_brightness = 1.02
	_env.adjustment_contrast = 1.18
	_env.adjustment_saturation = 1.14
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL

	world_env = WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.shadow_enabled = bool(GraphicsManager.get_spec()["shadows_enabled"])
	sun.directional_shadow_max_distance = float(GraphicsManager.get_spec()["shadow_distance"])
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.15
	add_child(sun)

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
	drop.size = Vector3(0.025, 0.72, 0.025)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.75, 0.84, 0.94, 0.45)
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
	var flake := BoxMesh.new()
	flake.size = Vector3(0.14, 0.14, 0.14)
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
	_env.ambient_light_color = Color(0.55, 0.66, 0.88)
	match tp:
		GameConfig.TimePreset.DAY:
			sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
			sun.light_color = Color(1.0, 0.96, 0.88)
			sun.light_energy = 1.90 if not is_rain else 0.92
			_sky_mat.sky_top_color = Color(0.16, 0.39, 0.74)
			_sky_mat.sky_horizon_color = Color(0.66, 0.77, 0.86)
			_sky_mat.ground_bottom_color = Color(0.18, 0.22, 0.18)
			_env.ambient_light_energy = 0.48
			_env.fog_light_color = Color(0.68, 0.77, 0.86)
		GameConfig.TimePreset.SUNRISE:
			sun.rotation_degrees = Vector3(-14.0, 68.0, 0.0)
			sun.light_color = Color(1.0, 0.68, 0.38)
			sun.light_energy = 1.60
			_sky_mat.sky_top_color = Color(0.17, 0.26, 0.52)
			_sky_mat.sky_horizon_color = Color(0.96, 0.62, 0.40)
			_sky_mat.ground_bottom_color = Color(0.16, 0.14, 0.18)
			_env.ambient_light_energy = 0.42
			_env.fog_light_color = Color(0.86, 0.66, 0.52)
		GameConfig.TimePreset.SUNSET:
			sun.rotation_degrees = Vector3(-12.0, -108.0, 0.0)
			sun.light_color = Color(1.0, 0.76, 0.55)
			sun.light_energy = 1.25
			_sky_mat.sky_top_color = Color(0.20, 0.26, 0.46)
			_sky_mat.sky_horizon_color = Color(0.80, 0.54, 0.42)
			_sky_mat.ground_bottom_color = Color(0.12, 0.10, 0.14)
			_env.ambient_light_energy = 0.62
			_env.fog_light_color = Color(0.66, 0.53, 0.50)
		GameConfig.TimePreset.NIGHT:
			sun.rotation_degrees = Vector3(-42.0, 125.0, 0.0)
			sun.light_color = Color(0.58, 0.68, 0.90)
			sun.light_energy = 0.95
			_sky_mat.sky_top_color = Color(0.05, 0.08, 0.15)
			_sky_mat.sky_horizon_color = Color(0.13, 0.18, 0.27)
			_sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.05)
			_env.ambient_light_energy = 0.42
			_env.fog_light_color = Color(0.12, 0.16, 0.23)

	# Darjeeling's signature mountain mist & fog density (crisper contrast in Misty mode)
	match wp:
		GameConfig.WeatherPreset.CLEAR:
			_env.fog_density = 0.00045
			_rain_particles.emitting = false
			AudioManager.set_rain_level(0.0)
		GameConfig.WeatherPreset.MISTY_FOG:
			_env.fog_density = 0.0014
			_rain_particles.emitting = false
			AudioManager.set_rain_level(0.0)
		GameConfig.WeatherPreset.HEAVY_FOG:
			_env.fog_density = 0.0072
			_rain_particles.emitting = false
			AudioManager.set_rain_level(0.0)
		GameConfig.WeatherPreset.RAIN:
			_env.fog_density = 0.0038
			_rain_particles.emitting = not is_snowing
			AudioManager.set_rain_level(0.35 if is_snowing else 0.85)

	if _mats != null:
		_mats.apply_weather(is_rain, is_night)
		match tp:
			GameConfig.TimePreset.DAY:
				_mats.snow_peak_mat.albedo_color = Color(0.88, 0.92, 0.97)
			GameConfig.TimePreset.SUNRISE:
				_mats.snow_peak_mat.albedo_color = Color(1.0, 0.78, 0.68)
			GameConfig.TimePreset.SUNSET:
				_mats.snow_peak_mat.albedo_color = Color(0.95, 0.64, 0.54)
			GameConfig.TimePreset.NIGHT:
				_mats.snow_peak_mat.albedo_color = Color(0.16, 0.22, 0.34)

	if _target != null and _target.has_method("apply_wet_grip"):
		_target.call("apply_wet_grip", is_rain)

	emit_signal("atmosphere_changed", GameConfig.get_time_label(), GameConfig.get_weather_label())
