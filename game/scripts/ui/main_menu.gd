extends Control
## Main menu: taxi trips first, then garage, leaderboard, free exploring and settings.

const MARGIN := 24

var _panels: Dictionary = {}
var _info_card: PanelContainer
var _stats_lbl: Label
var _garage_list: VBoxContainer
var _board_lbl: Label
var _gfx_btn: Button
var _touch_chk: CheckButton


func _ready() -> void:
	GameConfig.apply_ui_scale(true)
	_build_menu()


## Sunrise sky with the Kanchenjunga range over dark tea hills
func _draw() -> void:
	var top := Color(0.10, 0.17, 0.30)
	var low := Color(0.93, 0.62, 0.42)
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		PackedColorArray([top, top, low, low])
	)
	# Heights as a share of the screen, measured up from the bottom
	_draw_ridge([0.46, 0.55, 0.51, 0.64, 0.60, 0.74, 0.66, 0.69, 0.58, 0.61, 0.50, 0.53, 0.44], Color(0.90, 0.86, 0.90))
	_draw_ridge([0.38, 0.42, 0.36, 0.45, 0.40, 0.47, 0.41, 0.46, 0.39, 0.43, 0.37, 0.41, 0.36], Color(0.36, 0.42, 0.56))
	_draw_ridge([0.30, 0.25, 0.29, 0.22, 0.27, 0.20, 0.24, 0.21, 0.28, 0.24, 0.31, 0.27, 0.33], Color(0.13, 0.24, 0.24))


func _draw_ridge(heights: Array, color: Color) -> void:
	var pts := PackedVector2Array([Vector2(0, size.y)])
	for i in range(heights.size()):
		pts.append(Vector2(size.x * i / (heights.size() - 1), size.y * (1.0 - float(heights[i]))))
	pts.append(size)
	draw_colored_polygon(pts, color)


func _style_panel(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.84, 0.70, 0.36, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	return sb


func _build_menu() -> void:
	# Left card
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.09, 0.13, 0.90)))
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.offset_left = MARGIN; card.offset_right = MARGIN + 380; card.offset_top = MARGIN
	add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	card.add_child(v)
	v.add_child(_label("DARJEELING 3D", 34, Color(0.98, 0.84, 0.42)))
	v.add_child(_label("Drive the hill roads of the real Darjeeling", 14, Color(0.80, 0.86, 0.90)))

	var next := TaxiTrips.next_index()
	var play := _button("▶  Trip %d: %s" % [next + 1, String(TaxiTrips.get_trip(next)["title"])], 60, func(): _launch_trip(next))
	play.add_theme_font_size_override("font_size", 20)
	v.add_child(play)
	var story_next := StoryMissions.next_index()
	var story_btn := _button("▶  Story: %s" % String(StoryMissions.get_mission(story_next)["title"]), 50, func(): _launch_story(story_next))
	story_btn.add_theme_font_size_override("font_size", 18)
	v.add_child(story_btn)
	var lists := HBoxContainer.new()
	v.add_child(lists)
	for spec in [["All Trips", "trips"], ["All Missions", "story"]]:
		var lb := _button(String(spec[0]), 42, func(): _show_panel(String(spec[1])))
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lists.add_child(lb)
	var menu_mid := HBoxContainer.new()
	v.add_child(menu_mid)
	var b_gar := _button("Garage", 42, func(): _show_panel("garage"))
	b_gar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b_bgm := _button("♪ Nepali BGM", 42, func(): _show_panel("bgm"))
	b_bgm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_mid.add_child(b_gar)
	menu_mid.add_child(b_bgm)
	v.add_child(_button("Leaderboard", 42, func():
		_show_panel("board")
		OnlineManager.load_taxi_board()
	))
	var row := HBoxContainer.new()
	v.add_child(row)
	for spec in [["Explore", GameConfig.GameMode.FREE_DRIVE], ["Hill Climb", GameConfig.GameMode.CHALLENGE], ["Parking", GameConfig.GameMode.PARKING]]:
		var mode: GameConfig.GameMode = spec[1]
		var mb := _button(String(spec[0]), 42, func(): _launch(mode, false))
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(mb)
	var row2 := HBoxContainer.new()
	v.add_child(row2)
	var btn_cont := _button("Continue Exploring", 42, func(): _launch(GameConfig.GameMode.FREE_DRIVE, true))
	btn_cont.visible = SaveManager.has_saved_drive()
	row2.add_child(btn_cont)
	row2.add_child(_button("Settings", 42, func(): _show_panel("settings")))
	if not OS.has_feature("web"):
		row2.add_child(_button("Exit", 42, func(): get_tree().quit()))
	for b in row2.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play.grab_focus()

	# Right card: progress, sign-in and map credits
	_info_card = PanelContainer.new()
	_info_card.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.09, 0.13, 0.78)))
	_info_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_info_card.offset_left = -MARGIN - 376; _info_card.offset_right = -MARGIN; _info_card.offset_top = MARGIN
	add_child(_info_card)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	_info_card.add_child(iv)
	iv.add_child(_label("YOUR TAXI", 14, Color(0.95, 0.80, 0.36)))
	_stats_lbl = _label("", 17)
	iv.add_child(_stats_lbl)
	_refresh_stats()

	iv.add_child(HSeparator.new())
	var auth_lbl := _label("", 13)
	auth_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	var auth_btn := _button("", 38, func():
		if OnlineManager.is_signed_in:
			OnlineManager.sign_out()
		else:
			OnlineManager.sign_in_google()
	)
	var refresh_auth := func():
		if OnlineManager.is_signed_in:
			auth_lbl.text = "Signed in: %s%s" % [OnlineManager.display_name, " [OWNER]" if OnlineManager.is_owner else ""]
			auth_btn.text = "Sign Out"
		else:
			auth_lbl.text = "Sign in with Google to join the leaderboard and see other players"
			auth_btn.text = "Sign in with Google"
	refresh_auth.call()
	var on_auth_changed := func(_s: bool, _n: String, _o: bool): refresh_auth.call()
	OnlineManager.auth_changed.connect(on_auth_changed)
	OnlineManager.taxi_board_changed.connect(_refresh_board)
	tree_exiting.connect(func(): OnlineManager.auth_changed.disconnect(on_auth_changed))
	iv.add_child(auth_lbl)
	iv.add_child(auth_btn)
	iv.add_child(_label("Map © OpenStreetMap contributors (ODbL 1.0)\nElevation: AWS Open Data Terrain Tiles", 11, Color(0.70, 0.76, 0.80)))

	_build_trips_panel()
	_build_story_panel()
	_garage_list = _make_panel("garage", "GARAGE")
	_refresh_garage()
	_board_lbl = _label("", 16)
	_board_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_make_panel("board", "LEADERBOARD").add_child(_board_lbl)
	_refresh_board()
	_build_settings_panel()
	_make_panel("bgm", "NEPALI BGM").add_child(BgmPanel.new(true))


func _label(text: String, font_size: int, color: Color = Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.modulate = color
	return l


func _button(text: String, height: int, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.pressed.connect(on_pressed)
	return b


## A scrolling panel on the right that replaces the info card while open. Returns its content box.
func _make_panel(id: String, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.10, 0.14, 0.95)))
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -MARGIN - 500; panel.offset_right = -MARGIN; panel.offset_top = MARGIN; panel.offset_bottom = -MARGIN
	panel.visible = false
	add_child(panel)
	_panels[id] = panel
	var outer := VBoxContainer.new()
	panel.add_child(outer)
	var top := HBoxContainer.new()
	outer.add_child(top)
	var heading := _label(title, 20, Color(0.98, 0.84, 0.42))
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	top.add_child(_button("Close", 36, func(): _show_panel("")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)
	return content


## Opens one panel, or closes it when it is already open.
func _show_panel(id: String) -> void:
	var opened := false
	for key in _panels:
		_panels[key].visible = key == id and not _panels[key].visible
		opened = opened or _panels[key].visible
	_info_card.visible = not opened


func _refresh_stats() -> void:
	var score := SaveManager.get_taxi_score()
	_stats_lbl.text = "Trips finished: %d / %d\nStars: %d / %d\nStory missions: %d / %d\nWallet: ₹%d" % [
		score["trips"], TaxiTrips.count(), score["stars"], TaxiTrips.count() * 3,
		StoryMissions.finished(), StoryMissions.count(), SaveManager.get_wallet_inr(),
	]


func _build_trips_panel() -> void:
	var list := _make_panel("trips", "TRIPS")
	for i in range(TaxiTrips.count()):
		var trip := TaxiTrips.get_trip(i)
		var rec := SaveManager.get_trip_record(String(trip["id"]))
		var stars := int(rec.get("stars", 0))
		var unlocked := TaxiTrips.is_unlocked(i)
		var b := _button("%d. %s   %s\n%s → %s  ·  ₹%d" % [
			i + 1, String(trip["title"]), "★".repeat(stars) + "☆".repeat(3 - stars) if unlocked else "Locked",
			TaxiTrips.stop_name(String(trip["from"])), TaxiTrips.stop_name(String(trip["to"])), int(trip["fare_inr"]),
		], 58, func(): _launch_trip(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not unlocked
		list.add_child(b)


func _build_story_panel() -> void:
	var list := _make_panel("story", StoryMissions.title().to_upper())
	list.add_child(_label(StoryMissions.chapter(), 16))
	for i in range(StoryMissions.count()):
		var mission := StoryMissions.get_mission(i)
		var state := "Done" if StoryMissions.is_done(i) else ("" if StoryMissions.is_unlocked(i) else "Locked")
		var b := _button("%d. %s (%s)   %s\nPlay as %s  ·  ₹%d" % [i + 1, String(mission["title"]), String(mission["year"]), state, String(StoryMissions.character(String(mission["hero"]))["name"]), int(mission["reward_inr"])], 58, func(): _launch_story(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not StoryMissions.is_unlocked(i)
		list.add_child(b)
	list.add_child(_label(StoryMissions.notice(), 12, Color(0.72, 0.78, 0.82)))


func _refresh_garage() -> void:
	for c in _garage_list.get_children():
		c.queue_free()
	_garage_list.add_child(_label("Wallet: ₹%d" % SaveManager.get_wallet_inr(), 17))
	for i in range(GameConfig.TAXI_PAINTS.size()):
		var paint: Dictionary = GameConfig.TAXI_PAINTS[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_garage_list.add_child(row)
		for part in ["body", "roof"]:
			var swatch := ColorRect.new()
			swatch.color = paint[part]
			swatch.custom_minimum_size = Vector2(26, 42)
			row.add_child(swatch)
		var name_lbl := _label(String(paint["name"]), 15)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)
		var price := int(paint["price_inr"])
		var b := _button("", 42, func(): _pick_paint(i))
		b.custom_minimum_size.x = 110
		if GameConfig.selected_paint_index == i:
			b.text = "In use"
			b.disabled = true
		elif SaveManager.owns_paint(i):
			b.text = "Use"
		else:
			b.text = "Buy ₹%d" % price
			b.disabled = SaveManager.get_wallet_inr() < price
		row.add_child(b)


func _pick_paint(index: int) -> void:
	if not SaveManager.owns_paint(index) and not SaveManager.buy_paint(index):
		return
	GameConfig.selected_paint_index = index
	SaveManager.save_settings()
	_refresh_garage()
	_refresh_stats()


func _refresh_board() -> void:
	var mine := SaveManager.get_taxi_score()
	var lines: PackedStringArray = ["Your score: %d  ·  %d stars" % [mine["score"], mine["stars"]], "Best payout of every trip, added up", ""]
	match OnlineManager.taxi_board_status:
		"ok":
			for i in range(OnlineManager.taxi_board.size()):
				var r: Dictionary = OnlineManager.taxi_board[i]
				lines.append("%d.  %s   %d  ·  %d stars" % [i + 1, String(r["displayName"]), int(r["score"]), int(r["stars"])])
			if OnlineManager.taxi_board.is_empty():
				lines.append("No scores yet. Finish a trip to be first!")
		"loading":
			lines.append("Loading...")
		"failed":
			lines.append("The leaderboard isn't available right now.")
		_:
			lines.append("Sign in with Google to see everyone's scores.")
	_board_lbl.text = "\n".join(lines)


func _build_settings_panel() -> void:
	var sv := _make_panel("settings", "SETTINGS")
	_gfx_btn = Button.new()
	_gfx_btn.text = "Graphics: %s" % String(GraphicsManager.get_spec()["label"])
	_gfx_btn.pressed.connect(func():
		GameConfig.graphics_preset = ((int(GameConfig.graphics_preset) + 1) % 3) as GameConfig.GraphicsPreset
		_gfx_btn.text = "Graphics: %s" % String(GraphicsManager.get_spec()["label"])
		SaveManager.data["graphics_chosen"] = true
		SaveManager.save_settings()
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
	pad_help.text = "Assign any PC key, Mobile/USB Joystick, or Gamepad button.\nIn-game tap 'Customize Btns' to drag, resize & assign HUD buttons."
	sv.add_child(pad_help)

	var remap_modal := ControlsRemapPanel.new()
	add_child(remap_modal)
	var btn_open_remap := Button.new()
	btn_open_remap.text = "Customize Key / Joy Bindings"
	btn_open_remap.custom_minimum_size = Vector2(0, 34)
	btn_open_remap.pressed.connect(func(): remap_modal.open_panel())
	sv.add_child(btn_open_remap)


func _launch_trip(index: int) -> void:
	GameConfig.taxi_trip_index = index
	_launch(GameConfig.GameMode.TAXI, false)


func _launch_story(index: int) -> void:
	GameConfig.story_mission_index = index
	GameConfig.play_story_opening = index == 0 and not StoryMissions.is_done(0)
	_launch(GameConfig.GameMode.STORY, false)


func _launch(mode: GameConfig.GameMode, resume: bool) -> void:
	GameConfig.current_mode = mode
	GameConfig.resume_from_save = resume
	_show_loading()
	# Building the town freezes the picture, so wait until the loading screen is really on it
	for i in range(2):
		await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/world/world.tscn")


func _show_loading() -> void:
	var back := ColorRect.new()
	back.color = Color(0.08, 0.13, 0.18)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var text := _label("Loading Darjeeling...\nदार्जिलिङ लोड हुँदैछ...", 28, Color(0.98, 0.84, 0.42))
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	back.add_child(text)
