class_name CarSpeedometer
extends Control
## Circular analog tachometer + digital km/h & gear gauge for Car Control mode.

var speed_kmh: float = 0.0
var rpm_norm: float = 0.14
var gear_label: String = "1"


func set_telemetry(spd: float, gear_txt: String, rpm: float) -> void:
	speed_kmh = spd
	gear_label = gear_txt
	rpm_norm = clampf(rpm, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 4.0

	# Dark translucent circular dial
	draw_circle(c, r, Color(0.05, 0.07, 0.10, 0.78))
	draw_arc(c, r, 0.0, TAU, 64, Color(0.85, 0.90, 0.95, 0.35), 2.0, true)

	# Tachometer ticks (240 deg sweep from 150 deg to 390 deg)
	var start_a := deg_to_rad(150.0)
	var sweep := deg_to_rad(240.0)
	var ticks := 24
	for i in range(ticks + 1):
		var t := float(i) / float(ticks)
		var a := start_a + t * sweep
		var dir := Vector2(cos(a), sin(a))
		var major := (i % 4 == 0)
		var inner := r * (0.76 if major else 0.84)
		var col := Color(0.95, 0.25, 0.22, 0.95) if t >= 0.78 else Color(0.90, 0.94, 0.98, 0.85 if major else 0.45)
		draw_line(c + dir * inner, c + dir * (r - 4.0), col, 2.5 if major else 1.5, true)

	# RPM needle
	var needle_a := start_a + rpm_norm * sweep
	var n_dir := Vector2(cos(needle_a), sin(needle_a))
	draw_line(c - n_dir * 8.0, c + n_dir * (r * 0.74), Color(0.96, 0.98, 1.0, 0.95), 3.0, true)
	draw_circle(c, 5.0, Color(0.24, 0.84, 0.94, 0.95))

	# Gear + Speed digital readouts
	var font := ThemeDB.fallback_font
	draw_string(font, c + Vector2(-12.0, -14.0), gear_label, HORIZONTAL_ALIGNMENT_CENTER, 24.0, 16, Color(0.24, 0.88, 0.96))
	draw_string(font, c + Vector2(-36.0, 26.0), "%d" % int(round(speed_kmh)), HORIZONTAL_ALIGNMENT_CENTER, 72.0, 24, Color.WHITE)
	draw_string(font, c + Vector2(-24.0, 42.0), "km/h", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 11, Color(0.76, 0.82, 0.88))
