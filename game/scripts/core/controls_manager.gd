extends Node
## Centralized customizable controls manager for DARJEELING 3D (Mobile + PC + Gamepad).
## Manages:
## 1) Rebindable Keyboard & Joystick/Gamepad InputMap bindings (persisted separately per slot)
## 2) Customizable on-screen button layouts (position offset, size scale, opacity, visibility,
##    custom display label, and assignable action_id — including extra user-added buttons).

signal bindings_changed
signal layout_changed

const SAVE_PATH := "user://darjeeling_controls.json"

## Ordered catalog of all actions assignable to on-screen buttons and/or Key/Joy bindings.
const ACTION_CATALOG := [
	{"id": "throttle",        "label": "Move Fwd / Gas",    "short": "GO",      "hold": true,  "rebind": true,  "group": "Movement"},
	{"id": "brake",           "label": "Move Back / Brake", "short": "BACK",    "hold": true,  "rebind": true,  "group": "Movement"},
	{"id": "steer_left",      "label": "Turn / Steer Left", "short": "◀",       "hold": true,  "rebind": true,  "group": "Movement"},
	{"id": "steer_right",     "label": "Turn / Steer Right","short": "▶",       "hold": true,  "rebind": true,  "group": "Movement"},
	{"id": "handbrake",       "label": "Handbrake",         "short": "PARK",    "hold": false, "rebind": true,  "group": "Car"},
	{"id": "reverse",         "label": "Car Reverse",       "short": "REV",     "hold": true,  "rebind": false, "group": "Car"},
	{"id": "avatar_sprint",   "label": "Sprint / Fast Soar","short": "SPRINT",  "hold": true,  "rebind": true,  "group": "Avatar"},
	{"id": "avatar_jump",     "label": "Jump / Wing Flap",  "short": "JUMP",    "hold": false, "rebind": true,  "group": "Avatar"},
	{"id": "avatar_climb",    "label": "Climb / Ascend",    "short": "CLIMB",   "hold": true,  "rebind": true,  "group": "Avatar"},
	{"id": "avatar_sit",      "label": "Sit / Perch",       "short": "SIT",     "hold": false, "rebind": true,  "group": "Avatar"},
	{"id": "avatar_fire",     "label": "Fire / Attack",     "short": "FIRE",    "hold": false, "rebind": true,  "group": "Avatar"},
	{"id": "cycle_weapon",    "label": "Switch Weapon",     "short": "WPN",     "hold": false, "rebind": true,  "group": "Avatar"},
	{"id": "avatar_skill",    "label": "Avatar Skill",      "short": "SKILL",   "hold": false, "rebind": true,  "group": "Avatar"},
	{"id": "avatar_walk",     "label": "Walk / Run",        "short": "WALK",    "hold": false, "rebind": true,  "group": "Avatar"},
	{"id": "avatar_face",     "label": "Face Ahead (Sidestep)", "short": "FACE", "hold": true, "rebind": true,  "group": "Avatar"},
	{"id": "avatar_up",       "label": "Eagle Climb Up",    "short": "▲ UP",    "hold": true,  "rebind": true,  "group": "Eagle"},
	{"id": "avatar_down",     "label": "Eagle Dive Down",   "short": "▼ DIVE",  "hold": true,  "rebind": true,  "group": "Eagle"},
	{"id": "avatar_cycle",    "label": "Switch Avatar",     "short": "AVATAR",  "hold": false, "rebind": true,  "group": "World"},
	{"id": "camera_switch",   "label": "Switch Camera",     "short": "CAM",     "hold": false, "rebind": true,  "group": "Camera"},
	{"id": "bird_eye",        "label": "Bird's-Eye View",   "short": "MAP",     "hold": false, "rebind": true,  "group": "Camera"},
	{"id": "toggle_labels",   "label": "Place Names",       "short": "NAMES",   "hold": false, "rebind": true,  "group": "World"},
	{"id": "toggle_build",    "label": "Build Mode",        "short": "BUILD",   "hold": false, "rebind": true,  "group": "World"},
	{"id": "toggle_chests",   "label": "Treasure Chests",   "short": "CHEST",   "hold": false, "rebind": false, "group": "World"},
	{"id": "headlights",      "label": "Headlights",        "short": "LIGHTS",  "hold": false, "rebind": true,  "group": "Car"},
	{"id": "indicator_left",  "label": "Left Indicator",    "short": "◄ TURN",  "hold": false, "rebind": true,  "group": "Car"},
	{"id": "indicator_right", "label": "Right Indicator",   "short": "TURN ►",  "hold": false, "rebind": true,  "group": "Car"},
	{"id": "horn",            "label": "Horn",              "short": "HORN",    "hold": true,  "rebind": true,  "group": "Car"},
	{"id": "reset_vehicle",   "label": "Reset to Road",     "short": "RESET",   "hold": false, "rebind": true,  "group": "World"},
	{"id": "cycle_time",      "label": "Cycle Time",        "short": "TIME",    "hold": false, "rebind": true,  "group": "World"},
	{"id": "cycle_weather",   "label": "Cycle Weather",     "short": "FOG",     "hold": false, "rebind": true,  "group": "World"},
	{"id": "taxi_mission",    "label": "Taxi Mission",      "short": "TAXI",    "hold": false, "rebind": true,  "group": "World"},
	{"id": "toggle_bgm",      "label": "Nepali BGM Player", "short": "BGM",     "hold": false, "rebind": true,  "group": "World"},
	{"id": "pause",           "label": "Pause Menu",        "short": "PAUSE",   "hold": false, "rebind": true,  "group": "World"},
	{"id": "none",            "label": "(Unassigned)",      "short": "EMPTY",   "hold": false, "rebind": false, "group": "Other"},
]

## Default extra avatar bindings ensured in InputMap at startup
const EXTRA_DEFAULT_KEYS := {
	"avatar_sprint": KEY_SHIFT,
	"avatar_jump":   KEY_SPACE,
	"avatar_climb":  KEY_E,
	"avatar_walk":   KEY_CAPSLOCK,
	"avatar_face":   KEY_O,
	"avatar_sit":    KEY_Z,
	"avatar_fire":   KEY_J,
	"cycle_weapon":  KEY_1,
	"avatar_skill":  KEY_X,
	"avatar_up":     KEY_F,
	"avatar_down":   KEY_Q,
	"avatar_cycle":  KEY_V,
	"bird_eye":      KEY_G,
	"toggle_labels": KEY_L,
	"toggle_build":  KEY_B,
	"toggle_bgm":    KEY_U,
}

const EXTRA_DEFAULT_JOY_BTN := {
	"avatar_sprint": JOY_BUTTON_LEFT_SHOULDER,
	"avatar_jump":   JOY_BUTTON_A,
	"avatar_climb":  JOY_BUTTON_RIGHT_SHOULDER,
	"avatar_sit":    JOY_BUTTON_LEFT_STICK,
	"avatar_fire":   JOY_BUTTON_X,
	"avatar_skill":  JOY_BUTTON_B,
	"avatar_up":     JOY_BUTTON_DPAD_UP,
	"avatar_down":   JOY_BUTTON_DPAD_DOWN,
	"avatar_cycle":  JOY_BUTTON_BACK,
	"bird_eye":      JOY_BUTTON_RIGHT_STICK,
}

## Original InputMap snapshot for clean Reset Defaults
var _default_events: Dictionary = {}

## Saved per-button customizations: button_id -> {dx, dy, scale, opacity, visible, action_id, label}
var button_layouts: Dictionary = {}

## Extra user-added custom floating buttons (up to 4): Array of {id, action_id, label, x_frac, y_frac, scale, opacity, visible}
var custom_buttons: Array = []

## Saved custom Key/Joy slot overrides: action_id -> {"key": {...}, "joy": {...}}
var custom_bindings: Dictionary = {}

var global_button_opacity: float = 0.88
var global_button_scale: float = 1.0


func _ready() -> void:
	_ensure_extra_actions()
	_snapshot_defaults()
	load_controls()
	apply_all_bindings()


func _ensure_extra_actions() -> void:
	for act in EXTRA_DEFAULT_KEYS.keys():
		if not InputMap.has_action(act):
			InputMap.add_action(act, 0.2)
		if InputMap.action_get_events(act).is_empty():
			var ev := InputEventKey.new()
			ev.keycode = int(EXTRA_DEFAULT_KEYS[act])
			InputMap.action_add_event(act, ev)
		if EXTRA_DEFAULT_JOY_BTN.has(act):
			var has_joy := false
			for existing in InputMap.action_get_events(act):
				if existing is InputEventJoypadButton or existing is InputEventJoypadMotion:
					has_joy = true
					break
			if not has_joy:
				var jv := InputEventJoypadButton.new()
				jv.button_index = int(EXTRA_DEFAULT_JOY_BTN[act])
				InputMap.action_add_event(act, jv)


func _snapshot_defaults() -> void:
	_default_events.clear()
	for entry in ACTION_CATALOG:
		var aid := String(entry["id"])
		if bool(entry["rebind"]) and InputMap.has_action(aid):
			_default_events[aid] = InputMap.action_get_events(aid).duplicate(true)


func get_rebindable_actions() -> Array:
	var out: Array = []
	for entry in ACTION_CATALOG:
		if bool(entry["rebind"]):
			out.append(entry)
	return out


func get_action_meta(action_id: String) -> Dictionary:
	for entry in ACTION_CATALOG:
		if String(entry["id"]) == action_id:
			return entry
	return ACTION_CATALOG[ACTION_CATALOG.size() - 1]


func get_button_config(btn_id: String, default_action: String, default_label: String) -> Dictionary:
	if button_layouts.has(btn_id):
		var c: Dictionary = button_layouts[btn_id]
		return {
			"dx": float(c.get("dx", 0.0)),
			"dy": float(c.get("dy", 0.0)),
			"scale": clampf(float(c.get("scale", 1.0)), 0.65, 1.80),
			"opacity": clampf(float(c.get("opacity", global_button_opacity)), 0.25, 1.0),
			"visible": bool(c.get("visible", true)),
			"action_id": String(c.get("action_id", default_action)),
			"label": String(c.get("label", default_label)),
		}
	return {
		"dx": 0.0,
		"dy": 0.0,
		"scale": 1.0,
		"opacity": global_button_opacity,
		"visible": true,
		"action_id": default_action,
		"label": default_label,
	}


func set_button_config(btn_id: String, cfg: Dictionary, save_now: bool = true) -> void:
	button_layouts[btn_id] = {
		"dx": snappedf(float(cfg.get("dx", 0.0)), 1.0),
		"dy": snappedf(float(cfg.get("dy", 0.0)), 1.0),
		"scale": snappedf(clampf(float(cfg.get("scale", 1.0)), 0.65, 1.80), 0.05),
		"opacity": snappedf(clampf(float(cfg.get("opacity", 0.88)), 0.25, 1.0), 0.05),
		"visible": bool(cfg.get("visible", true)),
		"action_id": String(cfg.get("action_id", "none")),
		"label": String(cfg.get("label", "")).left(18),
	}
	if save_now:
		save_controls()
	emit_signal("layout_changed")


func add_custom_button(action_id: String = "avatar_fire") -> Dictionary:
	if custom_buttons.size() >= 4:
		return {}
	var meta := get_action_meta(action_id)
	var cid := "custom_%d" % (custom_buttons.size() + 1)
	var rec := {
		"id": cid,
		"action_id": action_id,
		"label": String(meta["short"]),
		"dx": float((custom_buttons.size() - 1) * 92.0),
		"dy": -120.0,
		"scale": 1.0,
		"opacity": 0.90,
		"visible": true,
	}
	custom_buttons.append(rec)
	button_layouts[cid] = rec.duplicate()
	save_controls()
	emit_signal("layout_changed")
	return rec


func reset_layout_defaults() -> void:
	button_layouts.clear()
	custom_buttons.clear()
	global_button_opacity = 0.88
	global_button_scale = 1.0
	save_controls()
	emit_signal("layout_changed")


func set_action_binding(action_id: String, slot: String, event: InputEvent) -> bool:
	## slot is "key" or "joy". Updates InputMap immediately & persists to disk.
	if not InputMap.has_action(action_id):
		return false
	var serialized := serialize_event(event)
	if serialized.is_empty():
		return false
	if not custom_bindings.has(action_id):
		custom_bindings[action_id] = {}
	custom_bindings[action_id][slot] = serialized
	_apply_single_binding(action_id)
	save_controls()
	emit_signal("bindings_changed")
	return true


func clear_action_slot(action_id: String, slot: String) -> void:
	if not InputMap.has_action(action_id):
		return
	if not custom_bindings.has(action_id):
		custom_bindings[action_id] = {}
	custom_bindings[action_id][slot] = {"cleared": true}
	_apply_single_binding(action_id)
	save_controls()
	emit_signal("bindings_changed")


func reset_bindings_defaults() -> void:
	custom_bindings.clear()
	for aid in _default_events.keys():
		if not InputMap.has_action(aid):
			InputMap.add_action(aid, 0.2)
		InputMap.action_erase_events(aid)
		for ev in _default_events[aid]:
			InputMap.action_add_event(aid, ev.duplicate(true))
	save_controls()
	emit_signal("bindings_changed")


func apply_all_bindings() -> void:
	for aid in custom_bindings.keys():
		if InputMap.has_action(String(aid)):
			_apply_single_binding(String(aid))


func _apply_single_binding(action_id: String) -> void:
	if not _default_events.has(action_id):
		return
	var overrides: Dictionary = custom_bindings.get(action_id, {})
	var base_events: Array = _default_events[action_id]

	InputMap.action_erase_events(action_id)

	# Keyboard slot
	if overrides.has("key"):
		var kd: Dictionary = overrides["key"]
		if not bool(kd.get("cleared", false)):
			var ev := deserialize_event(kd)
			if ev != null:
				InputMap.action_add_event(action_id, ev)
	else:
		for ev in base_events:
			if ev is InputEventKey:
				InputMap.action_add_event(action_id, ev.duplicate(true))

	# Joy / Gamepad slot
	if overrides.has("joy"):
		var jd: Dictionary = overrides["joy"]
		if not bool(jd.get("cleared", false)):
			var ev := deserialize_event(jd)
			if ev != null:
				InputMap.action_add_event(action_id, ev)
	else:
		for ev in base_events:
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				InputMap.action_add_event(action_id, ev.duplicate(true))


func get_binding_label(action_id: String, slot: String) -> String:
	if not InputMap.has_action(action_id):
		return "—"
	for ev in InputMap.action_get_events(action_id):
		if slot == "key" and ev is InputEventKey:
			var k := OS.get_keycode_string(ev.keycode if ev.keycode != 0 else ev.physical_keycode)
			return k if k != "" else "Key"
		elif slot == "joy" and ev is InputEventJoypadButton:
			return _joy_button_name(ev.button_index)
		elif slot == "joy" and ev is InputEventJoypadMotion:
			return _joy_axis_name(ev.axis, ev.axis_value)
	return "Unbound"


static func serialize_event(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var kc: int = int(ev.keycode) if int(ev.keycode) != 0 else int(ev.physical_keycode)
		if kc == 0:
			return {}
		return {"type": "key", "keycode": kc}
	elif ev is InputEventJoypadButton:
		return {"type": "joy_btn", "button_index": int(ev.button_index)}
	elif ev is InputEventJoypadMotion:
		var sgn := 1.0 if ev.axis_value >= 0.0 else -1.0
		return {"type": "joy_axis", "axis": int(ev.axis), "axis_value": sgn}
	return {}


static func deserialize_event(d: Dictionary) -> InputEvent:
	var t := String(d.get("type", ""))
	if t == "key":
		var e := InputEventKey.new()
		e.keycode = int(d.get("keycode", 0))
		return e if e.keycode != 0 else null
	elif t == "joy_btn":
		var e := InputEventJoypadButton.new()
		e.button_index = int(d.get("button_index", 0))
		return e
	elif t == "joy_axis":
		var e := InputEventJoypadMotion.new()
		e.axis = int(d.get("axis", 0))
		e.axis_value = float(d.get("axis_value", 1.0))
		return e
	return null


static func _joy_button_name(idx: int) -> String:
	match idx:
		JOY_BUTTON_A: return "A / ✕"
		JOY_BUTTON_B: return "B / ○"
		JOY_BUTTON_X: return "X / □"
		JOY_BUTTON_Y: return "Y / △"
		JOY_BUTTON_BACK: return "Back"
		JOY_BUTTON_START: return "Start"
		JOY_BUTTON_LEFT_STICK: return "L3"
		JOY_BUTTON_RIGHT_STICK: return "R3"
		JOY_BUTTON_LEFT_SHOULDER: return "LB / L1"
		JOY_BUTTON_RIGHT_SHOULDER: return "RB / R1"
		JOY_BUTTON_DPAD_UP: return "D-Up"
		JOY_BUTTON_DPAD_DOWN: return "D-Down"
		JOY_BUTTON_DPAD_LEFT: return "D-Left"
		JOY_BUTTON_DPAD_RIGHT: return "D-Right"
	return "Btn %d" % idx


static func _joy_axis_name(axis: int, val: float) -> String:
	var pos := val >= 0.0
	match axis:
		JOY_AXIS_LEFT_X: return "L-Stick →" if pos else "L-Stick ←"
		JOY_AXIS_LEFT_Y: return "L-Stick ↓" if pos else "L-Stick ↑"
		JOY_AXIS_RIGHT_X: return "R-Stick →" if pos else "R-Stick ←"
		JOY_AXIS_RIGHT_Y: return "R-Stick ↓" if pos else "R-Stick ↑"
		JOY_AXIS_TRIGGER_LEFT: return "LT / L2"
		JOY_AXIS_TRIGGER_RIGHT: return "RT / R2"
	return "Axis %d%s" % [axis, "+" if pos else "-"]


func save_controls() -> bool:
	var payload := {
		"version": 2,
		"global_button_opacity": global_button_opacity,
		"global_button_scale": global_button_scale,
		"button_layouts": button_layouts,
		"custom_buttons": custom_buttons,
		"custom_bindings": custom_bindings,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


func load_controls() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	global_button_opacity = clampf(float(parsed.get("global_button_opacity", 0.88)), 0.25, 1.0)
	global_button_scale = clampf(float(parsed.get("global_button_scale", 1.0)), 0.65, 1.80)
	if typeof(parsed.get("button_layouts")) == TYPE_DICTIONARY:
		button_layouts = parsed["button_layouts"]
		# Version 2 moved the phone buttons, so old moves would push them to odd places
		if GameConfig.is_phone and int(parsed.get("version", 1)) < 2:
			for id in button_layouts:
				if not String(id).begins_with("custom_"):
					button_layouts[id]["dx"] = 0.0
					button_layouts[id]["dy"] = 0.0
	if typeof(parsed.get("custom_buttons")) == TYPE_ARRAY:
		custom_buttons = parsed["custom_buttons"]
	if typeof(parsed.get("custom_bindings")) == TYPE_DICTIONARY:
		custom_bindings = parsed["custom_bindings"]
