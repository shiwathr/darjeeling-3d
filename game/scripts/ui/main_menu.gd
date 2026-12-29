extends Control
## Landing & Navigation Hub for DARJEELING 3D Geographical & Cultural Exploration Platform.
## Clean navigation: Explore | Map | Places | About, with zero game modes or game menus.

const MARGIN := 18
const CARD_WIDTH := 540

var _panels: Dictionary = {}
var _gfx_panel: Control
var _search_edit: LineEdit
var _places_list: VBoxContainer
var _active_region: String = ""


func _ready() -> void:
	theme = UiTheme.make()
	GameConfig.apply_ui_scale(true)
	_build_ui()
	UiTheme.let_drag(self)


## Sunrise sky with the Kanchenjunga range over dark tea hills
func _draw() -> void:
	var top := Color(0.09, 0.16, 0.28)
	var low := Color(0.88, 0.58, 0.39)
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		PackedColorArray([top, top, low, low])
	)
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
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(16)
	return sb


func _build_ui() -> void:
	# Top Navigation Bar: Explore | Map | Places | About
	var nav := PanelContainer.new()
	nav.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.09, 0.14, 0.90)))
	nav.set_anchors_preset(Control.PRESET_TOP_WIDE)
	nav.offset_left = MARGIN; nav.offset_right = -MARGIN; nav.offset_top = MARGIN; nav.offset_bottom = MARGIN + 58
	add_child(nav)

	var nh := HBoxContainer.new()
	nh.add_theme_constant_override("separation", 10)
	nav.add_child(nh)
	var brand := _label("DARJEELING 3D", 24, Color(0.98, 0.84, 0.42))
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(brand)
	nh.add_child(_button("Explore", 40, func(): _launch_explore("darjeeling", false)))
	nh.add_child(_button("Map", 40, func(): _launch_explore("darjeeling", false, true)))
	nh.add_child(_button("Places", 40, func(): _show_panel("places")))
	nh.add_child(_button("About", 40, func(): _show_panel("about")))
	nh.add_child(_button("Graphics", 40, func():
		if _gfx_panel != null:
			_gfx_panel.call("open_panel")
	))

	# Main Hero Card
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.09, 0.13, 0.90)))
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.offset_left = MARGIN; card.offset_right = MARGIN + CARD_WIDTH; card.offset_top = MARGIN + 72
	add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	v.add_child(_label("Eastern Himalayan Geographical & Cultural Platform", 20, Color(0.92, 0.95, 0.98)))
	var desc := _label(
		"Explore real OpenStreetMap roads, DEM mountain terrain, colonial heritage architecture, monasteries, tea ridges, and landmarks across Darjeeling, Kalimpong, Kurseong, Mirik, and Siliguri.",
		15, Color(0.76, 0.82, 0.88)
	)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(desc)

	var enter_btn := _button("▶  Enter 3D Exploration", 60, func(): _launch_explore("darjeeling", false))
	enter_btn.add_theme_font_size_override("font_size", 20)
	v.add_child(enter_btn)

	if SaveManager.has_saved_drive():
		v.add_child(_button("Resume Last Viewpoint", 44, func(): _launch_explore("darjeeling", true)))

	v.add_child(HSeparator.new())
	v.add_child(_label("REGIONS", 13, Color(0.95, 0.80, 0.36)))
	var reg_grid := GridContainer.new()
	reg_grid.columns = 3
	reg_grid.add_theme_constant_override("h_separation", 8)
	reg_grid.add_theme_constant_override("v_separation", 8)
	v.add_child(reg_grid)
	for reg in RegionsCatalog.get_regions():
		var rid := String(reg["id"])
		var rname := String(reg["name"])
		var b := _button("%s\n%dm" % [rname, int(reg["elevation_m"])], 50, func(): _launch_explore(rid, false))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reg_grid.add_child(b)

	if not OS.has_feature("web"):
		v.add_child(_button("Exit", 38, func(): get_tree().quit()))
	enter_btn.grab_focus()

	_build_places_panel()
	_build_about_panel()
	_gfx_panel = load("res://scripts/ui/graphics_settings_panel.gd").new()
	add_child(_gfx_panel)


func _build_places_panel() -> void:
	var panel := _make_modal_panel("places", "PLACES & LANDMARKS")
	var v := panel.get_node("Box/VBox") as VBoxContainer

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search Darjeeling, Kalimpong, Kurseong, Mirik, Siliguri..."
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.text_changed.connect(func(_t: String): _refresh_places())
	top.add_child(_search_edit)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 380)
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
	for p in RegionsCatalog.search_locations(q, _active_region):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(_label("%s  (%s · %dm)" % [String(p["name"]), String(p["category"]), int(p["elevation_m"])], 16, Color(0.98, 0.88, 0.56)))
		var sub := _label("%s — %s" % [String(p["coords"]), String(p["description"])], 13, Color(0.76, 0.82, 0.88))
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD
		info.add_child(sub)
		row.add_child(info)
		var rid := String(p.get("region", "darjeeling"))
		row.add_child(_button("Explore", 40, func(): _launch_explore(rid, false)))
		_places_list.add_child(row)


func _build_about_panel() -> void:
	var panel := _make_modal_panel("about", "ABOUT DARJEELING 3D")
	var v := panel.get_node("Box/VBox") as VBoxContainer
	var txt := _label(
		"DARJEELING 3D is a geographical and cultural 3D exploration platform for Darjeeling Town and the Eastern Himalayas (Kalimpong, Kurseong, Mirik, Siliguri).\n\n" +
		"NAVIGATION:\n" +
		"• Free Camera: Fly freely over terrain, valleys, and ridges (WASD / Touch Stick, E/Q up/down).\n" +
		"• First-Person & Third-Person: Walk along Darjeeling's streets, stairs, and Mall Road.\n" +
		"• Aerial View: High-altitude 3D overview with pan and pinch/scroll zoom.\n" +
		"• Map & Places: Search 325+ mapped localities, inspect heritage architecture, and bookmark locations.\n\n" +
		"DATA PROVENANCE:\n" +
		"• Road Network, Buildings & Place Names: © OpenStreetMap contributors (ODbL 1.0)\n" +
		"• Digital Elevation Model: AWS Open Data Terrain Tiles (EPSG:32645 metric processing)",
		15, Color(0.84, 0.90, 0.94)
	)
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(txt)


func _make_modal_panel(key: String, heading: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.09, 0.14, 0.96)))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -360; panel.offset_right = 360; panel.offset_top = -260; panel.offset_bottom = 260
	panel.visible = false
	add_child(panel)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var hdr := HBoxContainer.new()
	box.add_child(hdr)
	var title := _label(heading, 20, Color(0.98, 0.84, 0.42))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	hdr.add_child(_button("Close", 34, func(): panel.visible = false))

	var inner := VBoxContainer.new()
	inner.name = "VBox"
	inner.add_theme_constant_override("separation", 8)
	box.add_child(inner)
	_panels[key] = panel
	return panel


func _show_panel(key: String) -> void:
	for k in _panels:
		(_panels[k] as Control).visible = (k == key)


func _launch_explore(region_id: String, resume: bool, open_map: bool = false) -> void:
	GameConfig.active_region_id = region_id
	GameConfig.resume_from_save = resume
	if open_map:
		SaveManager.data["open_map_on_start"] = true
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
