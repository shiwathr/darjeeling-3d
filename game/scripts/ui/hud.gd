class_name GameHUD
extends CanvasLayer
## Clean, Responsive HUD for DARJEELING 3D (Phone, Tablet & PC).
## - No map in the lower-right corner (Map is inside the collapsible menu).
## - One collapsible top-right menu (Menu) holding all extra options.
## - Virtual Joystick + Up/Down/Left/Right directional buttons + Camera rotation.
## - Context-aware controls for Human/Dog/Cat, Car/Motorcycle, and full Eagle flight.

signal camera_pressed
signal labels_pressed
signal time_pressed
signal weather_pressed
signal main_menu_pressed
signal avatar_selected(kind: int)
signal enter_vehicle_pressed
signal location_selected(place: Dictionary)
signal roof_lab_pressed
signal choice_made(index: int)

var _full_map: MinimapControl
var _map_overlay: Control
var _places_panel: PanelContainer
var _about_panel: PanelContainer
var _poi_card: PanelContainer
var _gfx_panel: Control
var _menu_drawer: PanelContainer

var _vehicle: VehicleBase
var _avatar: AvatarController
var _camera_rig: CameraRig

var _road_lbl: Label
var _elev_lbl: Label
var _menu_btn: Button
var _cam_menu_btn: Button
var _time_menu_btn: Button
var _weather_menu_btn: Button
var _labels_menu_btn: Button
var _search_edit: LineEdit
var _places_list: VBoxContainer

var _poi_title: Label
var _poi_meta: Label
var _poi_desc: Label
var _poi_bm_btn: Button
var _selected_poi: Dictionary = {}

var _choice_panel: PanelContainer
var _choice_title: Label
var _choice_lbl: Label
var _choice_btns: VBoxContainer

var _toast_lbl: Label
var _toast_timer: float = 0.0

## Navigation Controls (Joystick + D-Pad + Camera Rotate + Context Actions + Car Control)
var _controls_root: Control
var _stick: TouchStick
var _dpad_panel: Control
var _dpad_vec: Vector2 = Vector2.ZERO
var _cam_rot_dir: float = 0.0
var _gas: float = 0.0  # The pedals, used together with the joystick
var _brake: float = 0.0

var _car_wheel: SteeringWheel
var _car_gauge: CarSpeedometer
var _car_util_box: Control
var _drift_on: bool = false
var _drift_btn: Button
var _gear_lbl: Label
var _lights_btn: Button

var _foot_box: Control
var _car_box: Control
var _eagle_box: Control
var _enter_veh_btn: Button
var _door_btn: Button
var _eagle_spd_lbl: Label

var _is_car_mode: bool = false
var _is_eagle_mode: bool = false


func _style_box(bg: Color = Color(0.06, 0.09, 0.14, 0.88)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.84, 0.70, 0.36, 0.50)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(10)
	return sb


func _label(txt: String, px: int, col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	return l


func _vpad_style(bg: Color, radius: int, glow: bool = false, border_col: Color = Color(0.76, 0.80, 0.86, 0.85)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = Color(0.24, 0.84, 0.94, 0.98) if glow else border_col
	sb.set_border_width_all(2 if glow else 1)
	sb.shadow_color = Color(0.20, 0.82, 0.94, 0.78) if glow else Color(0.0, 0.0, 0.0, 0.42)
	sb.shadow_size = 11 if glow else 4
	sb.shadow_offset = Vector2.ZERO if glow else Vector2(0, 2)
	sb.set_content_margin_all(4)
	return sb


func _style_vpad_btn(b: Button, radius: int, font_px: int = 13, start_glow: bool = false) -> Button:
	var normal := _vpad_style(Color(0.95, 0.96, 0.98, 0.95), radius, start_glow)
	var hover := _vpad_style(Color(0.99, 0.99, 1.0, 0.98), radius, start_glow, Color(0.45, 0.85, 0.94, 0.9))
	var pressed := _vpad_style(Color(1.0, 1.0, 1.0, 1.0), radius, true)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(0.22, 0.28, 0.36))
	b.add_theme_color_override("font_hover_color", Color(0.12, 0.18, 0.26))
	b.add_theme_color_override("font_pressed_color", Color(0.08, 0.42, 0.52))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.08, 0.42, 0.52))
	b.add_theme_font_size_override("font_size", font_px)
	return b


func _style_car_btn(b: Button, radius: int, font_px: int = 12) -> Button:
	var normal := _vpad_style(Color(0.06, 0.08, 0.12, 0.56), radius, false, Color(0.92, 0.95, 0.98, 0.80))
	var hover := _vpad_style(Color(0.10, 0.14, 0.20, 0.72), radius, false, Color(0.45, 0.88, 0.96, 0.92))
	var pressed := _vpad_style(Color(0.18, 0.24, 0.30, 0.88), radius, true)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	b.add_theme_color_override("font_hover_color", Color(0.85, 0.96, 1.0))
	b.add_theme_color_override("font_pressed_color", Color(0.24, 0.90, 0.98))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.24, 0.90, 0.98))
	b.add_theme_font_size_override("font_size", font_px)
	return b


func _button(txt: String, min_w: int, min_h: int, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.pressed.connect(on_press)
	return b


func _hold_button(txt: String, min_w: int, min_h: int, on_down: Callable, on_up: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.button_down.connect(on_down)
	b.button_up.connect(on_up)
	return b


func setup(vehicle: VehicleBase, avatar: AvatarController, cam_rig: CameraRig = null) -> void:
	_vehicle = vehicle
	_avatar = avatar
	_camera_rig = cam_rig
	_build_top_bar()
	_build_navigation_controls()
	_build_collapsible_menu()
	_build_poi_card()
	_build_places_panel()
	_build_about_panel()
	_build_full_map()
	_build_choice_panel()
	_build_toast()

	_gfx_panel = load("res://scripts/ui/graphics_settings_panel.gd").new()
	add_child(_gfx_panel)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()


func set_graphics_refs(sun: DirectionalLight3D, cam: Camera3D, env: Environment) -> void:
	if _gfx_panel != null and _gfx_panel.has_method("set_scene_refs"):
		_gfx_panel.call("set_scene_refs", sun, cam, env)


func _on_viewport_resized() -> void:
	GameConfig.apply_ui_scale(false)
	UiTheme.fit(_places_panel, Vector2(330, 230))
	UiTheme.fit(_about_panel, Vector2(300, 180))
	_menu_drawer.offset_bottom = minf(510.0, _menu_drawer.get_viewport_rect().size.y - 10.0)


func _build_top_bar() -> void:
	# Compact top-left location badge (uncluttered main screen)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.78)))
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.offset_left = 12; badge.offset_top = 12; badge.offset_right = 262; badge.offset_bottom = 66
	add_child(badge)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	badge.add_child(v)
	_road_lbl = _label("Hill Cart Road · Darjeeling", 15, Color(0.98, 0.88, 0.56))
	_elev_lbl = _label("2,042 m ASL · 14.5°C", 13, Color(0.78, 0.86, 0.92))
	v.add_child(_road_lbl)
	v.add_child(_elev_lbl)

	# Single collapsible menu button at top-right
	_menu_btn = _button("Menu", 96, 42, func():
		if _menu_drawer != null:
			_menu_drawer.visible = not _menu_drawer.visible
	)
	_menu_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_menu_btn.offset_left = -112; _menu_btn.offset_top = 12; _menu_btn.offset_right = -12; _menu_btn.offset_bottom = 54
	add_child(_menu_btn)

	_door_btn = _button("Enter Building [E]", 150, 38, func(): pass)
	_door_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_door_btn.offset_left = -85; _door_btn.offset_right = 85; _door_btn.offset_top = 12; _door_btn.offset_bottom = 60
	_door_btn.visible = false
	add_child(_door_btn)


func _build_collapsible_menu() -> void:
	_menu_drawer = PanelContainer.new()
	_menu_drawer.add_theme_stylebox_override("panel", _style_box(Color(0.05, 0.08, 0.13, 0.94)))
	_menu_drawer.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_menu_drawer.offset_left = -290; _menu_drawer.offset_right = -12; _menu_drawer.offset_top = 62; _menu_drawer.offset_bottom = 510
	_menu_drawer.visible = false
	add_child(_menu_drawer)

	var scroll := ScrollContainer.new()
	_menu_drawer.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	scroll.add_child(v)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	v.add_child(_label("EXPLORATION CHARACTER", 12, Color(0.95, 0.80, 0.36)))
	var char_grid := GridContainer.new()
	char_grid.columns = 2
	char_grid.add_theme_constant_override("h_separation", 6)
	char_grid.add_theme_constant_override("v_separation", 6)
	v.add_child(char_grid)
	for item in [[1, "Human"], [2, "Dog"], [3, "Cat"], [4, "Eagle"]]:
		var k := int(item[0])
		var cb := _button(String(item[1]), 116, 40, func():
			_menu_drawer.visible = false
			emit_signal("avatar_selected", k)
		)
		char_grid.add_child(cb)

	v.add_child(HSeparator.new())
	v.add_child(_label("NAVIGATION & PLACES", 12, Color(0.95, 0.80, 0.36)))
	v.add_child(_button("Darjeeling Map", 240, 40, func(): _menu_drawer.visible = false; open_map()))
	v.add_child(_button("Places & Search", 240, 40, func(): _menu_drawer.visible = false; _toggle_places(true)))
	v.add_child(_button("Architectural Roof Lab", 240, 40, func(): _menu_drawer.visible = false; emit_signal("roof_lab_pressed")))
	v.add_child(_button("About Darjeeling 3D", 240, 40, func(): _menu_drawer.visible = false; _toggle_about()))

	v.add_child(HSeparator.new())
	v.add_child(_label("VIEW & ATMOSPHERE", 12, Color(0.95, 0.80, 0.36)))
	_cam_menu_btn = _button("Camera: Chase", 240, 40, func(): emit_signal("camera_pressed"))
	_time_menu_btn = _button("Time: Day", 240, 40, func(): emit_signal("time_pressed"))
	_weather_menu_btn = _button("Weather: Misty Fog", 240, 40, func(): emit_signal("weather_pressed"))
	_labels_menu_btn = _button("Place Labels: ON", 240, 40, func(): emit_signal("labels_pressed"))
	v.add_child(_cam_menu_btn)
	v.add_child(_time_menu_btn)
	v.add_child(_weather_menu_btn)
	v.add_child(_labels_menu_btn)
	v.add_child(_button("Graphics Settings", 240, 40, func():
		_menu_drawer.visible = false
		if _gfx_panel != null:
			_gfx_panel.call("open_panel")
	))
	if OS.has_feature("web"):
		v.add_child(_button("⛶ Fullscreen", 240, 40, func():
			_menu_drawer.visible = false
			JavaScriptBridge.eval("window.DarjeelingWeb && window.DarjeelingWeb.toggleFullscreen()")
		))
		v.add_child(_button("⬇ Download App (PWA)", 240, 40, func():
			_menu_drawer.visible = false
			JavaScriptBridge.eval("window.DarjeelingWeb && window.DarjeelingWeb.installPWA()")
		))
	v.add_child(_button("Main Screen", 240, 40, func(): _menu_drawer.visible = false; emit_signal("main_menu_pressed")))
	UiTheme.let_drag(scroll)


func _vpad_bezel(radius: int = 20) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.13, 0.72)
	sb.border_color = Color(0.03, 0.04, 0.06, 0.90)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(8)
	return sb


func _place_diamond_btn(parent: Control, b: Button, cx: float, cy: float, dia: float = 54.0, font_px: int = 12) -> Button:
	_style_vpad_btn(b, 999, font_px)
	b.position = Vector2(cx - dia * 0.5, cy - dia * 0.5)
	b.size = Vector2(dia, dia)
	b.custom_minimum_size = Vector2(dia, dia)
	parent.add_child(b)
	return b


func _build_navigation_controls() -> void:
	_controls_root = Control.new()
	_controls_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_controls_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_controls_root)

	# Bottom-Left: Virtual Joystick + Sculpted 4-Way D-Pad (General Control)
	_stick = TouchStick.new()
	_stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_stick.offset_left = 14; _stick.offset_bottom = -14; _stick.offset_top = -154; _stick.offset_right = 154
	_controls_root.add_child(_stick)

	_dpad_panel = PanelContainer.new()
	_dpad_panel.add_theme_stylebox_override("panel", _vpad_bezel(22))
	_dpad_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_dpad_panel.offset_left = 166; _dpad_panel.offset_bottom = -14; _dpad_panel.offset_top = -168; _dpad_panel.offset_right = 322
	_controls_root.add_child(_dpad_panel)

	var dpad := GridContainer.new()
	dpad.columns = 3
	dpad.add_theme_constant_override("h_separation", 4)
	dpad.add_theme_constant_override("v_separation", 4)
	_dpad_panel.add_child(dpad)

	dpad.add_child(Control.new())
	dpad.add_child(_style_vpad_btn(_hold_button("▲", 44, 44, func(): _dpad_vec.y = 1.0, func(): if _dpad_vec.y > 0.0: _dpad_vec.y = 0.0), 10, 15))
	dpad.add_child(Control.new())
	dpad.add_child(_style_vpad_btn(_hold_button("◀", 44, 44, func(): _dpad_vec.x = -1.0, func(): if _dpad_vec.x < 0.0: _dpad_vec.x = 0.0), 10, 15))
	dpad.add_child(_style_vpad_btn(_hold_button("▼", 44, 44, func(): _dpad_vec.y = -1.0, func(): if _dpad_vec.y < 0.0: _dpad_vec.y = 0.0), 10, 15))
	dpad.add_child(_style_vpad_btn(_hold_button("▶", 44, 44, func(): _dpad_vec.x = 1.0, func(): if _dpad_vec.x > 0.0: _dpad_vec.x = 0.0), 10, 15))

	# Car Control: Bottom-Left Interactive Steering Wheel
	_car_wheel = SteeringWheel.new()
	_car_wheel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_car_wheel.offset_left = 18; _car_wheel.offset_bottom = -14; _car_wheel.offset_top = -186; _car_wheel.offset_right = 190
	_car_wheel.visible = false
	_car_wheel.horn_pressed.connect(func():
		show_toast("Beep! Beep!")
		if AudioManager != null and AudioManager.has_method("play_horn"):
			AudioManager.call("play_horn")
	)
	_controls_root.add_child(_car_wheel)

	# Car Control: Top-Left Utility Cluster (Lights & Indicators)
	_car_util_box = VBoxContainer.new()
	_car_util_box.add_theme_constant_override("separation", 6)
	_car_util_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_car_util_box.offset_left = 14; _car_util_box.offset_top = 74; _car_util_box.offset_right = 200; _car_util_box.offset_bottom = 166
	_car_util_box.visible = false
	_controls_root.add_child(_car_util_box)
	var util_top := HBoxContainer.new()
	util_top.add_theme_constant_override("separation", 6)
	_car_util_box.add_child(util_top)
	_lights_btn = _style_car_btn(_button("Lights", 56, 36, func():
		if _vehicle:
			_vehicle.headlights_on = not _vehicle.headlights_on
			_lights_btn.text = "Lights ON" if _vehicle.headlights_on else "Lights"
	), 18, 10)
	util_top.add_child(_lights_btn)
	util_top.add_child(_style_car_btn(_button("Cam", 48, 36, func(): emit_signal("camera_pressed")), 18, 11))
	var ind_row := HBoxContainer.new()
	ind_row.add_theme_constant_override("separation", 6)
	_car_util_box.add_child(ind_row)
	ind_row.add_child(_style_car_btn(_button("◀ Ind", 48, 34, func():
		if _vehicle:
			_vehicle.indicator_left_on = not _vehicle.indicator_left_on
			_vehicle.indicator_right_on = false
	), 17, 10))
	ind_row.add_child(_style_car_btn(_button("⚠", 38, 34, func():
		if _vehicle:
			var both: bool = not (_vehicle.indicator_left_on and _vehicle.indicator_right_on)
			_vehicle.indicator_left_on = both
			_vehicle.indicator_right_on = both
	), 17, 13))
	ind_row.add_child(_style_car_btn(_button("Ind ▶", 48, 34, func():
		if _vehicle:
			_vehicle.indicator_right_on = not _vehicle.indicator_right_on
			_vehicle.indicator_left_on = false
	), 17, 10))

	# Car Control: Top-Right Tachometer & Digital Speedometer Gauge
	_car_gauge = CarSpeedometer.new()
	_car_gauge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_car_gauge.offset_left = -152; _car_gauge.offset_right = -14; _car_gauge.offset_top = 64; _car_gauge.offset_bottom = 202
	_car_gauge.visible = false
	_controls_root.add_child(_car_gauge)

	# Bottom-Center: General Control BACK & START pills
	var sys_row := HBoxContainer.new()
	sys_row.add_theme_constant_override("separation", 18)
	sys_row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	sys_row.offset_left = -88; sys_row.offset_right = 88; sys_row.offset_top = -48; sys_row.offset_bottom = -14
	_controls_root.add_child(sys_row)
	var back_btn := _style_vpad_btn(_button("BACK", 78, 32, func():
		if _menu_drawer != null and _menu_drawer.visible:
			_menu_drawer.visible = false
		else:
			emit_signal("main_menu_pressed")
	), 8, 12, false)
	var start_btn := _style_vpad_btn(_button("START", 78, 32, func():
		if _menu_drawer != null:
			_menu_drawer.visible = not _menu_drawer.visible
	), 8, 12, true)
	sys_row.add_child(back_btn)
	sys_row.add_child(start_btn)

	# Bottom-Right: Camera Rotation + Diamond Circular Action Buttons (NO Map in lower-right corner!)
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 6)
	cam_row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cam_row.offset_left = -212; cam_row.offset_right = -14; cam_row.offset_top = -236; cam_row.offset_bottom = -196
	_controls_root.add_child(cam_row)
	cam_row.add_child(_style_vpad_btn(_hold_button("◀ Cam", 62, 38, func(): _cam_rot_dir = -1.0, func(): _cam_rot_dir = 0.0), 10, 12))
	cam_row.add_child(_style_vpad_btn(_button("View", 56, 38, func(): emit_signal("camera_pressed")), 10, 12))
	cam_row.add_child(_style_vpad_btn(_hold_button("Cam ▶", 62, 38, func(): _cam_rot_dir = 1.0, func(): _cam_rot_dir = 0.0), 10, 12))

	# On-foot diamond circular cluster (Human / Dog / Cat)
	_foot_box = Panel.new()
	_foot_box.add_theme_stylebox_override("panel", _vpad_bezel(90))
	_foot_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_foot_box.offset_left = -194; _foot_box.offset_right = -14; _foot_box.offset_top = -188; _foot_box.offset_bottom = -8
	_controls_root.add_child(_foot_box)
	_place_diamond_btn(_foot_box, _button("Jump", 54, 54, func(): if _avatar: _avatar.trigger_jump()), 90.0, 32.0, 56.0, 12)
	_enter_veh_btn = _place_diamond_btn(_foot_box, _button("Enter Car", 54, 54, func(): emit_signal("enter_vehicle_pressed")), 32.0, 90.0, 56.0, 10)
	_place_diamond_btn(_foot_box, _button("Sit", 54, 54, func(): if _avatar: _avatar.toggle_sit()), 148.0, 90.0, 56.0, 12)
	_place_diamond_btn(_foot_box, _hold_button("Sprint", 54, 54, func(): if _avatar: _avatar.touch_sprint = true, func(): if _avatar: _avatar.touch_sprint = false), 90.0, 148.0, 56.0, 11)

	# Car Control Cluster (Gas Pedal, Brake/Rev Pedal, Handbrake, DRIFT, Gear Shifter, Exit)
	_car_box = Control.new()
	_car_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_car_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_car_box.offset_left = -268; _car_box.offset_right = -12; _car_box.offset_top = -194; _car_box.offset_bottom = -10
	_car_box.visible = false
	_controls_root.add_child(_car_box)

	var gas_btn := _style_car_btn(_hold_button("▲\n▲\n▲\nGas", 74, 116, func(): _gas = 1.0, func(): _gas = 0.0), 12, 14)
	gas_btn.position = Vector2(180, 66); gas_btn.size = Vector2(74, 116)
	_car_box.add_child(gas_btn)

	var brk_btn := _style_car_btn(_hold_button("▼\n▼\nBrake/Rev", 66, 86, func(): _brake = 1.0, func(): _brake = 0.0), 12, 11)
	brk_btn.position = Vector2(104, 96); brk_btn.size = Vector2(66, 86)
	_car_box.add_child(brk_btn)

	var hb_btn := _style_car_btn(_hold_button("Handbrake", 66, 36, func(): if _vehicle: _vehicle.touch_handbrake = true, func(): if _vehicle: _vehicle.touch_handbrake = false), 14, 10)
	hb_btn.position = Vector2(104, 54); hb_btn.size = Vector2(66, 36)
	_car_box.add_child(hb_btn)

	var exit_car_btn := _style_car_btn(_button("Exit", 46, 46, func(): emit_signal("enter_vehicle_pressed")), 999, 12)
	exit_car_btn.position = Vector2(46, 134); exit_car_btn.size = Vector2(46, 46)
	_car_box.add_child(exit_car_btn)

	_drift_btn = _style_car_btn(_button("DRIFT", 62, 32, func():
		_drift_on = not _drift_on
		_drift_btn.text = "DRIFT ON" if _drift_on else "DRIFT"
		if _vehicle != null:
			_vehicle.surface_grip_multiplier = 0.72 if _drift_on else 1.0
	), 16, 11)
	_drift_btn.position = Vector2(106, 10); _drift_btn.size = Vector2(66, 32)
	_car_box.add_child(_drift_btn)

	var gear_up := _style_car_btn(_button("▲", 34, 24, func():
		if _vehicle != null:
			_vehicle.gear = mini(5, _vehicle.gear + 1)
	), 10, 11)
	gear_up.position = Vector2(200, 0); gear_up.size = Vector2(34, 24)
	_car_box.add_child(gear_up)

	_gear_lbl = _label("1", 13, Color(0.24, 0.92, 0.56))
	_gear_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_lbl.position = Vector2(200, 22); _gear_lbl.size = Vector2(34, 18)
	_car_box.add_child(_gear_lbl)

	var gear_dn := _style_car_btn(_button("▼", 34, 24, func():
		if _vehicle != null:
			_vehicle.gear = maxi(-1, _vehicle.gear - 1)
	), 10, 11)
	gear_dn.position = Vector2(200, 38); gear_dn.size = Vector2(34, 24)
	_car_box.add_child(gear_dn)

	# Complete Eagle Flight Controls (Take off, Land, Ascend, Descend, Flap, Glide, Speed)
	_eagle_box = GridContainer.new()
	_eagle_box.columns = 3
	_eagle_box.add_theme_constant_override("h_separation", 8)
	_eagle_box.add_theme_constant_override("v_separation", 8)
	_eagle_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_eagle_box.offset_left = -224; _eagle_box.offset_right = -14; _eagle_box.offset_top = -186; _eagle_box.offset_bottom = -12
	_eagle_box.visible = false
	_controls_root.add_child(_eagle_box)

	_eagle_box.add_child(_style_vpad_btn(_button("Take Off", 64, 52, func():
		if _avatar:
			_avatar.touch_land = false
			_avatar.is_sitting = false
			_avatar.trigger_jump()
	), 999, 11))
	_eagle_box.add_child(_style_vpad_btn(_hold_button("Ascend", 64, 52, func(): if _avatar: _avatar.touch_ascend = 1.0; _avatar.touch_land = false, func(): if _avatar: _avatar.touch_ascend = 0.0), 999, 11))
	_eagle_box.add_child(_style_vpad_btn(_hold_button("Flap", 64, 52, func(): if _avatar: _avatar.touch_flap = true; _avatar.touch_land = false, func(): if _avatar: _avatar.touch_flap = false), 999, 12))

	_eagle_box.add_child(_style_vpad_btn(_button("Land", 64, 52, func():
		if _avatar:
			_avatar.touch_land = true
			_avatar.is_sitting = true
	), 999, 12))
	_eagle_box.add_child(_style_vpad_btn(_hold_button("Descend", 64, 52, func(): if _avatar: _avatar.touch_ascend = -1.0, func(): if _avatar: _avatar.touch_ascend = 0.0), 999, 11))
	_eagle_box.add_child(_style_vpad_btn(_hold_button("Glide", 64, 52, func(): if _avatar: _avatar.touch_glide = true, func(): if _avatar: _avatar.touch_glide = false), 999, 12))

	_eagle_box.add_child(_style_vpad_btn(_button("Speed -", 64, 44, func():
		if _avatar:
			_avatar.eagle_speed_scale = maxf(0.5, _avatar.eagle_speed_scale - 0.25)
			_refresh_eagle_speed()
	), 14, 11))
	_eagle_spd_lbl = _label("1.0x", 14, Color(0.98, 0.88, 0.56))
	_eagle_spd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_eagle_spd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_eagle_box.add_child(_eagle_spd_lbl)
	_eagle_box.add_child(_style_vpad_btn(_button("Speed +", 64, 44, func():
		if _avatar:
			_avatar.eagle_speed_scale = minf(2.0, _avatar.eagle_speed_scale + 0.25)
			_refresh_eagle_speed()
	), 14, 11))


func _refresh_eagle_speed() -> void:
	if _eagle_spd_lbl != null and _avatar != null:
		_eagle_spd_lbl.text = "%.2fx" % _avatar.eagle_speed_scale


func set_active_mode(is_car: bool, is_eagle: bool, veh_label: String = "Car") -> void:
	_is_car_mode = is_car
	_let_go()
	_is_eagle_mode = is_eagle
	if _stick != null: _stick.visible = not is_car
	if _dpad_panel != null: _dpad_panel.visible = not is_car
	if _car_wheel != null: _car_wheel.visible = is_car
	if _car_util_box != null: _car_util_box.visible = is_car
	if _car_gauge != null: _car_gauge.visible = is_car
	if _foot_box != null: _foot_box.visible = not is_car and not is_eagle
	if _car_box != null: _car_box.visible = is_car
	if _eagle_box != null: _eagle_box.visible = is_eagle
	if _enter_veh_btn != null: _enter_veh_btn.text = veh_label


func set_nearby_vehicle_prompt(prompt: String) -> void:
	if _enter_veh_btn != null:
		_enter_veh_btn.text = prompt if not prompt.is_empty() else "Enter Car"


## The controls step aside while a window is open, so nothing behind it can be pressed.
func _show_controls(on: bool) -> void:
	if _controls_root.visible == on:
		return
	_controls_root.visible = on
	_let_go()


func _let_go() -> void:
	_gas = 0.0
	_brake = 0.0
	_cam_rot_dir = 0.0
	_dpad_vec = Vector2.ZERO
	if _car_wheel != null:
		_car_wheel.release()
	if _vehicle != null:
		_vehicle.touch_throttle = 0.0
		_vehicle.touch_brake = 0.0
		_vehicle.touch_steer = 0.0
		_vehicle.touch_handbrake = false
	if _avatar != null:
		_avatar.touch_stick = Vector2.ZERO
		_avatar.touch_sprint = false
		_avatar.touch_ascend = 0.0
		_avatar.touch_flap = false
		_avatar.touch_glide = false


func _process(delta: float) -> void:
	if _controls_root != null:
		_show_controls(not [_menu_drawer, _places_panel, _about_panel, _map_overlay, _choice_panel, _gfx_panel].any(func(w): return w != null and w.visible))
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_lbl != null:
			_toast_lbl.visible = false

	var stick_val := _stick.value if _stick != null else Vector2.ZERO
	var combined := Vector2(clampf(stick_val.x + _dpad_vec.x, -1.0, 1.0), clampf(stick_val.y + _dpad_vec.y, -1.0, 1.0))

	if _is_car_mode and _vehicle != null:
		var wheel_val := _car_wheel.value if _car_wheel != null else 0.0
		_vehicle.touch_steer = -clampf(combined.x + wheel_val, -1.0, 1.0)
		_vehicle.touch_throttle = maxf(_gas, combined.y)
		_vehicle.touch_brake = maxf(_brake, -combined.y)
		if _car_gauge != null:
			_car_gauge.set_telemetry(_vehicle.speed_kmh, _vehicle.gear_label, _vehicle.rpm_norm)
		if _gear_lbl != null:
			_gear_lbl.text = _vehicle.gear_label
	elif _avatar != null:
		_avatar.touch_stick = combined

	if _cam_rot_dir != 0.0 and _camera_rig != null:
		_camera_rig._user_yaw_offset += _cam_rot_dir * 1.9 * delta


func _build_poi_card() -> void:
	_poi_card = PanelContainer.new()
	_poi_card.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.92)))
	_poi_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_poi_card.offset_left = 12; _poi_card.offset_right = 350; _poi_card.offset_top = 74; _poi_card.offset_bottom = 230
	_poi_card.visible = false
	add_child(_poi_card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_poi_card.add_child(v)
	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	_poi_title = _label("Landmark", 16, Color(0.98, 0.86, 0.46))
	_poi_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_poi_title)
	_poi_bm_btn = _button("☆ Save", 72, 40, func():
		if not _selected_poi.is_empty():
			var pid := String(_selected_poi.get("id", _selected_poi.get("name", "")))
			var saved := SaveManager.toggle_bookmark(pid, _selected_poi)
			_poi_bm_btn.text = "★ Saved" if saved else "☆ Save"
	)
	hdr.add_child(_poi_bm_btn)
	hdr.add_child(_button("✕", 40, 40, func(): _poi_card.visible = false))
	_poi_meta = _label("", 12, Color(0.68, 0.84, 0.94))
	v.add_child(_poi_meta)
	_poi_desc = _label("", 12, Color(0.86, 0.90, 0.94))
	_poi_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(_poi_desc)


func _build_places_panel() -> void:
	_places_panel = PanelContainer.new()
	_places_panel.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.96)))
	_places_panel.set_anchors_preset(Control.PRESET_CENTER)
	_places_panel.offset_left = -330; _places_panel.offset_right = 330; _places_panel.offset_top = -230; _places_panel.offset_bottom = 230
	_places_panel.visible = false
	add_child(_places_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_places_panel.add_child(v)
	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	var title := _label("DARJEELING PLACES & LANDMARKS", 17, Color(0.98, 0.84, 0.42))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	hdr.add_child(_button("Close", 68, 40, func(): _places_panel.visible = false))

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search Chowrasta, Mall Road, Batasia Loop, Peace Pagoda..."
	_search_edit.text_changed.connect(func(_t: String): _refresh_places_list())
	v.add_child(_search_edit)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 100)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	_places_list = VBoxContainer.new()
	_places_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_places_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_places_list)


func _refresh_places_list() -> void:
	if _places_list == null:
		return
	for c in _places_list.get_children():
		c.queue_free()
	var q := _search_edit.text if _search_edit != null else ""
	for p in RegionsCatalog.search_locations(q, "darjeeling"):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(_label("%s (%dm)" % [String(p.get("name", "")), int(p.get("elevation_m", 2042))], 14, Color(0.98, 0.88, 0.56)))
		var sub := _label(String(p.get("description", "")), 12, Color(0.78, 0.84, 0.90))
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD
		info.add_child(sub)
		row.add_child(info)
		row.add_child(_button("Visit", 62, 40, func():
			_places_panel.visible = false
			show_poi_info(p)
			emit_signal("location_selected", p)
		))
		_places_list.add_child(row)
	UiTheme.let_drag(_places_list)


func _build_about_panel() -> void:
	_about_panel = PanelContainer.new()
	_about_panel.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.96)))
	_about_panel.set_anchors_preset(Control.PRESET_CENTER)
	_about_panel.offset_left = -300; _about_panel.offset_right = 300; _about_panel.offset_top = -180; _about_panel.offset_bottom = 180
	_about_panel.visible = false
	add_child(_about_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_about_panel.add_child(v)
	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	var title := _label("ABOUT DARJEELING 3D", 17, Color(0.98, 0.84, 0.42))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	hdr.add_child(_button("Close", 68, 40, func(): _about_panel.visible = false))
	var body := _label(
		"Explore Darjeeling Town, West Bengal, India in 3D.\n\n" +
		"• Switch between Human, Dog, Cat, and Eagle\n" +
		"• Approach & enter cars or ride motorcycles\n" +
		"• Use the virtual joystick or directional arrows + camera controls\n" +
		"• Map © OpenStreetMap contributors (ODbL 1.0) · AWS DEM Terrain",
		13, Color(0.84, 0.90, 0.94)
	)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(body)


func _build_full_map() -> void:
	_map_overlay = Control.new()
	_map_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_overlay.visible = false
	add_child(_map_overlay)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.06, 0.09, 0.95)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_overlay.add_child(bg)
	_full_map = MinimapControl.new()
	_full_map.full = true
	_full_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_full_map.offset_left = 14; _full_map.offset_right = -14; _full_map.offset_top = 64; _full_map.offset_bottom = -14
	_map_overlay.add_child(_full_map)
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 14; bar.offset_right = -14; bar.offset_top = 14; bar.offset_bottom = 58
	bar.add_theme_constant_override("separation", 8)
	_map_overlay.add_child(bar)
	var title := _label("DARJEELING MAP", 16, Color(0.98, 0.84, 0.42))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	bar.add_child(_button("Zoom +", 72, 40, func(): _full_map.zoom_in()))
	bar.add_child(_button("Zoom -", 72, 40, func(): _full_map.zoom_out()))
	bar.add_child(_button("Center", 72, 40, func(): _full_map.show_player()))
	bar.add_child(_button("Close", 72, 40, func(): _map_overlay.visible = false))


func _build_choice_panel() -> void:
	_choice_panel = PanelContainer.new()
	_choice_panel.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.96)))
	_choice_panel.visible = false
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	middle.add_child(_choice_panel)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(380, 0)
	v.add_theme_constant_override("separation", 8)
	_choice_panel.add_child(v)
	_choice_title = _label("", 17, Color(0.98, 0.84, 0.42))
	_choice_lbl = _label("", 15, Color(0.88, 0.92, 0.95))
	for l: Label in [_choice_title, _choice_lbl]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size.x = 380
		v.add_child(l)
	_choice_btns = VBoxContainer.new()
	_choice_btns.add_theme_constant_override("separation", 8)
	v.add_child(_choice_btns)


## Asks the player something. The answer comes back in choice_made as the number of the button.
func show_choice(choice: Dictionary) -> void:
	_choice_title.text = String(choice.get("title", ""))
	_choice_lbl.text = "\n".join(choice["ask"])
	for c in _choice_btns.get_children():
		_choice_btns.remove_child(c)
		c.queue_free()
	for i in range(choice["options"].size()):
		_choice_btns.add_child(_button(String(choice["options"][i]["label"]), 360, 46, func():
			hide_choice()
			choice_made.emit(i)
		))
	_toast_lbl.visible = false
	_choice_panel.visible = true


func hide_choice() -> void:
	_choice_panel.visible = false


func _build_toast() -> void:
	_toast_lbl = _label("", 15, Color(0.98, 0.90, 0.56))
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -240; _toast_lbl.offset_right = 240; _toast_lbl.offset_top = 66; _toast_lbl.offset_bottom = 96
	_toast_lbl.visible = false
	add_child(_toast_lbl)


func show_toast(msg: String) -> void:
	if _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_lbl.visible = true
	_toast_timer = 3.0


func show_poi_info(poi: Dictionary) -> void:
	_selected_poi = poi
	if _poi_card == null:
		return
	_poi_title.text = String(poi.get("name", "Location"))
	_poi_meta.text = "%s · %dm ASL · %s" % [String(poi.get("category", "")), int(poi.get("elevation_m", 2042)), String(poi.get("coords", ""))]
	_poi_desc.text = "%s\n%s" % [String(poi.get("architecture", "")), String(poi.get("description", ""))]
	var pid := String(poi.get("id", poi.get("name", "")))
	_poi_bm_btn.text = "★ Saved" if SaveManager.is_bookmarked(pid) else "☆ Save"
	_poi_card.visible = true


func open_map() -> void:
	if _places_panel != null: _places_panel.visible = false
	if _about_panel != null: _about_panel.visible = false
	if _map_overlay != null and _full_map != null:
		if _avatar != null or _vehicle != null:
			var active: Node3D = _vehicle if _is_car_mode else _avatar
			if active != null:
				_full_map.update_state(active.global_position, active.rotation.y)
		_full_map.set_bookmarks(SaveManager.get_bookmarks())
		_full_map.zoom_m = 650.0
		_full_map.show_player()
		_map_overlay.visible = true


func update_map_pos(pos: Vector3, yaw: float) -> void:
	if _full_map != null and _map_overlay != null and _map_overlay.visible:
		_full_map.update_state(pos, yaw)


func _toggle_places(force_open: bool) -> void:
	if _about_panel != null: _about_panel.visible = false
	if _map_overlay != null: _map_overlay.visible = false
	if _places_panel != null:
		_places_panel.visible = true if force_open else not _places_panel.visible
		if _places_panel.visible:
			_refresh_places_list()


func _toggle_about() -> void:
	if _places_panel != null: _places_panel.visible = false
	if _map_overlay != null: _map_overlay.visible = false
	if _about_panel != null:
		_about_panel.visible = not _about_panel.visible


func set_camera_label(lbl: String) -> void:
	if _cam_menu_btn != null:
		_cam_menu_btn.text = "Camera: " + lbl


func set_atmosphere_labels(time_lbl: String, weather_lbl: String) -> void:
	if _time_menu_btn != null: _time_menu_btn.text = "Time: " + time_lbl
	if _weather_menu_btn != null: _weather_menu_btn.text = "Weather: " + weather_lbl


func set_labels_active(on: bool) -> void:
	if _labels_menu_btn != null:
		_labels_menu_btn.text = "Place Labels: " + ("ON" if on else "OFF")


func set_location_info(road_name: String, elev_m: float, temp_c: float) -> void:
	if _road_lbl != null:
		_road_lbl.text = road_name
	if _elev_lbl != null:
		_elev_lbl.text = "%d m ASL · %.1f°C" % [int(round(elev_m)), temp_c]


func set_door_prompt(label: String, action: Callable = Callable()) -> void:
	if _door_btn == null:
		return
	_door_btn.visible = not label.is_empty()
	if not label.is_empty():
		_door_btn.text = GameConfig.without_keys(label)
		for c in _door_btn.pressed.get_connections():
			_door_btn.pressed.disconnect(c["callable"])
		if action.is_valid():
			_door_btn.pressed.connect(action)
