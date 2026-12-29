extends Node
## Manages Low / Medium / High graphics presets targeting mid-range Android & Windows PC.

signal preset_applied(preset: int)

const PRESET_SPECS := {
	GameConfig.GraphicsPreset.LOW: {
		"label": "Low",
		"fps": 30,
		"traffic": 3,
		"crowd": 10,
		"shadow_size": 1024,
		"render_scale": 0.85,
		"chunk_radius": 2,
		"shadows_enabled": false,
		"shadow_distance": 45.0,
		"shadow_splits": 2,
		"vegetation_density": 0.45,
		"camera_far": 700.0,
		"msaa": Viewport.MSAA_DISABLED,
		"fxaa": false,
		"debanding": false,
		"ssao": false,
		"ssr": false,
		"glow": false,
		"radiance_size": Sky.RADIANCE_SIZE_32,
		"fog_enabled": true,
	},
	GameConfig.GraphicsPreset.MEDIUM: {
		"label": "Medium",
		"fps": 45,
		"traffic": 4,
		"crowd": 20,
		"shadow_size": 2048,
		"render_scale": 1.0,
		"chunk_radius": 3,
		"shadows_enabled": true,
		"shadow_distance": 110.0,
		"shadow_splits": 4,
		"vegetation_density": 0.78,
		"camera_far": 1250.0,
		"msaa": Viewport.MSAA_2X,
		"fxaa": true,
		"debanding": true,
		"ssao": true,
		"ssr": false,
		"glow": true,
		"radiance_size": Sky.RADIANCE_SIZE_64,
		"fog_enabled": true,
	},
	GameConfig.GraphicsPreset.HIGH: {
		"label": "High",
		"fps": 60,
		"traffic": 6,
		"crowd": 30,
		"shadow_size": 4096,
		"render_scale": 1.25,
		"chunk_radius": 4,
		"shadows_enabled": true,
		"shadow_distance": 180.0,
		"shadow_splits": 4,
		"vegetation_density": 1.0,
		"camera_far": 1800.0,
		"msaa": Viewport.MSAA_4X,
		"fxaa": true,
		"debanding": true,
		"ssao": true,
		"ssr": true,
		"glow": true,
		"radiance_size": Sky.RADIANCE_SIZE_128,
		"fog_enabled": true,
	},
}


const ANDROID_SCALE := 0.75  # Phone screens have far more dots than the 3D picture needs

var on_android: bool = OS.has_feature("android")
var _stats: Label
var _slowest: float = 0.0
var _last_frame_us: int = 0
var _window_us: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if on_android:
		Engine.max_fps = int(get_spec()["fps"])
	show_stats(bool(SaveManager.data["show_stats"]))


## Below this many frames a second the picture has to get simpler.
func slow_fps() -> float:
	return float(get_spec()["fps"]) * 0.75 if on_android else 22.0


## Numbers for testing on a real phone: frames a second, the longest freeze and memory.
func show_stats(on: bool) -> void:
	set_process(on)
	if on and _stats == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		_stats = Label.new()
		_stats.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_stats.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_stats.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stats.add_theme_font_size_override("font_size", 13)
		_stats.add_theme_constant_override("outline_size", 5)
		_stats.add_theme_color_override("font_outline_color", Color.BLACK)
		layer.add_child(_stats)
	if _stats != null:
		_stats.visible = on


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()  # Godot shortens the time it reports for very long frames
	if _last_frame_us > 0:
		_slowest = maxf(_slowest, (now - _last_frame_us) / 1000.0)
	_last_frame_us = now
	if now - _window_us < 2000000:
		return
	_stats.text = "%d FPS · slowest %d ms · %s %d%% · %d MB · %d draws\n%s" % [
		Engine.get_frames_per_second(), _slowest, get_spec()["label"], get_viewport().scaling_3d_scale * 100.0,
		(Performance.get_monitor(Performance.MEMORY_STATIC) + Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_video_adapter_name()]
	_window_us = now
	_slowest = 0.0


func get_spec(preset: int = -1) -> Dictionary:
	var p := preset if preset >= 0 else int(GameConfig.graphics_preset)
	return PRESET_SPECS.get(p, PRESET_SPECS[GameConfig.GraphicsPreset.MEDIUM])


func apply_preset(preset: GameConfig.GraphicsPreset, sun: DirectionalLight3D = null, cam: Camera3D = null, env: Environment = null) -> void:
	GameConfig.graphics_preset = preset
	var spec := get_spec(int(preset))
	GameConfig.traffic_density = int(spec["traffic"])
	GameConfig.crowd_count = int(spec["crowd"])
	if on_android:
		Engine.max_fps = int(spec["fps"])
	if not OS.has_feature("web"):
		RenderingServer.directional_shadow_atlas_set_size(int(spec["shadow_size"]), true)
	var vp := get_viewport()
	if vp != null and DisplayServer.get_name() != "headless":
		vp.scaling_3d_scale = float(spec["render_scale"]) * (ANDROID_SCALE if on_android else 1.0)
		if OS.has_feature("web"):
			vp.msaa_3d = Viewport.MSAA_DISABLED
		else:
			vp.msaa_3d = spec["msaa"]
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(spec.get("fxaa", false)) else Viewport.SCREEN_SPACE_AA_DISABLED
		vp.use_debanding = bool(spec.get("debanding", false))
	if sun != null:
		sun.shadow_enabled = bool(spec["shadows_enabled"])
		sun.directional_shadow_max_distance = float(spec["shadow_distance"])
		var splits: int = int(spec.get("shadow_splits", 4))
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if splits >= 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits = splits >= 4
	if env != null:
		apply_env_quality(env, env.sky)
	emit_signal("preset_applied", int(preset))
	if cam != null:
		cam.far = float(spec["camera_far"])


func apply_env_quality(env: Environment, sky: Sky = null) -> void:
	if env == null:
		return
	var spec := get_spec()
	var is_web := OS.has_feature("web")
	env.glow_enabled = bool(spec.get("glow", false)) and not is_web
	env.glow_intensity = 0.36
	env.glow_bloom = 0.10
	env.glow_hdr_threshold = 1.08
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = bool(spec.get("ssao", false)) and not is_web
	env.ssao_radius = 1.35
	env.ssao_intensity = 1.25
	env.ssao_power = 1.55
	env.ssao_horizon = 0.08
	env.ssr_enabled = bool(spec.get("ssr", false)) and not is_web
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25
	if sky != null:
		sky.radiance_size = Sky.RADIANCE_SIZE_64 if is_web else int(spec.get("radiance_size", Sky.RADIANCE_SIZE_64))
