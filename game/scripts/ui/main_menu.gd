extends Control
## Main Menu for DARJEELING 3D with Garage, Settings, Graphics Presets, and Mode Launchers.

var _garage_panel: PanelContainer
var _settings_panel: PanelContainer
var _paint_lbl: Label
var _stats_lbl: Label
var _gfx_btn: Button
var _touch_chk: CheckButton


func _ready() -> void:
	_build_menu()


func _style_panel(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.84, 0.70, 0.36, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	return sb


func _build_menu() -> void:
	# Atmospheric Himalayan twilight backdrop gradient
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.13, 0.18)
	add_child(bg)

	var ridge := ColorRect.new()
	ridge.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	ridge.offset_top = -220
	ridge.color = Color(0.11, 0.18, 0.16, 0.92)
	add_child(ridge)

	var mist := ColorRect.new()
	mist.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	mist.offset_left = -800; mist.offset_right = 800; mist.offset_top = -260; mist.offset_bottom = -160
	mist.color = Color(0.70, 0.78, 0.84, 0.12)
	add_child(mist)

	# Left Hero Card
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.09, 0.13, 0.90)))
	card.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	card.offset_left = 54; card.offset_right = 410; card.offset_top = 48; card.offset_bottom = -48
	add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	var title := Label.new()
	title.text = "DARJEELING 3D"
	title.add_theme_font_size_override("font_size", 34)
	title.modulate = Color(0.98, 0.84, 0.42)
	v.add_child(title)

	var sub := Label.new()
	sub.text = "Open-World Himalayan Driving Simulator  ·  V1.0 Alpha"
	sub.add_theme_font_size_override("font_size", 13)
	sub.modulate = Color(0.80, 0.86, 0.90)
	v.add_child(sub)

	var sep := HSeparator.new()
	v.add_child(sep)

	var btn_cont := Button.new(); btn_cont.text = "Continue Drive"
	btn_cont.disabled = not SaveManager.has_saved_drive()
	btn_cont.pressed.connect(func(): _launch(GameConfig.GameMode.FREE_DRIVE, true))

	var btn_new := Button.new(); btn_new.text = "New Drive (Railway Station)"
	btn_new.pressed.connect(func(): _launch(GameConfig.GameMode.FREE_DRIVE, false))

	var btn_free := Button.new(); btn_free.text = "Free Drive"
	btn_free.pressed.connect(func(): _launch(GameConfig.GameMode.FREE_DRIVE, false))

	var btn_taxi := Button.new(); btn_taxi.text = "Taxi Mode (A* Pickup & Drop)"
	btn_taxi.pressed.connect(func(): _launch(GameConfig.GameMode.TAXI, false))

	var btn_chal := Button.new(); btn_chal.text = "Driving Challenges (Hill Climb)"
	btn_chal.pressed.connect(func(): _launch(GameConfig.GameMode.CHALLENGE, false))

	var btn_park := Button.new(); btn_park.text = "Parking Drill"
	btn_park.pressed.connect(func(): _launch(GameConfig.GameMode.PARKING, false))

	var btn_gar := Button.new(); btn_gar.text = "Garage"
	btn_gar.pressed.connect(func():
		_garage_panel.visible = not _garage_panel.visible
		_settings_panel.visible = false
	)

	var btn_set := Button.new(); btn_set.text = "Settings"
	btn_set.pressed.connect(func():
		_settings_panel.visible = not _settings_panel.visible
		_garage_panel.visible = false
	)

	var btn_exit := Button.new(); btn_exit.text = "Exit"
	btn_exit.pressed.connect(func(): get_tree().quit())

	for b in [btn_cont, btn_new, btn_free, btn_taxi, btn_chal, btn_park, btn_gar, btn_set, btn_exit]:
		b.custom_minimum_size = Vector2(0, 38)
		v.add_child(b)

	if not btn_cont.disabled:
		btn_cont.grab_focus()
	else:
		btn_new.grab_focus()

	# Right Info Card (real loaded GIS stats!)
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.09, 0.13, 0.78)))
	info.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	info.offset_left = -430; info.offset_right = -54; info.offset_top = 48; info.offset_bottom = 336
	add_child(info)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	info.add_child(iv)
	var ih := Label.new(); ih.text = "DARJEELING GEOGRAPHIC DATABASE"
	ih.add_theme_font_size_override("font_size", 14)
	ih.modulate = Color(0.95, 0.80, 0.36)
	iv.add_child(ih)

	var chunk_n: int = int(WorldDatabase.manifest.get("chunk_grid", {}).get("count", 0))
	var lm_n: int = WorldDatabase.landmarks.size()
	var road_n: int = WorldDatabase.minimap_roads.size()
	var b_status: String = String(WorldDatabase.manifest.get("boundary_status", "provisional")).to_upper()
	_stats_lbl = Label.new()
	_stats_lbl.text = "CRS: WGS84 → EPSG:32645 (UTM 45N)\nBoundary Status: %s\nChunks: %d (250 m × 250 m)\nRoad Polylines: %d  |  Landmarks: %d\nSaved Trips: %d  |  Earnings: ₹%d\n\n© OpenStreetMap contributors (ODbL 1.0)\nElevation: AWS Open Data Terrain Tiles" % [
		b_status,
		chunk_n,
		road_n,
		lm_n,
		int(SaveManager.data.get("trips_completed", 0)),
		int(SaveManager.data.get("total_fare_inr", 0)),
	]
	_stats_lbl.add_theme_font_size_override("font_size", 13)
	iv.add_child(_stats_lbl)

	var auth_sep := HSeparator.new()
	iv.add_child(auth_sep)
	var auth_lbl := Label.new()
	auth_lbl.add_theme_font_size_override("font_size", 12)
	auth_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	var auth_btn := Button.new()
	auth_btn.custom_minimum_size = Vector2(0, 34)
	var refresh_auth := func():
		if OnlineManager.is_signed_in:
			var role_tag := " [OWNER]" if OnlineManager.is_owner else " [PLAYER]"
			auth_lbl.text = "Signed in: %s%s\n%s" % [OnlineManager.display_name, role_tag, OnlineManager.email]
			auth_lbl.modulate = Color(1.0, 0.88, 0.36) if OnlineManager.is_owner else Color(0.58, 0.96, 0.72)
			auth_btn.text = "Sign Out"
		else:
			auth_lbl.text = "Sign in with Google to join players & Chest Hunt\n(Owner: shiwathr@gmail.com)"
			auth_lbl.modulate = Color(0.84, 0.90, 0.94)
			auth_btn.text = "Sign in with Google"
	refresh_auth.call()
	auth_btn.pressed.connect(func():
		if OnlineManager.is_signed_in:
			OnlineManager.sign_out()
		else:
			OnlineManager.sign_in_google()
	)
	var on_auth_changed := func(_s: bool, _n: String, _o: bool): refresh_auth.call()
	OnlineManager.auth_changed.connect(on_auth_changed)
	tree_exiting.connect(func(): OnlineManager.auth_changed.disconnect(on_auth_changed))
	iv.add_child(auth_lbl)
	iv.add_child(auth_btn)

	# --- GARAGE PANEL ---
	_garage_panel = PanelContainer.new()
	_garage_panel.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.10, 0.14, 0.92)))
	_garage_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_garage_panel.offset_left = -430; _garage_panel.offset_right = -54; _garage_panel.offset_top = -350; _garage_panel.offset_bottom = -48
	_garage_panel.visible = false
	add_child(_garage_panel)

	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 10)
	_garage_panel.add_child(gv)
	var gt := Label.new(); gt.text = "GARAGE"; gt.add_theme_font_size_override("font_size", 18); gt.modulate = Color(0.98, 0.84, 0.42)
	gv.add_child(gt)
	var vdesc := Label.new()
	vdesc.text = "Active Vehicle:\nHimalayan City Taxi (Tall-Boy Hatchback)\nOriginal design · FWD · 5-speed + R · Hill-tuned"
	vdesc.autowrap_mode = TextServer.AUTOWRAP_WORD
	gv.add_child(vdesc)
	_paint_lbl = Label.new()
	_paint_lbl.text = "Paint: %s" % String(GameConfig.get_paint_info()["name"])
	gv.add_child(_paint_lbl)
	var pbtn := Button.new(); pbtn.text = "Cycle Taxi Livery"
	pbtn.pressed.connect(func():
		GameConfig.selected_paint_index = (GameConfig.selected_paint_index + 1) % GameConfig.TAXI_PAINTS.size()
		_paint_lbl.text = "Paint: %s" % String(GameConfig.get_paint_info()["name"])
	)
	gv.add_child(pbtn)
	var future := Label.new()
	future.text = "Planned Expansion: Hill Utility SUV, Mountain Jeep, Local Cab"
	future.modulate = Color(0.70, 0.76, 0.80)
	future.autowrap_mode = TextServer.AUTOWRAP_WORD
	future.add_theme_font_size_override("font_size", 12)
	gv.add_child(future)

	# --- SETTINGS PANEL ---
	_settings_panel = PanelContainer.new()
	_settings_panel.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.10, 0.14, 0.92)))
	_settings_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_settings_panel.offset_left = -430; _settings_panel.offset_right = -54; _settings_panel.offset_top = -390; _settings_panel.offset_bottom = -48
	_settings_panel.visible = false
	add_child(_settings_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	_settings_panel.add_child(sv)
	var st := Label.new(); st.text = "SETTINGS"; st.add_theme_font_size_override("font_size", 18); st.modulate = Color(0.98, 0.84, 0.42)
	sv.add_child(st)
	_gfx_btn = Button.new()
	_gfx_btn.text = "Graphics: %s" % String(GraphicsManager.get_spec()["label"])
	_gfx_btn.pressed.connect(func():
		GameConfig.graphics_preset = ((int(GameConfig.graphics_preset) + 1) % 3) as GameConfig.GraphicsPreset
		_gfx_btn.text = "Graphics: %s" % String(GraphicsManager.get_spec()["label"])
	)
	sv.add_child(_gfx_btn)
	_touch_chk = CheckButton.new()
	_touch_chk.text = "Show Android Touch Controls"
	_touch_chk.button_pressed = GameConfig.show_touch_controls
	_touch_chk.toggled.connect(func(v_on: bool): GameConfig.show_touch_controls = v_on)
	sv.add_child(_touch_chk)
	var traffic_chk := CheckButton.new()
	traffic_chk.text = "Enable Road-Graph Traffic"
	traffic_chk.button_pressed = GameConfig.traffic_enabled
	traffic_chk.toggled.connect(func(v_on: bool): GameConfig.traffic_enabled = v_on)
	sv.add_child(traffic_chk)
	var vib_chk := CheckButton.new()
	vib_chk.text = "Controller Vibration (Rumble)"
	vib_chk.button_pressed = GameConfig.gamepad_vibration
	vib_chk.toggled.connect(func(v_on: bool): GameConfig.gamepad_vibration = v_on)
	sv.add_child(vib_chk)

	var pad_status := Label.new()
	pad_status.add_theme_font_size_override("font_size", 12)
	pad_status.modulate = Color(0.76, 0.90, 0.78) if GameConfig.gamepad_connected else Color(0.74, 0.78, 0.82)
	pad_status.text = "Controller: %s" % (GameConfig.gamepad_name if GameConfig.gamepad_connected else "None detected (plug in or pair Bluetooth)")
	GameConfig.controller_changed.connect(func(conn: bool, nm: String):
		pad_status.modulate = Color(0.76, 0.90, 0.78) if conn else Color(0.74, 0.78, 0.82)
		pad_status.text = "Controller: %s" % (nm if conn else "Disconnected")
	)
	sv.add_child(pad_status)

	var pad_help := Label.new()
	pad_help.add_theme_font_size_override("font_size", 11)
	pad_help.modulate = Color(0.80, 0.85, 0.88)
	pad_help.text = "RT/LT: Gas & Brake · L-Stick: Steer · R-Stick: Zoom\nB: Handbrake · Y: Cam · X: Reset · LB/RB: Signals\nD-Pad: Lights / Fog / Time / Horn · Back: Taxi · Start: Pause"
	sv.add_child(pad_help)


func _launch(mode: GameConfig.GameMode, resume: bool) -> void:
	GameConfig.current_mode = mode
	GameConfig.resume_from_save = resume
	get_tree().change_scene_to_file("res://scenes/world/world.tscn")
