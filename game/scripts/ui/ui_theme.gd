class_name UiTheme
extends RefCounted
## One look for every button and text box. On phones they are tall enough for a thumb.


static func make() -> Theme:
	var phone: bool = GameConfig.is_phone
	var t := Theme.new()
	t.default_font_size = 18 if phone else 16
	var side := 14 if phone else 8
	var tall := 17 if phone else 4
	var normal := _box(Color(0.15, 0.21, 0.29, 0.94), side, tall)
	var pressed := _box(Color(0.98, 0.80, 0.34), side, tall)
	t.set_stylebox("normal", "Button", normal)
	# A finger leaves no pointer behind, so a phone button must not stay highlighted
	t.set_stylebox("hover", "Button", normal if phone else _box(Color(0.24, 0.32, 0.42, 0.96), side, tall))
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", _box(Color(0.10, 0.13, 0.18, 0.80), side, tall))
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, "Button", Color(0.08, 0.10, 0.14))
	t.set_color("font_disabled_color", "Button", Color(0.62, 0.68, 0.74))
	if phone:
		t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	# Switches show their state with the switch itself
	for state in ["pressed", "hover_pressed"]:
		t.set_stylebox(state, "CheckButton", normal)
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, "CheckButton", Color(0.95, 0.96, 0.98))
	t.set_stylebox("normal", "LineEdit", _box(Color(0.03, 0.05, 0.08, 0.95), side, tall))
	return t


static func _box(color: Color, side: int, tall: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(8)
	sb.content_margin_left = side; sb.content_margin_right = side
	sb.content_margin_top = tall; sb.content_margin_bottom = tall
	return sb


## Puts a window in the middle of the screen, no larger than the screen itself.
static func fit(panel: Control, half: Vector2) -> void:
	var room := panel.get_viewport_rect().size * 0.5 - Vector2(8, 8)
	var h := Vector2(minf(half.x, room.x), minf(half.y, room.y))
	panel.offset_left = -h.x
	panel.offset_right = h.x
	panel.offset_top = -h.y
	panel.offset_bottom = h.y


## Lets a list be dragged with a finger that starts on one of its buttons.
static func let_drag(node: Node) -> void:
	if node is ScrollContainer:
		node.scroll_deadzone = 12
	for c in node.get_children():
		if c is BaseButton:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
		let_drag(c)
