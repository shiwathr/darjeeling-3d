extends Node
## Procedural audio synthesizer for engine note, horn, and Himalayan wind/rain ambience.
## Avoids missing external audio asset errors on fresh builds.

var _engine_player: AudioStreamPlayer
var _engine_pb: AudioStreamGeneratorPlayback
var _engine_phase: float = 0.0
var _target_rpm_norm: float = 0.12
var _horn_active: bool = false
var _horn_phase_a: float = 0.0
var _horn_phase_b: float = 0.0
var _rain_level: float = 0.0
var _siren_active: bool = false
var _siren_phase: float = 0.0
var _siren_time: float = 0.0
var _audio_active: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.08
	_engine_player = AudioStreamPlayer.new()
	_engine_player.stream = gen
	_engine_player.volume_db = -12.0
	# Generated audio cannot be sampled; ask for streaming so web builds do not log a warning.
	_engine_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(_engine_player)
	_engine_player.play()
	_engine_pb = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_audio_active = _engine_pb != null


func set_engine_state(speed_kmh: float, throttle: float) -> void:
	_target_rpm_norm = clampf(0.14 + absf(speed_kmh) / 95.0 + throttle * 0.25, 0.12, 1.0)


func set_horn(active: bool) -> void:
	_horn_active = active


func set_siren(active: bool) -> void:
	_siren_active = active


func set_rain_level(level: float) -> void:
	_rain_level = clampf(level, 0.0, 1.0)


## Plays a short generated sound: "bell", "shutter", "punch" or "birds".
func play_sound(id: String) -> void:
	if not _audio_active:
		return
	var rate := 22050
	var seconds: float = {"bell": 2.6, "shutter": 0.16, "punch": 0.18, "birds": 2.4}[id]
	var bytes := PackedByteArray()
	bytes.resize(int(seconds * rate) * 2)
	for i in range(int(seconds * rate)):
		var t := float(i) / rate
		var s := 0.0
		match id:
			"bell":
				s = (sin(t * TAU * 392.0) * 0.5 + sin(t * TAU * 784.0 * 1.19) * 0.28 + sin(t * TAU * 1568.0) * 0.12) * exp(-t * 1.9)
			"shutter":
				s = randf_range(-1.0, 1.0) * (exp(-t * 90.0) + 0.7 * exp(-absf(t - 0.09) * 160.0))
			"punch":
				s = (sin(TAU * (150.0 * t - 280.0 * t * t)) * 0.9 + randf_range(-0.4, 0.4) * exp(-t * 70.0)) * exp(-t * 24.0)
			"birds":
				# Three short falling chirps, then two more
				var c := fmod(t, 0.24)
				var on := (t < 0.72 or (t > 1.3 and t < 1.78)) and c < 0.11
				s = sin(TAU * (3400.0 * c - 5200.0 * c * c)) * sin(c / 0.11 * PI) * 0.35 if on else 0.0
		bytes.encode_s16(i * 2, int(clampf(s * GameConfig.master_volume, -1.0, 1.0) * 15000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = bytes
	var player := AudioStreamPlayer.new()
	player.stream = wav
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func _process(_delta: float) -> void:
	if not _audio_active or _engine_pb == null:
		return
	var vol := clampf(GameConfig.master_volume, 0.0, 1.0)
	var rate := 22050.0
	var base_freq := 52.0 + _target_rpm_norm * 135.0
	var frames := _engine_pb.get_frames_available()
	for _i in range(frames):
		_engine_phase = fmod(_engine_phase + base_freq / rate, 1.0)
		var engine_sig := (sin(_engine_phase * TAU) * 0.55 + sin(_engine_phase * TAU * 2.0) * 0.28 + sin(_engine_phase * TAU * 3.0) * 0.12) * 0.16
		var horn_sig := 0.0
		if _horn_active:
			_horn_phase_a = fmod(_horn_phase_a + 415.0 / rate, 1.0)
			_horn_phase_b = fmod(_horn_phase_b + 523.0 / rate, 1.0)
			horn_sig = (sin(_horn_phase_a * TAU) + sin(_horn_phase_b * TAU)) * 0.18
		var siren_sig := 0.0
		if _siren_active:
			_siren_time = fmod(_siren_time + 1.0 / rate, 1.4)
			_siren_phase = fmod(_siren_phase + (620.0 if _siren_time < 0.7 else 470.0) / rate, 1.0)
			siren_sig = sin(_siren_phase * TAU) * 0.07
		var rain_sig := 0.0
		if _rain_level > 0.01:
			rain_sig = (randf() * 2.0 - 1.0) * 0.06 * _rain_level
		var s := clampf((engine_sig + horn_sig + siren_sig + rain_sig) * vol, -0.85, 0.85)
		_engine_pb.push_frame(Vector2(s, s))
