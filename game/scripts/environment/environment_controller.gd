class_name EnvironmentController
extends Node3D
## Dynamic Himalayan atmosphere controller: Sunrise, Day, Sunset, Night, Darjeeling fog, and Rain.

signal atmosphere_changed(time_label: String, weather_label: String)

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _rain_particles: CPUParticles3D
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
	_env.ambient_light_energy = 0.85
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL

	world_env = WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.shadow_enabled = bool(GraphicsManager.get_spec()["shadows_enabled"])
	sun.directional_shadow_max_distance = float(GraphicsManager.get_spec()["shadow_distance"])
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

	apply_atmosphere()


func setup(target_node: Node3D, mats: MaterialLibrary) -> void:
	_target = target_node
	_mats = mats
	apply_atmosphere()


func _process(_delta: float) -> void:
	if _target != null and _rain_particles != null:
		_rain_particles.global_position = _target.global_position + Vector3(0.0, 14.0, 0.0)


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

	match tp:
		GameConfig.TimePreset.DAY:
			sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
			sun.light_color = Color(1.0, 0.97, 0.90)
			sun.light_energy = 1.45 if not is_rain else 0.72
			_sky_mat.sky_top_color = Color(0.28, 0.50, 0.78)
			_sky_mat.sky_horizon_color = Color(0.72, 0.79, 0.85)
			_sky_mat.ground_bottom_color = Color(0.24, 0.28, 0.24)
			_env.ambient_light_energy = 0.85
			_env.fog_light_color = Color(0.74, 0.80, 0.85)
		GameConfig.TimePreset.SUNRISE:
			sun.rotation_degrees = Vector3(-14.0, 68.0, 0.0)
			sun.light_color = Color(1.0, 0.70, 0.44)
			sun.light_energy = 1.15
			_sky_mat.sky_top_color = Color(0.25, 0.34, 0.56)
			_sky_mat.sky_horizon_color = Color(0.95, 0.66, 0.48)
			_sky_mat.ground_bottom_color = Color(0.22, 0.20, 0.22)
			_env.ambient_light_energy = 0.68
			_env.fog_light_color = Color(0.88, 0.70, 0.58)
		GameConfig.TimePreset.SUNSET:
			sun.rotation_degrees = Vector3(-12.0, -108.0, 0.0)
			sun.light_color = Color(1.0, 0.54, 0.30)
			sun.light_energy = 1.05
			_sky_mat.sky_top_color = Color(0.18, 0.22, 0.42)
			_sky_mat.sky_horizon_color = Color(0.92, 0.48, 0.34)
			_sky_mat.ground_bottom_color = Color(0.16, 0.14, 0.18)
			_env.ambient_light_energy = 0.55
			_env.fog_light_color = Color(0.76, 0.52, 0.46)
		GameConfig.TimePreset.NIGHT:
			sun.rotation_degrees = Vector3(-42.0, 125.0, 0.0)
			sun.light_color = Color(0.45, 0.56, 0.82)
			sun.light_energy = 0.32
			_sky_mat.sky_top_color = Color(0.03, 0.05, 0.10)
			_sky_mat.sky_horizon_color = Color(0.09, 0.12, 0.18)
			_sky_mat.ground_bottom_color = Color(0.04, 0.05, 0.06)
			_env.ambient_light_energy = 0.26
			_env.fog_light_color = Color(0.09, 0.12, 0.17)

	# Darjeeling's signature mountain mist & fog density
	match wp:
		GameConfig.WeatherPreset.CLEAR:
			_env.fog_density = 0.0008
			_rain_particles.emitting = false
			AudioManager.set_rain_level(0.0)
		GameConfig.WeatherPreset.MISTY_FOG:
			_env.fog_density = 0.0032
			_rain_particles.emitting = false
			AudioManager.set_rain_level(0.0)
		GameConfig.WeatherPreset.HEAVY_FOG:
			_env.fog_density = 0.0085
			_rain_particles.emitting = false
			AudioManager.set_rain_level(0.0)
		GameConfig.WeatherPreset.RAIN:
			_env.fog_density = 0.0052
			_rain_particles.emitting = true
			AudioManager.set_rain_level(0.85)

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
