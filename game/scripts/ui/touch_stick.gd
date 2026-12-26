class_name TouchStick
extends Control
## An on-screen joystick for a thumb or the mouse. Works while other fingers hold buttons.

## x = right, y = up, length 0 to 1.
signal moved(value: Vector2)

const DEAD_ZONE := 0.12
const MOUSE := -2
const NONE := -1
const GRAB_MARGIN := 26.0  # Thumbs often land just outside the circle

## Set while a menu is open.
static var locked: bool = false

var value: Vector2 = Vector2.ZERO
var accent: Color = Color(0.95, 0.78, 0.30)
var _finger: int = NONE


## Turns the stick into walking: up walks, sideways turns while walking, down steps back.
static func to_walk(stick: Vector2) -> Vector2:
	var push := stick.length()
	if push < 0.01:
		return Vector2.ZERO
	var angle := atan2(stick.x, stick.y)
	if absf(angle) > deg_to_rad(140.0):
		return Vector2(0.0, -push)
	return Vector2(clampf(angle / deg_to_rad(60.0), -1.0, 1.0) * push, push)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	visibility_changed.connect(func(): if not is_visible_in_tree(): release())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		release()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if _finger != NONE or locked or not is_visible_in_tree():
				return
			var at: Vector2 = make_input_local(event).position
			if at.distance_to(size * 0.5) <= _radius() + GRAB_MARGIN:
				_finger = event.index
				_move_to(at)
				get_viewport().set_input_as_handled()
		elif event.index == _finger:
			release()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _finger:
		_move_to(make_input_local(event).position)
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	accept_event()
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return  # Already handled as a finger
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _finger == NONE:
			_finger = MOUSE
			_move_to(event.position)
		elif not event.pressed and _finger == MOUSE:
			release()
	elif event is InputEventMouseMotion and _finger == MOUSE:
		_move_to(event.position)


func release() -> void:
	if _finger == NONE:
		return
	_finger = NONE
	_set_value(Vector2.ZERO)


func _move_to(at: Vector2) -> void:
	var offset := (at - size * 0.5) / (_radius() * 0.72)
	var raw := Vector2(offset.x, -offset.y).limit_length(1.0)
	var push := raw.length()
	_set_value(Vector2.ZERO if push < DEAD_ZONE else raw / push * inverse_lerp(DEAD_ZONE, 1.0, push))


func _set_value(new_value: Vector2) -> void:
	value = new_value
	moved.emit(value)
	queue_redraw()


func _radius() -> float:
	return minf(size.x, size.y) * 0.5


func _draw() -> void:
	var c := size * 0.5
	var r := _radius()
	draw_circle(c, r, Color(0.04, 0.07, 0.10, 0.55))
	draw_arc(c, r - 1.5, 0.0, TAU, 48, Color(accent, 0.65), 3.0, true)
	for i in range(4):
		var dir := Vector2.UP.rotated(i * PI * 0.5)
		var side := dir.orthogonal() * 7.0
		var tip := c + dir * (r - 10.0)
		draw_colored_polygon(PackedVector2Array([tip, tip - dir * 10.0 + side, tip - dir * 10.0 - side]), Color(accent, 0.55))
	var knob := c + Vector2(value.x, -value.y) * r * 0.58
	draw_circle(knob, r * 0.40, Color(accent, 0.95 if _finger != NONE else 0.72))
	draw_circle(knob, r * 0.33, Color(0.10, 0.15, 0.20, 0.85))
