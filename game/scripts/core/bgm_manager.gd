extends Node
## Nepali BGM & Radio Manager for DARJEELING 3D (Web, Android, Windows PC).
## Ships 4 original copyright-free procedurally synthesized Nepali/Himalayan folk
## instrumental loops (Bansuri bamboo flute, Madal drum incl. 6/8 Jhyaure, Sarangi drone)
## AND lets players load their own locally owned MP3/OGG/WAV Nepali songs:
##   - On Web (Vercel): delegates to window.DarjeelingBGM (HTML5 <audio> + file picker)
##   - On PC/Android: scans user://nepali_bgm/ and supports adding local audio files.

signal state_changed
signal tracks_changed
signal track_changed(title: String, subtitle: String)

const SAVE_PATH := "user://darjeeling_bgm.json"
const CUSTOM_DIR := "user://nepali_bgm"
const SHARED_DIR := "user://shared_songs"
const SHARED_LIST := SHARED_DIR + "/list.json"
const SHARED_LIST_URL := "https://firestore.googleapis.com/v1/projects/triple-element-86t0w/databases/darjeeling-3d-db/documents:runQuery"
const SAMPLE_RATE := 22050

enum RepeatMode { ALL = 0, ONE = 1, OFF = 2 }

const BUILTIN_TRACKS := [
	{
		"id": "darjeeling_dawn",
		"title": "Darjeeling Dawn (Bansuri & Madal)",
		"subtitle": "Nepali folk · Bhupali",
		"source": "builtin",
		"bpm": 92.0,
		"style": "dawn",
	},
	{
		"id": "hill_cart_jhyaure",
		"title": "Hill Cart Road (Jhyaure 6/8)",
		"subtitle": "Nepali folk · Jhyaure",
		"source": "builtin",
		"bpm": 118.0,
		"style": "jhyaure",
	},
	{
		"id": "misty_chowrasta",
		"title": "Misty Chowrasta (Evening Sarangi)",
		"subtitle": "Nepali folk · Pahadi",
		"source": "builtin",
		"bpm": 74.0,
		"style": "sarangi",
	},
	{
		"id": "ghoom_snow_calm",
		"title": "Ghoom Ridge Snow (Mountain Calm)",
		"subtitle": "Himalayan calm · Chimes",
		"source": "builtin",
		"bpm": 68.0,
		"style": "calm",
	},
]

const FEATURED_DRIVE_TRACKS := [
	{
		"id": "gdrive_19VSUuIW8JrMkmZ8_yQI_Va5mBLK129Xr",
		"title": "Darjeeling Mist",
		"artist": "Darjeeling Music",
		"sourceType": "gdrive",
		"sourceRef": "19VSUuIW8JrMkmZ8_yQI_Va5mBLK129Xr",
	},
]

var volume: float = 0.45
var muted: bool = false
var shuffle: bool = false
var repeat_mode: int = RepeatMode.ALL
var auto_play: bool = true
var last_error: String = ""
## YouTube only plays inside a web page, so the app leaves those songs out of its list.
var plays_youtube: bool = OS.has_feature("web") or DisplayServer.get_name() == "headless"

var _tracks: Array[Dictionary] = []
var _shared_tracks: Array[Dictionary] = []
var _web_tracks_cache: Array = []
var _custom_native_paths: Array[String] = []
var _wav_cache: Dictionary = {}
var _current_index: int = 0
var _is_playing: bool = false
var _is_paused: bool = false
var _web_poll_timer: float = 0.0
var _web_known_count: int = 0
var _shared_known_sig: String = ""
var _web_pos: float = 0.0
var _web_dur: float = 0.0
var _pending_autoplay: bool = false
var _loading_id: String = ""
var _downloads: Dictionary = {}
var _player: AudioStreamPlayer
var _last_track_id: String = "darjeeling_dawn"
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	_rebuild_track_list()

	if DisplayServer.get_name() != "headless":
		_player = AudioStreamPlayer.new()
		_player.name = "BgmAudioPlayer"
		_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		_player.finished.connect(_on_native_track_finished)
		add_child(_player)
		_apply_player_volume()

		if OS.has_feature("web"):
			_sync_web_state()
			_sync_web_tracks()
		else:
			_scan_custom_dir()
			_fetch_shared_list()

		if auto_play:
			# On web, browsers block audio until first user interaction; remember intent.
			if OS.has_feature("web"):
				_pending_autoplay = true
			else:
				play_track(_current_index, false)


func _input(event: InputEvent) -> void:
	if not _pending_autoplay:
		return
	if event is InputEventMouseButton and event.pressed:
		_pending_autoplay = false
		if not _is_playing and not _is_paused:
			play_track(_current_index, false)
	elif event is InputEventScreenTouch and event.pressed:
		_pending_autoplay = false
		if not _is_playing and not _is_paused:
			play_track(_current_index, false)
	elif event is InputEventKey and event.pressed and not event.echo:
		_pending_autoplay = false
		if not _is_playing and not _is_paused:
			play_track(_current_index, false)


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not OS.has_feature("web"):
		return
	_web_poll_timer += delta
	if _web_poll_timer < 0.25:
		return
	_web_poll_timer = 0.0
	_poll_web_bridge()


func get_tracks() -> Array[Dictionary]:
	return _tracks


func get_current_index() -> int:
	return _current_index


func get_current_track() -> Dictionary:
	if _tracks.is_empty():
		return {}
	var idx: int = clampi(_current_index, 0, _tracks.size() - 1)
	return _tracks[idx]


func is_playing() -> bool:
	return _is_playing


func is_paused() -> bool:
	return _is_paused


func get_progress_ratio() -> float:
	var tr := get_current_track()
	if tr.is_empty():
		return 0.0
	var src: String = String(tr.get("source", ""))
	if src == "web_custom" or (src == "shared" and OS.has_feature("web")):
		return clampf(_web_pos / maxf(0.1, _web_dur), 0.0, 1.0) if _web_dur > 0.1 else 0.0
	if _player != null and _player.stream != null:
		var len_s: float = _player.stream.get_length()
		if len_s > 0.05:
			return clampf(_player.get_playback_position() / len_s, 0.0, 1.0)
	return 0.0


func get_time_readout() -> String:
	var tr := get_current_track()
	if tr.is_empty():
		return ""
	var src: String = String(tr.get("source", ""))
	if (src == "web_custom" or (src == "shared" and OS.has_feature("web"))) and _web_dur > 0.1:
		return "%s / %s" % [_fmt_sec(_web_pos), _fmt_sec(_web_dur)]
	if _player != null and _player.stream != null:
		var len_s: float = _player.stream.get_length()
		if len_s > 0.1:
			return "%s / %s" % [_fmt_sec(_player.get_playback_position()), _fmt_sec(len_s)]
	return ""


func get_repeat_label() -> String:
	match repeat_mode:
		RepeatMode.ONE:
			return "One"
		RepeatMode.OFF:
			return "Off"
		_:
			return "All"


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply_player_volume()
	_sync_web_state()
	save_settings()
	emit_signal("state_changed")


func set_muted(m: bool) -> void:
	muted = m
	_apply_player_volume()
	_sync_web_state()
	save_settings()
	emit_signal("state_changed")


func toggle_mute() -> void:
	set_muted(not muted)


func toggle_shuffle() -> void:
	shuffle = not shuffle
	save_settings()
	emit_signal("state_changed")


func cycle_repeat() -> void:
	repeat_mode = (repeat_mode + 1) % 3
	if _player != null and _player.stream is AudioStreamWAV:
		var wav := _player.stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if repeat_mode == RepeatMode.ONE else AudioStreamWAV.LOOP_DISABLED
	save_settings()
	emit_signal("state_changed")


func play_track(index: int, announce: bool = true) -> void:
	if _tracks.is_empty():
		return
	_pending_autoplay = false
	_loading_id = ""
	last_error = ""
	_current_index = posmod(index, _tracks.size())
	var tr: Dictionary = _tracks[_current_index]
	_last_track_id = String(tr.get("id", "darjeeling_dawn"))
	var src: String = String(tr.get("source", "builtin"))

	if DisplayServer.get_name() == "headless":
		_is_playing = true
		_is_paused = false
		save_settings()
		emit_signal("state_changed")
		if announce:
			emit_signal("track_changed", String(tr.get("title", "")), String(tr.get("subtitle", "")))
		return

	if src == "web_custom":
		if _player != null:
			_player.stop()
		_web_play_index(int(tr.get("web_index", 0)))
		_is_playing = true
		_is_paused = false
	elif src == "shared":
		if _player != null:
			_player.stop()
		var stype: String = String(tr.get("sourceType", "youtube"))
		var sref: String = String(tr.get("sourceRef", ""))
		if OS.has_feature("web"):
			JavaScriptBridge.eval("window.DarjeelingBGM && window.DarjeelingBGM.playShared(%s,%s,%s);" % [
				JSON.stringify(_last_track_id), JSON.stringify(stype), JSON.stringify(sref)
			])
			_sync_web_state()
			_is_playing = true
			_is_paused = false
		elif stype == "gdrive" or stype == "url":
			_play_native_remote_track(_last_track_id, stype, sref)
		else:
			last_error = "YouTube songs only play on the website."
			_is_playing = false
			_is_paused = false
	else:
		_web_stop()
		var stream: AudioStream = null
		if src == "builtin":
			var wav := get_or_synthesize_wav(_last_track_id)
			if wav != null:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if repeat_mode == RepeatMode.ONE else AudioStreamWAV.LOOP_DISABLED
				stream = wav
		elif src == "native_custom":
			stream = _load_native_audio(String(tr.get("path", "")))
		if stream != null and _player != null:
			_player.stream = stream
			_apply_player_volume()
			_player.play(0.0)
			_is_playing = true
			_is_paused = false
		else:
			_is_playing = false
			_is_paused = false

	save_settings()
	emit_signal("state_changed")
	if announce:
		emit_signal("track_changed", String(tr.get("title", "")), String(tr.get("subtitle", "")))


func toggle_play_pause() -> void:
	_pending_autoplay = false
	if _tracks.is_empty() or _loading_id != "":
		return
	var tr := get_current_track()
	var src: String = String(tr.get("source", ""))
	var is_web_track: bool = src == "web_custom" or (src == "shared" and OS.has_feature("web"))

	if _is_playing:
		if DisplayServer.get_name() != "headless":
			if is_web_track:
				_web_call("pause()")
			elif _player != null:
				_player.stream_paused = true
		_is_playing = false
		_is_paused = true
		emit_signal("state_changed")
		return

	if _is_paused:
		if DisplayServer.get_name() != "headless":
			if is_web_track:
				_web_call("resume()")
			elif _player != null:
				_player.stream_paused = false
		_is_playing = true
		_is_paused = false
		emit_signal("state_changed")
		return

	play_track(_current_index, true)


func stop() -> void:
	_pending_autoplay = false
	_loading_id = ""
	if DisplayServer.get_name() != "headless":
		if _player != null:
			_player.stream_paused = false
			_player.stop()
		_web_stop()
	_is_playing = false
	_is_paused = false
	_web_pos = 0.0
	emit_signal("state_changed")


func next_track() -> void:
	if _tracks.is_empty():
		return
	var nxt: int = _pick_next_index(1)
	play_track(nxt, true)


func prev_track() -> void:
	if _tracks.is_empty():
		return
	var prv: int = _pick_next_index(-1)
	play_track(prv, true)


func pick_user_song() -> bool:
	if OS.has_feature("web") and DisplayServer.get_name() != "headless":
		_web_call("pickFiles()")
		return true
	return false


func add_custom_file(path: String) -> bool:
	var clean: String = path.strip_edges()
	if clean == "" or not FileAccess.file_exists(clean):
		return false
	var ext: String = clean.get_extension().to_lower()
	if ext not in ["mp3", "ogg", "wav"]:
		return false
	if clean not in _custom_native_paths:
		_custom_native_paths.append(clean)
		_rebuild_track_list()
		save_settings()
		emit_signal("tracks_changed")
	for i in range(_tracks.size()):
		if String(_tracks[i].get("path", "")) == clean:
			play_track(i, true)
			break
	return true


func remove_custom_track(track_id: String) -> bool:
	var found_idx: int = -1
	var removed_web: bool = false
	var web_idx: int = -1
	var removed_path: String = ""
	for i in range(_tracks.size()):
		if String(_tracks[i].get("id", "")) == track_id:
			var src: String = String(_tracks[i].get("source", ""))
			if src == "builtin":
				return false
			found_idx = i
			if src == "web_custom":
				removed_web = true
				web_idx = int(_tracks[i].get("web_index", -1))
			else:
				removed_path = String(_tracks[i].get("path", ""))
			break
	if found_idx == -1:
		return false

	var was_current: bool = found_idx == _current_index
	if removed_web and OS.has_feature("web") and DisplayServer.get_name() != "headless":
		JavaScriptBridge.eval("window.DarjeelingBGM && window.DarjeelingBGM.removeIndex(%d);" % web_idx)
		_sync_web_tracks()
	elif removed_path != "":
		_custom_native_paths.erase(removed_path)
		_rebuild_track_list()
		save_settings()
		emit_signal("tracks_changed")

	if was_current:
		_current_index = clampi(_current_index, 0, max(0, _tracks.size() - 1))
		if _is_playing:
			play_track(_current_index, true)
		else:
			stop()
	elif found_idx < _current_index:
		_current_index = max(0, _current_index - 1)
	emit_signal("state_changed")
	return true


func _pick_next_index(step: int) -> int:
	if _tracks.size() <= 1:
		return 0
	if shuffle:
		var candidate: int = _current_index
		for _i in range(6):
			candidate = _rng.randi_range(0, _tracks.size() - 1)
			if candidate != _current_index:
				return candidate
	return posmod(_current_index + step, _tracks.size())


func _on_native_track_finished() -> void:
	if not _is_playing:
		return
	if repeat_mode == RepeatMode.ONE:
		if _player != null:
			_player.play(0.0)
		return
	if repeat_mode == RepeatMode.OFF and _current_index >= _tracks.size() - 1:
		stop()
		return
	next_track()


func _apply_player_volume() -> void:
	if _player == null:
		return
	var eff: float = 0.0 if muted else clampf(volume * GameConfig.master_volume, 0.0, 1.0)
	_player.volume_db = -80.0 if eff <= 0.001 else linear_to_db(eff * 0.65)


## Android and Windows: a shared song is downloaded once, checked, kept, and then played from the device.
func _play_native_remote_track(track_id: String, stype: String, sref: String) -> void:
	_is_playing = false
	_is_paused = false
	var base: String = SHARED_DIR + "/" + track_id.validate_filename()
	for ext in ["mp3", "ogg", "wav"]:
		var kept := _load_native_audio(base + "." + ext)
		if kept != null:
			_start_native(kept)
			return
	_loading_id = track_id
	last_error = "Loading the song…"
	if _downloads.has(track_id):
		return
	DirAccess.make_dir_recursive_absolute(SHARED_DIR)
	var url: String = sref if stype == "url" else ("https://drive.usercontent.google.com/download?id=%s&export=download" % sref.uri_encode())
	var http := HTTPRequest.new()
	http.use_threads = true
	http.timeout = 120.0
	http.body_size_limit = 40 * 1024 * 1024
	http.download_file = base + ".part"
	add_child(http)
	_downloads[track_id] = true
	http.request_completed.connect(func(res: int, code: int, _hdrs: PackedStringArray, _body: PackedByteArray):
		http.queue_free()
		_on_song_downloaded(track_id, base, res == HTTPRequest.RESULT_SUCCESS and code == 200)
	)
	if http.request(url) != OK:
		http.queue_free()
		_on_song_downloaded.call_deferred(track_id, base, false)


func _on_song_downloaded(track_id: String, base: String, arrived: bool) -> void:
	_downloads.erase(track_id)
	var part: String = base + ".part"
	var stream: AudioStream = null
	if arrived and FileAccess.file_exists(part):
		var f := FileAccess.open(part, FileAccess.READ)
		var ext := audio_type(f.get_buffer(12))
		f.close()
		if ext != "":
			DirAccess.rename_absolute(part, base + "." + ext)
			stream = _load_native_audio(base + "." + ext)
	if FileAccess.file_exists(part):
		DirAccess.remove_absolute(part)
	if _loading_id != track_id:
		return  # Another song was chosen, or the music was stopped, while this one loaded
	_loading_id = ""
	if stream != null:
		last_error = ""
		_start_native(stream)
	else:
		next_track()
		last_error = "That song could not load. Check the internet, or that the file is an MP3 shared with 'Anyone with the link'."
	emit_signal("state_changed")


func _start_native(stream: AudioStream) -> void:
	if _player == null:
		return
	_player.stream = stream
	_player.stream_paused = false
	_apply_player_volume()
	_player.play(0.0)
	_is_playing = true
	_is_paused = false


## What the first bytes of a file say it is. Google Drive can answer with a web page instead of the song.
static func audio_type(head: PackedByteArray) -> String:
	if head.size() < 12:
		return ""
	if head.slice(0, 3).get_string_from_ascii() == "ID3" or (head[0] == 0xFF and head[1] & 0xE6 == 0xE2):
		return "mp3"
	if head.slice(0, 4).get_string_from_ascii() == "OggS":
		return "ogg"
	if head.slice(0, 4).get_string_from_ascii() == "RIFF" and head.slice(8, 12).get_string_from_ascii() == "WAVE":
		return "wav"
	return ""


## The web page hands over the admin's list. The app has no page, so it reads the same public list itself.
func _fetch_shared_list() -> void:
	if FileAccess.file_exists(SHARED_LIST):
		_use_shared_list(FileAccess.get_file_as_string(SHARED_LIST))
	var http := HTTPRequest.new()
	http.use_threads = true
	http.timeout = 20.0
	http.body_size_limit = 1024 * 1024
	add_child(http)
	http.request_completed.connect(func(res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if res == HTTPRequest.RESULT_SUCCESS and code == 200 and _use_shared_list(body.get_string_from_utf8()):
			DirAccess.make_dir_recursive_absolute(SHARED_DIR)
			var f := FileAccess.open(SHARED_LIST, FileAccess.WRITE)
			if f != null:
				f.store_buffer(body)
	)
	var ask := {"structuredQuery": {"from": [{"collectionId": "bgm_tracks"}], "limit": 100, "where": {"fieldFilter": {
		"field": {"fieldPath": "active"}, "op": "EQUAL", "value": {"booleanValue": true}}}}}
	if http.request(SHARED_LIST_URL, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(ask)) != OK:
		http.queue_free()


func _use_shared_list(answer: String) -> bool:
	var rows: Variant = JSON.parse_string(answer)
	if not (rows is Array):
		return false
	var list: Array[Dictionary] = []
	for row in rows:
		if not (row is Dictionary and row.has("document")):
			continue
		var fields: Dictionary = row["document"].get("fields", {})
		var song := {"active": true, "made": String(fields.get("createdAt", {}).get("timestampValue", ""))}
		for key in ["id", "title", "artist", "sourceType", "sourceRef"]:
			song[key] = String(fields.get(key, {}).get("stringValue", ""))
		if song["id"] != "" and song["sourceRef"] != "":
			list.append(song)
	list.sort_custom(func(a, b): return a["made"] < b["made"])
	_shared_tracks = list
	_rebuild_track_list()
	emit_signal("tracks_changed")
	return true


func _rebuild_track_list() -> void:
	_tracks.clear()
	for t in BUILTIN_TRACKS:
		_tracks.append((t as Dictionary).duplicate())
	var seen_refs: Dictionary = {}
	for st in _shared_tracks:
		if st is Dictionary:
			var sd: Dictionary = st
			if not bool(sd.get("active", true)):
				continue
			var stype: String = String(sd.get("sourceType", "youtube"))
			if stype == "youtube" and not plays_youtube:
				continue
			var sref: String = String(sd.get("sourceRef", ""))
			seen_refs[sref] = true
			var badge: String = "YouTube" if stype == "youtube" else ("Google Drive" if stype == "gdrive" else "Audio URL")
			var artist: String = String(sd.get("artist", "")).strip_edges()
			var sub: String = ("Shared by Admin · %s · %s" % [artist, badge]) if artist != "" else ("Shared by Admin · %s" % badge)
			_tracks.append({
				"id": String(sd.get("id", "")),
				"title": String(sd.get("title", "Nepali Song")),
				"subtitle": sub,
				"source": "shared",
				"sourceType": stype,
				"sourceRef": sref,
				"artist": artist,
				"featured": false,
			})
	for ft in FEATURED_DRIVE_TRACKS:
		var fd: Dictionary = ft
		var fref: String = String(fd.get("sourceRef", ""))
		if seen_refs.has(fref):
			continue
		var fart: String = String(fd.get("artist", "")).strip_edges()
		_tracks.append({
			"id": String(fd.get("id", "")),
			"title": String(fd.get("title", "Darjeeling Music")),
			"subtitle": "Google Drive · %s" % (fart if fart != "" else "Darjeeling"),
			"source": "shared",
			"sourceType": String(fd.get("sourceType", "gdrive")),
			"sourceRef": fref,
			"artist": fart,
			"featured": true,
		})
	for wt in _web_tracks_cache:
		if wt is Dictionary:
			var d: Dictionary = wt
			_tracks.append({
				"id": String(d.get("id", "web_%d" % int(d.get("index", 0)))),
				"title": String(d.get("title", "Nepali Song")),
				"subtitle": "Your Nepali Song · Browser Audio",
				"source": "web_custom",
				"web_index": int(d.get("index", 0)),
			})
	for p in _custom_native_paths:
		var base: String = p.get_file().get_basename()
		_tracks.append({
			"id": "native_%s" % str(p.hash()),
			"title": base.replace("_", " ").replace("-", " "),
			"subtitle": "Your Nepali Song · %s" % p.get_extension().to_upper(),
			"source": "native_custom",
			"path": p,
		})
	# Restore current index matching _last_track_id if present.
	var matched: int = -1
	for i in range(_tracks.size()):
		if String(_tracks[i].get("id", "")) == _last_track_id:
			matched = i
			break
	if matched >= 0:
		_current_index = matched
	else:
		_current_index = clampi(_current_index, 0, max(0, _tracks.size() - 1))


static func parse_song_source(raw_input: String, hint_type: String = "") -> Dictionary:
	var txt: String = raw_input.strip_edges()
	if txt == "":
		return {"ok": false, "error": "Please paste a YouTube or Google Drive link."}
	var low: String = txt.to_lower()
	var effective_type: String = hint_type.strip_edges().to_lower()

	# Auto-detect YouTube
	if effective_type == "youtube" or (effective_type == "" and ("youtube.com" in low or "youtu.be" in low or "music.youtube.com" in low)):
		var yt_id: String = ""
		var re_v := RegEx.new()
		re_v.compile("(?:v=|youtu\\.be/|shorts/|embed/|live/)([a-zA-Z0-9_-]{6,20})")
		var m := re_v.search(txt)
		if m != null:
			yt_id = m.get_string(1)
		elif txt.length() >= 6 and txt.length() <= 20 and not ("/" in txt) and not ("." in txt):
			var re_raw := RegEx.new()
			re_raw.compile("^[a-zA-Z0-9_-]{6,20}$")
			if re_raw.search(txt) != null:
				yt_id = txt
		if yt_id != "":
			return {"ok": true, "sourceType": "youtube", "sourceRef": yt_id}
		return {"ok": false, "error": "Could not extract YouTube video ID from link."}

	# Auto-detect Google Drive
	if effective_type == "gdrive" or (effective_type == "" and ("drive.google.com" in low or "docs.google.com" in low)):
		if "/folders/" in low:
			return {"ok": false, "error": "That's a Drive folder link. Open the folder, right-click the MP3 file -> Share -> Copy link."}
		var gd_id: String = ""
		var re_gd := RegEx.new()
		re_gd.compile("(?:/d/|id=)([a-zA-Z0-9_-]{10,80})")
		var m2 := re_gd.search(txt)
		if m2 != null:
			gd_id = m2.get_string(1)
		elif txt.length() >= 10 and txt.length() <= 80 and not ("/" in txt) and not ("." in txt):
			var re_graw := RegEx.new()
			re_graw.compile("^[a-zA-Z0-9_-]{10,80}$")
			if re_graw.search(txt) != null:
				gd_id = txt
		if gd_id != "":
			return {"ok": true, "sourceType": "gdrive", "sourceRef": gd_id}
		return {"ok": false, "error": "Could not extract Google Drive file ID from link."}

	# Direct HTTPS audio URL
	if txt.begins_with("https://") and txt.length() >= 13 and txt.length() <= 500:
		return {"ok": true, "sourceType": "url", "sourceRef": txt}

	return {"ok": false, "error": "Enter a YouTube link, Google Drive link, or https:// audio URL."}


func publish_shared_track(title: String, artist: String, raw_url_or_id: String, hint_type: String = "") -> Dictionary:
	var online := get_node_or_null("/root/OnlineManager")
	if online == null or not bool(online.get("is_owner")):
		return {"ok": false, "error": "Only Admin (shiwathr@gmail.com) can publish shared songs."}
	var clean_title: String = title.strip_edges()
	if clean_title == "":
		return {"ok": false, "error": "Please enter a song title."}
	var parsed: Dictionary = parse_song_source(raw_url_or_id, hint_type)
	if not bool(parsed.get("ok", false)):
		return parsed
	var stype: String = String(parsed["sourceType"])
	var sref: String = String(parsed["sourceRef"])
	var clean_artist: String = artist.strip_edges()
	var tid: String = "bgm_%d" % int(Time.get_unix_time_from_system() * 1000.0)

	if OS.has_feature("web") and DisplayServer.get_name() != "headless":
		JavaScriptBridge.eval("window.DarjeelingBridge && window.DarjeelingBridge.publishBgmTrack(%s,%s,%s,%s,%s);" % [
			JSON.stringify(tid), JSON.stringify(clean_title), JSON.stringify(clean_artist), JSON.stringify(stype), JSON.stringify(sref)
		])
	else:
		# Local/headless preview list update
		_shared_tracks.append({
			"id": tid,
			"title": clean_title,
			"artist": clean_artist,
			"sourceType": stype,
			"sourceRef": sref,
			"active": true,
		})
		_rebuild_track_list()
		emit_signal("tracks_changed")
	return {"ok": true, "id": tid, "sourceType": stype, "sourceRef": sref}


func remove_shared_track(track_id: String) -> bool:
	var online := get_node_or_null("/root/OnlineManager")
	if online == null or not bool(online.get("is_owner")):
		return false
	if OS.has_feature("web") and DisplayServer.get_name() != "headless":
		JavaScriptBridge.eval("window.DarjeelingBridge && window.DarjeelingBridge.deleteBgmTrack(%s);" % JSON.stringify(track_id))
	var removed := false
	var next_shared: Array[Dictionary] = []
	for st in _shared_tracks:
		if String(st.get("id", "")) == track_id:
			removed = true
		else:
			next_shared.append(st)
	if removed:
		_shared_tracks = next_shared
		_rebuild_track_list()
		emit_signal("tracks_changed")
		emit_signal("state_changed")
	return true


func _scan_custom_dir() -> void:
	var dir := DirAccess.open(CUSTOM_DIR)
	if dir == null:
		return
	var changed: bool = false
	dir.list_dir_begin()
	var fn: String = dir.get_next()
	while fn != "":
		if not dir.current_is_dir():
			var ext: String = fn.get_extension().to_lower()
			if ext in ["mp3", "ogg", "wav"]:
				var full: String = "%s/%s" % [CUSTOM_DIR, fn]
				if full not in _custom_native_paths:
					_custom_native_paths.append(full)
					changed = true
		fn = dir.get_next()
	dir.list_dir_end()
	if changed:
		_rebuild_track_list()
		emit_signal("tracks_changed")


func _load_native_audio(path: String) -> AudioStream:
	if not FileAccess.file_exists(path):
		return null
	var ext: String = path.get_extension().to_lower()
	if ext == "mp3":
		var mp3 := AudioStreamMP3.new()
		mp3.data = FileAccess.get_file_as_bytes(path)
		return mp3 if not mp3.data.is_empty() else null
	if ext == "ogg":
		return AudioStreamOggVorbis.load_from_file(path)
	if ext == "wav":
		return AudioStreamWAV.load_from_file(path)
	return null


func _web_call(method_expr: String) -> Variant:
	if not OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return null
	return JavaScriptBridge.eval("window.DarjeelingBGM ? window.DarjeelingBGM.%s : null" % method_expr)


func _web_play_index(idx: int) -> void:
	if not OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return
	JavaScriptBridge.eval("window.DarjeelingBGM && window.DarjeelingBGM.playIndex(%d);" % idx)
	_sync_web_state()


func _web_stop() -> void:
	if OS.has_feature("web") and DisplayServer.get_name() != "headless":
		JavaScriptBridge.eval("window.DarjeelingBGM && window.DarjeelingBGM.stop();")


func _sync_web_state() -> void:
	if not OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return
	var eff: float = 0.0 if muted else clampf(volume * GameConfig.master_volume, 0.0, 1.0)
	JavaScriptBridge.eval("window.DarjeelingBGM && (window.DarjeelingBGM.setVolume(%f), window.DarjeelingBGM.setMuted(%s));" % [eff, "true" if muted else "false"])


func _sync_web_tracks() -> void:
	if not OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return
	var raw_shared: Variant = _web_call("getSharedTracksJson()")
	if raw_shared != null:
		var ps: Variant = JSON.parse_string(String(raw_shared))
		if ps is Array:
			_shared_tracks.clear()
			for item in (ps as Array):
				if item is Dictionary:
					_shared_tracks.append(item as Dictionary)
			_shared_known_sig = String(raw_shared)
	var raw: Variant = _web_call("getTracksJson()")
	if raw != null:
		var parsed: Variant = JSON.parse_string(String(raw))
		if parsed is Array:
			_web_tracks_cache = parsed as Array
			_web_known_count = _web_tracks_cache.size()
	_rebuild_track_list()
	emit_signal("tracks_changed")


func _poll_web_bridge() -> void:
	var raw_shared: Variant = _web_call("getSharedTracksJson()")
	if raw_shared != null and String(raw_shared) != _shared_known_sig:
		_sync_web_tracks()
	var raw: Variant = _web_call("getStatusJson()")
	if raw == null:
		return
	var parsed: Variant = JSON.parse_string(String(raw))
	if not (parsed is Dictionary):
		return
	var st: Dictionary = parsed
	var cnt: int = int(st.get("count", 0))
	if cnt != _web_known_count:
		var prev_cnt: int = _web_known_count
		_sync_web_tracks()
		# Auto-play the newly added Nepali song when the user adds files in the browser.
		if cnt > prev_cnt:
			var first_new_idx: int = BUILTIN_TRACKS.size() + _shared_tracks.size() + prev_cnt
			if first_new_idx < _tracks.size():
				play_track(first_new_idx, true)
			return
	_web_pos = float(st.get("currentTime", 0.0))
	_web_dur = float(st.get("duration", 0.0))
	var werr: String = String(st.get("lastError", ""))
	if werr != last_error:
		last_error = werr
		emit_signal("state_changed")
	if bool(st.get("ended", false)):
		_web_call("clearEndedFlag()")
		var tr := get_current_track()
		var tsrc: String = String(tr.get("source", ""))
		if tsrc == "web_custom" or tsrc == "shared":
			if repeat_mode == RepeatMode.ONE:
				play_track(_current_index, false)
			elif repeat_mode == RepeatMode.OFF and _current_index >= _tracks.size() - 1:
				stop()
			else:
				next_track()


func get_or_synthesize_wav(track_id: String) -> AudioStreamWAV:
	if _wav_cache.has(track_id):
		return _wav_cache[track_id] as AudioStreamWAV
	var wav := synthesize_track_wav(track_id)
	if wav != null:
		_wav_cache[track_id] = wav
	return wav


## Pure procedural Nepali/Himalayan folk loop generator (16-bit mono WAV, 22050 Hz).
## Uses Bhupali / Pahadi pentatonic scales, breathy Bansuri flute, Madal patterns (incl. 6/8 Jhyaure),
## warm Sarangi drone, and soft Himalayan temple/singing-bowl chimes.
static func synthesize_track_wav(track_id: String) -> AudioStreamWAV:
	var rate: int = SAMPLE_RATE
	var duration_sec: float = 10.4
	var style: String = "dawn"
	for t in BUILTIN_TRACKS:
		if String(t["id"]) == track_id:
			style = String(t["style"])
			break

	# Choose exact bar-aligned loop durations so the loop seam is seamless & musical.
	match style:
		"dawn":
			duration_sec = 4.0 * 4.0 * (60.0 / 92.0) # 4 bars of 4/4 at 92 BPM (~10.43 s)
		"jhyaure":
			duration_sec = 8.0 * 6.0 * (60.0 / (118.0 * 3.0)) # 8 bars of 6/8 at 118 dotted-quarter (~12.20 s)
		"sarangi":
			duration_sec = 4.0 * 4.0 * (60.0 / 74.0) # 4 bars of 4/4 at 74 BPM (~12.97 s)
		"calm":
			duration_sec = 4.0 * 4.0 * (60.0 / 68.0) # 4 bars of 4/4 at 68 BPM (~14.12 s)

	var total_samples: int = int(round(duration_sec * float(rate)))
	var bytes := PackedByteArray()
	bytes.resize(total_samples * 2)

	# D major pentatonic / Bhupali: D, E, F#, A, B (warm Himalayan Bansuri key)
	var melody_notes: Array = []
	var drone_root: float = 146.83 # D3
	var drone_fifth: float = 220.00 # A3
	var step_count: int = 16
	var hit_pattern: Array = []

	match style:
		"dawn":
			# Sa Re Ga Pa Dha — serene morning mountain Bansuri over 4/4 gentle Madal
			melody_notes = [
				[0.0, 1.5, 587.33], [1.5, 0.5, 659.25], [2.0, 1.0, 739.99], [3.0, 1.0, 880.00],
				[4.0, 1.5, 987.77], [5.5, 0.5, 880.00], [6.0, 2.0, 739.99],
				[8.0, 1.0, 659.25], [9.0, 1.0, 739.99], [10.0, 1.5, 880.00], [11.5, 0.5, 739.99],
				[12.0, 1.0, 659.25], [13.0, 1.0, 587.33], [14.0, 2.0, 587.33],
			]
			step_count = 16
			hit_pattern = [1, 0, 2, 0, 1, 2, 3, 0, 1, 0, 2, 0, 1, 3, 2, 0] # 1=bass dhin, 2=rim na, 3=soft clap
		"jhyaure":
			# Lively Nepali 6/8 Jhyaure folk groove (Dha - - Na - ti | Dha - - Na ti na)
			drone_root = 164.81 # E3
			drone_fifth = 246.94 # B3
			melody_notes = [
				[0.0, 1.5, 659.25], [1.5, 0.75, 739.99], [2.25, 0.75, 830.61],
				[3.0, 1.5, 987.77], [4.5, 0.75, 830.61], [5.25, 0.75, 739.99],
				[6.0, 1.5, 659.25], [7.5, 1.5, 830.61],
				[9.0, 1.5, 987.77], [10.5, 0.75, 1108.73], [11.25, 0.75, 987.77],
				[12.0, 1.5, 830.61], [13.5, 0.75, 739.99], [14.25, 0.75, 659.25],
				[15.0, 1.5, 739.99], [16.5, 1.5, 830.61],
				[18.0, 1.5, 987.77], [19.5, 0.75, 830.61], [20.25, 0.75, 739.99],
				[21.0, 2.25, 659.25], [23.25, 0.75, 554.37],
			]
			step_count = 24
			hit_pattern = [
				1, 0, 2, 3, 2, 0,
				1, 0, 2, 3, 0, 2,
				1, 0, 2, 3, 2, 0,
				1, 2, 3, 2, 1, 0,
			]
		"sarangi":
			# Warm evening Pahadi melody played on bowed Sarangi + gentle tanpura drone
			drone_root = 130.81 # C3
			drone_fifth = 196.00 # G3
			melody_notes = [
				[0.0, 2.5, 523.25], [2.5, 1.5, 587.33],
				[4.0, 2.0, 659.25], [6.0, 1.0, 783.99], [7.0, 1.0, 659.25],
				[8.0, 2.5, 587.33], [10.5, 1.5, 440.00],
				[12.0, 2.0, 392.00], [14.0, 2.0, 523.25],
			]
			step_count = 16
			hit_pattern = [1, 0, 0, 0, 2, 0, 0, 0, 1, 0, 0, 0, 2, 0, 3, 0]
		"calm":
			# High ridge quiet flute + singing bowl chimes
			drone_root = 146.83 # D3
			drone_fifth = 220.00 # A3
			melody_notes = [
				[0.0, 3.0, 880.00], [3.0, 1.0, 739.99],
				[4.0, 3.0, 659.25], [7.0, 1.0, 587.33],
				[8.0, 2.5, 739.99], [10.5, 1.5, 880.00],
				[12.0, 4.0, 587.33],
			]
			step_count = 8
			hit_pattern = [4, 0, 0, 0, 4, 0, 0, 0] # 4 = singing bowl chime

	var total_units: float = 24.0 if style == "jhyaure" else 16.0
	var unit_dur: float = duration_sec / total_units
	var step_dur: float = duration_sec / float(step_count)
	var melody_count: int = melody_notes.size()
	var note_idx: int = 0
	var fl_phase: float = 0.0
	var dr_phase1: float = 0.0
	var dr_phase2: float = 0.0
	var fade_len: int = min(int(rate * 0.08), total_samples / 10)
	var noise_state: int = 1234567

	for i in range(total_samples):
		var t: float = float(i) / float(rate)
		var u: float = t / unit_dur

		# Advance current melody note pointer linearly.
		while note_idx < melody_count - 1 and u >= float(melody_notes[note_idx][0]) + float(melody_notes[note_idx][1]):
			note_idx += 1
		var note: Array = melody_notes[note_idx]
		var n_start: float = float(note[0])
		var n_len: float = float(note[1])
		var n_freq: float = float(note[2])

		var lead_sig: float = 0.0
		if u >= n_start and u < n_start + n_len:
			var local_t: float = (u - n_start) * unit_dur
			var note_dur_s: float = n_len * unit_dur
			var atk: float = clampf(local_t / (0.09 if style == "sarangi" else 0.055), 0.0, 1.0)
			var rel: float = clampf((note_dur_s - local_t) / 0.14, 0.0, 1.0)
			var env: float = atk * rel
			var vib: float = sin(local_t * TAU * (5.2 if style == "sarangi" else 4.8)) * (0.008 if style == "sarangi" else 0.005)
			var freq: float = n_freq * (1.0 + vib)
			fl_phase = fmod(fl_phase + freq / float(rate), 1.0)

			# Fast deterministic breath noise
			noise_state = (noise_state * 1103515245 + 12345) & 0x7FFFFFFF
			var nrm: float = (float(noise_state) / 1073741824.0) - 1.0

			if style == "sarangi":
				# Richer bowed string harmonics (odd + soft even partials)
				lead_sig = (sin(fl_phase * TAU) * 0.56 + sin(fl_phase * TAU * 2.0) * 0.24 + sin(fl_phase * TAU * 3.0) * 0.14 + nrm * 0.03) * env * 0.34
			elif style == "calm":
				# Airy soft high bansuri
				lead_sig = (sin(fl_phase * TAU) * 0.78 + sin(fl_phase * TAU * 2.0) * 0.10 + nrm * 0.07) * env * 0.26
			else:
				# Warm wooden Bansuri flute with gentle breath chiff
				lead_sig = (sin(fl_phase * TAU) * 0.72 + sin(fl_phase * TAU * 2.0) * 0.18 + sin(fl_phase * TAU * 3.0) * 0.05 + nrm * 0.05) * env * 0.36

		# Warm continuous Tanpura / mountain drone
		dr_phase1 = fmod(dr_phase1 + drone_root / float(rate), 1.0)
		dr_phase2 = fmod(dr_phase2 + drone_fifth / float(rate), 1.0)
		var dr_swell: float = 0.82 + 0.18 * sin(t * TAU * (2.0 / duration_sec))
		var drone_sig: float = (sin(dr_phase1 * TAU) * 0.50 + sin(dr_phase1 * TAU * 2.0) * 0.15 + sin(dr_phase2 * TAU) * 0.35) * dr_swell * (0.14 if style != "calm" else 0.11)

		# Percussion: Madal drum (bass "dhin" + crisp rim "na" + soft "ti") or singing bowl
		var perc_sig: float = 0.0
		var st_idx: int = int(t / step_dur) % step_count
		var st_t: float = fmod(t, step_dur)
		var hit: int = int(hit_pattern[st_idx])
		if hit == 1 and st_t < 0.28:
			# Madal resonant bass head with slight downward pitch bend
			var f_b: float = 112.0 * exp(-st_t * 14.0) + 68.0
			perc_sig = sin(st_t * TAU * f_b) * exp(-st_t * 11.0) * 0.34
		elif hit == 2 and st_t < 0.14:
			# Madal high right-side rim "na"
			perc_sig = (sin(st_t * TAU * 340.0) * 0.6 + sin(st_t * TAU * 510.0) * 0.35) * exp(-st_t * 28.0) * 0.20
		elif hit == 3 and st_t < 0.09:
			noise_state = (noise_state * 1103515245 + 12345) & 0x7FFFFFFF
			var nrp: float = (float(noise_state) / 1073741824.0) - 1.0
			perc_sig = nrp * exp(-st_t * 36.0) * 0.09
		elif hit == 4:
			# Himalayan singing bowl shimmer
			var bowl_f: float = 293.66 if st_idx == 0 else 440.00
			perc_sig = (sin(st_t * TAU * bowl_f) * 0.6 + sin(st_t * TAU * bowl_f * 2.71) * 0.25) * exp(-st_t * 0.72) * 0.17

		# Seamless micro-crossfade envelope at loop edges
		var edge_gain: float = 1.0
		if i < fade_len:
			edge_gain = float(i) / float(fade_len)
		elif i >= total_samples - fade_len:
			edge_gain = float(total_samples - 1 - i) / float(fade_len)

		var mixed: float = clampf((lead_sig + drone_sig + perc_sig) * edge_gain, -0.92, 0.92)
		bytes.encode_s16(i * 2, int(mixed * 24000.0))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total_samples
	wav.data = bytes
	return wav


func save_settings() -> void:
	var payload := {
		"volume": volume,
		"muted": muted,
		"shuffle": shuffle,
		"repeat_mode": repeat_mode,
		"auto_play": auto_play,
		"last_track_id": _last_track_id,
		"custom_native_paths": _custom_native_paths,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()


func _load_settings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	volume = clampf(float(d.get("volume", 0.45)), 0.0, 1.0)
	muted = bool(d.get("muted", false))
	shuffle = bool(d.get("shuffle", false))
	repeat_mode = clampi(int(d.get("repeat_mode", RepeatMode.ALL)), 0, 2)
	auto_play = bool(d.get("auto_play", true))
	_last_track_id = String(d.get("last_track_id", "darjeeling_dawn"))
	_custom_native_paths.clear()
	var saved_paths: Variant = d.get("custom_native_paths", [])
	if saved_paths is Array:
		for p in saved_paths:
			var ps: String = String(p)
			if ps != "" and FileAccess.file_exists(ps):
				_custom_native_paths.append(ps)


static func _fmt_sec(sec: float) -> String:
	var s: int = max(0, int(floor(sec)))
	return "%d:%02d" % [s / 60, s % 60]
