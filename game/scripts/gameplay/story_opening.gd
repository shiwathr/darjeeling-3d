class_name StoryOpening
extends Node3D
## The narrated camera shots that open the story. Any key, click or tap skips them.

signal finished

const FADE_SEC := 0.7
const BAR_SHARE := 0.15

var camera: Camera3D
var _shade: ColorRect
var _caption: Label
var _title: Label
var _skipped: bool = false
var _age: float = 0.0


func _init() -> void:
	camera = Camera3D.new()
	camera.fov = 55.0
	camera.far = 1600.0
	add_child(camera)


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 1.0 - BAR_SHARE
		bar.anchor_bottom = BAR_SHARE if top else 1.0
		layer.add_child(bar)
	_caption = _label(layer, 20, 1.0 - BAR_SHARE, 1.0)
	_shade = ColorRect.new()
	_shade.color = Color.BLACK
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_shade)
	_title = _label(layer, 38, 0.30, 0.70)
	_title.modulate = Color(0.98, 0.84, 0.42)
	var skip := _label(layer, 13, 0.0, BAR_SHARE)
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip.text = "Tap to skip"
	skip.modulate = Color(1, 1, 1, 0.6)


func _label(layer: CanvasLayer, font_size: int, top: float, bottom: float) -> Label:
	var l := Label.new()
	l.anchor_left = 0.08; l.anchor_right = 0.92; l.anchor_top = top; l.anchor_bottom = bottom
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	layer.add_child(l)
	return l


func _process(delta: float) -> void:
	_age += delta


func _input(event: InputEvent) -> void:
	# The tap that started the mission must not skip it
	if _age > 0.8 and (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton) and event.is_pressed():
		_skipped = true
		get_viewport().set_input_as_handled()


## Each shot: "at" a place, camera "from" and "to" as metres [along the road, up, to the side] from it, "look" in the same way.
func play(shots: Array, streamer: WorldStreamer) -> void:
	for shot in shots:
		if _skipped:
			break
		var road := WorldDatabase.get_nearest_road_point(StoryMissions.place_pos(String(shot["at"])), true)
		var at: Vector3 = road["pos"]
		var along := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(float(road["yaw_deg"])))
		var axes := Basis(along, Vector3.UP, along.cross(Vector3.UP))
		streamer.force_load_around(at, 1)
		var from := at + axes * _vec(shot["from"])
		var to := at + axes * _vec(shot["to"])
		var look := at + axes * _vec(shot["look"])
		camera.look_at_from_position(from, look)
		camera.current = true
		_caption.text = "%s\n%s" % [shot["en"], shot["ne"]] if shot.has("en") else ""
		_title.text = String(shot.get("title", ""))
		if shot.has("sound"):
			AudioManager.play_sound(String(shot["sound"]))
		var seconds := float(shot["seconds"])
		var t := 0.0
		while t < seconds and not _skipped:
			await get_tree().process_frame
			t += get_process_delta_time()
			camera.look_at_from_position(from.lerp(to, smoothstep(0.0, 1.0, t / seconds)), look)
			_shade.color.a = maxf(1.0 - t / FADE_SEC, 1.0 - (seconds - t) / FADE_SEC)
			_title.modulate.a = clampf(minf(t, seconds - t) / FADE_SEC, 0.0, 1.0)
	finished.emit()


func _vec(v: Array) -> Vector3:
	return Vector3(float(v[0]), float(v[1]), float(v[2]))
