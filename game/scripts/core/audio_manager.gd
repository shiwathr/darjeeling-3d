extends Node
## Unified procedural audio & voice-over engine for DARJEELING 3D:
## 1) Continuous stereo mixer: vehicle engine (gated when on foot), horn, siren,
##    Himalayan mountain wind (altitude + airspeed), rain, snow wind, and night crickets.
## 2) Character & vehicle SFX: footsteps/paw steps, jumps, climbs, dog bark, cat meow,
##    eagle screech & wing flap, flares, camera shutter, temple bell, mountain birds.
## 3) Voice Over: Web Speech API on hosted Web builds + soft speaker-pitched cadence on native.

const RATE := 22050
const SOUND_SEC := {"door": 0.45, "coin": 0.5, "bell": 2.6, "shutter": 0.16, "punch": 0.18, "birds": 2.4, "eagle_distant": 0.75, "gunshot": 0.22, "sword": 0.24, "blast": 0.52, "zombie_hit": 0.20, "zombie_groan": 0.58}
const BEDS := {"wind": 1.0 / 0.17, "rain": 2.0, "crickets": 1.6}  # Loop lengths in seconds

var _sounds: Dictionary = {}
var _making: Dictionary = {}
var _bed_players: Dictionary = {}

var _engine_player: AudioStreamPlayer
var _engine_pb: AudioStreamGeneratorPlayback
var _engine_phase: float = 0.0
var _engine_mix: float = 1.0
var _in_vehicle: bool = true
var _target_rpm_norm: float = 0.12
var _horn_active: bool = false
var _horn_phase_a: float = 0.0
var _horn_phase_b: float = 0.0
var _siren_active: bool = false
var _siren_phase: float = 0.0
var _siren_time: float = 0.0

## Atmosphere & ambience state
var _rain_level: float = 0.0
var _snow_level: float = 0.0
var _wind_level: float = 0.22
var _night_level: float = 0.0
var _fog_level: float = 0.25
var _elev_m: float = 2050.0
var _ambience_timer: float = 4.5

var _audio_active: bool = false
var _rng := RandomNumberGenerator.new()

## Runtime tracking (useful for UI & automated tests)
var last_vo_speaker: String = ""
var last_vo_text: String = ""
var last_char_sfx: String = ""


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.08
	_engine_player = AudioStreamPlayer.new()
	_engine_player.stream = gen
	_engine_player.volume_db = -10.0
	# Generated audio cannot be sampled; ask for streaming so web builds do not log a warning.
	_engine_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(_engine_player)
	_engine_player.play()
	_engine_pb = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_audio_active = _engine_pb != null


func set_in_vehicle(in_veh: bool) -> void:
	_in_vehicle = in_veh


func set_engine_state(speed_kmh: float, throttle: float) -> void:
	_target_rpm_norm = clampf(0.14 + absf(speed_kmh) / 95.0 + throttle * 0.25, 0.12, 1.0)


func set_horn(active: bool) -> void:
	_horn_active = active


func set_siren(active: bool) -> void:
	_siren_active = active


func set_rain_level(level: float) -> void:
	_rain_level = clampf(level, 0.0, 1.0)


func set_environment_state(elev_m: float, is_night: bool, is_foggy: bool, is_rain: bool, is_snow: bool, player_speed_kmh: float = 0.0) -> void:
	_elev_m = elev_m
	var alt_factor: float = clampf((elev_m - 1700.0) / 800.0, 0.0, 1.0)
	var wind_base: float = clampf(GameConfig.wind_kmh / 45.0, 0.08, 0.85)
	var speed_wind: float = clampf(absf(player_speed_kmh) / 90.0, 0.0, 0.55)
	_wind_level = clampf(wind_base * 0.55 + alt_factor * 0.35 + speed_wind * 0.45, 0.10, 1.0)
	_rain_level = (0.35 if is_snow else 0.85) if is_rain else 0.0
	_snow_level = clampf(0.45 + alt_factor * 0.45, 0.0, 1.0) if is_snow else 0.0
	_night_level = 0.75 if (is_night and not is_rain and not is_snow) else 0.0
	_fog_level = 0.75 if is_foggy else 0.18


## Speaks a dialogue line using browser Web Speech API on Web, or gentle vocal cadence on native.
func speak_voiceover(who: String, text_en: String, _text_ne: String = "") -> void:
	if not GameConfig.voiceover_enabled:
		return
	var clean_text: String = text_en.strip_edges()
	if clean_text == "":
		return
	last_vo_speaker = who
	last_vo_text = clean_text
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var vol: float = clampf(GameConfig.master_volume, 0.0, 1.0)
		var ok: Variant = JavaScriptBridge.eval("window.DarjeelingVO ? window.DarjeelingVO.speak(%s,%s,%f) : false" % [
			JSON.stringify(who), JSON.stringify(clean_text), vol
		])
		if bool(ok):
			return
	if _audio_active:
		_play_vo_cadence(who)


func stop_voiceover() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		JavaScriptBridge.eval("window.DarjeelingVO && window.DarjeelingVO.stop();")


func _play_vo_cadence(who: String) -> void:
	var w: String = who.to_lower()
	var base_f: float = 220.0
	if "maya" in w or "mira" in w or "passenger" in w:
		base_f = 285.0
	elif "karan" in w or "devendra" in w or "police" in w:
		base_f = 155.0
	_play_made("voice:%d" % int(base_f), _make_voice.bind(base_f), -4.0)


static func _make_voice(base_f: float) -> PackedByteArray:
	var rate: int = RATE
	var seconds: float = 0.42
	var total: int = int(seconds * rate)
	var bytes := PackedByteArray()
	bytes.resize(total * 2)
	for i in range(total):
		var t: float = float(i) / float(rate)
		var env1: float = sin(clampf(t / 0.18, 0.0, 1.0) * PI) if t < 0.18 else 0.0
		var env2: float = sin(clampf((t - 0.21) / 0.19, 0.0, 1.0) * PI) if t >= 0.21 else 0.0
		var f: float = base_f if t < 0.20 else base_f * 1.12
		var sig: float = (sin(t * TAU * f) * 0.6 + sin(t * TAU * f * 2.0) * 0.25) * (env1 * 0.22 + env2 * 0.20)
		bytes.encode_s16(i * 2, int(clampf(sig, -1.0, 1.0) * 14000.0))
	return bytes


## Plays avatar- and action-specific procedural SFX ("man"|"dog"|"cat"|"eagle"|"car", action).
func play_character_sound(kind_name: String, action: String) -> void:
	var k: String = kind_name.to_lower()
	var a: String = action.to_lower()
	last_char_sfx = "%s:%s" % [k, a]
	if not _audio_active:
		return

	var vol_db: float = {"footstep": -9.0, "climb": -6.0}.get(a, -5.0 if k == "eagle" and a == "flap" else -3.0)
	_play_made(last_char_sfx, _make_character_sound.bind(k, a), vol_db)


static func _make_character_sound(k: String, a: String) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	var rate: int = RATE
	var seconds: float = 0.22

	if a == "footstep":
		seconds = 0.09
	elif a == "jump":
		seconds = 0.18
	elif a == "climb":
		seconds = 0.16
	elif k == "dog" and a in ["bark", "skill", "fire"]:
		seconds = 0.42
	elif k == "cat" and a in ["meow", "skill", "fire"]:
		seconds = 0.48
	elif k == "eagle" and a in ["screech", "skill", "fire"]:
		seconds = 0.56
	elif k == "eagle" and a == "flap":
		seconds = 0.24
	elif a in ["fire", "flare", "skill"]:
		seconds = 0.30

	var total: int = int(seconds * rate)
	var bytes := PackedByteArray()
	bytes.resize(total * 2)
	for i in range(total):
		var t: float = float(i) / float(rate)
		var s: float = 0.0
		if a == "footstep":
			var thump: float = sin(t * TAU * (95.0 if k == "man" else 135.0)) * exp(-t * 42.0) * 0.45
			var grit: float = rng.randf_range(-1.0, 1.0) * exp(-t * 55.0) * 0.28
			s = thump + grit
		elif a == "jump":
			var f_j: float = (180.0 if k == "man" else (260.0 if k == "dog" else 340.0)) + t * 420.0
			s = sin(t * TAU * f_j) * exp(-t * 14.0) * 0.32 + rng.randf_range(-1.0, 1.0) * exp(-t * 28.0) * 0.12
		elif a == "climb":
			s = rng.randf_range(-1.0, 1.0) * sin(clampf(t / seconds, 0.0, 1.0) * PI) * 0.22 + sin(t * TAU * 150.0) * exp(-t * 18.0) * 0.20
		elif k == "dog" and a in ["bark", "skill", "fire"]:
			# Two punchy throat-formant barks: "woof! woof!"
			var b1: float = exp(-t * 18.0) if t < 0.16 else 0.0
			var b2: float = exp(-maxf(0.0, t - 0.19) * 16.0) if t >= 0.19 else 0.0
			var bt: float = t if t < 0.16 else (t - 0.19)
			var f_bark: float = 280.0 - bt * 720.0
			var tone: float = sin(t * TAU * maxf(130.0, f_bark)) * 0.65 + sin(t * TAU * maxf(260.0, f_bark * 2.1)) * 0.28
			var rasp: float = rng.randf_range(-1.0, 1.0) * 0.18
			s = (tone + rasp) * (b1 + b2) * 0.48
		elif k == "cat" and a in ["meow", "skill", "fire"]:
			# Expressive rising-then-falling cat meow
			var u: float = clampf(t / seconds, 0.0, 1.0)
			var f_m: float = 520.0 + sin(u * PI) * 340.0 - u * 110.0
			var env_m: float = sin(u * PI) * (1.0 - 0.25 * u)
			s = (sin(t * TAU * f_m) * 0.65 + sin(t * TAU * f_m * 2.0) * 0.25 + sin(t * TAU * f_m * 3.0) * 0.10) * env_m * 0.36
		elif k == "eagle" and a in ["screech", "skill", "fire"]:
			# Piercing Himalayan eagle cry
			var u_e: float = clampf(t / seconds, 0.0, 1.0)
			var f_e: float = 2450.0 - u_e * 820.0 + sin(t * TAU * 18.0) * 45.0
			var env_e: float = clampf(t / 0.04, 0.0, 1.0) * exp(-maxf(0.0, t - 0.12) * 5.2)
			s = (sin(t * TAU * f_e) * 0.72 + sin(t * TAU * f_e * 1.5) * 0.22) * env_e * 0.32
		elif k == "eagle" and a == "flap":
			var env_f: float = sin(clampf(t / seconds, 0.0, 1.0) * PI)
			s = (rng.randf_range(-1.0, 1.0) * 0.32 + sin(t * TAU * 88.0) * 0.22) * env_f
		else:
			# Car flare / Man signal flare / generic skill whoosh
			var env_fl: float = exp(-t * 8.5)
			s = (rng.randf_range(-1.0, 1.0) * 0.35 + sin(t * TAU * (780.0 - t * 1400.0)) * 0.30) * env_fl
		bytes.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 16000.0))
	return bytes


## Plays a short generated atmospheric/combat sound.
func play_sound(id: String, vol_db: float = -2.0) -> void:
	if not _audio_active:
		return
	if not SOUND_SEC.has(id):
		return
	_play_made(id, _make_sound.bind(id), vol_db)


static func _make_sound(id: String) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	var rate: int = RATE
	var seconds: float = SOUND_SEC[id]
	var bytes := PackedByteArray()
	bytes.resize(int(seconds * rate) * 2)
	for i in range(int(seconds * rate)):
		var t: float = float(i) / rate
		var s: float = 0.0
		match id:
			"bell":
				s = (sin(t * TAU * 392.0) * 0.5 + sin(t * TAU * 784.0 * 1.19) * 0.28 + sin(t * TAU * 1568.0) * 0.12) * exp(-t * 1.9)
			"shutter":
				s = rng.randf_range(-1.0, 1.0) * (exp(-t * 90.0) + 0.7 * exp(-absf(t - 0.09) * 160.0))
			"punch":
				s = (sin(TAU * (150.0 * t - 280.0 * t * t)) * 0.9 + rng.randf_range(-0.4, 0.4) * exp(-t * 70.0)) * exp(-t * 24.0)
			"door":  # A latch, then the door swings
				s = rng.randf_range(-0.5, 0.5) * exp(-t * 80.0) + sin(TAU * 95.0 * t) * 0.7 * exp(-absf(t - 0.26) * 38.0)
			"coin":
				s = (sin(TAU * 1980.0 * t) * exp(-t * 14.0) + (sin(TAU * 2640.0 * t) * exp(-(t - 0.08) * 11.0) if t > 0.08 else 0.0)) * 0.35
			"birds":
				var c := fmod(t, 0.24)
				var on := (t < 0.72 or (t > 1.3 and t < 1.78)) and c < 0.11
				s = sin(TAU * (3400.0 * c - 5200.0 * c * c)) * sin(c / 0.11 * PI) * 0.35 if on else 0.0
			"eagle_distant":
				var ue := clampf(t / seconds, 0.0, 1.0)
				s = sin(t * TAU * (2150.0 - ue * 620.0)) * sin(ue * PI) * exp(-ue * 1.4) * 0.22
			"gunshot":
				s = rng.randf_range(-1.0, 1.0) * exp(-t * 28.0) * 0.75 + sin(t * TAU * (220.0 * exp(-t * 18.0) + 70.0)) * exp(-t * 20.0) * 0.45
			"sword":
				var us := clampf(t / seconds, 0.0, 1.0)
				s = (rng.randf_range(-1.0, 1.0) * 0.38 + sin(t * TAU * (920.0 - us * 420.0)) * 0.28) * sin(us * PI)
			"blast":
				s = (sin(t * TAU * (98.0 * exp(-t * 4.5) + 38.0)) * 0.68 + rng.randf_range(-1.0, 1.0) * 0.45) * exp(-t * 5.2)
			"zombie_hit":
				s = (sin(t * TAU * 145.0) * 0.45 + rng.randf_range(-1.0, 1.0) * 0.35) * exp(-t * 16.0)
			"zombie_groan":
				var ug := clampf(t / seconds, 0.0, 1.0)
				var fg := 98.0 - ug * 26.0 + sin(t * TAU * 14.0) * 6.0
				s = (sin(t * TAU * fg) * 0.55 + sin(t * TAU * fg * 2.0) * 0.25 + rng.randf_range(-1.0, 1.0) * 0.12) * sin(ug * PI) * 0.45
		bytes.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 15000.0))
	return bytes


## Every sound is made once, away from the main thread so the picture never stops for it, and then kept.
func _play_made(key: String, make: Callable, vol_db: float) -> void:
	if _sounds.has(key):
		_play_kept(key, vol_db)
	elif OS.has_feature("web"):
		_keep(key, make.call())
		_play_kept(key, vol_db)
	elif not _making.has(key):
		_making[key] = WorkerThreadPool.add_task(func(): _made.call_deferred(key, make.call(), vol_db))


func _made(key: String, bytes: PackedByteArray, vol_db: float) -> void:
	WorkerThreadPool.wait_for_task_completion(_making[key])
	_making.erase(key)
	_keep(key, bytes)
	if BEDS.has(key):
		_start_bed(key)
	else:
		_play_kept(key, vol_db)


func _exit_tree() -> void:
	for key in _making:
		WorkerThreadPool.wait_for_task_completion(_making[key])
	_making.clear()


func _keep(key: String, bytes: PackedByteArray) -> void:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = BEDS.has(key)
	wav.data = bytes
	if BEDS.has(key):
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = bytes.size() / 4
	_sounds[key] = wav


func _play_kept(key: String, vol_db: float) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = _sounds[key]
	player.volume_db = vol_db + linear_to_db(maxf(0.0001, GameConfig.master_volume))
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


## Wind, rain and crickets are short loops. Playing a loop costs a phone almost nothing.
func _start_bed(key: String) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = _sounds[key]
	player.volume_db = -80.0
	add_child(player)
	player.play()
	_bed_players[key] = player


static func _make_bed(key: String) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	var total: int = int(BEDS[key] * RATE)
	var blend: int = 0 if key == "crickets" else RATE / 4
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(total + blend)
	right.resize(total + blend)
	var low_l := 0.0
	var low_r := 0.0
	var phase := 0.0
	for i in range(total + blend):
		if key == "crickets":
			var t := float(i) / RATE
			if t < 0.48 and fmod(t, 0.12) < 0.05:
				phase = fmod(phase + 4200.0 / RATE, 1.0)
				left[i] = sin(phase * TAU) * 0.8
				right[i] = sin(phase * TAU)
			continue
		var noise_l := rng.randf_range(-1.0, 1.0)
		var noise_r := rng.randf_range(-1.0, 1.0)
		low_l = lerpf(low_l, noise_l, 0.075)
		low_r = lerpf(low_r, noise_r, 0.075)
		if key == "wind":
			var gust := 0.72 + 0.28 * sin(float(i) / total * TAU)
			left[i] = low_l * gust * 2.0
			right[i] = low_r * gust * 2.0
		else:
			left[i] = noise_l * 0.55 + low_l * 0.45
			right[i] = noise_r * 0.55 + low_r * 0.45
	var bytes := PackedByteArray()
	bytes.resize(total * 4)
	for i in range(total):
		var l := left[i]
		var r := right[i]
		if i < blend:  # What comes after the end fades into the start, so the loop has no click
			var w := float(i) / blend
			l = l * sqrt(w) + left[total + i] * sqrt(1.0 - w)
			r = r * sqrt(w) + right[total + i] * sqrt(1.0 - w)
		bytes.encode_s16(i * 4, int(clampf(l, -1.0, 1.0) * 32000.0))
		bytes.encode_s16(i * 4 + 2, int(clampf(r, -1.0, 1.0) * 32000.0))
	return bytes


func _update_beds() -> void:
	var loud := {
		"wind": (_wind_level * 0.12 + _snow_level * 0.10) * 0.5,
		"rain": 0.08 * _rain_level,
		"crickets": 0.024 * _night_level,
	}
	for key in loud:
		if not _bed_players.has(key):
			if loud[key] > 0.001 and not _making.has(key):
				if OS.has_feature("web"):
					_keep(key, _make_bed(key))
					_start_bed(key)
				else:
					_making[key] = WorkerThreadPool.add_task(func(): _made.call_deferred(key, _make_bed(key), 0.0))
			continue
		var player: AudioStreamPlayer = _bed_players[key]
		player.volume_db = linear_to_db(maxf(0.0001, loud[key] * GameConfig.master_volume)) - 10.0
		player.stream_paused = loud[key] <= 0.001
		if key == "wind":
			player.pitch_scale = 0.75 if _fog_level > 0.5 else 1.0


func _process(delta: float) -> void:
	if not _audio_active or _engine_pb == null:
		return

	# Smoothly gate engine audio when exiting vehicle
	var target_mix: float = 1.0 if _in_vehicle and not get_tree().paused else 0.0
	_engine_mix = lerpf(_engine_mix, target_mix, clampf(delta * 5.0, 0.0, 1.0))

	# Periodic subtle Himalayan atmospheric cues (birds, distant temple bell, high-altitude eagle)
	_ambience_timer -= delta
	if _ambience_timer <= 0.0:
		_ambience_timer = _rng.randf_range(7.5, 14.5)
		if _rain_level < 0.2 and _snow_level < 0.2 and _night_level < 0.2:
			if _elev_m >= 2180.0 and _rng.randf() < 0.35:
				play_sound("eagle_distant", -10.0)
			elif _rng.randf() < 0.65:
				play_sound("birds", -11.0)
			else:
				play_sound("bell", -13.0)
		elif _night_level < 0.2 and _rng.randf() < 0.25:
			play_sound("bell", -14.0)

	_update_beds()

	var vol := clampf(GameConfig.master_volume, 0.0, 1.0)
	var rate := 22050.0
	var base_freq := 52.0 + _target_rpm_norm * 135.0
	var frames := _engine_pb.get_frames_available()
	if _engine_mix < 0.01 and not _horn_active and not _siren_active:
		var quiet := PackedVector2Array()
		quiet.resize(frames)
		_engine_pb.push_buffer(quiet)
		return
	for _i in range(frames):
		_engine_phase = fmod(_engine_phase + base_freq / rate, 1.0)
		var engine_sig := (sin(_engine_phase * TAU) * 0.55 + sin(_engine_phase * TAU * 2.0) * 0.28 + sin(_engine_phase * TAU * 3.0) * 0.12) * 0.15 * _engine_mix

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

		var both := clampf((engine_sig + horn_sig + siren_sig) * vol, -0.85, 0.85)
		_engine_pb.push_frame(Vector2(both, both))
