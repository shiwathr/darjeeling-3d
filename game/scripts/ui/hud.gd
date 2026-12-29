class_name GameHUD
extends CanvasLayer
## Clean Exploration-focused HUD for DARJEELING 3D.
## Navigation: Explore | Map | Places | About + Search Locations + Camera Modes + Bookmarks.
## Contains zero game HUD elements (no health, stamina, score, weapons, or vehicle pedals).

signal camera_mode_requested(mode_name: String)
signal labels_pressed
signal time_pressed
signal weather_pressed
signal main_menu_pressed
signal location_selected(place: Dictionary)
signal bookmark_toggled(place_id: String, place: Dictionary)
signal roof_lab_pressed
signal roof_truss_toggled

var minimap: MinimapControl
var _full_map: MinimapControl
var _map_overlay: Control
var _places_panel: PanelContainer
var _about_panel: PanelContainer
var _poi_card: PanelContainer
var _gfx_panel: Control
var _explorer: ExplorerController

var _road_lbl: Label
var _elev_lbl: Label
var _cam_btn: Button
var _time_btn: Button
var _weather_btn: Button
var _labels_btn: Button
var _search_edit: LineEdit
var _places_list: VBoxContainer
var _region_filter: String = ""
var _bookmarks_only: bool = false

var _poi_title: Label
var _poi_meta: Label
var _poi_desc: Label
var _poi_bm_btn: Button
var _selected_poi: Dictionary = {}

var _toast_lbl: Label
var _toast_timer: float = 0.0
var _touch_root: Control
var _touch_fly_box: Control
var _stick: TouchStick
var _door_btn: Button


func _style_box(bg: Color = Color(0.06, 0.09, 0.14, 0.88)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.84, 0.70, 0.36, 0.45)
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


func _button(txt: String, min_w: int, min_h: int, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.pressed.connect(on_press)
	return b


func setup(explorer_node: ExplorerController) -> void:
	_explorer = explorer_node
	_build_top_nav()
	_build_geo_readout()
	_build_minimap()
	_build_poi_card()
	_build_places_panel()
	_build_about_panel()
	_build_full_map()
	_build_touch_controls()
	_build_toast()

	_gfx_panel = load("res://scripts/ui/graphics_settings_panel.gd").new()
	add_child(_gfx_panel)
	refresh_bookmarks()


func set_graphics_refs(sun: DirectionalLight3D, cam: Camera3D, env: Environment) -> void:
	if _gfx_panel != null and _gfx_panel.has_method("set_scene_refs"):
		_gfx_panel.call("set_scene_refs", sun, cam, env)


func _build_top_nav() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.88)))
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 12; bar.offset_right = -12; bar.offset_top = 10; bar.offset_bottom = 62
	add_child(bar)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	bar.add_child(h)

	h.add_child(_label("DARJEELING 3D", 18, Color(0.98, 0.84, 0.42)))
	h.add_child(_button("Explore", 74, 34, func(): _close_overlays()))
	h.add_child(_button("Map", 60, 34, func(): open_map()))
	h.add_child(_button("Places", 68, 34, func(): _toggle_places(false)))
	h.add_child(_button("About", 64, 34, func(): _toggle_about()))

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search locations..."
	_search_edit.custom_minimum_size = Vector2(180, 34)
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.text_submitted.connect(func(q: String):
		_toggle_places(true, q)
	)
	h.add_child(_search_edit)

	_cam_btn = _button("Third-Person", 112, 34, func(): emit_signal("camera_mode_requested", "cycle"))
	h.add_child(_cam_btn)

	_time_btn = _button("Day", 68, 34, func(): emit_signal("time_pressed"))
	h.add_child(_time_btn)

	_weather_btn = _button("Misty Fog", 90, 34, func(): emit_signal("weather_pressed"))
	h.add_child(_weather_btn)

	_labels_btn = _button("Labels", 68, 34, func(): emit_signal("labels_pressed"))
	h.add_child(_labels_btn)

	h.add_child(_button("Graphics", 78, 34, func():
		if _gfx_panel != null:
			_gfx_panel.call("open_panel")
	))
	h.add_child(_button("Roof Lab", 76, 34, func(): emit_signal("roof_lab_pressed")))
	h.add_child(_button("Home", 64, 34, func(): emit_signal("main_menu_pressed")))


func _build_geo_readout() -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.80)))
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.offset_left = 12; card.offset_top = 72; card.offset_right = 330; card.offset_bottom = 132
	add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	_road_lbl = _label("Hill Cart Road · Darjeeling", 15, Color(0.98, 0.88, 0.56))
	_elev_lbl = _label("2,042 m ASL · 14.5°C", 13, Color(0.78, 0.86, 0.92))
	v.add_child(_road_lbl)
	v.add_child(_elev_lbl)

	_door_btn = _button("Enter Building [E]", 150, 36, func(): pass)
	_door_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_door_btn.offset_left = 16; _door_btn.offset_bottom = -20; _door_btn.offset_top = -58; _door_btn.offset_right = 186
	_door_btn.visible = false
	add_child(_door_btn)


func _build_minimap() -> void:
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override("panel", _style_box(Color(0.05, 0.08, 0.12, 0.86)))
	wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wrap.offset_left = -236; wrap.offset_right = -12; wrap.offset_top = -236; wrap.offset_bottom = -12
	add_child(wrap)

	minimap = MinimapControl.new()
	wrap.add_child(minimap)
	wrap.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			open_map()
	)


func _build_poi_card() -> void:
	_poi_card = PanelContainer.new()
	_poi_card.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.92)))
	_poi_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_poi_card.offset_left = 12; _poi_card.offset_right = 380; _poi_card.offset_top = -210; _poi_card.offset_bottom = -12
	_poi_card.visible = false
	add_child(_poi_card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_poi_card.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	_poi_title = _label("Landmark", 17, Color(0.98, 0.86, 0.46))
	_poi_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_poi_title)
	_poi_bm_btn = _button("☆ Bookmark", 96, 30, func():
		if not _selected_poi.is_empty():
			var pid := String(_selected_poi.get("id", _selected_poi.get("name", "")))
			var saved := SaveManager.toggle_bookmark(pid, _selected_poi)
			_poi_bm_btn.text = "★ Saved" if saved else "☆ Bookmark"
			refresh_bookmarks()
			show_toast(("Bookmarked: " if saved else "Removed bookmark: ") + String(_selected_poi.get("name", "")))
	)
	hdr.add_child(_poi_bm_btn)
	hdr.add_child(_button("✕", 30, 30, func(): _poi_card.visible = false))

	_poi_meta = _label("", 13, Color(0.68, 0.84, 0.94))
	v.add_child(_poi_meta)
	_poi_desc = _label("", 13, Color(0.86, 0.90, 0.94))
	_poi_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(_poi_desc)


func _build_places_panel() -> void:
	_places_panel = PanelContainer.new()
	_places_panel.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.96)))
	_places_panel.set_anchors_preset(Control.PRESET_CENTER)
	_places_panel.offset_left = -380; _places_panel.offset_right = 380; _places_panel.offset_top = -270; _places_panel.offset_bottom = 270
	_places_panel.visible = false
	add_child(_places_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_places_panel.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	var title := _label("PLACES & EASTERN HIMALAYAN REGIONS", 18, Color(0.98, 0.84, 0.42))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	hdr.add_child(_button("Close", 70, 32, func(): _places_panel.visible = false))

	# Region filter tabs
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	v.add_child(tabs)
	tabs.add_child(_button("All", 46, 30, func(): _region_filter = ""; _bookmarks_only = false; _refresh_places_list()))
	for reg in RegionsCatalog.get_regions():
		var rid := String(reg["id"])
		tabs.add_child(_button(String(reg["name"]), 72, 30, func(): _region_filter = rid; _bookmarks_only = false; _refresh_places_list()))
	tabs.add_child(_button("★ Saved", 72, 30, func(): _bookmarks_only = true; _refresh_places_list()))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 380)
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

	var items: Array = []
	if _bookmarks_only:
		items = SaveManager.get_bookmarks()
	else:
		var q := _search_edit.text if _search_edit != null else ""
		items = RegionsCatalog.search_locations(q, _region_filter)

	if items.is_empty():
		_places_list.add_child(_label("No matching locations found.", 14, Color(0.75, 0.80, 0.85)))
		return

	for p in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(_label("%s  ·  %s (%dm)" % [String(p.get("name", "")), String(p.get("category", "")), int(p.get("elevation_m", 2042))], 15, Color(0.98, 0.88, 0.56)))
		var sub := _label("%s — %s" % [String(p.get("coords", "")), String(p.get("description", ""))], 12, Color(0.78, 0.84, 0.90))
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD
		info.add_child(sub)
		row.add_child(info)

		var pid := String(p.get("id", p.get("name", "")))
		var bm_btn := _button("★" if SaveManager.is_bookmarked(pid) else "☆", 36, 36, func():
			SaveManager.toggle_bookmark(pid, p)
			refresh_bookmarks()
			_refresh_places_list()
		)
		row.add_child(bm_btn)
		row.add_child(_button("Visit", 66, 36, func():
			_places_panel.visible = false
			show_poi_info(p)
			emit_signal("location_selected", p)
		))
		_places_list.add_child(row)


func _build_about_panel() -> void:
	_about_panel = PanelContainer.new()
	_about_panel.add_theme_stylebox_override("panel", _style_box(Color(0.06, 0.09, 0.14, 0.96)))
	_about_panel.set_anchors_preset(Control.PRESET_CENTER)
	_about_panel.offset_left = -340; _about_panel.offset_right = 340; _about_panel.offset_top = -220; _about_panel.offset_bottom = 220
	_about_panel.visible = false
	add_child(_about_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_about_panel.add_child(v)
	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	var title := _label("ABOUT DARJEELING 3D", 18, Color(0.98, 0.84, 0.42))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	hdr.add_child(_button("Close", 70, 32, func(): _about_panel.visible = false))

	var body := _label(
		"DARJEELING 3D is an interactive 3D geographical & cultural exploration platform for Darjeeling Town and the Eastern Himalayas (Kalimpong, Kurseong, Mirik, Siliguri).\n\n" +
		"Controls:\n" +
		"• WASD / Arrow Keys or Touch Stick: Move / Fly\n" +
		"• Drag Mouse / Finger: Orbit & Rotate Camera\n" +
		"• Scroll / Pinch: Zoom\n" +
		"• C: Switch Camera (Free Camera, First-Person, Third-Person, Aerial)\n" +
		"• E / Q (in Free Camera): Ascend / Descend\n\n" +
		"Geographic Sources: © OpenStreetMap contributors (ODbL 1.0) & AWS Open Data Terrain Tiles.",
		14, Color(0.84, 0.90, 0.94)
	)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(body)


func _build_full_map() -> void:
	_map_overlay = Control.new()
	_map_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_overlay.visible = false
	add_child(_map_overlay)

	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.06, 0.09, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_overlay.add_child(bg)

	_full_map = MinimapControl.new()
	_full_map.full = true
	_full_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_full_map.offset_left = 16; _full_map.offset_right = -16; _full_map.offset_top = 68; _full_map.offset_bottom = -16
	_map_overlay.add_child(_full_map)

	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 16; bar.offset_right = -16; bar.offset_top = 16; bar.offset_bottom = 58
	bar.add_theme_constant_override("separation", 8)
	_map_overlay.add_child(bar)
	var title := _label("DARJEELING GEOGRAPHIC MAP (Drag to pan · Scroll/Pinch to zoom)", 16, Color(0.98, 0.84, 0.42))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	bar.add_child(_button("Zoom +", 76, 36, func(): _full_map.zoom_in()))
	bar.add_child(_button("Zoom -", 76, 36, func(): _full_map.zoom_out()))
	bar.add_child(_button("Center", 76, 36, func(): _full_map.show_player()))
	bar.add_child(_button("Close Map", 92, 36, func(): _map_overlay.visible = false))


func _build_touch_controls() -> void:
	_touch_root = Control.new()
	_touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_root.visible = GameConfig.is_phone
	add_child(_touch_root)

	_stick = TouchStick.new()
	_stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_stick.offset_left = 20; _stick.offset_bottom = -20; _stick.offset_top = -180; _stick.offset_right = 180
	_touch_root.add_child(_stick)

	_touch_fly_box = HBoxContainer.new()
	_touch_fly_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_touch_fly_box.offset_left = -240; _touch_fly_box.offset_right = -20; _touch_fly_box.offset_top = -310; _touch_fly_box.offset_bottom = -250
	_touch_fly_box.visible = false
	_touch_root.add_child(_touch_fly_box)
	var up_b := _button("Ascend", 96, 48, func(): pass)
	up_b.button_down.connect(func(): if _explorer: _explorer.touch_ascend = 1.0)
	up_b.button_up.connect(func(): if _explorer: _explorer.touch_ascend = 0.0)
	var dn_b := _button("Descend", 96, 48, func(): pass)
	dn_b.button_down.connect(func(): if _explorer: _explorer.touch_ascend = -1.0)
	dn_b.button_up.connect(func(): if _explorer: _explorer.touch_ascend = 0.0)
	_touch_fly_box.add_child(up_b)
	_touch_fly_box.add_child(dn_b)


func _build_toast() -> void:
	_toast_lbl = _label("", 15, Color(0.98, 0.90, 0.56))
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -240; _toast_lbl.offset_right = 240; _toast_lbl.offset_top = 74; _toast_lbl.offset_bottom = 104
	_toast_lbl.visible = false
	add_child(_toast_lbl)


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_lbl != null:
			_toast_lbl.visible = false
	if _explorer != null and _stick != null and _touch_root.visible:
		_explorer.touch_stick = _stick.value
	if _touch_fly_box != null and _explorer != null:
		_touch_fly_box.visible = _touch_root.visible and _explorer.is_free_cam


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
	_poi_bm_btn.text = "★ Saved" if SaveManager.is_bookmarked(pid) else "☆ Bookmark"
	_poi_card.visible = true


func refresh_bookmarks() -> void:
	if minimap != null:
		minimap.set_bookmarks(SaveManager.get_bookmarks())
	if _full_map != null:
		_full_map.set_bookmarks(SaveManager.get_bookmarks())


func open_map() -> void:
	_close_overlays()
	if _map_overlay != null and _full_map != null:
		_full_map.open_from(minimap)
		_map_overlay.visible = true


func is_map_open() -> bool:
	return _map_overlay != null and _map_overlay.visible


func _toggle_places(force_open: bool, query: String = "") -> void:
	if _about_panel != null: _about_panel.visible = false
	if _map_overlay != null: _map_overlay.visible = false
	if _places_panel == null:
		return
	if not query.is_empty() and _search_edit != null:
		_search_edit.text = query
	_places_panel.visible = true if force_open else not _places_panel.visible
	if _places_panel.visible:
		_refresh_places_list()


func _toggle_about() -> void:
	if _places_panel != null: _places_panel.visible = false
	if _map_overlay != null: _map_overlay.visible = false
	if _about_panel != null:
		_about_panel.visible = not _about_panel.visible


func _close_overlays() -> void:
	if _places_panel != null: _places_panel.visible = false
	if _about_panel != null: _about_panel.visible = false
	if _map_overlay != null: _map_overlay.visible = false


func set_camera_label(lbl: String) -> void:
	if _cam_btn != null:
		_cam_btn.text = lbl


func set_atmosphere_labels(time_lbl: String, weather_lbl: String) -> void:
	if _time_btn != null: _time_btn.text = time_lbl
	if _weather_btn != null: _weather_btn.text = weather_lbl


func set_labels_active(on: bool) -> void:
	if _labels_btn != null:
		_labels_btn.text = "Labels: ON" if on else "Labels: OFF"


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
		_door_btn.text = label
		for c in _door_btn.pressed.get_connections():
			_door_btn.pressed.disconnect(c["callable"])
		if action.is_valid():
			_door_btn.pressed.connect(action)
