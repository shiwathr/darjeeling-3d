class_name ControlsRemapPanel
extends PanelContainer
## Reusable live Keyboard & Joystick/Gamepad remapping panel for DARJEELING 3D.
## Works seamlessly in both Main Menu Settings and in-game HUD Customize Mode.

signal closed

var _list_box: VBoxContainer
var _status_lbl: Label
var _capturing_action: String = ""
var _capturing_slot: String = ""
var _slot_buttons: Dictionary = {}  # "action:slot" -> Button


func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.07, 0.11, 0.96)
	sb.border_color = Color(0.95, 0.78, 0.32, 0.80)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(16)
	add_theme_stylebox_override("panel", sb)

	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -400; offset_right = 400; offset_top = -270; offset_bottom = 270

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	add_child(root_v)

	var header := HBoxContainer.new()
	root_v.add_child(header)
	var title := Label.new()
	title.text = "KEYS AND GAMEPAD"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	title.modulate = Color(1.0, 0.86, 0.38)
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Done"
	close_btn.custom_minimum_size = Vector2(72, 28)
	close_btn.pressed.connect(func():
		_cancel_capture()
		visible = false
		emit_signal("closed")
	)
	header.add_child(close_btn)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.modulate = Color(0.68, 0.90, 0.98)
	_status_lbl.text = "Choose a box, then press the key or gamepad button you want."
	root_v.add_child(_status_lbl)

	var col_hdr := HBoxContainer.new()
	var h_act := Label.new(); h_act.text = "ACTION"; h_act.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h_act.add_theme_font_size_override("font_size", 14); h_act.modulate = Color(0.75, 0.80, 0.84)
	var h_key := Label.new(); h_key.text = "KEYBOARD"; h_key.custom_minimum_size = Vector2(148, 0); h_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; h_key.add_theme_font_size_override("font_size", 14); h_key.modulate = Color(0.75, 0.80, 0.84)
	var h_joy := Label.new(); h_joy.text = "GAMEPAD"; h_joy.custom_minimum_size = Vector2(148, 0); h_joy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; h_joy.add_theme_font_size_override("font_size", 14); h_joy.modulate = Color(0.75, 0.80, 0.84)
	var h_sp := Label.new(); h_sp.custom_minimum_size = Vector2(30, 0)
	col_hdr.add_child(h_act); col_hdr.add_child(h_key); col_hdr.add_child(h_joy); col_hdr.add_child(h_sp)
	root_v.add_child(col_hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_list_box)

	_populate_rows()

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	root_v.add_child(foot)
	var pad_info := Label.new()
	pad_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad_info.add_theme_font_size_override("font_size", 14)
	pad_info.modulate = Color(0.76, 0.90, 0.78) if GameConfig.gamepad_connected else Color(0.72, 0.76, 0.80)
	pad_info.text = "Gamepad: %s" % (GameConfig.gamepad_name if GameConfig.gamepad_connected else "not connected")
	foot.add_child(pad_info)
	var rst_btn := Button.new()
	rst_btn.text = "Reset all"
	rst_btn.pressed.connect(func():
		_cancel_capture()
		ControlsManager.reset_bindings_defaults()
		refresh()
		_status_lbl.text = "All keys and gamepad buttons are back to normal."
	)
	foot.add_child(rst_btn)

	ControlsManager.bindings_changed.connect(refresh)


func open_panel() -> void:
	refresh()
	visible = true


func _populate_rows() -> void:
	for c in _list_box.get_children():
		c.queue_free()
	_slot_buttons.clear()

	for entry in ControlsManager.get_rebindable_actions():
		var aid := String(entry["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)

		var lbl := Label.new()
		lbl.text = "%s" % String(entry["label"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 14)
		row.add_child(lbl)

		var b_key := Button.new()
		b_key.custom_minimum_size = Vector2(148, 30)
		b_key.text = ControlsManager.get_binding_label(aid, "key")
		b_key.pressed.connect(func(): _begin_capture(aid, "key"))
		row.add_child(b_key)
		_slot_buttons[aid + ":key"] = b_key

		var b_joy := Button.new()
		b_joy.custom_minimum_size = Vector2(148, 30)
		b_joy.text = ControlsManager.get_binding_label(aid, "joy")
		b_joy.pressed.connect(func(): _begin_capture(aid, "joy"))
		row.add_child(b_joy)
		_slot_buttons[aid + ":joy"] = b_joy

		var b_clr := Button.new()
		b_clr.text = "✕"
		b_clr.tooltip_text = "Clear joypad binding"
		b_clr.custom_minimum_size = Vector2(60 if GameConfig.is_phone else 28, 30)
		b_clr.pressed.connect(func():
			_cancel_capture()
			ControlsManager.clear_action_slot(aid, "joy")
			refresh()
		)
		row.add_child(b_clr)

		_list_box.add_child(row)


func refresh() -> void:
	for entry in ControlsManager.get_rebindable_actions():
		var aid := String(entry["id"])
		for slot_v in ["key", "joy"]:
			var slot: String = String(slot_v)
			var key: String = aid + ":" + slot
			if _slot_buttons.has(key):
				var b: Button = _slot_buttons[key]
				if aid == _capturing_action and slot == _capturing_slot:
					b.text = "Press..."
					b.modulate = Color(1.0, 0.88, 0.30)
				else:
					b.text = ControlsManager.get_binding_label(aid, slot)
					b.modulate = Color(1, 1, 1)


func _begin_capture(action_id: String, slot: String) -> void:
	_capturing_action = action_id
	_capturing_slot = slot
	var meta := ControlsManager.get_action_meta(action_id)
	_status_lbl.text = "Press a %s for %s. Esc cancels." % ["key" if slot == "key" else "gamepad button", String(meta["label"])]
	refresh()


func _cancel_capture() -> void:
	_capturing_action = ""
	_capturing_slot = ""
	refresh()


func _input(event: InputEvent) -> void:
	if not visible or _capturing_action == "":
		return

	if _capturing_slot == "key" and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_status_lbl.text = "Cancelled."
			_cancel_capture()
			get_viewport().set_input_as_handled()
			return
		ControlsManager.set_action_binding(_capturing_action, "key", event)
		_status_lbl.text = "%s is now the key for %s." % [OS.get_keycode_string(event.keycode if event.keycode != 0 else event.physical_keycode), String(ControlsManager.get_action_meta(_capturing_action)["label"])]
		_cancel_capture()
		get_viewport().set_input_as_handled()
	elif _capturing_slot == "joy":
		if event is InputEventJoypadButton and event.pressed:
			ControlsManager.set_action_binding(_capturing_action, "joy", event)
			_status_lbl.text = "Saved for %s." % String(ControlsManager.get_action_meta(_capturing_action)["label"])
			_cancel_capture()
			get_viewport().set_input_as_handled()
		elif event is InputEventJoypadMotion and absf(event.axis_value) >= 0.58:
			ControlsManager.set_action_binding(_capturing_action, "joy", event)
			_status_lbl.text = "Saved for %s." % String(ControlsManager.get_action_meta(_capturing_action)["label"])
			_cancel_capture()
			get_viewport().set_input_as_handled()
