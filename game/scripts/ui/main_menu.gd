extends Control
## Clean, modern, responsive Starting Screen for DARJEELING 3D.
## Keeps only Darjeeling (the currently available playable map) and adapts to Phone, Tablet, and PC.

var _panels: Dictionary = {}
var _gfx_panel: Control
var _search_edit: LineEdit
var _places_list: VBoxContainer
var _hero_card: PanelContainer
var _start_char: int = 1  # 1=Human, 2=Dog, 3=Cat, 4=Eagle
var _char_btns: Array[Button] = []


func _ready() -> void:
	theme = UiTheme.make()
	GameConfig.apply_ui_scale(true)
	if _try_web_autostart():
		return
	_build_ui()
	UiTheme.let_drag(self)
	resized.connect(_on_resized)
	_on_resized()


func _try_web_autostart() -> bool:
	if not OS.has_feature("web"):
		return false
	var search := str(JavaScriptBridge.eval("window.location.search || ''"))
	if search.is_empty():
		return false
	var params := {}
	for part in search.trim_prefix("?").split("&", false):
		var kv := part.split("=", true, 1)
		if kv.size() == 2:
			params[kv[0].uri_decode()] = kv[1].uri_decode()
	if str(params.get("autostart", "")) != "1":
		return false
	var char_id := int(params.get("char", "1"))
	if char_id >= 1 and char_id <= 4:
		_start_char = char_id
	match str(params.get("gfx", "medium")).to_lower():
		"low":
			GameConfig.graphics_preset = GameConfig.GraphicsPreset.LOW
		"high":
			GameConfig.graphics_preset = GameConfig.GraphicsPreset.HIGH
		_:
			GameConfig.graphics_preset = GameConfig.GraphicsPreset.MEDIUM
	match str(params.get("atmo", "sunrise")).to_lower():
		"mist":
			GameConfig.time_preset = GameConfig.TimePreset.DAY
			GameConfig.weather_preset = GameConfig.WeatherPreset.MISTY_FOG
		"clear":
			GameConfig.time_preset = GameConfig.TimePreset.DAY
			GameConfig.weather_preset = GameConfig.WeatherPreset.CLEAR
		_:
			GameConfig.time_preset = GameConfig.TimePreset.SUNRISE
			GameConfig.weather_preset = GameConfig.WeatherPreset.CLEAR
	call_deferred("_launch_darjeeling", false, false)
	return true


func _on_resized() -> void:
	GameConfig.apply_ui_scale(true)
	if _hero_card != null:
		var w := clampf(size.x - 32.0, 320.0, 560.0)
		_hero_card.offset_left = -w * 0.5
		_hero_card.offset_right = w * 0.5
	queue_redraw()


## Sunrise sky with the Kanchenjunga range over dark tea hills
func _draw() -> void:
	var top := Color(0.08, 0.14, 0.26)
	var low := Color(0.86, 0.56, 0.37)
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		PackedColorArray([top, top, low, low])
	)
	_draw_ridge([0.46, 0.55, 0.51, 0.64, 0.60, 0.74, 0.66, 0.69, 0.58, 0.61, 0.50, 0.53, 0.44], Color(0.90, 0.86, 0.90))
	_draw_ridge([0.38, 0.42, 0.36, 0.45, 0.40, 0.47, 0.41, 0.46, 0.39, 0.43, 0.37, 0.41, 0.36], Color(0.36, 0.42, 0.56))
	_draw_ridge([0.30, 0.25, 0.29, 0.22, 0.27, 0.20, 0.24, 0.21, 0.28, 0.24, 0.31, 0.27, 0.33], Color(0.12, 0.22, 0.22))


func _draw_ridge(heights: Array, color: Color) -> void:
	var pts := PackedVector2Array([Vector2(0, size.y)])
	for i in range(heights.size()):
		pts.append(Vector2(size.x * i / (heights.size() - 1), size.y * (1.0 - float(heights[i]))))
	pts.append(size)
	draw_colored_polygon(pts, color)


func _style_panel(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.86, 0.72, 0.38, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(18)
	return sb


func _build_ui() -> void:
	_hero_card = PanelContainer.new()
	_hero_card.add_theme_stylebox_override("panel", _style_panel(Color(0.05, 0.08, 0.13, 0.92)))
	_hero_card.set_anchors_preset(Control.PRESET_CENTER)
	_hero_card.offset_left = -260; _hero_card.offset_right = 260; _hero_card.offset_top = -230; _hero_card.offset_bottom = 230
	add_child(_hero_card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_hero_card.add_child(v)

	var title := _label("DARJEELING 3D", 34, Color(0.98, 0.84, 0.42))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	var sub := _label("Darjeeling Town · West Bengal, India · 2,042 m ASL", 15, Color(0.78, 0.85, 0.92))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)

	var desc := _label(
		"Explore Darjeeling's real mountain roads, colonial & Himalayan architecture, live traffic & motorcycles, wildlife, and aerial Eagle flight.",
		14, Color(0.84, 0.88, 0.92)
	)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(desc)

	# Exploration Character Quick-Select (Human, Dog, Cat, Eagle)
	v.add_child(_label("EXPLORE AS", 12, Color(0.95, 0.80, 0.36)))
	var char_row := HBoxContainer.new()
	char_row.add_theme_constant_override("separation", 8)
	v.add_child(char_row)
	var chars := [[1, "Human"], [2, "Dog"], [3, "Cat"], [4, "Eagle"]]
	for c in chars:
		var cid := int(c[0])
		var cb := _button(String(c[1]), 40, func(): _select_start_char(cid))
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.toggle_mode = true
		cb.button_pressed = (cid == _start_char)
		char_row.add_child(cb)
		_char_btns.append(cb)

	var enter_btn := _button("▶  Explore Darjeeling", 56, func(): _launch_darjeeling(false, false))
	enter_btn.add_theme_font_size_override("font_size", 20)
	v.add_child(enter_btn)

	if SaveManager.has_saved_drive():
		v.add_child(_button("Resume Last Position", 42, func(): _launch_darjeeling(true, false)))

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	v.add_child(nav_row)
	for item in [
		["Map", func(): _launch_darjeeling(false, true)],
		["Places", func(): _show_panel("places")],
		["Graphics", func(): if _gfx_panel: _gfx_panel.call("open_panel")],
		["About", func(): _show_panel("about")],
	]:
		var nb := _button(String(item[0]), 38, item[1])
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav_row.add_child(nb)

	if not OS.has_feature("web"):
		v.add_child(_button("Exit", 36, func(): get_tree().quit()))
	enter_btn.grab_focus()

	_build_places_panel()
	_build_about_panel()
	_gfx_panel = load("res://scripts/ui/graphics_settings_panel.gd").new()
	add_child(_gfx_panel)


func _select_start_char(cid: int) -> void:
	_start_char = cid
	var idx := 0
	for c in [1, 2, 3, 4]:
		if idx < _char_btns.size():
			_char_btns[idx].button_pressed = (c == cid)
		idx += 1


func _build_places_panel() -> void:
	var panel := _make_modal_panel("places", "DARJEELING PLACES & LANDMARKS")
	var v := panel.get_node("Box/VBox") as VBoxContainer
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search Chowrasta, Mall Road, Batasia Loop, Peace Pagoda..."
	_search_edit.text_changed.connect(func(_t: String): _refresh_places())
	v.add_child(_search_edit)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 320)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	_places_list = VBoxContainer.new()
	_places_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_places_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_places_list)
	_refresh_places()


func _refresh_places() -> void:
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
		info.add_child(_label("%s (%dm)" % [String(p["name"]), int(p["elevation_m"])], 15, Color(0.98, 0.88, 0.56)))
		var sub := _label(String(p["description"]), 12, Color(0.76, 0.82, 0.88))
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD
		info.add_child(sub)
		row.add_child(info)
		row.add_child(_button("Visit", 36, func():
			SaveManager.data["start_place"] = p
			_launch_darjeeling(false, false)
		))
		_places_list.add_child(row)


func _build_about_panel() -> void:
	var panel := _make_modal_panel("about", "ABOUT DARJEELING 3D")
	var v := panel.get_node("Box/VBox") as VBoxContainer
	var txt := _label(
		"DARJEELING 3D recreates Darjeeling Town, West Bengal, India in 3D using OpenStreetMap road & building footprints and AWS DEM elevation.\n\n" +
		"• Explore as Human, Dog, Cat, or Eagle\n" +
		"• Enter & drive cars or ride motorcycles on mountain roads\n" +
		"• Responsive controls for Android phones, tablets, and PC\n\n" +
		"Map © OpenStreetMap contributors (ODbL 1.0) · Elevation: AWS Open Data Terrain Tiles",
		14, Color(0.84, 0.90, 0.94)
	)
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(txt)


func _make_modal_panel(key: String, heading: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style_panel(Color(0.05, 0.08, 0.13, 0.96)))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -320; panel.offset_right = 320; panel.offset_top = -240; panel.offset_bottom = 240
	panel.visible = false
	add_child(panel)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var hdr := HBoxContainer.new()
	box.add_child(hdr)
	var title := _label(heading, 18, Color(0.98, 0.84, 0.42))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	hdr.add_child(_button("Close", 32, func(): panel.visible = false))

	var inner := VBoxContainer.new()
	inner.name = "VBox"
	inner.add_theme_constant_override("separation", 8)
	box.add_child(inner)
	_panels[key] = panel
	return panel


func _show_panel(key: String) -> void:
	for k in _panels:
		(_panels[k] as Control).visible = (k == key)


func _launch_darjeeling(resume: bool, open_map: bool) -> void:
	GameConfig.active_region_id = "darjeeling"
	GameConfig.resume_from_save = resume
	SaveManager.data["start_avatar"] = _start_char
	SaveManager.data["open_map_on_start"] = open_map
	get_tree().change_scene_to_file("res://scenes/world/world.tscn")


func _label(txt: String, px: int, col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	return l


func _button(txt: String, min_h: int, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	if min_h > 0:
		b.custom_minimum_size = Vector2(0, min_h)
	b.pressed.connect(on_press)
	return b
