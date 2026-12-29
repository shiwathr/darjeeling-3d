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
signal punch_pressed
signal choice_made(option: int)
signal switch_pressed

signal free_roam_pressed
signal next_mission_pressed
signal restart_mission_pressed
signal custom_action_triggered(action_id: String, pressed: bool)
signal weapon_pressed

## Phone places for the buttons, measured from the bottom right corner. The most used ones sit under the thumb.
const PHONE_RECTS := {
	"car_gas": Rect2(-126, -126, 112, 112),
	"car_brk": Rect2(-246, -126, 112, 112),
	"car_rev": Rect2(-352, -106, 98, 92),
	"car_hbrk": Rect2(-126, -208, 112, 72),
	"car_horn": Rect2(-246, -208, 112, 72),
	"car_lights": Rect2(-352, -190, 98, 74),
	"car_fire": Rect2(-352, -274, 98, 74),
	"car_skill": Rect2(-246, -290, 112, 72),
	"av_jump": Rect2(-126, -126, 112, 112),
	"av_sprint": Rect2(-246, -126, 112, 112),
	"av_fire": Rect2(-352, -106, 98, 92),
	"av_climb": Rect2(-126, -208, 112, 72),
	"av_sit": Rect2(-246, -208, 112, 72),
	"av_skill": Rect2(-352, -190, 98, 74),
	"eagle_up": Rect2(-126, -290, 112, 72),
	"eagle_dn": Rect2(-246, -290, 112, 72),
}

## Joystick and one button: on foot, RUN and JUMP stand around the large button.
const SIMPLE_RECTS := {
	"av_jump": Rect2(-160, -306, 108, 108),
	"av_sprint": Rect2(-306, -146, 108, 108),
}
const RUN_HOLD_SEC := 0.35  # A shorter tap on RUN keeps running until the joystick is let go

var _run_pressed_at: float = 0.0
var _was_simple: bool = false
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
var _custom_extra_root: Control
var _customize_mode: bool = false
var _customize_bar: PanelContainer
var _remap_panel: ControlsRemapPanel
var _bgm_panel: BgmPanel
var _gfx_panel: GraphicsSettingsPanel
var _bgm_btn: Button
var _custom_btn_registry: Dictionary = {}
var _selected_btn_id: String = ""
var _cust_id_lbl: Label
var _cust_action_opt: OptionButton
var _cust_label_edit: LineEdit
var _cust_scale_slider: HSlider
var _cust_alpha_slider: HSlider
var _cust_vis_chk: CheckButton
var _cust_ignore_ui: bool = false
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
var _wpn_btn: Button
var _taxi_btn: Button
var _btn_restart_trip: Button
var _dim: ColorRect  # Covers the controls while a window is open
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
var _main_btn: Button  # Simple controls: the only button for playing
var _main_kind: String = ""
var _main_held: bool = false
var _prompt: String = ""
var _map_window: Control
var _big_map: MinimapControl
var _map_paused_game: bool = false
var _btn_more: Button
var _btn_move: Button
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
	_was_simple = _simple()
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
			var tag := " (owner)" if OnlineManager.is_owner else ""
			_auth_status_lbl.text = "%s%s  ·  Players online: %d" % [OnlineManager.display_name, tag, maxi(1, OnlineManager.online_players.size())]
			_auth_status_lbl.modulate = Color(1.0, 0.88, 0.36) if OnlineManager.is_owner else Color(0.58, 0.96, 0.72)
		else:
			_auth_status_lbl.text = "You are playing offline. Sign in to save your chests."
			_auth_status_lbl.modulate = Color(0.84, 0.88, 0.92)
	if _auth_hud_btn != null:
		_auth_hud_btn.text = "Sign out" if OnlineManager.is_signed_in else "Sign in with Google"
	if _owner_box != null:
		_owner_box.visible = OnlineManager.is_owner
	if _chest_list_lbl != null:
		var lines: PackedStringArray = []
		lines.append("Chests to find: %d" % OnlineManager.active_chests.size())
		for c in OnlineManager.active_chests.slice(0, 6):
			var done := "  (found)" if OnlineManager.has_found_chest(String(c.get("id", ""))) else ""
			lines.append("• %s, %d points%s" % [String(c.get("name", "")), int(c.get("rewardPoints", 100)), done])
		var lb := OnlineManager.get_leaderboard()
		lines.append("")
		lines.append("Best chest hunters")
		if lb.is_empty():
			lines.append("Nobody has found a chest yet.")
		else:
			for i in range(mini(5, lb.size())):
				var row: Dictionary = lb[i]
				lines.append("%d. %s (%s): %d points" % [i + 1, String(row["displayName"]), String(row["avatarType"]).capitalize(), int(row["points"])])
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
		_skill_btn.text = GameConfig.without_keys("Skill: %s [X]" % skill_name)
	for i in range(_avatar_btns.size()):
		_avatar_btns[i].modulate = Color(1.0, 0.88, 0.36) if i == kind else Color(0.84, 0.88, 0.90)
	if _ctrl_badge_lbl != null:
		_ctrl_badge_lbl.text = label.to_upper()
	if _btn_jump != null and not ControlsManager.button_layouts.has("av_jump"):
		_btn_jump.text = "FLAP" if _is_eagle_mode else "JUMP"
	if _btn_sit != null and not ControlsManager.button_layouts.has("av_sit"):
		_btn_sit.text = "PERCH" if _is_eagle_mode else "SIT"
	if _btn_fire != null and not ControlsManager.button_layouts.has("av_fire"):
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
	if _custom_extra_root != null:
		_custom_extra_root.visible = GameConfig.show_touch_controls


func set_controller_status(connected: bool, pad_name: String) -> void:
	if _pad_lbl != null:
		_pad_lbl.visible = connected
		_pad_lbl.text = "Gamepad: %s" % (pad_name.left(18) if pad_name != "" else "connected")


func set_camera_label(label_txt: String) -> void:
	if _cam_btn != null:
		_cam_btn.text = "Camera" if GameConfig.is_phone else "Camera: %s [C]" % label_txt


func set_atmosphere_labels(t_lbl: String, w_lbl: String) -> void:
	if _time_btn != null:
		_time_btn.text = t_lbl
	if _weather_btn != null:
		_weather_btn.text = w_lbl


func set_location_info(road_name: String, elev_m: float, lat_lon: Vector2, temp_c: float = 15.0, wind_kmh: float = 10.0) -> void:
	if _road_lbl != null:
		_road_lbl.text = road_name
	if _elev_lbl != null:
		if GameConfig.is_phone:
			_elev_lbl.text = "%.0f m  ·  %.0f°C" % [elev_m, temp_c]
			return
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
		_build_btn.text = GameConfig.without_keys("Done [B]" if vis else "Build [B]")
		_build_btn.modulate = Color(0.55, 0.96, 1.0) if vis else Color(1, 1, 1)


func update_editor_selection(rec: Dictionary, total_count: int) -> void:
	if _ed_count_lbl != null:
		_ed_count_lbl.text = "Your buildings: %d" % total_count
	if _ed_sel_lbl != null:
		if rec.is_empty():
			_ed_sel_lbl.text = "Tap the ground to add a building"
		else:
			_ed_sel_lbl.text = "Selected: %s (%s, floors: %d)" % [String(rec.get("name", "")), String(rec.get("category", "")), int(rec.get("floors", 1))]


## Taxi trips use a simpler screen with larger trip text; exploring shows every tool.
func set_taxi_layout(on: bool) -> void:
	for c in _explore_only:
		c.visible = not on
	_taxi_btn.text = GameConfig.without_keys("Trip [T]" if on else "Taxi [T]")
	_mission_title.add_theme_font_size_override("font_size", (22 if on else 18) if GameConfig.is_phone else (19 if on else 15))
	_mission_detail.add_theme_font_size_override("font_size", (18 if on else 16) if GameConfig.is_phone else (15 if on else 13))
	_btn_restart_trip.visible = on


func set_story_layout() -> void:
	set_taxi_layout(true)
	_btn_restart_trip.text = "Restart mission"
	_btn_sprint.text = "RUN"
	_ctrl_badge_lbl.text = "WALK"
	for c in _story_hidden:
		c.visible = false


## The get in / get out button. An empty text hides it.
func set_action(text: String) -> void:
	_prompt = GameConfig.without_keys(text)
	_action_btn.text = _prompt
	_action_btn.visible = text != "" and not _simple()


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
	AudioManager.speak_voiceover(who, text_en, text_ne)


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


func set_zombie_mode(on: bool, wpn_lbl: String = "GUN [1]") -> void:
	if _wpn_btn != null:
		_wpn_btn.visible = on
		_wpn_btn.text = "Weapon: %s [1]" % wpn_lbl
	if _mission_title != null and _mission_detail != null and not on:
		_mission_title.text = "Explore Darjeeling"
		_mission_detail.text = "Free drive or pick a mode"


func show_zombie_result(cleared: bool, wave: int, kills: int, zone_name: String) -> void:
	_result_title.text = "Wave %d Cleared!" % wave if cleared else "Zone Overrun!"
	_result_lbl.text = "%s\nZombies eliminated: %d\nArea: %s" % [
		"Darjeeling sector secured!" if cleared else "Zombies breached the protected perimeter.",
		kills,
		zone_name,
	]
	var actions := [["Next Wave %d" % (wave + 1), next_mission_pressed]] if cleared else [["Retry Defense", restart_mission_pressed]]
	actions.append_array([["Free Roam", free_roam_pressed], ["Main Menu", main_menu_pressed]])
	_show_result(actions)


## A story decision. Nothing has focus, so a held key can't pick by accident.
func show_choice(choice: Dictionary) -> void:
	_result_title.text = String(choice.get("title", "Your choice"))
	_result_lbl.text = "%s\n%s" % [choice["ask"][0], choice["ask"][1]]
	_dialogue_card.visible = false
	AudioManager.stop_voiceover()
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
	AudioManager.stop_voiceover()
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
		_toast_lbl.text = GameConfig.without_keys(msg)
		_toast_lbl.visible = true
		_toast_timer = 3.2


## Releases every on-screen control. A call can take the screen away without the fingers ever being lifted.
func let_go() -> void:
	for id in _custom_btn_registry:
		_dispatch_custom_action(String(_custom_btn_registry[id]["action_id"]), false)
	_release_main()
	if _avatar != null:
		_avatar.stop_input()
	if _vehicle != null:
		_vehicle.touch_throttle = 0.0
		_vehicle.touch_brake = 0.0
		_vehicle.touch_steer = 0.0
		_vehicle.touch_reverse = false


## For the back button. True when a window was closed, or when a question has to be answered first.
func close_top_window() -> bool:
	if is_map_open():
		close_map()
		return true
	if _customize_mode:
		set_customize_mode(false)
		return true
	for panel in [_bgm_panel, _remap_panel]:
		if panel != null and panel.visible:
			panel.close_panel()
			return true
	if _chests_panel.visible:
		_chests_panel.visible = false
		return true
	return _result_panel != null and _result_panel.visible


func set_paused(paused: bool) -> void:
	if _pause_panel != null:
		_pause_panel.visible = paused
		if paused and GameConfig.is_phone:
			_fit_height(_pause_panel)
		if paused and _btn_resume != null:
			_btn_resume.grab_focus()


func set_touch_visible(vis: bool) -> void:
	if _touch_car_root != null:
		_touch_car_root.visible = vis and _is_car_mode
	if _touch_avatar_root != null:
		_touch_avatar_root.visible = vis and not _is_car_mode
	if _touch_eagle_alt != null:
		_touch_eagle_alt.visible = vis and _is_eagle_mode
	if _custom_extra_root != null:
		_custom_extra_root.visible = vis


func _simple() -> bool:
	return GameConfig.is_phone and GameConfig.simple_controls


func _is_person() -> bool:
	return not _is_car_mode and _avatar != null and _avatar.kind == AvatarController.Kind.MAN


## RUN: hold it, or tap it once and keep running until the joystick is let go.
func _press_run(pressed: bool) -> void:
	if _avatar == null:
		return
	var now := float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
	if pressed:
		_run_pressed_at = now
		_avatar.touch_sprint = not _avatar.touch_sprint
	elif not _is_person() or now - _run_pressed_at > RUN_HOLD_SEC or _avatar.touch_stick == Vector2.ZERO:
		_avatar.touch_sprint = false


## Decides what the one button does right now.
func _update_main_btn() -> void:
	var on := _simple() and GameConfig.show_touch_controls and _vehicle != null
	if _simple() != _was_simple:
		_was_simple = _simple()
		_reapply_all_btn_layouts()
	_main_btn.visible = on
	if not on:
		return
	for id in _custom_btn_registry:
		_custom_btn_registry[id]["btn"].visible = id in SIMPLE_RECTS and _is_person()
	_custom_extra_root.visible = false
	var kind := "horn"
	if _prompt != "":
		kind = "action"
	elif _is_eagle_mode:
		kind = "fly"
	elif not _is_car_mode:
		kind = "jump" if _avatar != null and not _avatar.can_punch() else "punch"
	if _is_eagle_mode:
		_avatar.touch_ascend = 1.0 if _main_held and kind == "fly" else -0.12  # Sinks slowly when let go
	if kind != _main_kind:
		_release_main()
		_main_kind = kind
		var color: Color = {"action": Color(0.66, 0.46, 0.05), "horn": Color(0.36, 0.31, 0.14), "fly": Color(0.12, 0.42, 0.56), "jump": Color(0.14, 0.38, 0.68), "punch": Color(0.60, 0.17, 0.14)}[kind]
		_style_pad_btn(_main_btn, color, false, false)
		for state in ["normal", "hover", "pressed"]:
			_main_btn.get_theme_stylebox(state).set_corner_radius_all(76)
	_main_btn.text = _prompt if kind == "action" else {"horn": "HORN", "fly": "FLY UP", "jump": "JUMP", "punch": "PUNCH"}[kind]


func _press_main() -> void:
	_main_held = true
	match _main_kind:
		"action": action_pressed.emit()
		"horn": AudioManager.set_horn(true)
		"jump": _avatar.touch_jump_pressed = true
		"punch": punch_pressed.emit()


func _release_main() -> void:
	if _main_held and _main_kind == "horn":
		AudioManager.set_horn(false)
	_main_held = false


## Simple controls: up is gas, down brakes and then reverses.
func _drive_with_stick(v: Vector2) -> void:
	if _vehicle == null:
		return
	_vehicle.touch_steer = -v.x
	if _simple():
		_vehicle.touch_throttle = clampf((v.y - 0.12) / 0.5, 0.0, 1.0)
		_vehicle.touch_brake = clampf((-v.y - 0.3) / 0.45, 0.0, 1.0)


func set_simple_controls(on: bool) -> void:
	let_go()
	GameConfig.simple_controls = on
	SaveManager.save_settings()
	_reapply_all_btn_layouts()
	if _avatar != null and _avatar.is_ordinary:
		for c in _story_hidden:
			c.visible = false
	set_touch_visible(GameConfig.show_touch_controls)
	_action_btn.visible = _prompt != "" and not on
	_btn_more.text = "Show more buttons" if on else "Fewer buttons"
	_btn_move.visible = not on


func is_map_open() -> bool:
	return _map_window.visible


## The game waits while the player reads the map.
func open_map() -> void:
	if is_map_open():
		return
	let_go()
	process_mode = Node.PROCESS_MODE_ALWAYS  # The map still needs touches while the game waits
	_map_paused_game = not get_tree().paused
	get_tree().paused = true
	_map_window.visible = true
	_big_map.open_from(minimap)


func close_map() -> void:
	if not is_map_open():
		return
	_map_window.visible = false
	if _map_paused_game:
		get_tree().paused = false


func _build_map(root: Control) -> void:
	_map_window = Control.new()
	_map_window.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_window.visible = false
	root.add_child(_map_window)
	_big_map = MinimapControl.new()
	_big_map.full = true
	_big_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_window.add_child(_big_map)
	var side := VBoxContainer.new()
	side.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	side.offset_left = -154; side.offset_right = -14; side.offset_top = 14
	side.add_theme_constant_override("separation", 10)
	_map_window.add_child(side)
	for b in [["Close", close_map], ["+", _big_map.zoom_in], ["−", _big_map.zoom_out], ["Find me", _big_map.show_player]]:
		var btn := _menu_button(b[0], b[1])
		btn.custom_minimum_size = Vector2(140, 64)
		side.add_child(btn)
	minimap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	minimap.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed and not _customize_mode:
			open_map()
	)


func _process(delta: float) -> void:
	_update_main_btn()
	if _avatar != null:
		_btn_sprint.self_modulate = Color(1.5, 1.35, 0.9) if _avatar.touch_sprint else Color.WHITE
	_dim.visible = _pause_panel.visible or _result_panel.visible or _remap_panel.visible or _bgm_panel.visible or (GameConfig.is_phone and _chests_panel.visible)
	TouchStick.locked = _dim.visible or _customize_mode or _map_window.visible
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
		_gear_lbl.text = _pace_label() if _avatar.kind == AvatarController.Kind.MAN else _avatar.get_kind_label().to_upper()
		var cd_pct := 100.0 if _avatar.skill_cooldown <= 0.0 else (1.0 - _avatar.skill_cooldown / maxf(0.1, _avatar.skill_max_cooldown)) * 100.0
		_rpm_bar.value = cd_pct


func _pace_label() -> String:
	match _avatar.human.state:
		HumanMovement.State.RUN: return "RUN"
		HumanMovement.State.SPRINT: return "SPRINT"
		HumanMovement.State.JUMP, HumanMovement.State.FALL: return "JUMP"
	return "WALK"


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
	root.theme = UiTheme.make()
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
	zoom_row.name = "Zoom"
	map_box.add_child(zoom_row)

	_chests_btn = Button.new()
	_chests_btn.text = "Treasure chests [K]"
	_chests_btn.modulate = Color(1.0, 0.90, 0.42)
	_chests_btn.custom_minimum_size = Vector2(176, 28)
	_chests_btn.pressed.connect(func(): emit_signal("chests_pressed"))
	map_box.add_child(_chests_btn)
	_explore_only.append(_chests_btn)

	_pad_lbl = Label.new()
	_pad_lbl.text = "Gamepad connected"
	_pad_lbl.add_theme_font_size_override("font_size", 13)
	_pad_lbl.modulate = Color(0.58, 0.94, 0.66)
	_pad_lbl.visible = false
	map_box.add_child(_pad_lbl)

	# --- TOP CENTER: Location, Climate & Mission Banner ---
	var top_center := PanelContainer.new()
	top_center.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.09, 0.12, 0.80)))
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The card, the dialogue and short messages share one column, so they can't cover each other
	var top_stack := VBoxContainer.new()
	top_stack.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_stack.offset_left = 208 if GameConfig.is_phone else 240
	top_stack.offset_right = -256 if GameConfig.is_phone else -324
	top_stack.offset_top = 14
	top_stack.add_theme_constant_override("separation", 8)
	top_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_stack)
	top_stack.add_child(top_center)

	var tc_v := VBoxContainer.new()
	tc_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center.add_child(tc_v)
	_road_lbl = Label.new(); _road_lbl.text = "Hill Cart Road"; _road_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_road_lbl.add_theme_font_size_override("font_size", 15)
	_elev_lbl = Label.new(); _elev_lbl.text = "2076 m | Darjeeling Town"; _elev_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_elev_lbl.add_theme_font_size_override("font_size", 13)
	_elev_lbl.modulate = Color(0.84, 0.88, 0.90)
	_mission_title = Label.new(); _mission_title.text = "Free Drive"; _mission_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mission_title.add_theme_font_size_override("font_size", 13)
	_mission_title.modulate = Color(0.96, 0.80, 0.34)
	_mission_detail = Label.new(); _mission_detail.text = "Explore Darjeeling freely"; _mission_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mission_detail.add_theme_font_size_override("font_size", 13)
	for l in [_road_lbl, _mission_title, _mission_detail]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tc_v.add_child(_road_lbl); tc_v.add_child(_elev_lbl); tc_v.add_child(_mission_title); tc_v.add_child(_mission_detail)
	_explore_only.append(_elev_lbl)

	# --- TOP RIGHT: Quick Utility Bar ---
	var tr_panel := VBoxContainer.new()
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.offset_left = -310; tr_panel.offset_right = -14; tr_panel.offset_top = 14
	tr_panel.name = "Tools"
	root.add_child(tr_panel)

	var row1 := HBoxContainer.new()
	_cam_btn = Button.new(); _cam_btn.text = "Camera: Chase [C]"; _cam_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cam_btn.pressed.connect(func(): emit_signal("camera_pressed"))
	var pause_btn := Button.new(); pause_btn.text = "Menu"; pause_btn.custom_minimum_size = Vector2(62, 30)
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

	var row4 := HBoxContainer.new()
	var cust_btn := Button.new(); cust_btn.text = "Move buttons"; cust_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cust_btn.pressed.connect(func(): set_customize_mode(not _customize_mode))
	var bind_btn := Button.new(); bind_btn.text = "Keys"; bind_btn.custom_minimum_size = Vector2(72, 0)
	bind_btn.pressed.connect(func(): if _remap_panel: _remap_panel.open_panel())
	_bgm_btn = Button.new(); _bgm_btn.text = "♪ Music"; _bgm_btn.custom_minimum_size = Vector2(62, 0)
	_bgm_btn.pressed.connect(func(): toggle_bgm_panel())
	row4.add_child(cust_btn); row4.add_child(bind_btn); row4.add_child(_bgm_btn)
	tr_panel.add_child(row4)

	# --- BOTTOM CENTER: Avatar Switcher & Skill Bar ---
	var av_bar := PanelContainer.new()
	av_bar.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.12, 0.84)))
	av_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	av_bar.offset_left = -225; av_bar.offset_right = 225; av_bar.offset_top = -84; av_bar.offset_bottom = -12
	av_bar.name = "Avatars"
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

	var skill_row := HBoxContainer.new()
	skill_row.add_theme_constant_override("separation", 6)
	_skill_btn = Button.new()
	_skill_btn.text = "Skill: Turbo Horn [X]"
	_skill_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skill_btn.custom_minimum_size = Vector2(0, 26)
	_skill_btn.pressed.connect(func(): emit_signal("skill_pressed"))
	skill_row.add_child(_skill_btn)

	_wpn_btn = Button.new()
	_wpn_btn.text = "Weapon: GUN [1]"
	_wpn_btn.custom_minimum_size = Vector2(148, 26)
	_wpn_btn.modulate = Color(1.0, 0.72, 0.42)
	_wpn_btn.visible = false
	_wpn_btn.pressed.connect(func(): emit_signal("weapon_pressed"))
	skill_row.add_child(_wpn_btn)
	av_v.add_child(skill_row)

	# --- BOTTOM RIGHT: Speedometer & Gear / Avatar Gauge ---
	var gauge := PanelContainer.new()
	gauge.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.11, 0.84)))
	gauge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	gauge.offset_left = -168; gauge.offset_right = -16; gauge.offset_top = -116; gauge.offset_bottom = -14
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge.name = "Gauge"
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
	var kmh_lbl := Label.new(); kmh_lbl.text = "KM/H"; kmh_lbl.add_theme_font_size_override("font_size", 13)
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
	_editor_panel.offset_left = -310; _editor_panel.offset_right = -14; _editor_panel.offset_top = -170; _editor_panel.offset_bottom = 175
	_editor_panel.visible = false
	root.add_child(_editor_panel)

	var ev := _scroll_body(_editor_panel)
	var et := Label.new(); et.text = "BUILD MODE"
	et.add_theme_font_size_override("font_size", 13); et.modulate = Color(0.45, 0.92, 1.0)
	ev.add_child(_title_row(et, func(): emit_signal("build_mode_pressed")))

	_ed_sel_lbl = Label.new(); _ed_sel_lbl.text = "Tap the ground to add a building"
	_ed_sel_lbl.add_theme_font_size_override("font_size", 13); _ed_sel_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	ev.add_child(_ed_sel_lbl)

	_ed_count_lbl = Label.new(); _ed_count_lbl.text = "Your buildings: 0"
	_ed_count_lbl.add_theme_font_size_override("font_size", 13); _ed_count_lbl.modulate = Color(0.84, 0.90, 0.94)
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
	var fm := Button.new(); fm.custom_minimum_size.x = 64; fm.text = "−"; fm.pressed.connect(func():
		if _editor: _editor.next_floors = maxi(1, _editor.next_floors - 1); _ed_floors_lbl.text = "Floors: %d" % _editor.next_floors
	)
	_ed_floors_lbl = Label.new(); _ed_floors_lbl.text = "Floors: 3"; _ed_floors_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _ed_floors_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var fp := Button.new(); fp.custom_minimum_size.x = 64; fp.text = "+"; fp.pressed.connect(func():
		if _editor: _editor.next_floors = mini(10, _editor.next_floors + 1); _ed_floors_lbl.text = "Floors: %d" % _editor.next_floors
	)
	fl_row.add_child(fm); fl_row.add_child(_ed_floors_lbl); fl_row.add_child(fp)
	ev.add_child(fl_row)

	_ed_roof_btn = Button.new(); _ed_roof_btn.text = "Roof: Sloping tin"
	_ed_roof_btn.pressed.connect(func():
		if _editor == null: return
		_editor.next_roof_style = "flat_terrace" if _editor.next_roof_style == "pitched" else "pitched"
		_ed_roof_btn.text = "Roof: %s" % ("Sloping tin" if _editor.next_roof_style == "pitched" else "Flat terrace")
	)
	ev.add_child(_ed_roof_btn)

	var ed_acts1 := HBoxContainer.new()
	var b_rot := Button.new(); b_rot.text = "Turn"; b_rot.pressed.connect(func(): emit_signal("editor_action", "rotate"))
	var b_col := Button.new(); b_col.text = "Colour"; b_col.pressed.connect(func(): emit_signal("editor_action", "color"))
	var b_rf := Button.new(); b_rf.text = "Roof"; b_rf.pressed.connect(func(): emit_signal("editor_action", "roof"))
	ed_acts1.add_child(b_rot); ed_acts1.add_child(b_col); ed_acts1.add_child(b_rf)
	ev.add_child(ed_acts1)

	var ed_acts2 := HBoxContainer.new()
	var b_fh := Button.new(); b_fh.text = "+ Floor"; b_fh.pressed.connect(func(): emit_signal("editor_action", "floor_up"))
	var b_fl := Button.new(); b_fl.text = "− Floor"; b_fl.pressed.connect(func(): emit_signal("editor_action", "floor_down"))
	var b_del := Button.new(); b_del.text = "Delete"; b_del.modulate = Color(1.0, 0.56, 0.56)
	b_del.pressed.connect(func(): emit_signal("editor_action", "delete"))
	ed_acts2.add_child(b_fh); ed_acts2.add_child(b_fl); ed_acts2.add_child(b_del)
	ev.add_child(ed_acts2)

	var ed_acts3 := HBoxContainer.new()
	var b_sv := Button.new(); b_sv.text = "Save"; b_sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sv.pressed.connect(func(): emit_signal("editor_save_pressed"))
	var b_ex := Button.new(); b_ex.text = "Copy data"
	b_ex.pressed.connect(func(): emit_signal("editor_export_pressed"))
	ed_acts3.add_child(b_sv); ed_acts3.add_child(b_ex)
	ev.add_child(ed_acts3)

	# --- CHEST HUNT, LEADERBOARD & GOOGLE LOGIN PANEL ---
	_chests_panel = PanelContainer.new()
	_chests_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.09, 0.12, 0.94), Color(0.98, 0.80, 0.28, 0.78)))
	_chests_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_chests_panel.offset_left = 14; _chests_panel.offset_right = 350; _chests_panel.offset_top = -130; _chests_panel.offset_bottom = 220
	_chests_panel.visible = false
	root.add_child(_chests_panel)

	var cv := _scroll_body(_chests_panel)
	var ct := Label.new(); ct.text = "TREASURE CHESTS"
	ct.add_theme_font_size_override("font_size", 14); ct.modulate = Color(1.0, 0.86, 0.32)
	cv.add_child(_title_row(ct, func(): emit_signal("chests_pressed")))

	_auth_status_lbl = Label.new()
	_auth_status_lbl.add_theme_font_size_override("font_size", 13)
	_auth_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	cv.add_child(_auth_status_lbl)

	_auth_hud_btn = Button.new(); _auth_hud_btn.text = "Sign in with Google"
	_auth_hud_btn.pressed.connect(func(): emit_signal("google_auth_pressed"))
	cv.add_child(_auth_hud_btn)
	_auth_hud_btn.visible = not GraphicsManager.on_android

	_chest_list_lbl = Label.new()
	_chest_list_lbl.add_theme_font_size_override("font_size", 13)
	_chest_list_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	cv.add_child(_chest_list_lbl)

	_owner_box = VBoxContainer.new()
	_owner_box.add_theme_constant_override("separation", 4)
	cv.add_child(_owner_box)
	var o_lbl := Label.new(); o_lbl.text = "Owner tools"
	o_lbl.add_theme_font_size_override("font_size", 13); o_lbl.modulate = Color(1.0, 0.82, 0.34)
	_owner_box.add_child(o_lbl)
	_chest_name_edit = LineEdit.new(); _chest_name_edit.placeholder_text = "Chest name..."
	_chest_hint_edit = LineEdit.new(); _chest_hint_edit.placeholder_text = "Clue / hint..."
	_owner_box.add_child(_chest_name_edit); _owner_box.add_child(_chest_hint_edit)
	var o_row := HBoxContainer.new()
	var b_hide := Button.new(); b_hide.text = "Hide a chest here"; b_hide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hide.pressed.connect(func():
		emit_signal("owner_spawn_chest_pressed", _chest_name_edit.text, _chest_hint_edit.text, 150)
		_chest_name_edit.text = ""; _chest_hint_edit.text = ""
	)
	var b_seed := Button.new(); b_seed.text = "Add 6 chests"
	b_seed.pressed.connect(func(): emit_signal("owner_seed_chests_pressed"))
	o_row.add_child(b_hide); o_row.add_child(b_seed)
	_owner_box.add_child(o_row)

	# --- PASSENGER DIALOGUE ---
	_dialogue_card = PanelContainer.new()
	_dialogue_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.12, 0.90), Color(0.98, 0.80, 0.28, 0.78)))
	_dialogue_card.custom_minimum_size.x = 440 if GameConfig.is_phone else 520
	_dialogue_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dialogue_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_card.visible = false
	top_stack.add_child(_dialogue_card)
	_dialogue_lbl = Label.new()
	_dialogue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_lbl.add_theme_font_size_override("font_size", 19 if GameConfig.is_phone else 16)
	_dialogue_card.add_child(_dialogue_lbl)

	# --- TRIP RESULT ---
	_result_panel = PanelContainer.new()
	_result_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.12, 0.95), Color(0.98, 0.80, 0.28, 0.9)))
	_result_panel.set_anchors_preset(Control.PRESET_CENTER)
	_result_panel.offset_left = -230; _result_panel.offset_right = 230; _result_panel.offset_top = -30; _result_panel.offset_bottom = 180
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
	for i in range(4):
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
	for b in _result_btns.slice(1):
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_row.add_child(b)

	# --- STORY: WANTED STARS, CAUGHT METER AND GET IN / OUT ---
	_wanted_lbl = Label.new()
	_wanted_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_wanted_lbl.offset_left = -266; _wanted_lbl.offset_right = -14; _wanted_lbl.offset_top = 108
	_wanted_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wanted_lbl.add_theme_font_size_override("font_size", 34)
	_wanted_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.22))
	_wanted_lbl.add_theme_constant_override("outline_size", 6)
	_wanted_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_wanted_lbl.visible = false
	root.add_child(_wanted_lbl)
	_caught_bar = ProgressBar.new()
	_caught_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_caught_bar.offset_left = -174; _caught_bar.offset_right = -14; _caught_bar.offset_top = 158; _caught_bar.offset_bottom = 172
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
	_main_btn = _make_pad_btn("", Color(0.36, 0.31, 0.14), Vector2(152, 152))
	_place(_main_btn, Control.PRESET_BOTTOM_RIGHT, Rect2(-184, -184, 152, 152))
	_main_btn.focus_mode = Control.FOCUS_NONE
	_main_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_main_btn.add_theme_font_size_override("font_size", 20)
	_main_btn.visible = false
	_main_btn.button_down.connect(_press_main)
	_main_btn.button_up.connect(_release_main)
	root.add_child(_main_btn)

	_switch_btn = _make_pad_btn("SWITCH\n[TAB]", Color(0.20, 0.30, 0.46), Vector2(96, 46))
	_switch_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_switch_btn.offset_left = -110; _switch_btn.offset_right = -14; _switch_btn.offset_top = 182; _switch_btn.offset_bottom = 228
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
	_toast_lbl.custom_minimum_size.x = 440
	_toast_lbl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_lbl.add_theme_stylebox_override("normal", _make_card_style(Color(0.05, 0.08, 0.12, 0.80)))
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 17)
	_toast_lbl.modulate = Color(1.0, 0.92, 0.56)
	_toast_lbl.visible = false
	top_stack.add_child(_toast_lbl)

	# --- ALWAYS-PRESENT CUSTOMIZABLE CONTROLLER: CAR (keeps PR #3 TouchStick!) ---
	_touch_car_root = Control.new()
	_touch_car_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_car_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_car_root.visible = GameConfig.show_touch_controls and _is_car_mode
	root.add_child(_touch_car_root)

	var steer_stick := _make_stick(_touch_car_root, "STEER", Color(0.95, 0.78, 0.30))
	steer_stick.moved.connect(_drive_with_stick)

	_create_custom_btn("car_gas",    _touch_car_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-520, -90, 78, 66),  "throttle",     "GAS",    Color(0.14, 0.44, 0.24))
	_create_custom_btn("car_brk",    _touch_car_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-434, -90, 78, 66),  "brake",        "BRAKE",  Color(0.52, 0.16, 0.16))
	_create_custom_btn("car_rev",    _touch_car_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-348, -90, 78, 66),  "reverse",      "REVERSE", Color(0.32, 0.26, 0.14))
	_create_custom_btn("car_hbrk",   _touch_car_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-262, -90, 78, 66),  "handbrake",    "PARK",   Color(0.38, 0.18, 0.22))
	_create_custom_btn("car_lights", _touch_car_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-520, -156, 78, 56), "headlights",   "LIGHTS", Color(0.24, 0.30, 0.40))
	_create_custom_btn("car_horn",   _touch_car_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-434, -156, 78, 56), "horn",         "HORN",   Color(0.42, 0.34, 0.12))
	var c_fire  := _create_custom_btn("car_fire",  _touch_car_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-348, -156, 78, 56), "avatar_fire",  "FIRE",  Color(0.68, 0.22, 0.12))
	var c_skill := _create_custom_btn("car_skill", _touch_car_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-262, -156, 78, 56), "avatar_skill", "TURBO", Color(0.62, 0.46, 0.10))
	_explore_only.append(c_fire)
	_story_hidden.append(c_skill)

	# --- ALWAYS-PRESENT CUSTOMIZABLE CONTROLLER: MAN / DOG / CAT / EAGLE (keeps PR #3 TouchStick!) ---
	_touch_avatar_root = Control.new()
	_touch_avatar_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_avatar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_avatar_root.visible = GameConfig.show_touch_controls and not _is_car_mode
	root.add_child(_touch_avatar_root)

	var walk_stick := _make_stick(_touch_avatar_root, "EAGLE CONTROLS", Color(0.40, 0.88, 0.96))
	walk_stick.moved.connect(func(v: Vector2):
		if _avatar:
			_avatar.touch_stick = v
			if _simple() and not _is_person():
				_avatar.touch_sprint = v.length() > 0.95  # All the way out runs
			elif v == Vector2.ZERO:
				_avatar.touch_sprint = false
	)
	_ctrl_badge_lbl = walk_stick.get_node("Caption")

	_btn_sprint = _create_custom_btn("av_sprint", _touch_avatar_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-452, -164, 84, 66), "avatar_sprint", "SPRINT", Color(0.62, 0.42, 0.08))
	_btn_jump   = _create_custom_btn("av_jump",   _touch_avatar_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-360, -164, 84, 66), "avatar_jump",   "FLAP" if _is_eagle_mode else "JUMP", Color(0.14, 0.38, 0.68))
	_btn_climb  = _create_custom_btn("av_climb",  _touch_avatar_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-268, -164, 84, 66), "avatar_climb",  "CLIMB",  Color(0.14, 0.48, 0.28))
	_btn_sit    = _create_custom_btn("av_sit",    _touch_avatar_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-452, -90, 84, 66),  "avatar_sit",    "PERCH" if _is_eagle_mode else "SIT", Color(0.42, 0.22, 0.56))
	_btn_fire   = _create_custom_btn("av_fire",   _touch_avatar_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-360, -90, 84, 66),  "avatar_fire",   "FIRE",   Color(0.72, 0.18, 0.14))
	var av_skill_btn := _create_custom_btn("av_skill", _touch_avatar_root, Control.PRESET_BOTTOM_RIGHT, Rect2(-268, -90, 84, 66), "avatar_skill", "SKILL", Color(0.58, 0.46, 0.10))
	_story_hidden.append_array([_btn_climb, _btn_sit, _btn_fire, av_skill_btn])

	# Extra Eagle Altitude Pad right above Avatar Action Pad
	_touch_eagle_alt = Control.new()
	_touch_eagle_alt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_eagle_alt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_eagle_alt.visible = GameConfig.show_touch_controls and _is_eagle_mode
	root.add_child(_touch_eagle_alt)
	_create_custom_btn("eagle_up", _touch_eagle_alt, Control.PRESET_BOTTOM_RIGHT, Rect2(-452, -218, 130, 46), "avatar_up",   "▲ UP",   Color(0.12, 0.42, 0.56))
	_create_custom_btn("eagle_dn", _touch_eagle_alt, Control.PRESET_BOTTOM_RIGHT, Rect2(-314, -218, 130, 46), "avatar_down", "▼ DIVE", Color(0.32, 0.28, 0.46))

	# Extra User-Added Custom Assignable Floating Buttons (up to 4)
	_custom_extra_root = Control.new()
	_custom_extra_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_custom_extra_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_custom_extra_root.visible = GameConfig.show_touch_controls
	root.add_child(_custom_extra_root)
	_rebuild_extra_custom_buttons()

	# --- CUSTOMIZE BUTTONS INSPECTOR BAR (top-center when editing layout) ---
	_customize_bar = PanelContainer.new()
	_customize_bar.add_theme_stylebox_override("panel", _make_card_style(Color(0.03, 0.06, 0.10, 0.96), Color(0.30, 0.92, 1.0, 0.88)))
	_customize_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_customize_bar.offset_left = -450; _customize_bar.offset_right = 450; _customize_bar.offset_top = 132; _customize_bar.offset_bottom = 248
	_customize_bar.visible = false
	root.add_child(_customize_bar)

	var cbv := VBoxContainer.new(); cbv.add_theme_constant_override("separation", 6); _customize_bar.add_child(cbv)
	var cb_top := HBoxContainer.new(); cb_top.add_theme_constant_override("separation", 8); cbv.add_child(cb_top)
	_cust_id_lbl = Label.new()
	_cust_id_lbl.text = "Drag a button to move it"
	_cust_id_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cust_id_lbl.add_theme_font_size_override("font_size", 13)
	_cust_id_lbl.modulate = Color(0.45, 0.95, 1.0)
	cb_top.add_child(_cust_id_lbl)
	var b_add_c := Button.new(); b_add_c.text = "Add button"
	b_add_c.pressed.connect(func():
		var created := ControlsManager.add_custom_button("camera_switch")
		if not created.is_empty():
			_rebuild_extra_custom_buttons()
			_select_custom_btn(String(created["id"]))
			show_toast("Button added. Drag it, then choose what it does")
		else:
			show_toast("You can add up to 4 buttons")
	)
	var b_keys := Button.new(); b_keys.text = "Keys"
	b_keys.pressed.connect(func(): if _remap_panel: _remap_panel.open_panel())
	var b_rst_l := Button.new(); b_rst_l.text = "Reset"
	b_rst_l.pressed.connect(func():
		ControlsManager.reset_layout_defaults()
		_rebuild_extra_custom_buttons()
		_reapply_all_btn_layouts()
		show_toast("Buttons are back in their usual places")
	)
	var b_done := Button.new(); b_done.text = "Save"; b_done.modulate = Color(0.55, 1.0, 0.65)
	b_done.pressed.connect(func():
		ControlsManager.save_controls()
		set_customize_mode(false)
		show_toast("Buttons saved")
	)
	for hb in [b_add_c, b_keys, b_rst_l, b_done]:
		cb_top.add_child(hb)

	var cb_row := HBoxContainer.new(); cb_row.add_theme_constant_override("separation", 8); cbv.add_child(cb_row)
	var act_lbl := Label.new(); act_lbl.text = "Action:"; act_lbl.add_theme_font_size_override("font_size", 13); cb_row.add_child(act_lbl)
	_cust_action_opt = OptionButton.new(); _cust_action_opt.custom_minimum_size = Vector2(150, 26)
	for entry in ControlsManager.ACTION_CATALOG:
		_cust_action_opt.add_item(String(entry["label"]))
		_cust_action_opt.set_item_metadata(_cust_action_opt.item_count - 1, String(entry["id"]))
	_cust_action_opt.item_selected.connect(func(idx: int):
		if _cust_ignore_ui or _selected_btn_id == "": return
		var aid := String(_cust_action_opt.get_item_metadata(idx))
		var meta := ControlsManager.get_action_meta(aid)
		_cust_label_edit.text = String(meta["short"])
		_save_selected_btn_edit(aid, String(meta["short"]), _cust_scale_slider.value, _cust_alpha_slider.value, _cust_vis_chk.button_pressed)
	)
	cb_row.add_child(_cust_action_opt)

	var l_lbl := Label.new(); l_lbl.text = "Label:"; l_lbl.add_theme_font_size_override("font_size", 13); cb_row.add_child(l_lbl)
	_cust_label_edit = LineEdit.new(); _cust_label_edit.custom_minimum_size = Vector2(96, 26); _cust_label_edit.max_length = 16
	_cust_label_edit.text_submitted.connect(func(nt: String):
		if _selected_btn_id == "": return
		var aid := String(_cust_action_opt.get_item_metadata(_cust_action_opt.selected))
		_save_selected_btn_edit(aid, nt, _cust_scale_slider.value, _cust_alpha_slider.value, _cust_vis_chk.button_pressed)
	)
	cb_row.add_child(_cust_label_edit)

	var s_lbl := Label.new(); s_lbl.text = "Size:"; s_lbl.add_theme_font_size_override("font_size", 13); cb_row.add_child(s_lbl)
	_cust_scale_slider = HSlider.new(); _cust_scale_slider.min_value = 0.65; _cust_scale_slider.max_value = 1.80; _cust_scale_slider.step = 0.05; _cust_scale_slider.value = 1.0; _cust_scale_slider.custom_minimum_size = Vector2(88, 22)
	_cust_scale_slider.value_changed.connect(func(val: float):
		if _cust_ignore_ui or _selected_btn_id == "": return
		var aid := String(_cust_action_opt.get_item_metadata(_cust_action_opt.selected))
		_save_selected_btn_edit(aid, _cust_label_edit.text, val, _cust_alpha_slider.value, _cust_vis_chk.button_pressed)
	)
	cb_row.add_child(_cust_scale_slider)

	var o_lbl2 := Label.new(); o_lbl2.text = "Fade:"; o_lbl2.add_theme_font_size_override("font_size", 13); cb_row.add_child(o_lbl2)
	_cust_alpha_slider = HSlider.new(); _cust_alpha_slider.min_value = 0.25; _cust_alpha_slider.max_value = 1.0; _cust_alpha_slider.step = 0.05; _cust_alpha_slider.value = 0.88; _cust_alpha_slider.custom_minimum_size = Vector2(78, 22)
	_cust_alpha_slider.value_changed.connect(func(val: float):
		if _cust_ignore_ui or _selected_btn_id == "": return
		var aid := String(_cust_action_opt.get_item_metadata(_cust_action_opt.selected))
		_save_selected_btn_edit(aid, _cust_label_edit.text, _cust_scale_slider.value, val, _cust_vis_chk.button_pressed)
	)
	cb_row.add_child(_cust_alpha_slider)

	_cust_vis_chk = CheckButton.new(); _cust_vis_chk.text = "Show"
	_cust_vis_chk.toggled.connect(func(v_on: bool):
		if _cust_ignore_ui or _selected_btn_id == "": return
		var aid := String(_cust_action_opt.get_item_metadata(_cust_action_opt.selected))
		_save_selected_btn_edit(aid, _cust_label_edit.text, _cust_scale_slider.value, _cust_alpha_slider.value, v_on)
	)
	cb_row.add_child(_cust_vis_chk)

	# --- LIVE KEY & JOYSTICK REMAPPER MODAL ---
	_remap_panel = ControlsRemapPanel.new()
	root.add_child(_remap_panel)

	# --- NEPALI BGM PLAYER MODAL ---
	_bgm_panel = BgmPanel.new(false)
	root.add_child(_bgm_panel)
	_gfx_panel = load("res://scripts/ui/graphics_settings_panel.gd").new()
	root.add_child(_gfx_panel)
	var bgm_node := get_node_or_null("/root/BgmManager")
	if bgm_node != null:
		var on_track := func(_title: String, _sub: String):
			if _bgm_btn != null:
				_bgm_btn.modulate = Color(1.0, 0.88, 0.40) if bool(bgm_node.call("is_playing")) else Color(1, 1, 1)
		bgm_node.track_changed.connect(on_track)
		tree_exiting.connect(func():
			if bgm_node.track_changed.is_connected(on_track):
				bgm_node.track_changed.disconnect(on_track)
		)

	# --- PAUSE MENU OVERLAY ---
	_pause_panel = PanelContainer.new()
	_pause_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.05, 0.08, 0.11, 0.94)))
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -182; _pause_panel.offset_right = 182; _pause_panel.offset_top = -244; _pause_panel.offset_bottom = 244
	_pause_panel.visible = false
	root.add_child(_pause_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	_pause_panel.add_child(pv)
	var ptitle := Label.new(); ptitle.text = "PAUSED"; ptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ptitle.add_theme_font_size_override("font_size", 18)
	pv.add_child(ptitle)

	_btn_resume = Button.new(); _btn_resume.text = "Resume"; _btn_resume.pressed.connect(func(): emit_signal("resume_pressed"))
	var btn_save := Button.new(); btn_save.text = "Save"; btn_save.pressed.connect(func(): emit_signal("save_pressed"))
	var btn_bgm := Button.new(); btn_bgm.text = "♪ Music"
	btn_bgm.pressed.connect(func(): if _bgm_panel: _bgm_panel.open_panel())
	var btn_cust := Button.new(); btn_cust.text = "Move the on-screen buttons"
	btn_cust.pressed.connect(func():
		emit_signal("resume_pressed")
		set_customize_mode(true)
	)
	var btn_remap := Button.new(); btn_remap.text = "Keys and gamepad"
	btn_remap.pressed.connect(func(): if _remap_panel: _remap_panel.open_panel())
	var btn_touch := Button.new(); btn_touch.text = "Show or hide the on-screen buttons"
	btn_touch.pressed.connect(func():
		GameConfig.show_touch_controls = not GameConfig.show_touch_controls
		set_touch_visible(GameConfig.show_touch_controls)
	)
	var btn_menu := Button.new(); btn_menu.text = "Main menu"; btn_menu.pressed.connect(func(): emit_signal("main_menu_pressed"))
	_btn_restart_trip = Button.new(); _btn_restart_trip.text = "Restart trip"; _btn_restart_trip.visible = false
	_btn_restart_trip.pressed.connect(func(): emit_signal("restart_trip_pressed"))
	pv.add_child(_btn_resume); pv.add_child(_btn_restart_trip); pv.add_child(btn_save); pv.add_child(btn_bgm); pv.add_child(btn_cust); pv.add_child(btn_remap); pv.add_child(btn_touch); pv.add_child(btn_menu)

	var pad_legend := Label.new()
	pad_legend.text = "WASD: move  ·  Shift: sprint  ·  Space: jump  ·  Caps Lock: walk\nHold the right mouse button: look around and sidestep\nE: get in, climb  ·  Z: sit  ·  J: fire"
	pad_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pad_legend.add_theme_font_size_override("font_size", 13)
	pad_legend.modulate = Color(0.76, 0.84, 0.86)
	pv.add_child(pad_legend)

	var attr := Label.new()
	attr.text = "© OpenStreetMap contributors (ODbL)"
	attr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	attr.add_theme_font_size_override("font_size", 12)
	attr.modulate = Color(0.65, 0.72, 0.75)
	pv.add_child(attr)

	if GameConfig.is_phone:
		_arrange_for_phone(root)
	_build_map(root)
	# Windows go above the controls, each on top of the one it is opened from
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.02, 0.05, 0.62)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	root.add_child(_dim)
	for window in [_editor_panel, _customize_bar, _chests_panel, _result_panel, _pause_panel, _bgm_panel, _remap_panel]:
		window.move_to_front()
	if not GameConfig.is_phone:
		_dim.get_parent().move_child(_dim, _result_panel.get_index() - 1)
	UiTheme.let_drag(root)


## A phone keeps only what is needed while moving. Everything else is one tap away in the Menu.
func _arrange_for_phone(root: Control) -> void:
	for id in ["Tools", "Avatars"]:
		root.get_node(id).visible = false
	_explore_only.erase(root.get_node("Avatars"))
	_explore_only.erase(_chests_btn)
	_chests_btn.visible = false
	_taxi_btn.visible = false
	_taxi_btn.get_parent().visible = false  # Tapping the map opens the large one, which can be zoomed
	minimap.custom_minimum_size = Vector2(180, 180)
	for b in _taxi_btn.get_parent().get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 56
	_road_lbl.add_theme_font_size_override("font_size", 16)
	_elev_lbl.add_theme_font_size_override("font_size", 14)
	_mission_title.add_theme_font_size_override("font_size", 18)
	_mission_detail.add_theme_font_size_override("font_size", 16)

	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top.offset_left = -246; top.offset_right = -14; top.offset_top = 14; top.offset_bottom = 78
	root.add_child(top)
	_cam_btn = _menu_button("Camera", func(): emit_signal("camera_pressed"))
	top.add_child(_cam_btn)
	top.add_child(_menu_button("Menu", func(): emit_signal("resume_pressed")))
	_place(root.get_node("Gauge"), Control.PRESET_TOP_RIGHT, Rect2(-166, 88, 152, 84))
	_speed_lbl.add_theme_font_size_override("font_size", 30)
	_place(_wanted_lbl, Control.PRESET_TOP_RIGHT, Rect2(-190, 176, 176, 40))
	_place(_caught_bar, Control.PRESET_TOP_RIGHT, Rect2(-174, 220, 160, 12))
	_place(_switch_btn, Control.PRESET_TOP_RIGHT, Rect2(-126, 240, 112, 62))
	_switch_btn.text = "SWITCH"
	_place(_action_btn, Control.PRESET_CENTER_BOTTOM, Rect2(-105, -104, 210, 88))
	_action_btn.add_theme_font_size_override("font_size", 19)

	_place(_result_panel, Control.PRESET_CENTER, Rect2(-300, -120, 600, 240))
	_result_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_result_lbl.add_theme_font_size_override("font_size", 19)
	_place(_chests_panel, Control.PRESET_CENTER, Rect2(-330, -256, 660, 512))
	_place(_editor_panel, Control.PRESET_CENTER_RIGHT, Rect2(-374, -256, 360, 512))
	_place(_customize_bar, Control.PRESET_CENTER_TOP, Rect2(-466, 8, 932, 150))
	for l in [_auth_status_lbl, _chest_list_lbl, _ed_sel_lbl, _ed_count_lbl, _cust_id_lbl]:
		l.add_theme_font_size_override("font_size", 17)
	_build_phone_menu()


func _place(c: Control, preset: Control.LayoutPreset, r: Rect2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = r.position.x; c.offset_top = r.position.y
	c.offset_right = r.end.x; c.offset_bottom = r.end.y


func _menu_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


func set_graphics_refs(sun: DirectionalLight3D, cam: Camera3D, env: Environment) -> void:
	if _gfx_panel != null:
		_gfx_panel.set_scene_refs(sun, cam, env)


func _build_phone_menu() -> void:
	for c in _pause_panel.get_children():
		_pause_panel.remove_child(c)
		c.queue_free()
	_place(_pause_panel, Control.PRESET_CENTER, Rect2(-440, -256, 880, 512))
	_pause_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := _scroll_body(_pause_panel)
	v.add_theme_constant_override("separation", 10)

	# Closes the menu first, so the change can be seen
	var tool := func(text: String, sig: Signal) -> Button:
		return _menu_button(text, func():
			resume_pressed.emit()
			sig.emit()
		)
	var first := HBoxContainer.new()
	_btn_resume = _menu_button("Resume", func(): resume_pressed.emit())
	_btn_resume.modulate = Color(1.0, 0.88, 0.45)
	_btn_restart_trip = _menu_button("Restart trip", func(): restart_trip_pressed.emit())
	_btn_restart_trip.visible = false
	for b in [_btn_resume, _btn_restart_trip, _menu_button("Main menu", func(): main_menu_pressed.emit())]:
		first.add_child(b)
	v.add_child(first)

	var grid := GridContainer.new()
	grid.columns = 4
	v.add_child(grid)
	var music := _menu_button("♪ Music", func(): _bgm_panel.open_panel())
	var gfx_btn := _menu_button("Graphics", func(): if _gfx_panel: _gfx_panel.open_panel())
	var explore: Array[Control] = [
		tool.call("Drive a taxi trip", taxi_pressed), tool.call("Chests", chests_pressed),
		tool.call("Bird's-eye view", bird_eye_pressed), tool.call("Place names", labels_pressed),
		tool.call("Build", build_mode_pressed), tool.call("Change time", time_pressed),
		tool.call("Change weather", weather_pressed),
	]
	_btn_move = _menu_button("Move buttons", func():
		resume_pressed.emit()
		set_customize_mode(true)
	)
	_btn_move.visible = not GameConfig.simple_controls
	_btn_more = _menu_button("Show more buttons" if GameConfig.simple_controls else "Fewer buttons", func():
		set_simple_controls(not GameConfig.simple_controls)
		resume_pressed.emit()
	)
	var cam_speed := _menu_button(GameConfig.get_camera_speed_label(), Callable())
	cam_speed.pressed.connect(func():
		GameConfig.cycle_camera_speed()
		cam_speed.text = GameConfig.get_camera_speed_label()
		SaveManager.save_settings()
	)
	var map := _menu_button("Map", func():
		resume_pressed.emit()
		open_map()
	)
	for b in [map, tool.call("Back on the road", reset_pressed), music, gfx_btn, tool.call("Save", save_pressed), tool.call("Lights", headlights_pressed), cam_speed, _btn_more, _btn_move]:
		grid.add_child(b)
	for b in explore:
		grid.add_child(b)
	_explore_only.append_array(explore)
	if GameConfig.gamepad_connected:
		grid.add_child(_menu_button("Gamepad", func(): _remap_panel.open_panel()))

	var who := HBoxContainer.new()
	v.add_child(who)
	_explore_only.append(who)
	var who_lbl := Label.new()
	who_lbl.text = "Play as"
	who.add_child(who_lbl)
	_avatar_btns.clear()
	for i in range(5):
		var b := _menu_button(["Car", "Man", "Dog", "Cat", "Eagle"][i], func():
			resume_pressed.emit()
			avatar_selected.emit(i)
		)
		who.add_child(b)
		_avatar_btns.append(b)
	var credit := Label.new()
	credit.text = "© OpenStreetMap contributors (ODbL)"
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.add_theme_font_size_override("font_size", 13)
	credit.modulate = Color(0.65, 0.72, 0.75)
	v.add_child(credit)


## A column inside a panel that can be scrolled when the screen is too low for it.
func _scroll_body(panel: PanelContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	scroll.add_child(v)
	return v


## Makes a centred window as tall as its content, up to the height of a phone screen.
func _fit_height(panel: PanelContainer) -> void:
	var body: Control = panel.get_child(0).get_child(0)
	var half := minf(256.0, body.get_combined_minimum_size().y * 0.5 + 12.0)
	panel.offset_top = -half
	panel.offset_bottom = half


func _title_row(title: Label, on_close: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(on_close)
	row.add_child(close)
	return row


## A joystick in the bottom left corner, with a small caption above it.
func _make_stick(parent: Control, caption: String, accent: Color) -> TouchStick:
	var stick := TouchStick.new()
	stick.accent = accent
	stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	var side := 224.0 if GameConfig.is_phone else 190.0
	stick.offset_left = 26; stick.offset_right = 26 + side; stick.offset_top = -22 - side; stick.offset_bottom = -22
	parent.add_child(stick)
	var lbl := Label.new()
	lbl.name = "Caption"
	lbl.visible = not GameConfig.is_phone
	lbl.text = caption
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	lbl.offset_top = -20; lbl.offset_bottom = -2
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = accent
	stick.add_child(lbl)
	return stick


func set_customize_mode(on: bool) -> void:
	_customize_mode = on
	if _customize_bar != null:
		_customize_bar.visible = on
	if on:
		GameConfig.show_touch_controls = true
		set_touch_visible(true)
	_reapply_all_btn_layouts()
	if not on:
		_selected_btn_id = ""
	else:
		show_toast("Tap a button to change its size, name or action")


func _create_custom_btn(btn_id: String, parent: Control, anchor_preset: int, base_rect: Rect2, default_action: String, default_label: String, bg: Color) -> Button:
	var cfg := ControlsManager.get_button_config(btn_id, default_action, default_label)
	var b := _make_pad_btn(String(cfg["label"]), bg, Vector2(36, 32))
	if GameConfig.is_phone:
		base_rect = PHONE_RECTS.get(btn_id, base_rect)
	b.name = "Btn_" + btn_id
	b.set_anchors_preset(anchor_preset)
	parent.add_child(b)

	var entry := {
		"id": btn_id,
		"btn": b,
		"base_rect": base_rect,
		"bg": bg,
		"default_action": default_action,
		"default_label": default_label,
		"action_id": String(cfg["action_id"]),
		"dx": float(cfg["dx"]),
		"dy": float(cfg["dy"]),
		"scale": float(cfg["scale"]),
		"opacity": float(cfg["opacity"]),
		"visible": bool(cfg["visible"]),
		"dragging": false,
	}
	_custom_btn_registry[btn_id] = entry
	_apply_single_btn_layout(btn_id)

	b.button_down.connect(func():
		if _customize_mode:
			return
		var aid := String(_custom_btn_registry[btn_id]["action_id"])
		_dispatch_custom_action(aid, true)
	)
	b.button_up.connect(func():
		if _customize_mode:
			return
		var aid := String(_custom_btn_registry[btn_id]["action_id"])
		_dispatch_custom_action(aid, false)
	)
	b.gui_input.connect(func(ev: InputEvent):
		if not _customize_mode:
			return
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_select_custom_btn(btn_id)
				_custom_btn_registry[btn_id]["dragging"] = true
			else:
				if bool(_custom_btn_registry[btn_id]["dragging"]):
					_custom_btn_registry[btn_id]["dragging"] = false
					_commit_btn_config(btn_id)
			b.accept_event()
		elif ev is InputEventMouseMotion and bool(_custom_btn_registry[btn_id]["dragging"]):
			_custom_btn_registry[btn_id]["dx"] = float(_custom_btn_registry[btn_id]["dx"]) + ev.relative.x
			_custom_btn_registry[btn_id]["dy"] = float(_custom_btn_registry[btn_id]["dy"]) + ev.relative.y
			_apply_single_btn_layout(btn_id)
			b.accept_event()
		elif ev is InputEventScreenTouch:
			if ev.pressed:
				_select_custom_btn(btn_id)
				_custom_btn_registry[btn_id]["dragging"] = true
			else:
				if bool(_custom_btn_registry[btn_id]["dragging"]):
					_custom_btn_registry[btn_id]["dragging"] = false
					_commit_btn_config(btn_id)
			b.accept_event()
		elif ev is InputEventScreenDrag and bool(_custom_btn_registry[btn_id]["dragging"]):
			_custom_btn_registry[btn_id]["dx"] = float(_custom_btn_registry[btn_id]["dx"]) + ev.relative.x
			_custom_btn_registry[btn_id]["dy"] = float(_custom_btn_registry[btn_id]["dy"]) + ev.relative.y
			_apply_single_btn_layout(btn_id)
			b.accept_event()
	)
	return b


func _rebuild_extra_custom_buttons() -> void:
	if _custom_extra_root == null:
		return
	for c in _custom_extra_root.get_children():
		c.queue_free()
	for k in _custom_btn_registry.keys().duplicate():
		if String(k).begins_with("custom_"):
			_custom_btn_registry.erase(k)
	for rec in ControlsManager.custom_buttons:
		var cid := String(rec.get("id", ""))
		if cid == "":
			continue
		var aid := String(rec.get("action_id", "camera_switch"))
		var lbl := String(rec.get("label", "BTN"))
		_create_custom_btn(cid, _custom_extra_root, Control.PRESET_CENTER, Rect2(-44, -28, 88, 56), aid, lbl, Color(0.18, 0.34, 0.54))


func _select_custom_btn(btn_id: String) -> void:
	_selected_btn_id = btn_id
	_reapply_all_btn_layouts()
	if not _custom_btn_registry.has(btn_id) or _cust_id_lbl == null:
		return
	var e: Dictionary = _custom_btn_registry[btn_id]
	_cust_ignore_ui = true
	_cust_id_lbl.text = "Editing: %s" % String((e["btn"] as Button).text).replace("\n", " ")
	_cust_label_edit.text = String((e["btn"] as Button).text)
	_cust_scale_slider.value = float(e["scale"])
	_cust_alpha_slider.value = float(e["opacity"])
	_cust_vis_chk.button_pressed = bool(e["visible"])
	for i in range(_cust_action_opt.item_count):
		if String(_cust_action_opt.get_item_metadata(i)) == String(e["action_id"]):
			_cust_action_opt.select(i)
			break
	_cust_ignore_ui = false


func _save_selected_btn_edit(aid: String, lbl: String, sc: float, op: float, vis: bool) -> void:
	if _selected_btn_id == "" or not _custom_btn_registry.has(_selected_btn_id):
		return
	var e: Dictionary = _custom_btn_registry[_selected_btn_id]
	e["action_id"] = aid
	e["scale"] = sc
	e["opacity"] = op
	e["visible"] = vis
	(e["btn"] as Button).text = lbl
	_apply_single_btn_layout(_selected_btn_id)
	_commit_btn_config(_selected_btn_id)


func _commit_btn_config(btn_id: String) -> void:
	if not _custom_btn_registry.has(btn_id):
		return
	var e: Dictionary = _custom_btn_registry[btn_id]
	ControlsManager.set_button_config(btn_id, {
		"dx": e["dx"],
		"dy": e["dy"],
		"scale": e["scale"],
		"opacity": e["opacity"],
		"visible": e["visible"],
		"action_id": e["action_id"],
		"label": (e["btn"] as Button).text,
	})


func _reapply_all_btn_layouts() -> void:
	for btn_id in _custom_btn_registry.keys():
		var e: Dictionary = _custom_btn_registry[btn_id]
		var cfg := ControlsManager.get_button_config(String(btn_id), String(e["default_action"]), String(e["default_label"]))
		e["dx"] = float(cfg["dx"])
		e["dy"] = float(cfg["dy"])
		e["scale"] = float(cfg["scale"])
		e["opacity"] = float(cfg["opacity"])
		e["visible"] = bool(cfg["visible"])
		e["action_id"] = String(cfg["action_id"])
		(e["btn"] as Button).text = String(cfg["label"])
		_apply_single_btn_layout(String(btn_id))


func _apply_single_btn_layout(btn_id: String) -> void:
	var e: Dictionary = _custom_btn_registry[btn_id]
	var b: Button = e["btn"]
	var simple := _simple() and btn_id in SIMPLE_RECTS
	var br: Rect2 = SIMPLE_RECTS[btn_id] if simple else e["base_rect"]
	var sc := 1.0 if simple else float(e["scale"])
	var cx := br.position.x + br.size.x * 0.5 + (0.0 if simple else float(e["dx"]))
	var cy := br.position.y + br.size.y * 0.5 + (0.0 if simple else float(e["dy"]))
	var hw := br.size.x * 0.5 * sc
	var hh := br.size.y * 0.5 * sc
	b.offset_left = cx - hw
	b.offset_right = cx + hw
	b.offset_top = cy - hh
	b.offset_bottom = cy + hh
	b.visible = bool(e["visible"]) or _customize_mode
	b.modulate.a = float(e["opacity"]) if bool(e["visible"]) else 0.30
	_style_pad_btn(b, e["bg"], _customize_mode, btn_id == _selected_btn_id)
	if simple:
		for state in ["normal", "hover", "pressed"]:
			b.get_theme_stylebox(state).set_corner_radius_all(54)


func _dispatch_custom_action(action_id: String, pressed: bool) -> void:
	if action_id == "none" or action_id == "":
		return
	match action_id:
		"throttle":
			if _is_car_mode and _vehicle: _vehicle.touch_throttle = 1.0 if pressed else 0.0
			elif _avatar: _avatar.touch_move.y = 1.0 if pressed else 0.0
		"brake":
			if _is_car_mode and _vehicle: _vehicle.touch_brake = 1.0 if pressed else 0.0
			elif _avatar: _avatar.touch_move.y = -1.0 if pressed else 0.0
		"steer_left":
			if _is_car_mode and _vehicle: _vehicle.touch_steer = 1.0 if pressed else 0.0
			elif _avatar: _avatar.touch_move.x = -1.0 if pressed else 0.0
		"steer_right":
			if _is_car_mode and _vehicle: _vehicle.touch_steer = -1.0 if pressed else 0.0
			elif _avatar: _avatar.touch_move.x = 1.0 if pressed else 0.0
		"reverse":
			if _vehicle: _vehicle.touch_reverse = pressed
		"handbrake":
			if pressed and _is_car_mode and _vehicle:
				_hb_active = not _hb_active
				_vehicle.touch_handbrake = _hb_active
				show_toast("Handbrake on" if _hb_active else "Handbrake off")
		"avatar_sprint":
			_press_run(pressed)
		"avatar_jump":
			if pressed and _avatar: _avatar.touch_jump_pressed = true
		"avatar_climb":
			if _avatar: _avatar.touch_climb = pressed
		"avatar_sit":
			if pressed and _avatar: _avatar.toggle_sit()
		"avatar_fire":
			if pressed:
				if _is_car_mode: emit_signal("car_fire_pressed")
				elif _avatar: _avatar.trigger_fire()
		"avatar_skill":
			if pressed: emit_signal("skill_pressed")
		"avatar_up":
			if _avatar: _avatar.touch_ascend = 1.0 if pressed else 0.0
		"avatar_down":
			if _avatar: _avatar.touch_ascend = -1.0 if pressed else 0.0
		"horn":
			AudioManager.set_horn(pressed)
		"headlights":
			if pressed: emit_signal("headlights_pressed")
		"indicator_left":
			if pressed: emit_signal("ind_left_pressed")
		"indicator_right":
			if pressed: emit_signal("ind_right_pressed")
		"camera_switch":
			if pressed: emit_signal("camera_pressed")
		"bird_eye":
			if pressed: emit_signal("bird_eye_pressed")
		"toggle_labels":
			if pressed: emit_signal("labels_pressed")
		"toggle_build":
			if pressed: emit_signal("build_mode_pressed")
		"toggle_chests":
			if pressed: emit_signal("chests_pressed")
		"reset_vehicle":
			if pressed: emit_signal("reset_pressed")
		"cycle_time":
			if pressed: emit_signal("time_pressed")
		"cycle_weather":
			if pressed: emit_signal("weather_pressed")
		"taxi_mission":
			if pressed: emit_signal("taxi_pressed")
		"toggle_bgm":
			if pressed: toggle_bgm_panel()
		"cycle_weapon":
			if pressed: emit_signal("weapon_pressed")
		"pause":
			if pressed: emit_signal("resume_pressed")
		_:
			emit_signal("custom_action_triggered", action_id, pressed)


func toggle_bgm_panel() -> void:
	if _bgm_panel == null:
		return
	if _bgm_panel.visible:
		_bgm_panel.close_panel()
	else:
		_bgm_panel.open_panel()


func _style_pad_btn(b: Button, bg: Color, edit_mode: bool, selected: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_content_margin_all(2)
	sb.bg_color = Color(bg.r, bg.g, bg.b, 0.88)
	sb.border_color = Color(1.0, 0.90, 0.25, 1.0) if selected else (Color(0.32, 0.92, 1.0, 0.92) if edit_mode else Color(0.95, 0.88, 0.62, 0.62))
	sb.set_border_width_all(3 if selected else (2 if edit_mode else 1))
	sb.set_corner_radius_all(8)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(bg.lightened(0.35), 0.98)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb if GameConfig.is_phone else sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	for state in ["font_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, Color(0.98, 0.98, 0.98))


func _make_pad_btn(lbl: String, bg: Color, min_sz: Vector2) -> Button:
	var b := Button.new()
	b.text = lbl
	b.custom_minimum_size = min_sz
	b.add_theme_font_size_override("font_size", 17 if GameConfig.is_phone else 13)
	_style_pad_btn(b, bg, false, false)
	return b
