class_name SteeringWheel
extends Control
## Interactive translucent 3-spoke steering wheel for Car Control mode.

signal horn_pressed

const MOUSE := -2
const NONE := -1
const MAX_ANGLE := deg_to_rad(135.0)

var value: float = 0.0  # -1.0 (full left) .. +1.0 (full right)
var _angle: float = 0.0
var _finger: int = NONE
var _last_at: Vector2 = Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	visibility_changed.connect(func(): if not is_visible_in_tree(): release())


func release() -> void:
	_finger = NONE


func _process(delta: float) -> void:
	if _finger == NONE and absf(value) > 0.001:
		value = lerpf(value, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		if absf(value) < 0.005:
			value = 0.0
		_angle = value * MAX_ANGLE
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var at: Vector2 = make_input_local(event).position
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		if event.pressed and _finger == NONE and at.distance_to(c) <= r + 18.0:
			if at.distance_to(c) <= r * 0.28:
				horn_pressed.emit()
				get_viewport().set_input_as_handled()
				return
			_finger = event.index
			_update_from_pos(at)
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == _finger:
			release()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _finger:
		_update_from_pos(make_input_local(event).position)
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	accept_event()
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _finger == NONE:
			if event.position.distance_to(c) <= r * 0.28:
				horn_pressed.emit()
				return
			_finger = MOUSE
			_update_from_pos(event.position)
		elif not event.pressed and _finger == MOUSE:
			release()
	elif event is InputEventMouseMotion and _finger == MOUSE:
		_update_from_pos(event.position)


func _update_from_pos(at: Vector2) -> void:
	var c := size * 0.5
	var dx := (at.x - c.x) / maxf(1.0, minf(size.x, size.y) * 0.42)
	value = clampf(dx, -1.0, 1.0)
	_angle = value * MAX_ANGLE
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 6.0
	var rim_col := Color(0.92, 0.95, 0.98, 0.85)
	var fill_col := Color(0.06, 0.08, 0.12, 0.34)
	var spoke_col := Color(0.88, 0.92, 0.96, 0.62)

	# Subtle dark backdrop + outer translucent white rim
	draw_circle(c, r, fill_col)
	draw_arc(c, r, 0.0, TAU, 64, rim_col, 7.0, true)
	draw_arc(c, r - 6.0, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.25), 1.5, true)

	# 3-spoke steering wheel rotated by _angle
	for deg in [180.0, 35.0, -35.0]:
		var a := _angle + deg_to_rad(deg)
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * (r * 0.25), c + dir * (r - 5.0), spoke_col, 9.0, true)

	# Center horn hub
	draw_circle(c, r * 0.26, Color(0.10, 0.13, 0.18, 0.72))
	draw_arc(c, r * 0.26, 0.0, TAU, 32, rim_col, 2.5, true)
	# Horn icon dot
	draw_circle(c, 5.0, Color(0.95, 0.97, 1.0, 0.90))
