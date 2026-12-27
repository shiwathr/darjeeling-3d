class_name BgmPanel
extends PanelContainer
## Reusable Nepali BGM & Folk Radio player panel for Main Menu and in-game HUD.
## Plays 4 built-in original Nepali folk instrumentals (Bansuri, Madal, Jhyaure, Sarangi)
## and lets users add their own legally owned MP3/OGG/WAV Nepali songs locally.

signal closed

var embedded: bool = false

var _title_lbl: Label
var _sub_lbl: Label
var _status_lbl: Label
var _time_lbl: Label
var _progress: ProgressBar
var _play_btn: Button
var _shuf_btn: Button
var _rep_btn: Button
var _mute_btn: Button
var _vol_slider: HSlider
var _vol_pct: Label
var _err_lbl: Label
var _list_box: VBoxContainer
var _admin_box: PanelContainer
var _adm_type_opt: OptionButton
var _adm_title_edit: LineEdit
var _adm_artist_edit: LineEdit
var _adm_url_edit: LineEdit
var _adm_status_lbl: Label
var _file_dialog: FileDialog
var _ignore_vol: bool = false
var _refresh_timer: float = 0.0
var _bgm: Node
var _online: Node


func _init(is_embedded: bool = false) -> void:
	embedded = is_embedded


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm = get_node_or_null("/root/BgmManager")
	_online = get_node_or_null("/root/OnlineManager")
	_build_ui()
	if _bgm != null:
		_bgm.state_changed.connect(_refresh_state)
		_bgm.tracks_changed.connect(_rebuild_playlist)
	if _online != null and _online.has_signal("auth_changed"):
		_online.auth_changed.connect(_on_auth_changed)
	_rebuild_playlist()
	_refresh_state()


func _exit_tree() -> void:
	if _bgm != null:
		if _bgm.state_changed.is_connected(_refresh_state):
			_bgm.state_changed.disconnect(_refresh_state)
		if _bgm.tracks_changed.is_connected(_rebuild_playlist):
			_bgm.tracks_changed.disconnect(_rebuild_playlist)
	if _online != null and _online.has_signal("auth_changed"):
		if _online.auth_changed.is_connected(_on_auth_changed):
			_online.auth_changed.disconnect(_on_auth_changed)


func _on_auth_changed(_s: bool, _n: String, _o: bool) -> void:
	_refresh_state()
	_rebuild_playlist()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _bgm == null:
		return
	if OS.has_feature("web") and DisplayServer.get_name() != "headless":
		var raw_in: Variant = JavaScriptBridge.eval("window.DarjeelingBGM ? window.DarjeelingBGM.consumePendingInputJson() : ''")
		if raw_in != null and String(raw_in) != "":
			var parsed: Variant = JSON.parse_string(String(raw_in))
			if parsed is Dictionary:
				var slot: String = String((parsed as Dictionary).get("slot", ""))
				var txt: String = String((parsed as Dictionary).get("text", ""))
				if slot == "url" and _adm_url_edit != null:
					_adm_url_edit.text = txt
					_adm_url_edit.caret_column = txt.length()
				elif slot == "title" and _adm_title_edit != null:
					_adm_title_edit.text = txt
					_adm_title_edit.caret_column = txt.length()
				elif slot == "artist" and _adm_artist_edit != null:
					_adm_artist_edit.text = txt
					_adm_artist_edit.caret_column = txt.length()
	_refresh_timer += delta
	if _refresh_timer < 0.25:
		return
	_refresh_timer = 0.0
	if _progress != null:
		_progress.value = float(_bgm.call("get_progress_ratio")) * 100.0
	if _time_lbl != null:
		_time_lbl.text = String(_bgm.call("get_time_readout"))


func open_panel() -> void:
	visible = true
	_rebuild_playlist()
	_refresh_state()


func close_panel() -> void:
	if embedded:
		return
	visible = false
	emit_signal("closed")


func _make_box_style(bg: Color, border: Color, pad: int = 12, radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _build_ui() -> void:
	if embedded:
		add_theme_stylebox_override("panel", _make_box_style(Color(0.05, 0.08, 0.12, 0.65), Color(0.84, 0.70, 0.36, 0.40), 12, 8))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		visible = true
	else:
		add_theme_stylebox_override("panel", _make_box_style(Color(0.05, 0.08, 0.12, 0.96), Color(0.95, 0.80, 0.36, 0.85), 16, 12))
		set_anchors_preset(Control.PRESET_CENTER)
		var half := Vector2(460, 256) if GameConfig.is_phone else Vector2(270, 280)
		offset_left = -half.x
		offset_right = half.x
		offset_top = -half.y
		offset_bottom = half.y
		visible = false

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	if GameConfig.is_phone and not embedded:
		var page := ScrollContainer.new()
		page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(page)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_child(v)
	else:
		add_child(v)

	# Header
	var header := HBoxContainer.new()
	header.visible = not embedded  # The menu panel has its own title and Close
	v.add_child(header)
	var h_lbl := Label.new()
	h_lbl.text = "♪ NEPALI MUSIC"
	h_lbl.add_theme_font_size_override("font_size", 16)
	h_lbl.modulate = Color(0.98, 0.84, 0.42)
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(h_lbl)
	if not embedded:
		var close_b := Button.new()
		close_b.text = "Close"
		close_b.custom_minimum_size = Vector2(68, 28)
		close_b.pressed.connect(close_panel)
		header.add_child(close_b)

	# Now Playing Card
	var np_card := PanelContainer.new()
	np_card.add_theme_stylebox_override("panel", _make_box_style(Color(0.09, 0.14, 0.20, 0.92), Color(0.84, 0.70, 0.36, 0.42), 10, 8))
	v.add_child(np_card)
	var npv := VBoxContainer.new()
	npv.add_theme_constant_override("separation", 4)
	np_card.add_child(npv)

	var status_row := HBoxContainer.new()
	npv.add_child(status_row)
	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.modulate = Color(0.96, 0.80, 0.34)
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status_lbl)
	_time_lbl = Label.new()
	_time_lbl.text = ""
	_time_lbl.add_theme_font_size_override("font_size", 14)
	_time_lbl.modulate = Color(0.76, 0.84, 0.88)
	status_row.add_child(_time_lbl)

	_title_lbl = Label.new()
	_title_lbl.text = "Darjeeling Dawn (Bansuri & Madal)"
	_title_lbl.add_theme_font_size_override("font_size", 15)
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	npv.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = ""
	_sub_lbl.add_theme_font_size_override("font_size", 14)
	_sub_lbl.modulate = Color(0.74, 0.82, 0.86)
	npv.add_child(_sub_lbl)

	_progress = ProgressBar.new()
	_progress.min_value = 0.0
	_progress.max_value = 100.0
	_progress.value = 0.0
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(0, 6)
	npv.add_child(_progress)

	# Transport Row
	var trans := HBoxContainer.new()
	trans.add_theme_constant_override("separation", 6)
	v.add_child(trans)

	var prev_b := Button.new()
	prev_b.text = "Previous"
	prev_b.custom_minimum_size = Vector2(72, 34)
	prev_b.pressed.connect(func(): if _bgm: _bgm.call("prev_track"))
	_play_btn = Button.new()
	_play_btn.text = "▶ Play"
	_play_btn.custom_minimum_size = Vector2(96, 34)
	_play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_play_btn.pressed.connect(func(): if _bgm: _bgm.call("toggle_play_pause"))
	var next_b := Button.new()
	next_b.text = "Next"
	next_b.custom_minimum_size = Vector2(72, 34)
	next_b.pressed.connect(func(): if _bgm: _bgm.call("next_track"))
	var stop_b := Button.new()
	stop_b.text = "Stop"
	stop_b.custom_minimum_size = Vector2(40, 34)
	stop_b.tooltip_text = "Stop"
	stop_b.pressed.connect(func(): if _bgm: _bgm.call("stop"))
	for b in [prev_b, _play_btn, next_b, stop_b]:
		trans.add_child(b)

	# Mode Row
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 6)
	v.add_child(modes)
	_shuf_btn = Button.new()
	_shuf_btn.text = "Shuffle: Off"
	_shuf_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shuf_btn.pressed.connect(func(): if _bgm: _bgm.call("toggle_shuffle"))
	_rep_btn = Button.new()
	_rep_btn.text = "Repeat: All"
	_rep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rep_btn.pressed.connect(func(): if _bgm: _bgm.call("cycle_repeat"))
	_mute_btn = Button.new()
	_mute_btn.text = "Mute"
	_mute_btn.custom_minimum_size = Vector2(74, 0)
	_mute_btn.pressed.connect(func(): if _bgm: _bgm.call("toggle_mute"))
	modes.add_child(_shuf_btn)
	modes.add_child(_rep_btn)
	modes.add_child(_mute_btn)

	# Volume Row
	var vol_row := HBoxContainer.new()
	vol_row.add_theme_constant_override("separation", 8)
	v.add_child(vol_row)
	var v_lbl := Label.new()
	v_lbl.text = "Volume"
	v_lbl.add_theme_font_size_override("font_size", 14)
	vol_row.add_child(v_lbl)
	_vol_slider = HSlider.new()
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 100.0
	_vol_slider.step = 1.0
	_vol_slider.value = 45.0
	_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vol_slider.value_changed.connect(func(val: float):
		if _ignore_vol or _bgm == null:
			return
		_bgm.call("set_volume", val / 100.0)
	)
	vol_row.add_child(_vol_slider)
	_vol_pct = Label.new()
	_vol_pct.text = "45%"
	_vol_pct.custom_minimum_size = Vector2(40, 0)
	_vol_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vol_pct.add_theme_font_size_override("font_size", 14)
	vol_row.add_child(_vol_pct)

	# Playback Error / Notice Label
	_err_lbl = Label.new()
	_err_lbl.text = ""
	_err_lbl.visible = false
	_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_err_lbl.add_theme_font_size_override("font_size", 14)
	_err_lbl.modulate = Color(1.0, 0.62, 0.44)
	v.add_child(_err_lbl)

	# Playlist
	var pl_lbl := Label.new()
	pl_lbl.text = "SONGS (FOLK · SHARED · YOURS)"
	pl_lbl.add_theme_font_size_override("font_size", 14)
	pl_lbl.modulate = Color(0.95, 0.80, 0.36)
	v.add_child(pl_lbl)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	if embedded or GameConfig.is_phone:
		v.add_child(_list_box)  # The whole page scrolls
	else:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(scroll)
		scroll.add_child(_list_box)

	# Admin-only: Publish YouTube / Google Drive song for everyone
	_admin_box = PanelContainer.new()
	_admin_box.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.13, 0.18, 0.90), Color(0.45, 0.86, 0.64, 0.65), 10, 8))
	_admin_box.visible = false
	v.add_child(_admin_box)

	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 5)
	_admin_box.add_child(av)

	var adm_hdr := Label.new()
	adm_hdr.text = "ADMIN: PUBLISH SONG FOR EVERYONE (YOUTUBE / GOOGLE DRIVE)"
	adm_hdr.add_theme_font_size_override("font_size", 11)
	adm_hdr.modulate = Color(0.48, 0.95, 0.68)
	av.add_child(adm_hdr)

	var row_meta := HBoxContainer.new()
	row_meta.add_theme_constant_override("separation", 6)
	av.add_child(row_meta)
	_adm_type_opt = OptionButton.new()
	_adm_type_opt.add_item("Auto-Detect")
	_adm_type_opt.set_item_metadata(0, "")
	_adm_type_opt.add_item("YouTube")
	_adm_type_opt.set_item_metadata(1, "youtube")
	_adm_type_opt.add_item("Google Drive")
	_adm_type_opt.set_item_metadata(2, "gdrive")
	_adm_type_opt.add_item("HTTPS URL")
	_adm_type_opt.set_item_metadata(3, "url")
	_adm_type_opt.custom_minimum_size = Vector2(108, 28)
	row_meta.add_child(_adm_type_opt)

	var inp_h: int = 38 if GameConfig.is_phone else 32
	_adm_title_edit = LineEdit.new()
	_adm_title_edit.placeholder_text = "Song title (e.g. Resham Firiri)"
	_adm_title_edit.max_length = 120
	_adm_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prep_line_edit(_adm_title_edit, inp_h)
	row_meta.add_child(_adm_title_edit)

	var row_src := HBoxContainer.new()
	row_src.add_theme_constant_override("separation", 6)
	av.add_child(row_src)
	_adm_artist_edit = LineEdit.new()
	_adm_artist_edit.placeholder_text = "Artist (optional)"
	_adm_artist_edit.max_length = 100
	_adm_artist_edit.custom_minimum_size = Vector2(120, inp_h)
	_prep_line_edit(_adm_artist_edit, inp_h)
	row_src.add_child(_adm_artist_edit)

	_adm_url_edit = LineEdit.new()
	_adm_url_edit.placeholder_text = "YouTube / Google Drive link"
	_adm_url_edit.max_length = 500
	_adm_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prep_line_edit(_adm_url_edit, inp_h)
	row_src.add_child(_adm_url_edit)

	var paste_btn := Button.new()
	paste_btn.text = "Paste"
	paste_btn.custom_minimum_size = Vector2(68, inp_h)
	paste_btn.tooltip_text = "Paste link from clipboard"
	paste_btn.pressed.connect(_on_paste_url_pressed)
	row_src.add_child(paste_btn)

	var pub_row := HBoxContainer.new()
	pub_row.add_theme_constant_override("separation", 6)
	av.add_child(pub_row)
	var pub_btn := Button.new()
	pub_btn.text = "Publish for Everyone"
	pub_btn.custom_minimum_size = Vector2(150, 30)
	pub_btn.pressed.connect(_on_admin_publish_pressed)
	pub_row.add_child(pub_btn)

	_adm_status_lbl = Label.new()
	_adm_status_lbl.text = "Drive files: set sharing to 'Anyone with the link'."
	_adm_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_adm_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_adm_status_lbl.add_theme_font_size_override("font_size", 10)
	_adm_status_lbl.modulate = Color(0.76, 0.88, 0.84)
	pub_row.add_child(_adm_status_lbl)

	# Add custom Nepali song button
	var add_btn := Button.new()
	add_btn.text = "+ Add your own song (MP3, OGG or WAV)"
	add_btn.custom_minimum_size = Vector2(0, 36)
	add_btn.pressed.connect(_on_add_song_pressed)
	v.add_child(add_btn)

	var note := Label.new()
	note.text = "Four songs made for this game, shared songs, and your own songs. Shared songs need the internet the first time."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.add_theme_font_size_override("font_size", 14)
	note.modulate = Color(0.72, 0.80, 0.84)
	v.add_child(note)

	if not OS.has_feature("web"):
		_file_dialog = FileDialog.new()
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.filters = PackedStringArray(["*.mp3,*.ogg,*.wav ; Audio Files"])
		_file_dialog.files_selected.connect(_on_native_files_selected)
		add_child(_file_dialog)


func _prep_line_edit(le: LineEdit, min_h: int) -> void:
	le.editable = true
	le.selecting_enabled = true
	le.focus_mode = Control.FOCUS_ALL
	le.mouse_filter = Control.MOUSE_FILTER_STOP
	le.caret_blink = true
	le.virtual_keyboard_enabled = true
	le.custom_minimum_size.y = min_h
	var sb_norm := _make_box_style(Color(0.03, 0.05, 0.08, 0.96), Color(0.55, 0.68, 0.78, 0.55), 8, 6)
	var sb_focus := _make_box_style(Color(0.05, 0.08, 0.13, 1.0), Color(0.98, 0.82, 0.36, 0.95), 8, 6)
	sb_focus.set_border_width_all(2)
	le.add_theme_stylebox_override("normal", sb_norm)
	le.add_theme_stylebox_override("focus", sb_focus)
	le.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99))
	le.add_theme_color_override("font_placeholder_color", Color(0.62, 0.70, 0.76))
	le.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			le.grab_focus()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
				DisplayServer.virtual_keyboard_show(le.text)
			le.accept_event()
	)


func _on_paste_url_pressed() -> void:
	if _adm_url_edit == null:
		return
	if OS.has_feature("web") and DisplayServer.get_name() != "headless":
		JavaScriptBridge.eval("window.DarjeelingBGM && window.DarjeelingBGM.requestClipboardIntoSlot('url', 'Paste YouTube or Google Drive song link:', %s);" % JSON.stringify(_adm_url_edit.text))
		return
	var clip: String = DisplayServer.clipboard_get().strip_edges()
	if clip != "":
		_adm_url_edit.text = clip
		_adm_url_edit.caret_column = clip.length()
		_adm_url_edit.grab_focus()


func _on_admin_publish_pressed() -> void:
	if _bgm == null:
		return
	var hint: String = String(_adm_type_opt.get_item_metadata(_adm_type_opt.selected))
	var res: Dictionary = _bgm.call("publish_shared_track", _adm_title_edit.text, _adm_artist_edit.text, _adm_url_edit.text, hint)
	if bool(res.get("ok", false)):
		_adm_title_edit.text = ""
		_adm_artist_edit.text = ""
		_adm_url_edit.text = ""
		_adm_status_lbl.text = "Published (%s)! Everyone can now listen." % String(res.get("sourceType", ""))
		_adm_status_lbl.modulate = Color(0.45, 0.96, 0.64)
	else:
		_adm_status_lbl.text = String(res.get("error", "Could not publish track."))
		_adm_status_lbl.modulate = Color(1.0, 0.56, 0.44)


func _on_add_song_pressed() -> void:
	if _bgm == null:
		return
	if OS.has_feature("web"):
		_bgm.call("pick_user_song")
	elif _file_dialog != null:
		_file_dialog.popup_centered(Vector2i(640, 420))


func _on_native_files_selected(paths: PackedStringArray) -> void:
	if _bgm == null:
		return
	for p in paths:
		_bgm.call("add_custom_file", p)


func _rebuild_playlist() -> void:
	if _list_box == null or _bgm == null:
		return
	for ch in _list_box.get_children():
		ch.queue_free()
	var tracks: Array = _bgm.call("get_tracks")
	var cur_idx: int = int(_bgm.call("get_current_index"))
	var playing: bool = bool(_bgm.call("is_playing"))
	var is_admin: bool = _online != null and bool(_online.get("is_owner"))

	for i in range(tracks.size()):
		var tr: Dictionary = tracks[i]
		var tr_id: String = String(tr.get("id", ""))
		var src: String = String(tr.get("source", "builtin"))
		var is_active: bool = i == cur_idx
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		_list_box.add_child(row)

		var btn := Button.new()
		var prefix: String = "♪ " if (is_active and playing) else ("• " if is_active else "")
		var tag: String = ""
		if src == "shared":
			var stype: String = String(tr.get("sourceType", "youtube"))
			tag = "[YT] " if stype == "youtube" else ("[Drive] " if stype == "gdrive" else "[URL] ")
		btn.text = "%s%s%s" % [prefix, tag, String(tr.get("title", "Track"))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 32)
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if is_active:
			btn.modulate = Color(1.0, 0.88, 0.40)
		elif src == "shared":
			btn.modulate = Color(0.68, 0.94, 0.84)
		var captured_i: int = i
		btn.pressed.connect(func():
			if _bgm:
				_bgm.call("play_track", captured_i, true)
		)
		row.add_child(btn)

		var can_delete: bool = (src == "web_custom" or src == "native_custom") or (src == "shared" and is_admin and not bool(tr.get("featured", false)))
		if can_delete:
			var del_b := Button.new()
			del_b.text = "✕"
			del_b.custom_minimum_size = Vector2(32, 32)
			del_b.tooltip_text = "Remove shared song" if src == "shared" else "Remove song"
			del_b.pressed.connect(func():
				if _bgm:
					if src == "shared":
						_bgm.call("remove_shared_track", tr_id)
					else:
						_bgm.call("remove_custom_track", tr_id)
			)
			row.add_child(del_b)


func _refresh_state() -> void:
	if _bgm == null:
		return
	var tr: Dictionary = _bgm.call("get_current_track")
	var playing: bool = bool(_bgm.call("is_playing"))
	var paused: bool = bool(_bgm.call("is_paused"))
	var vol: float = float(_bgm.get("volume"))
	var is_muted: bool = bool(_bgm.get("muted"))
	var is_shuf: bool = bool(_bgm.get("shuffle"))
	var err_msg: String = String(_bgm.get("last_error"))
	var is_admin: bool = _online != null and bool(_online.get("is_owner"))

	if _admin_box != null:
		_admin_box.visible = is_admin
	if _err_lbl != null:
		_err_lbl.visible = err_msg != ""
		_err_lbl.text = err_msg
	if _title_lbl != null:
		_title_lbl.text = String(tr.get("title", "No track"))
	if _sub_lbl != null:
		_sub_lbl.text = String(tr.get("subtitle", ""))
	if _status_lbl != null:
		_status_lbl.text = "Playing" if playing else ("Paused" if paused else "Stopped")
		_status_lbl.modulate = Color(0.45, 0.94, 0.62) if playing else Color(0.96, 0.80, 0.34)
	if _play_btn != null:
		_play_btn.text = "Pause" if playing else "▶ Play"
	if _shuf_btn != null:
		_shuf_btn.text = "Shuffle: On" if is_shuf else "Shuffle: Off"
	if _rep_btn != null:
		_rep_btn.text = "Repeat: %s" % String(_bgm.call("get_repeat_label"))
	if _mute_btn != null:
		_mute_btn.text = "Unmute" if is_muted else "Mute"
		_mute_btn.modulate = Color(1.0, 0.55, 0.45) if is_muted else Color(1, 1, 1)
	if _vol_slider != null:
		_ignore_vol = true
		_vol_slider.value = round(vol * 100.0)
		_ignore_vol = false
	if _vol_pct != null:
		_vol_pct.text = "0%" if is_muted else "%d%%" % int(round(vol * 100.0))
	_rebuild_playlist()
