class_name GameHUD
extends CanvasLayer
## Adaptive touch-responsive HUD for DARJEELING 3D.
## Supports Car, Man, Dog, Cat & Eagle avatars with Skills, Bird's-Eye view,
## Place Names toggle, and the Editable/Addable Building Editor panel.

signal camera_pressed
signal bird_eye_pressed
signal labels_pressed
signal build_mode_pressed
signal headlights_pressed
signal ind_left_pressed
signal ind_right_pressed
signal reset_pressed
signal time_pressed
signal weather_pressed
signal taxi_pressed
signal avatar_selected(kind: int)
signal skill_pressed
signal resume_pressed
signal main_menu_pressed
signal save_pressed
signal editor_save_pressed
signal editor_export_pressed
signal editor_action(action: String)
signal chests_pressed
signal google_auth_pressed
signal owner_spawn_chest_pressed(chest_name: String, chest_hint: String, points: int)
signal owner_seed_chests_pressed
signal car_fire_pressed
signal next_trip_pressed
signal restart_trip_pressed
signal action_pressed
signal choice_made(option: int)
signal switch_pressed

signal free_roam_pressed
signal next_mission_pressed
signal restart_mission_pressed

var _vehicle: VehicleBase
var _avatar: AvatarController
var _editor: WorldEditor
var _is_car_mode: bool = true
var _is_eagle_mode: bool = false
var minimap: MinimapControl

var _speed_lbl: Label
var _gear_lbl: Label
var _rpm_bar: ProgressBar
var _road_lbl: Label
var _elev_lbl: Label
var _mission_title: Label
var _mission_detail: Label
var _toast_lbl: Label
var _toast_timer: float = 0.0
var _pause_panel: PanelContainer
var _editor_panel: PanelContainer
var _touch_car_root: Control
var _touch_avatar_root: Control
var _touch_eagle_alt: Control
var _btn_jump: Button
var _btn_sit: Button
var _btn_fire: Button
var _btn_sprint: Button
var _btn_climb: Button
var _ctrl_badge_lbl: Label
var _cam_btn: Button
var _bird_btn: Button
var _labels_btn: Button
var _build_btn: Button
var _time_btn: Button
var _weather_btn: Button
var _lights_btn: Button
var _ind_l_btn: Button
var _ind_r_btn: Button
var _pad_lbl: Label
var _btn_resume: Button
var _skill_btn: Button
var _taxi_btn: Button
var _btn_restart_trip: Button
var _explore_only: Array[Control] = []  # Hidden while driving taxi trips to keep the screen clear
var _dialogue_card: PanelContainer
var _dialogue_lbl: Label
var _dialogue_timer: float = 0.0
var _result_panel: PanelContainer
var _result_title: Label
var _result_lbl: Label
var _result_btns: Array[Button] = []
var _result_actions: Array = []
var _story_hidden: Array[Control] = []  # Special skills, which an ordinary person does not have
var _action_btn: Button
var _switch_btn: Button
var _title_card: Label
var _flash: ColorRect
var _wanted_lbl: Label
var _caught_bar: ProgressBar
var _wanted_hidden: bool = false
var _blink_t: float = 0.0
var _avatar_btns: Array[Button] = []
var _ed_cat_btn: Button
var _ed_floors_lbl: Label
var _ed_roof_btn: Button
var _ed_name_edit: LineEdit
var _ed_sel_lbl: Label
var _ed_count_lbl: Label
var _chests_panel: PanelContainer
var _chests_btn: Button
var _auth_hud_btn: Button
var _auth_status_lbl: Label
var _chest_list_lbl: Label
var _owner_box: VBoxContainer
var _chest_name_edit: LineEdit
var _chest_hint_edit: LineEdit
var _hb_active: bool = false
var _follow_node: Node3D


func _ready() -> void:
	layer = 5
	_build_ui()


func set_chests_visible(vis: bool) -> void:
	if _chests_panel != null:
		_chests_panel.visible = vis
	if vis:
		update_chests_panel()


func update_chests_panel() -> void:
	if _auth_status_lbl != null:
		if OnlineManager.is_signed_in:
			var tag := " [OWNER]" if OnlineManager.is_owner else ""
			_auth_status_lbl.text = "%s%s · %d player(s) online" % [OnlineManager.display_name, tag, maxi(1, OnlineManager.online_players.size())]
			_auth_status_lbl.modulate = Color(1.0, 0.88, 0.36) if OnlineManager.is_owner else Color(0.58, 0.96, 0.72)
		else:
			_auth_status_lbl.text = "Playing offline — sign in with Google to sync!"
			_auth_status_lbl.modulate = Color(0.84, 0.88, 0.92)
	if _auth_hud_btn != null:
		_auth_hud_btn.text = "Sign Out" if OnlineManager.is_signed_in else "Google Sign-In"
	if _owner_box != null:
		_owner_box.visible = OnlineManager.is_owner or not OnlineManager.is_signed_in
	if _chest_list_lbl != null:
		var lines: PackedStringArray = []
		lines.append("CHESTS (%d active):" % OnlineManager.active_chests.size())
		for c in OnlineManager.active_chests.slice(0, 6):
			var done := " [FOUND]" if OnlineManager.has_found_chest(String(c.get("id", ""))) else ""
			lines.append("• %s (%d pts)%s" % [String(c.get("name", "")), int(c.get("rewardPoints", 100)), done])
		var lb := OnlineManager.get_leaderboard()
		lines.append("")
		lines.append("LEADERBOARD:")
		if lb.is_empty():
			lines.append("  No chests claimed yet — go explore!")
		else:
			for i in range(mini(5, lb.size())):
				var row: Dictionary = lb[i]
				lines.append("  #%d %s (%s): %d pts" % [i + 1, String(row["displayName"]), String(row["avatarType"]).capitalize(), int(row["points"])])
		_chest_list_lbl.text = "\n".join(lines)


func setup(vehicle: VehicleBase, avatar: AvatarController = null, editor: WorldEditor = null) -> void:
	_vehicle = vehicle
	_avatar = avatar
	_editor = editor
	_follow_node = vehicle
	if _vehicle != null:
		_vehicle.telemetry_updated.connect(_on_telemetry)
	set_touch_visible(GameConfig.show_touch_controls)
	set_controller_status(GameConfig.gamepad_connected, GameConfig.gamepad_name)


func set_active_avatar(kind: int, label: String, skill_name: String, active_node: Node3D) -> void:
	_follow_node = active_node
	_is_car_mode = (kind == 0)
	_is_eagle_mode = (kind == 4)
	if _skill_btn != null:
		_skill_btn.text = "Skill: %s [X]" % skill_name
	for i in range(_avatar_btns.size()):
		_avatar_btns[i].modulate = Color(1.0, 0.88, 0.36) if i == kind else Color(0.84, 0.88, 0.90)
	if _ctrl_badge_lbl != null:
		_ctrl_badge_lbl.text = "%s CONTROLS" % label.to_upper()
	if _btn_jump != null:
		_btn_jump.text = "FLAP" if _is_eagle_mode else "JUMP"
	if _btn_sit != null:
		_btn_sit.text = "PERCH" if _is_eagle_mode else "SIT"
	if _btn_fire != null:
		match kind:
			1: _btn_fire.text = "FIRE\nFLARE"
			2: _btn_fire.text = "FIRE\nBARK"
			3: _btn_fire.text = "FIRE\nSPARK"
			4: _btn_fire.text = "FIRE\nBOLT"
			_: _btn_fire.text = "FIRE"
	if _touch_car_root != null:
		_touch_car_root.visible = GameConfig.show_touch_controls and _is_car_mode
	if _touch_avatar_root != null:
		_touch_avatar_root.visible = GameConfig.show_touch_controls and not _is_car_mode
	if _touch_eagle_alt != null:
		_touch_eagle_alt.visible = GameConfig.show_touch_controls and _is_eagle_mode


func set_controller_status(connected: bool, pad_name: String) -> void:
	if _pad_lbl != null:
		_pad_lbl.visible = connected
		_pad_lbl.text = "PAD: %s" % (pad_name.left(18) if pad_name != "" else "Connected")


func set_camera_label(label_txt: String) -> void:
	if _cam_btn != null:
		_cam_btn.text = "Cam: %s [C]" % label_txt


func set_atmosphere_labels(t_lbl: String, w_lbl: String) -> void:
	if _time_btn != null:
		_time_btn.text = t_lbl
	if _weather_btn != null:
		_weather_btn.text = w_lbl


func set_location_info(road_name: String, elev_m: float, lat_lon: Vector2, temp_c: float = 15.0, wind_kmh: float = 10.0) -> void:
	if _road_lbl != null:
		_road_lbl.text = road_name
	if _elev_lbl != null:
		_elev_lbl.text = "%.0f m  |  %.1f°C  |  Wind %.0f km/h  |  %.4f°N %.4f°E" % [elev_m, temp_c, wind_kmh, lat_lon.x, lat_lon.y]


func set_mission_info(title: String, detail: String, _dist_m: float) -> void:
	if _mission_title != null:
		_mission_title.text = title
	if _mission_detail != null:
		_mission_detail.text = detail


func set_editor_visible(vis: bool) -> void:
	if _editor_panel != null:
		_editor_panel.visible = vis
	if _build_btn != null:
		_build_btn.text = "Build: ON [B]" if vis else "Build [B]"
		_build_btn.modulate = Color(0.55, 0.96, 1.0) if vis else Color(1, 1, 1)


func update_editor_selection(rec: Dictionary, total_count: int) -> void:
	if _ed_count_lbl != null:
		_ed_count_lbl.text = "Authored Buildings: %d" % total_count
	if _ed_sel_lbl != null:
		if rec.is_empty():
			_ed_sel_lbl.text = "Tap/click ground to add building"
		else:
			_ed_sel_lbl.text = "Selected: %s (%s, %d fl)" % [String(rec.get("name", "")), String(rec.get("category", "")), int(rec.get("floors", 1))]


## Taxi trips use a simpler screen with larger trip text; exploring shows every tool.
func set_taxi_layout(on: bool) -> void:
	for c in _explore_only:
		c.visible = not on
	_taxi_btn.text = "Trip [T]" if on else "Taxi [T]"
	_mission_title.add_theme_font_size_override("font_size", 19 if on else 13)
	_mission_detail.add_theme_font_size_override("font_size", 15 if on else 11)
	_btn_restart_trip.visible = on


func set_story_layout() -> void:
	set_taxi_layout(true)
	_btn_restart_trip.text = "Restart Mission"
	_btn_sprint.text = "RUN"
	_ctrl_badge_lbl.text = "WALK"
	for c in _story_hidden:
		c.visible = false


## The get in / get out button. An empty text hides it.
func set_action(text: String) -> void:
	_action_btn.text = text
	_action_btn.visible = text != ""


func set_wanted(stars: int, hidden: bool) -> void:
	_wanted_lbl.visible = stars > 0
	_wanted_lbl.text = "★".repeat(stars) + "☆".repeat(PoliceManager.MAX_STARS - stars)
	_wanted_hidden = hidden


func set_caught(share: float) -> void:
	_caught_bar.visible = share > 0.02
	_caught_bar.value = share * 100.0


func show_dialogue(who: String, text_en: String, text_ne: String) -> void:
	# The narrator has no name
	_dialogue_lbl.text = "%s%s\n%s" % [who + ": " if who != "" else "", text_en, text_ne]
	_dialogue_card.visible = true
	_dialogue_timer = 8.0


func is_trip_result_open() -> bool:
	return _result_panel.visible


func hide_trip_result() -> void:
	_result_panel.visible = false


func show_trip_result(index: int, result: Dictionary) -> void:
	var stars := int(result["stars"])
	_result_title.text = "Trip %d done   %s%s" % [index + 1, "★".repeat(stars), "☆".repeat(3 - stars)]
	_result_lbl.text = "Fare ₹%d\nTip ₹%d  (comfort %.0f%%, %s)\nEarned ₹%d  ·  Wallet ₹%d" % [
		int(result["fare"]), int(result["tip"]), float(result["comfort"]),
		"on time" if bool(result["on_time"]) else "late", int(result["total"]), SaveManager.get_wallet_inr(),
	]
	var in_story := GameConfig.current_mode == GameConfig.GameMode.STORY
	_show_result([
		["Next: %s" % String(TaxiTrips.get_trip(TaxiTrips.next_index())["title"]), next_trip_pressed],
		["Drive again", restart_trip_pressed],
		["Back to town", free_roam_pressed] if in_story else ["Menu & Garage", main_menu_pressed],
	])


func show_story_result(title: String, text: String, actions: Array) -> void:
	_result_title.text = title
	_result_lbl.text = text
	_show_result(actions)


## A story decision. Nothing has focus, so a held key can't pick by accident.
func show_choice(choice: Dictionary) -> void:
	_result_title.text = "Your choice"
	_result_lbl.text = "%s\n%s" % [choice["ask"][0], choice["ask"][1]]
	_dialogue_card.visible = false
	var actions := []
	for i in range(choice["options"].size()):
		actions.append([String(choice["options"][i]["label"]), choice_made, i])
	_show_result(actions)
	if not GameConfig.gamepad_connected:
		_result_btns[0].release_focus()


## Large words in the middle of the screen that fade by themselves.
func show_title_card(big: String, small: String) -> void:
	_title_card.text = big if small == "" else "%s\n%s" % [big, small]
	_title_card.modulate.a = 0.0
	_dialogue_card.visible = false
	var tw := create_tween()
	tw.tween_property(_title_card, "modulate:a", 1.0, 0.5)
	tw.tween_interval(2.4)
	tw.tween_property(_title_card, "modulate:a", 0.0, 0.8)


func flash_photo() -> void:
	_flash.color.a = 0.9
	create_tween().tween_property(_flash, "color:a", 0.0, 0.45)


func set_switch_visible(vis: bool) -> void:
	_switch_btn.visible = vis


## Each action is a button label, the signal it sends and an optional value. The first one is the large button.
func _show_result(actions: Array) -> void:
	_result_actions = actions
	for i in range(_result_btns.size()):
		_result_btns[i].visible = i < actions.size()
		if i < actions.size():
			_result_btns[i].text = String(actions[i][0])
	_result_panel.visible = true
	_result_btns[0].grab_focus()


func show_toast(msg: String) -> void:
	if _toast_lbl != null:
		_toast_lbl.text = msg
		_toast_lbl.visible = true
		_toast_timer = 3.2


func set_paused(paused: bool) -> void:
	if _pause_panel != null:
		_pause_panel.visible = paused
		if paused and _btn_resume != null:
			_btn_resume.grab_focus()


func set_touch_visible(vis: bool) -> void:
	if _touch_car_root != null:
		_touch_car_root.visible = vis and _is_car_mode
	if _touch_avatar_root != null:
		_touch_avatar_root.visible = vis and not _is_car_mode
	if _touch_eagle_alt != null:
		_touch_eagle_alt.visible = vis and _is_eagle_mode


func _process(delta: float) -> void:
	TouchStick.locked = _pause_panel.visible or _result_panel.visible
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_lbl != null:
			_toast_lbl.visible = false
	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0:
			_dialogue_card.visible = false
	if _wanted_lbl.visible:
		_blink_t += delta
		# Blinking stars mean the police have lost sight of you
		_wanted_lbl.modulate.a = 1.0 if not _wanted_hidden or fmod(_blink_t, 0.7) < 0.4 else 0.25
	if _follow_node != null and minimap != null:
		var fwd := _follow_node.global_transform.basis.z
		minimap.update_state(_follow_node.global_position, atan2(fwd.x, fwd.z))
	if not _is_car_mode and _avatar != null:
		var hspd := Vector2(_avatar.velocity.x, _avatar.velocity.z).length() * 3.6
		_speed_lbl.text = "%d" % int(round(hspd))
		_gear_lbl.text = "WALK" if _avatar.is_ordinary else _avatar.get_kind_label().to_upper().left(3)
		var cd_pct := 100.0 if _avatar.skill_cooldown <= 0.0 else (1.0 - _avatar.skill_cooldown / maxf(0.1, _avatar.skill_max_cooldown)) * 100.0
		_rpm_bar.value = cd_pct


func _on_telemetry(speed_kmh: float, gear_txt: String, rpm_norm: float) -> void:
	if not _is_car_mode:
		return
	if _speed_lbl != null:
		_speed_lbl.text = "%d" % int(round(speed_kmh))
	if _gear_lbl != null:
		_gear_lbl.text = gear_txt
	if _rpm_bar != null:
		_rpm_bar.value = rpm_norm * 100.0


func _make_card_style(bg: Color, border: Color = Color(0.82, 0.70, 0.38, 0.45)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	return sb


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP LEFT: Minimap + Zoom + PAD ---
	var map_box := VBoxContainer.new()
	map_box.position = Vector2(14, 14)
	root.add_child(map_box)
	minimap = MinimapControl.new()
	map_box.add_child(minimap)
	var zoom_row := HBoxContainer.new()
	var z_in := Button.new(); z_in.text = "+"; z_in.custom_minimum_size = Vector2(36, 28)
	z_in.pressed.connect(func(): minimap.zoom_in())
	var z_out := Button.new(); z_out.text = "−"; z_out.custom_minimum_size = Vector2(36, 28)
	z_out.pressed.connect(func(): minimap.zoom_out())
	_taxi_btn = Button.new(); _taxi_btn.text = "Taxi [T]"; _taxi_btn.custom_minimum_size = Vector2(88, 28)
	_taxi_btn.pressed.connect(func(): emit_signal("taxi_pressed"))
	zoom_row.add_child(z_in); zoom_row.add_child(z_out); zoom_row.add_child(_taxi_btn)
	map_box.add_child(zoom_row)

	_chests_btn = Button.new()
	_chests_btn.text = "Chests & Google Login [K]"
	_chests_btn.modulate = Color(1.0, 0.90, 0.42)
	_chests_btn.custom_minimum_size = Vector2(176, 28)
	_chests_btn.pressed.connect(func(): emit_signal("chests_pressed"))
	map_box.add_child(_chests_btn)
	_explore_only.append(_chests_btn)

	_pad_lbl = Label.new()
	_pad_lbl.text = "PAD: Connected"
	_pad_lbl.add_theme_font_size_override("font_size", 11)
	_pad_lbl.modulate = Color(0.58, 0.94, 0.66)
	_pad_lbl.visible = false
	map_box.add_child(_pad_lbl)

	# --- TOP CENTER: Location, Climate & Mission Banner ---
	var top_center := PanelContainer.new()
	top_center.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.09, 0.12, 0.80)))
	top_center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_center.offset_left = 236
	top_center.offset_right = -278
	top_center.offset_top = 14
	top_center.offset_bottom = 90
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_center)

	var tc_v := VBoxContainer.new()
	tc_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center.add_child(tc_v)
	_road_lbl = Label.new(); _road_lbl.text = "Hill Cart Road"; _road_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_road_lbl.add_theme_font_size_override("font_size", 15)
	_elev_lbl = Label.new(); _elev_lbl.text = "2076 m | Darjeeling Town"; _elev_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_elev_lbl.add_theme_font_size_override("font_size", 11)
	_elev_lbl.modulate = Color(0.84, 0.88, 0.90)
	_mission_title = Label.new(); _mission_title.text = "Free Drive"; _mission_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mission_title.add_theme_font_size_override("font_size", 13)
	_mission_title.modulate = Color(0.96, 0.80, 0.34)
	_mission_detail = Label.new(); _mission_detail.text = "Explore Darjeeling freely"; _mission_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mission_detail.add_theme_font_size_override("font_size", 11)
	tc_v.add_child(_road_lbl); tc_v.add_child(_elev_lbl); tc_v.add_child(_mission_title); tc_v.add_child(_mission_detail)
	_explore_only.append(_elev_lbl)

	# --- TOP RIGHT: Quick Utility Bar ---
	var tr_panel := VBoxContainer.new()
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.offset_left = -266; tr_panel.offset_right = -14; tr_panel.offset_top = 14
	root.add_child(tr_panel)

	var row1 := HBoxContainer.new()
	_cam_btn = Button.new(); _cam_btn.text = "Cam: Chase [C]"; _cam_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cam_btn.pressed.connect(func(): emit_signal("camera_pressed"))
	var pause_btn := Button.new(); pause_btn.text = "Pause"; pause_btn.custom_minimum_size = Vector2(62, 30)
	pause_btn.pressed.connect(func(): emit_signal("resume_pressed"))
	row1.add_child(_cam_btn); row1.add_child(pause_btn)
	tr_panel.add_child(row1)

	var row_views := HBoxContainer.new()
	_bird_btn = Button.new(); _bird_btn.text = "Bird [G]"; _bird_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bird_btn.pressed.connect(func(): emit_signal("bird_eye_pressed"))
	_labels_btn = Button.new(); _labels_btn.text = "Names [L]"; _labels_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_labels_btn.pressed.connect(func(): emit_signal("labels_pressed"))
	_build_btn = Button.new(); _build_btn.text = "Build [B]"; _build_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_btn.pressed.connect(func(): emit_signal("build_mode_pressed"))
	row_views.add_child(_bird_btn); row_views.add_child(_labels_btn); row_views.add_child(_build_btn)
	tr_panel.add_child(row_views)
	_explore_only.append(row_views)

	var row2 := HBoxContainer.new()
	_time_btn = Button.new(); _time_btn.text = GameConfig.get_time_label(); _time_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_btn.pressed.connect(func(): emit_signal("time_pressed"))
	_weather_btn = Button.new(); _weather_btn.text = GameConfig.get_weather_label(); _weather_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weather_btn.pressed.connect(func(): emit_signal("weather_pressed"))
	row2.add_child(_time_btn); row2.add_child(_weather_btn)
	tr_panel.add_child(row2)
	_explore_only.append(row2)

	var row3 := HBoxContainer.new()
	_ind_l_btn = Button.new(); _ind_l_btn.text = "◄"; _ind_l_btn.pressed.connect(func(): emit_signal("ind_left_pressed"))
	_lights_btn = Button.new(); _lights_btn.text = "Lights [F]"; _lights_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lights_btn.pressed.connect(func(): emit_signal("headlights_pressed"))
	_ind_r_btn = Button.new(); _ind_r_btn.text = "►"; _ind_r_btn.pressed.connect(func(): emit_signal("ind_right_pressed"))
	var rst_btn := Button.new(); rst_btn.text = "Reset [R]"; rst_btn.pressed.connect(func(): emit_signal("reset_pressed"))
	row3.add_child(_ind_l_btn); row3.add_child(_lights_btn); row3.add_child(_ind_r_btn); row3.add_child(rst_btn)
	tr_panel.add_child(row3)

	# --- BOTTOM CENTER: Avatar Switcher & Skill Bar ---
	var av_bar := PanelContainer.new()
	av_bar.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.12, 0.84)))
	av_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	av_bar.offset_left = -225; av_bar.offset_right = 225; av_bar.offset_top = -84; av_bar.offset_bottom = -12
	root.add_child(av_bar)
	_explore_only.append(av_bar)

	var av_v := VBoxContainer.new()
	av_v.add_theme_constant_override("separation", 4)
	av_bar.add_child(av_v)
	var av_row := HBoxContainer.new()
	av_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var av_names := ["Car", "Man", "Dog", "Cat", "Eagle"]
	_avatar_btns.clear()
	for i in range(av_names.size()):
		var b := Button.new()
		b.text = av_names[i]
		b.custom_minimum_size = Vector2(72, 28)
		b.pressed.connect(func(): emit_signal("avatar_selected", i))
		av_row.add_child(b)
		_avatar_btns.append(b)
	_avatar_btns[0].modulate = Color(1.0, 0.88, 0.36)
	av_v.add_child(av_row)

	_skill_btn = Button.new()
	_skill_btn.text = "Skill: Turbo Horn [X]"
	_skill_btn.custom_minimum_size = Vector2(0, 26)
	_skill_btn.pressed.connect(func(): emit_signal("skill_pressed"))
	av_v.add_child(_skill_btn)

	# --- BOTTOM RIGHT: Speedometer & Gear / Avatar Gauge ---
	var gauge := PanelContainer.new()
	gauge.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.11, 0.84)))
	gauge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	gauge.offset_left = -168; gauge.offset_right = -16; gauge.offset_top = -116; gauge.offset_bottom = -14
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(gauge)

	var gv := VBoxContainer.new()
	gauge.add_child(gv)
	var gh := HBoxContainer.new()
	_speed_lbl = Label.new(); _speed_lbl.text = "0"
	_speed_lbl.add_theme_font_size_override("font_size", 38)
	_speed_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unit_v := VBoxContainer.new()
	_gear_lbl = Label.new(); _gear_lbl.text = "N"
	_gear_lbl.add_theme_font_size_override("font_size", 20)
	_gear_lbl.modulate = Color(0.96, 0.80, 0.30)
	_gear_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var kmh_lbl := Label.new(); kmh_lbl.text = "KM/H"; kmh_lbl.add_theme_font_size_override("font_size", 10)
	kmh_lbl.modulate = Color(0.75, 0.80, 0.84)
	unit_v.add_child(_gear_lbl); unit_v.add_child(kmh_lbl)
	gh.add_child(_speed_lbl); gh.add_child(unit_v)
	gv.add_child(gh)

	_rpm_bar = ProgressBar.new()
	_rpm_bar.min_value = 0; _rpm_bar.max_value = 100; _rpm_bar.value = 15
	_rpm_bar.show_percentage = false
	_rpm_bar.custom_minimum_size = Vector2(128, 8)
	gv.add_child(_rpm_bar)

	# --- BUILDING EDITOR PANEL (right side, toggled by Build [B]) ---
	_editor_panel = PanelContainer.new()
	_editor_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.10, 0.14, 0.94), Color(0.26, 0.86, 1.0, 0.72)))
	_editor_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_editor_panel.offset_left = -270; _editor_panel.offset_right = -14; _editor_panel.offset_top = -170; _editor_panel.offset_bottom = 175
	_editor_panel.visible = false
	root.add_child(_editor_panel)

	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 6)
	_editor_panel.add_child(ev)
	var et := Label.new(); et.text = "DARJEELING BUILDER (EDIT MODE)"
	et.add_theme_font_size_override("font_size", 13); et.modulate = Color(0.45, 0.92, 1.0)
	ev.add_child(et)

	_ed_sel_lbl = Label.new(); _ed_sel_lbl.text = "Tap/click ground to add building"
	_ed_sel_lbl.add_theme_font_size_override("font_size", 11); _ed_sel_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	ev.add_child(_ed_sel_lbl)

	_ed_count_lbl = Label.new(); _ed_count_lbl.text = "Authored Buildings: 0"
	_ed_count_lbl.add_theme_font_size_override("font_size", 11); _ed_count_lbl.modulate = Color(0.84, 0.90, 0.94)
	ev.add_child(_ed_count_lbl)

	_ed_name_edit = LineEdit.new()
	_ed_name_edit.placeholder_text = "Optional building name..."
	_ed_name_edit.text_changed.connect(func(txt: String): if _editor: _editor.next_name = txt)
	ev.add_child(_ed_name_edit)

	_ed_cat_btn = Button.new(); _ed_cat_btn.text = "Type: Residential"
	_ed_cat_btn.pressed.connect(func():
		if _editor == null: return
		var cats := WorldEditor.CATEGORIES
		var idx := (cats.find(_editor.next_category) + 1) % cats.size()
		_editor.next_category = cats[idx]
		_ed_cat_btn.text = "Type: %s" % _editor.next_category.capitalize()
	)
	ev.add_child(_ed_cat_btn)

	var fl_row := HBoxContainer.new()
	var fm := Button.new(); fm.text = "−Fl"; fm.pressed.connect(func():
		if _editor: _editor.next_floors = maxi(1, _editor.next_floors - 1); _ed_floors_lbl.text = "Floors: %d" % _editor.next_floors
	)
	_ed_floors_lbl = Label.new(); _ed_floors_lbl.text = "Floors: 3"; _ed_floors_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _ed_floors_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var fp := Button.new(); fp.text = "+Fl"; fp.pressed.connect(func():
		if _editor: _editor.next_floors = mini(10, _editor.next_floors + 1); _ed_floors_lbl.text = "Floors: %d" % _editor.next_floors
	)
	fl_row.add_child(fm); fl_row.add_child(_ed_floors_lbl); fl_row.add_child(fp)
	ev.add_child(fl_row)

	_ed_roof_btn = Button.new(); _ed_roof_btn.text = "Roof: Pitched Tin"
	_ed_roof_btn.pressed.connect(func():
		if _editor == null: return
		_editor.next_roof_style = "flat_terrace" if _editor.next_roof_style == "pitched" else "pitched"
		_ed_roof_btn.text = "Roof: %s" % ("Pitched Tin" if _editor.next_roof_style == "pitched" else "Flat Terrace")
	)
	ev.add_child(_ed_roof_btn)

	var ed_acts1 := HBoxContainer.new()
	var b_rot := Button.new(); b_rot.text = "Rot+15°"; b_rot.pressed.connect(func(): emit_signal("editor_action", "rotate"))
	var b_col := Button.new(); b_col.text = "Color"; b_col.pressed.connect(func(): emit_signal("editor_action", "color"))
	var b_rf := Button.new(); b_rf.text = "FlipRoof"; b_rf.pressed.connect(func(): emit_signal("editor_action", "roof"))
	ed_acts1.add_child(b_rot); ed_acts1.add_child(b_col); ed_acts1.add_child(b_rf)
	ev.add_child(ed_acts1)

	var ed_acts2 := HBoxContainer.new()
	var b_fh := Button.new(); b_fh.text = "+1Fl"; b_fh.pressed.connect(func(): emit_signal("editor_action", "floor_up"))
	var b_fl := Button.new(); b_fl.text = "−1Fl"; b_fl.pressed.connect(func(): emit_signal("editor_action", "floor_down"))
	var b_del := Button.new(); b_del.text = "Delete"; b_del.modulate = Color(1.0, 0.56, 0.56)
	b_del.pressed.connect(func(): emit_signal("editor_action", "delete"))
	ed_acts2.add_child(b_fh); ed_acts2.add_child(b_fl); ed_acts2.add_child(b_del)
	ev.add_child(ed_acts2)

	var ed_acts3 := HBoxContainer.new()
	var b_sv := Button.new(); b_sv.text = "Save Edits"; b_sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sv.pressed.connect(func(): emit_signal("editor_save_pressed"))
	var b_ex := Button.new(); b_ex.text = "Export JSON"
	b_ex.pressed.connect(func(): emit_signal("editor_export_pressed"))
	ed_acts3.add_child(b_sv); ed_acts3.add_child(b_ex)
	ev.add_child(ed_acts3)

	# --- CHEST HUNT, LEADERBOARD & GOOGLE LOGIN PANEL ---
	_chests_panel = PanelContainer.new()
	_chests_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.09, 0.12, 0.94), Color(0.98, 0.80, 0.28, 0.78)))
	_chests_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_chests_panel.offset_left = 14; _chests_panel.offset_right = 310; _chests_panel.offset_top = -130; _chests_panel.offset_bottom = 220
	_chests_panel.visible = false
	root.add_child(_chests_panel)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	_chests_panel.add_child(cv)
	var ct := Label.new(); ct.text = "TREASURE CHEST HUNT"
	ct.add_theme_font_size_override("font_size", 14); ct.modulate = Color(1.0, 0.86, 0.32)
	cv.add_child(ct)

	_auth_status_lbl = Label.new()
	_auth_status_lbl.add_theme_font_size_override("font_size", 11)
	_auth_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	cv.add_child(_auth_status_lbl)

	_auth_hud_btn = Button.new(); _auth_hud_btn.text = "Google Sign-In"
	_auth_hud_btn.pressed.connect(func(): emit_signal("google_auth_pressed"))
	cv.add_child(_auth_hud_btn)

	_chest_list_lbl = Label.new()
	_chest_list_lbl.add_theme_font_size_override("font_size", 11)
	_chest_list_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	cv.add_child(_chest_list_lbl)

	_owner_box = VBoxContainer.new()
	_owner_box.add_theme_constant_override("separation", 4)
	cv.add_child(_owner_box)
	var o_lbl := Label.new(); o_lbl.text = "Owner Controls (shiwathr@gmail.com)"
	o_lbl.add_theme_font_size_override("font_size", 11); o_lbl.modulate = Color(1.0, 0.82, 0.34)
	_owner_box.add_child(o_lbl)
	_chest_name_edit = LineEdit.new(); _chest_name_edit.placeholder_text = "Chest name..."
	_chest_hint_edit = LineEdit.new(); _chest_hint_edit.placeholder_text = "Clue / hint..."
	_owner_box.add_child(_chest_name_edit); _owner_box.add_child(_chest_hint_edit)
	var o_row := HBoxContainer.new()
	var b_hide := Button.new(); b_hide.text = "Hide Chest Here"; b_hide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hide.pressed.connect(func():
		emit_signal("owner_spawn_chest_pressed", _chest_name_edit.text, _chest_hint_edit.text, 150)
		_chest_name_edit.text = ""; _chest_hint_edit.text = ""
	)
	var b_seed := Button.new(); b_seed.text = "Seed 6"
	b_seed.pressed.connect(func(): emit_signal("owner_seed_chests_pressed"))
	o_row.add_child(b_hide); o_row.add_child(b_seed)
	_owner_box.add_child(o_row)

	# --- PASSENGER DIALOGUE ---
	_dialogue_card = PanelContainer.new()
	_dialogue_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.12, 0.90), Color(0.98, 0.80, 0.28, 0.78)))
	_dialogue_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_dialogue_card.offset_left = -240; _dialogue_card.offset_right = 240; _dialogue_card.offset_top = 130
	_dialogue_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_card.visible = false
	root.add_child(_dialogue_card)
	_dialogue_lbl = Label.new()
	_dialogue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_lbl.add_theme_font_size_override("font_size", 16)
	_dialogue_card.add_child(_dialogue_lbl)

	# --- TRIP RESULT ---
	_result_panel = PanelContainer.new()
	_result_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.12, 0.95), Color(0.98, 0.80, 0.28, 0.9)))
	_result_panel.set_anchors_preset(Control.PRESET_CENTER)
	_result_panel.offset_left = -190; _result_panel.offset_right = 190; _result_panel.offset_top = -30; _result_panel.offset_bottom = 180
	_result_panel.visible = false
	root.add_child(_result_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	_result_panel.add_child(rv)
	_result_title = Label.new()
	_result_title.add_theme_font_size_override("font_size", 22)
	_result_title.modulate = Color(1.0, 0.86, 0.36)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(_result_title)
	_result_lbl = Label.new()
	_result_lbl.add_theme_font_size_override("font_size", 16)
	_result_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(_result_lbl)
	for i in range(3):
		var rb := Button.new()
		rb.pressed.connect(func():
			var action: Array = _result_actions[i]
			if action.size() > 2:
				_result_panel.visible = false
				(action[1] as Signal).emit(action[2])
			else:
				(action[1] as Signal).emit()
		)
		_result_btns.append(rb)
	_result_btns[0].custom_minimum_size = Vector2(0, 46)
	rv.add_child(_result_btns[0])
	var r_row := HBoxContainer.new()
	rv.add_child(r_row)
	for b in [_result_btns[1], _result_btns[2]]:
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_row.add_child(b)

	# --- STORY: WANTED STARS, CAUGHT METER AND GET IN / OUT ---
	_wanted_lbl = Label.new()
	_wanted_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_wanted_lbl.offset_left = -266; _wanted_lbl.offset_right = -14; _wanted_lbl.offset_top = 92
	_wanted_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wanted_lbl.add_theme_font_size_override("font_size", 34)
	_wanted_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.22))
	_wanted_lbl.add_theme_constant_override("outline_size", 6)
	_wanted_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_wanted_lbl.visible = false
	root.add_child(_wanted_lbl)
	_caught_bar = ProgressBar.new()
	_caught_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_caught_bar.offset_left = -174; _caught_bar.offset_right = -14; _caught_bar.offset_top = 142; _caught_bar.offset_bottom = 156
	_caught_bar.show_percentage = false
	_caught_bar.modulate = Color(1.0, 0.35, 0.3)
	_caught_bar.visible = false
	root.add_child(_caught_bar)
	_action_btn = _make_pad_btn("", Color(0.60, 0.42, 0.06), Vector2(132, 58))
	_action_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_action_btn.offset_left = -150; _action_btn.offset_right = -10; _action_btn.offset_top = -78; _action_btn.offset_bottom = -16
	_action_btn.focus_mode = Control.FOCUS_NONE
	_action_btn.visible = false
	_action_btn.pressed.connect(func(): emit_signal("action_pressed"))
	root.add_child(_action_btn)

	_switch_btn = _make_pad_btn("SWITCH\n[TAB]", Color(0.20, 0.30, 0.46), Vector2(96, 46))
	_switch_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_switch_btn.offset_left = -110; _switch_btn.offset_right = -14; _switch_btn.offset_top = 166; _switch_btn.offset_bottom = 212
	_switch_btn.focus_mode = Control.FOCUS_NONE
	_switch_btn.visible = false
	_switch_btn.pressed.connect(func(): emit_signal("switch_pressed"))
	root.add_child(_switch_btn)

	_title_card = Label.new()
	_title_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_card.anchor_top = 0.24
	_title_card.anchor_bottom = 0.52
	_title_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_card.add_theme_font_size_override("font_size", 34)
	_title_card.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42))
	_title_card.add_theme_constant_override("outline_size", 8)
	_title_card.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_title_card.modulate.a = 0.0
	root.add_child(_title_card)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_flash)

	# --- TOAST NOTIFICATION ---
	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -240; _toast_lbl.offset_right = 240; _toast_lbl.offset_top = 100
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 17)
	_toast_lbl.modulate = Color(1.0, 0.92, 0.56)
	_toast_lbl.visible = false
	root.add_child(_toast_lbl)

	# --- ALWAYS-PRESENT AVATAR-SPECIFIC CONTROLLER: CAR ---
	_touch_car_root = Control.new()
	_touch_car_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_car_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_car_root.visible = GameConfig.show_touch_controls and _is_car_mode
	root.add_child(_touch_car_root)

	var steer_stick := _make_stick(_touch_car_root, "STEER", Color(0.95, 0.78, 0.30))
	steer_stick.moved.connect(func(v: Vector2): if _vehicle: _vehicle.touch_steer = -v.x)

	var car_right := PanelContainer.new()
	car_right.add_theme_stylebox_override("panel", _make_card_style(Color(0.04, 0.07, 0.10, 0.72), Color(0.95, 0.78, 0.30, 0.55)))
	car_right.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	car_right.offset_left = -526; car_right.offset_right = -182; car_right.offset_top = -170; car_right.offset_bottom = -16
	_touch_car_root.add_child(car_right)
	var crg := GridContainer.new(); crg.columns = 4; crg.add_theme_constant_override("h_separation", 6); crg.add_theme_constant_override("v_separation", 6); car_right.add_child(crg)

	var gas_btn := _make_pad_btn("GAS", Color(0.14, 0.44, 0.24), Vector2(76, 58))
	gas_btn.button_down.connect(func(): if _vehicle: _vehicle.touch_throttle = 1.0)
	gas_btn.button_up.connect(func(): if _vehicle: _vehicle.touch_throttle = 0.0)
	var brk_btn := _make_pad_btn("BRK", Color(0.52, 0.16, 0.16), Vector2(76, 58))
	brk_btn.button_down.connect(func(): if _vehicle: _vehicle.touch_brake = 1.0)
	brk_btn.button_up.connect(func(): if _vehicle: _vehicle.touch_brake = 0.0)
	var rev_btn := _make_pad_btn("REV", Color(0.32, 0.26, 0.14), Vector2(76, 58))
	rev_btn.button_down.connect(func(): if _vehicle: _vehicle.touch_reverse = true)
	rev_btn.button_up.connect(func(): if _vehicle: _vehicle.touch_reverse = false)
	var hb_btn := _make_pad_btn("P-BRK", Color(0.38, 0.18, 0.22), Vector2(76, 58))
	hb_btn.pressed.connect(func():
		_hb_active = not _hb_active
		if _vehicle: _vehicle.touch_handbrake = _hb_active
		hb_btn.text = "P-ON" if _hb_active else "P-BRK"
	)
	var c_lights := _make_pad_btn("LIGHTS", Color(0.24, 0.30, 0.40), Vector2(76, 50))
	c_lights.pressed.connect(func(): emit_signal("headlights_pressed"))
	var c_horn := _make_pad_btn("HORN", Color(0.42, 0.34, 0.12), Vector2(76, 50))
	c_horn.button_down.connect(func(): AudioManager.set_horn(true))
	c_horn.button_up.connect(func(): AudioManager.set_horn(false))
	var c_fire := _make_pad_btn("FIRE", Color(0.68, 0.22, 0.12), Vector2(76, 50))
	c_fire.pressed.connect(func(): emit_signal("car_fire_pressed"))
	var c_skill := _make_pad_btn("TURBO", Color(0.62, 0.46, 0.10), Vector2(76, 50))
	c_skill.pressed.connect(func(): emit_signal("skill_pressed"))
	_explore_only.append(c_fire)
	_story_hidden.append(c_skill)
	for b in [gas_btn, brk_btn, rev_btn, hb_btn, c_lights, c_horn, c_fire, c_skill]:
		crg.add_child(b)

	# --- ALWAYS-PRESENT AVATAR-SPECIFIC CONTROLLER: MAN / DOG / CAT / EAGLE ---
	_touch_avatar_root = Control.new()
	_touch_avatar_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_avatar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_avatar_root.visible = GameConfig.show_touch_controls and not _is_car_mode
	root.add_child(_touch_avatar_root)

	var walk_stick := _make_stick(_touch_avatar_root, "EAGLE CONTROLS", Color(0.40, 0.88, 0.96))
	walk_stick.moved.connect(func(v: Vector2): if _avatar: _avatar.touch_move = TouchStick.to_walk(v))
	_ctrl_badge_lbl = walk_stick.get_node("Caption")

	# Bottom-Right Avatar Action Pad: SPRINT, JUMP/FLAP, CLIMB, SIT/PERCH, FIRE, SKILL
	var av_right := PanelContainer.new()
	av_right.add_theme_stylebox_override("panel", _make_card_style(Color(0.04, 0.07, 0.10, 0.72), Color(0.95, 0.78, 0.30, 0.55)))
	av_right.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	av_right.offset_left = -454; av_right.offset_right = -182; av_right.offset_top = -170; av_right.offset_bottom = -16
	_touch_avatar_root.add_child(av_right)
	var arg := GridContainer.new(); arg.columns = 3; arg.add_theme_constant_override("h_separation", 6); arg.add_theme_constant_override("v_separation", 6); av_right.add_child(arg)

	_btn_sprint = _make_pad_btn("SPRINT\n[SHIFT]", Color(0.62, 0.42, 0.08), Vector2(80, 62))
	_btn_sprint.button_down.connect(func(): if _avatar: _avatar.touch_sprint = true)
	_btn_sprint.button_up.connect(func(): if _avatar: _avatar.touch_sprint = false)

	_btn_jump = _make_pad_btn("FLAP" if _is_eagle_mode else "JUMP", Color(0.14, 0.38, 0.68), Vector2(80, 62))
	_btn_jump.pressed.connect(func(): if _avatar: _avatar.touch_jump_pressed = true)

	_btn_climb = _make_pad_btn("CLIMB\n[E]", Color(0.14, 0.48, 0.28), Vector2(80, 62))
	_btn_climb.button_down.connect(func(): if _avatar: _avatar.touch_climb = true)
	_btn_climb.button_up.connect(func(): if _avatar: _avatar.touch_climb = false)

	_btn_sit = _make_pad_btn("PERCH" if _is_eagle_mode else "SIT", Color(0.42, 0.22, 0.56), Vector2(80, 62))
	_btn_sit.pressed.connect(func():
		if _avatar:
			var s := _avatar.toggle_sit()
			_btn_sit.modulate = Color(1.0, 0.90, 0.42) if s else Color(1, 1, 1)
	)

	_btn_fire = _make_pad_btn("FIRE\nBOLT", Color(0.72, 0.18, 0.14), Vector2(80, 62))
	_btn_fire.pressed.connect(func(): if _avatar: _avatar.trigger_fire())

	var av_skill_btn := _make_pad_btn("SKILL\n[X]", Color(0.58, 0.46, 0.10), Vector2(80, 62))
	av_skill_btn.pressed.connect(func(): emit_signal("skill_pressed"))

	for b in [_btn_sprint, _btn_jump, _btn_climb, _btn_sit, _btn_fire, av_skill_btn]:
		arg.add_child(b)
	_story_hidden.append_array([_btn_climb, _btn_sit, _btn_fire, av_skill_btn])

	# Extra Eagle Altitude Pad right above the Avatar Action Pad
	_touch_eagle_alt = Control.new()
	_touch_eagle_alt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_eagle_alt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_eagle_alt.visible = GameConfig.show_touch_controls and _is_eagle_mode
	root.add_child(_touch_eagle_alt)
	var alt_box := HBoxContainer.new()
	alt_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	alt_box.offset_left = -454; alt_box.offset_right = -182; alt_box.offset_top = -222; alt_box.offset_bottom = -176
	alt_box.add_theme_constant_override("separation", 8)
	_touch_eagle_alt.add_child(alt_box)
	var e_up := _make_pad_btn("▲ UP [F]", Color(0.12, 0.42, 0.56), Vector2(128, 42))
	e_up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e_up.button_down.connect(func(): if _avatar: _avatar.touch_ascend = 1.0)
	e_up.button_up.connect(func(): if _avatar: _avatar.touch_ascend = 0.0)
	var e_dn := _make_pad_btn("▼ DIVE [Q]", Color(0.32, 0.28, 0.46), Vector2(128, 42))
	e_dn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e_dn.button_down.connect(func(): if _avatar: _avatar.touch_ascend = -1.0)
	e_dn.button_up.connect(func(): if _avatar: _avatar.touch_ascend = 0.0)
	alt_box.add_child(e_up); alt_box.add_child(e_dn)

	# --- PAUSE MENU OVERLAY ---
	_pause_panel = PanelContainer.new()
	_pause_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.11, 0.94)))
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -178; _pause_panel.offset_right = 178; _pause_panel.offset_top = -178; _pause_panel.offset_bottom = 178
	_pause_panel.visible = false
	root.add_child(_pause_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	_pause_panel.add_child(pv)
	var ptitle := Label.new(); ptitle.text = "PAUSED — DARJEELING 3D"; ptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ptitle.add_theme_font_size_override("font_size", 18)
	pv.add_child(ptitle)

	_btn_resume = Button.new(); _btn_resume.text = "Resume"; _btn_resume.pressed.connect(func(): emit_signal("resume_pressed"))
	var btn_save := Button.new(); btn_save.text = "Save Position & Edits"; btn_save.pressed.connect(func(): emit_signal("save_pressed"))
	var btn_touch := Button.new(); btn_touch.text = "Show / Hide On-Screen Controller"
	btn_touch.pressed.connect(func():
		GameConfig.show_touch_controls = not GameConfig.show_touch_controls
		set_touch_visible(GameConfig.show_touch_controls)
	)
	var btn_menu := Button.new(); btn_menu.text = "Return to Main Menu"; btn_menu.pressed.connect(func(): emit_signal("main_menu_pressed"))
	_btn_restart_trip = Button.new(); _btn_restart_trip.text = "Restart Trip"; _btn_restart_trip.visible = false
	_btn_restart_trip.pressed.connect(func(): emit_signal("restart_trip_pressed"))
	pv.add_child(_btn_resume); pv.add_child(_btn_restart_trip); pv.add_child(btn_save); pv.add_child(btn_touch); pv.add_child(btn_menu)

	var pad_legend := Label.new()
	pad_legend.text = "Keys: WASD Move · Shift Sprint · Space Jump · E Climb\nZ Sit/Perch · J Fire · X Skill · V Avatar · C Cam · G Bird-Eye"
	pad_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pad_legend.add_theme_font_size_override("font_size", 10)
	pad_legend.modulate = Color(0.76, 0.84, 0.86)
	pv.add_child(pad_legend)

	var attr := Label.new()
	attr.text = "© OpenStreetMap contributors (ODbL)"
	attr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	attr.add_theme_font_size_override("font_size", 10)
	attr.modulate = Color(0.65, 0.72, 0.75)
	pv.add_child(attr)


## A joystick in the bottom left corner, with a small caption above it.
func _make_stick(parent: Control, caption: String, accent: Color) -> TouchStick:
	var stick := TouchStick.new()
	stick.accent = accent
	stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stick.offset_left = 26; stick.offset_right = 216; stick.offset_top = -212; stick.offset_bottom = -22
	parent.add_child(stick)
	var lbl := Label.new()
	lbl.name = "Caption"
	lbl.text = caption
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	lbl.offset_top = -20; lbl.offset_bottom = -2
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.modulate = accent
	stick.add_child(lbl)
	return stick


func _make_pad_btn(lbl: String, bg: Color, min_sz: Vector2) -> Button:
	var b := Button.new()
	b.text = lbl
	b.custom_minimum_size = min_sz
	b.add_theme_font_size_override("font_size", 12)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(bg.r, bg.g, bg.b, 0.86)
	sb.border_color = Color(0.95, 0.88, 0.62, 0.62)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(minf(1.0, bg.r + 0.14), minf(1.0, bg.g + 0.14), minf(1.0, bg.b + 0.14), 0.96)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_color_override("font_color", Color(0.98, 0.98, 0.98))
	return b
