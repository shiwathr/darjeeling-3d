extends Node
## Manages Low / Medium / High graphics presets targeting mid-range Android & Windows PC.

signal preset_applied(preset: int)

const PRESET_SPECS := {
	GameConfig.GraphicsPreset.LOW: {
		"label": "Low (Android Battery / 30+ FPS)",
		"render_scale": 0.72,
		"chunk_radius": 2,
		"shadows_enabled": false,
		"shadow_distance": 35.0,
		"vegetation_density": 0.35,
		"camera_far": 550.0,
		"msaa": Viewport.MSAA_DISABLED,
		"fog_enabled": true,
	},
	GameConfig.GraphicsPreset.MEDIUM: {
		"label": "Medium (Balanced Android / PC)",
		"render_scale": 0.90,
		"chunk_radius": 3,
		"shadows_enabled": true,
		"shadow_distance": 75.0,
		"vegetation_density": 0.70,
		"camera_far": 900.0,
		"msaa": Viewport.MSAA_2X,
		"fog_enabled": true,
	},
	GameConfig.GraphicsPreset.HIGH: {
		"label": "High (PC 60 FPS / Flagship)",
		"render_scale": 1.0,
		"chunk_radius": 4,
		"shadows_enabled": true,
		"shadow_distance": 130.0,
		"vegetation_density": 1.0,
		"camera_far": 1400.0,
		"msaa": Viewport.MSAA_4X,
		"fog_enabled": true,
	},
}


func get_spec(preset: int = -1) -> Dictionary:
	var p := preset if preset >= 0 else int(GameConfig.graphics_preset)
	return PRESET_SPECS.get(p, PRESET_SPECS[GameConfig.GraphicsPreset.MEDIUM])


func apply_preset(preset: GameConfig.GraphicsPreset, sun: DirectionalLight3D = null, cam: Camera3D = null) -> void:
	GameConfig.graphics_preset = preset
	var spec := get_spec(int(preset))
	var vp := get_viewport()
	if vp != null and DisplayServer.get_name() != "headless":
		vp.scaling_3d_scale = float(spec["render_scale"])
		if OS.has_feature("web"):
			vp.msaa_3d = Viewport.MSAA_DISABLED
		else:
			vp.msaa_3d = spec["msaa"]
	if sun != null:
		sun.shadow_enabled = bool(spec["shadows_enabled"])
		sun.directional_shadow_max_distance = float(spec["shadow_distance"])
	if cam != null:
		cam.far = float(spec["camera_far"])
	emit_signal("preset_applied", int(preset))
