class_name GraphicsSettingsPanel
extends PanelContainer
## Advanced Graphics Settings Panel for DARJEELING 3D.
## Supports 5 presets (Low, Medium, High, Ultra, Cinematic), 11 granular quality
## controls, hardware auto-detection, adaptive scaling toggle, and local save/reset.

signal closed
signal settings_updated

var _sun: DirectionalLight3D
var _cam: Camera3D
var _env: Environment
var _refreshing: bool = false

var _preset_btns: Array[Button] = []
var _hw_lbl: Label
var _res_slider: HSlider
var _res_val: Label
var _shadow_opt: OptionButton
var _tex_opt: OptionButton
var _aa_opt: OptionButton
var _ao_chk: CheckButton
var _dist_slider: HSlider
var _dist_val: Label
var _veg_slider: HSlider
var _veg_val: Label
var _refl_opt: OptionButton
var _fog_opt: OptionButton
var _post_chk: CheckButton
var _fps_opt: OptionButton
var _adapt_chk: CheckButton


func _init(sun: DirectionalLight3D = null, cam: Camera3D = null, env: Environment = null) -> void:
	_sun = sun
	_cam = cam
	_env = env
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func set_scene_refs(sun: DirectionalLight3D, cam: Camera3D, env: Environment) -> void:
	_sun = sun
	_cam = cam
	_env = env


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.13, 0.96)
	sb.border_color = Color(0.86, 0.72, 0.36, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(16)
	add_theme_stylebox_override("panel", sb)

	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -330; offset_right = 330; offset_top = -255; offset_bottom = 255

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# Header
	var top := HBoxContainer.new()
	root.add_child(top)
	var title := Label.new()
	title.text = "ADVANCED GRAPHICS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42))
	top.add_child(title)

	var auto_btn := Button.new()
	auto_btn.text = "Auto-Detect"
	auto_btn.pressed.connect(func():
		var tier := GraphicsManager.detect_hardware_tier()
		GraphicsManager.select_preset(tier, _sun, _cam, _env)
		_refresh_ui()
		emit_signal("settings_updated")
	)
	top.add_child(auto_btn)

	var rst_btn := Button.new()
	rst_btn.text = "Reset"
	rst_btn.pressed.connect(func():
		GraphicsManager.reset_to_defaults(_sun, _cam, _env)
		_refresh_ui()
		emit_signal("settings_updated")
	)
	top.add_child(rst_btn)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.pressed.connect(func(): close_panel())
	top.add_child(close_btn)

	_hw_lbl = Label.new()
	_hw_lbl.add_theme_font_size_override("font_size", 12)
	_hw_lbl.modulate = Color(0.75, 0.84, 0.90)
	root.add_child(_hw_lbl)

	# 5 Presets Row
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 6)
	root.add_child(p_row)
	var preset_names := ["Low", "Medium", "High", "Ultra", "Cinematic"]
	for i in range(preset_names.size()):
		var b := Button.new()
		b.text = preset_names[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func():
			GraphicsManager.select_preset(idx as GameConfig.GraphicsPreset, _sun, _cam, _env)
			_refresh_ui()
			emit_signal("settings_updated")
		)
		p_row.add_child(b)
		_preset_btns.append(b)

	# Scrollable settings body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	# 1. Render Resolution
	var res_pack := _make_slider_row(body, "Render Resolution", 0.65, 1.50, 0.05)
	_res_slider = res_pack[0]; _res_val = res_pack[1]
	_res_slider.value_changed.connect(func(v: float):
		if _refreshing: return
		_res_val.text = "%d%%" % int(round(v * 100.0))
		GraphicsManager.set_override("render_scale", snappedf(v, 0.05), _sun, _cam, _env)
		emit_signal("settings_updated")
	)

	# 2. Shadow Quality
	_shadow_opt = _make_option_row(body, "Shadow Quality", ["Off", "Low", "Medium", "High", "Ultra"])
	_shadow_opt.item_selected.connect(func(idx: int):
		if not _refreshing:
			GraphicsManager.set_override("shadow_quality", idx, _sun, _cam, _env)
			emit_signal("settings_updated")
	)

	# 3. Texture Quality
	_tex_opt = _make_option_row(body, "Texture Quality", ["Low", "Medium", "High"])
	_tex_opt.item_selected.connect(func(idx: int):
		if not _refreshing:
			GraphicsManager.set_override("texture_quality", idx, _sun, _cam, _env)
			emit_signal("settings_updated")
	)

	# 4. Anti-Aliasing
	_aa_opt = _make_option_row(body, "Anti-Aliasing", ["Off", "FXAA", "MSAA 2x + FXAA", "MSAA 4x + FXAA"])
	_aa_opt.item_selected.connect(func(idx: int):
		if not _refreshing:
			GraphicsManager.set_override("aa_mode", idx, _sun, _cam, _env)
			emit_signal("settings_updated")
	)

	# 5. Ambient Occlusion
	_ao_chk = _make_check_row(body, "Ambient Occlusion (SSAO)")
	_ao_chk.toggled.connect(func(on: bool):
		if not _refreshing:
			GraphicsManager.set_override("ssao", on, _sun, _cam, _env)
			emit_signal("settings_updated")
	)

	# 6. Draw Distance
	var dist_pack := _make_slider_row(body, "Draw Distance", 600.0, 2600.0, 100.0)
	_dist_slider = dist_pack[0]; _dist_val = dist_pack[1]
	_dist_slider.value_changed.connect(func(v: float):
		if _refreshing: return
		_dist_val.text = "%d m" % int(round(v))
		GraphicsManager.set_override("draw_distance", v, _sun, _cam, _env)
		emit_signal("settings_updated")
	)

	# 7. Vegetation Density
	var veg_pack := _make_slider_row(body, "Vegetation Density", 0.30, 1.00, 0.05)
	_veg_slider = veg_pack[0]; _veg_val = veg_pack[1]
	_veg_slider.value_changed.connect(func(v: float):
		if _refreshing: return
		_veg_val.text = "%d%%" % int(round(v * 100.0))
		GraphicsManager.set_override("vegetation_density", snappedf(v, 0.05), _sun, _cam, _env)
		emit_signal("settings_updated")
	)

	# 8. Reflection Quality
	_refl_opt = _make_option_row(body, "Reflection Quality", ["Low", "Sky IBL", "Sky + SSR"])
	_refl_opt.item_selected.connect(func(idx: int):
		if not _refreshing:
			GraphicsManager.set_override("reflection_quality", idx, _sun, _cam, _env)
			emit_signal("settings_updated")
	)

	# 9. Fog Quality
	_fog_opt = _make_option_row(body, "Fog Quality", ["Fast", "Standard", "Atmospheric"])
	_fog_opt.item_selected.connect(func(idx: int):
		if not _refreshing:
			GraphicsManager.set_override("fog_quality", idx, _sun, _cam, _env)
			emit_signal("settings_updated")
	)

	# 10. Post-Processing
	_post_chk = _make_check_row(body, "Post-Processing (HDR Bloom & Color Grading)")
	_post_chk.toggled.connect(func(on: bool):
		if not _refreshing:
			GraphicsManager.set_override("post_processing", on, _sun, _cam, _env)
			emit_signal("settings_updated")
	)

	# 11. Frame-Rate Target
	_fps_opt = _make_option_row(body, "Frame-Rate Target", ["30 FPS", "45 FPS", "60 FPS"])
	_fps_opt.item_selected.connect(func(idx: int):
		if not _refreshing:
			var targets := [30, 45, 60]
			GraphicsManager.set_override("target_fps", targets[idx], _sun, _cam, _env)
			emit_signal("settings_updated")
	)

	# Adaptive Performance Scaling
	_adapt_chk = _make_check_row(body, "Adaptive Performance Scaling (Auto-balance FPS)")
	_adapt_chk.toggled.connect(func(on: bool):
		if not _refreshing:
			SaveManager.data["auto_adaptive_graphics"] = on
			SaveManager.save_settings()
			emit_signal("settings_updated")
	)

	for b in find_children("*", "BaseButton", true, false):
		b.custom_minimum_size.y = 40.0
	UiTheme.let_drag(self)
	_refresh_ui()


func open_panel() -> void:
	UiTheme.fit(self, Vector2(330, 255))
	_refresh_ui()
	visible = true


func close_panel() -> void:
	visible = false
	emit_signal("closed")


func _refresh_ui() -> void:
	if _res_slider == null:
		return
	_refreshing = true
	var spec := GraphicsManager.get_effective_spec()
	var p_idx := int(GameConfig.graphics_preset)
	for i in range(_preset_btns.size()):
		_preset_btns[i].modulate = Color(1.0, 0.88, 0.36) if i == p_idx else Color(0.85, 0.88, 0.92)

	var adapter := RenderingServer.get_video_adapter_name()
	var auto_label: String = String(GraphicsManager.get_spec(int(GraphicsManager.detect_hardware_tier()))["label"])
	_hw_lbl.text = "GPU: %s · Recommended: %s · Active: %s" % [adapter if adapter != "" else "Headless", auto_label, String(spec["label"])]

	var rs := float(spec.get("render_scale", 1.0))
	_res_slider.value = rs
	_res_val.text = "%d%%" % int(round(rs * 100.0))

	_shadow_opt.selected = clampi(int(spec.get("shadow_quality", 2)), 0, 4)
	_tex_opt.selected = clampi(int(spec.get("texture_quality", 1)), 0, 2)
	_aa_opt.selected = clampi(int(spec.get("aa_mode", 2)), 0, 3)
	_ao_chk.button_pressed = bool(spec.get("ssao", true))

	var dd := float(spec.get("camera_far", 1250.0))
	_dist_slider.value = dd
	_dist_val.text = "%d m" % int(round(dd))

	var vd := float(spec.get("vegetation_density", 0.78))
	_veg_slider.value = vd
	_veg_val.text = "%d%%" % int(round(vd * 100.0))

	_refl_opt.selected = clampi(int(spec.get("reflection_quality", 1)), 0, 2)
	_fog_opt.selected = clampi(int(spec.get("fog_quality", 1)), 0, 2)
	_post_chk.button_pressed = bool(spec.get("post_processing", true))

	var fps := int(spec.get("fps", 45))
	_fps_opt.selected = 0 if fps <= 30 else (1 if fps <= 45 else 2)
	_adapt_chk.button_pressed = bool(SaveManager.data.get("auto_adaptive_graphics", true))
	_refreshing = false


func _make_slider_row(parent: Control, label_txt: String, min_v: float, max_v: float, step_v: float) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(210, 0)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = min_v; sl.max_value = max_v; sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sl)
	var val := Label.new()
	val.custom_minimum_size = Vector2(64, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	return [sl, val]


func _make_option_row(parent: Control, label_txt: String, items: Array) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(200, 32)
	for it in items:
		opt.add_item(it)
	row.add_child(opt)
	return opt


func _make_check_row(parent: Control, label_txt: String) -> CheckButton:
	var chk := CheckButton.new()
	chk.text = label_txt
	parent.add_child(chk)
	return chk
