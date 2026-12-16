extends Node
## Менеджер автомобильного радио (сканирует res://assets/audio/radio и user://radio).

signal station_changed(station_name: String, track_name: String)

const RES_RADIO_DIR := "res://assets/audio/radio"
const USER_RADIO_DIR := "user://radio"
const RADIO_VOLUME_DB := -4.0
const DUCKED_VOLUME_DB := -22.0

const FRIENDLY_NAMES := {
	"01_Zavod_FM": "Радио Завод FM",
	"02_Potok_Beat": "Поток Бит",
	"03_Barnaul_Retro": "Барнаул Ретро",
	"__OFF__": "Радио выключено",
}

const SUPPORTED_EXTS := ["mp3", "ogg", "wav"]

## Список станций: Array[Dictionary] { "id": String, "name": String, "tracks": Array[String], "is_off": bool }
var stations: Array[Dictionary] = []
var current_station_idx: int = 0
var current_track_idx: int = 0
var is_in_car: bool = false

var _player: AudioStreamPlayer
var _fade_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.name = "RadioPlayer"
	_player.bus = "Radio"
	_player.volume_db = RADIO_VOLUME_DB
	_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_player.finished.connect(_on_track_finished)
	add_child(_player)

	_ensure_user_radio_dir()
	rescan_stations()

	GameManager.player_entered_car.connect(_on_player_entered_car)
	GameManager.player_exited_car.connect(_on_player_exited_car)
	GameManager.cutscene_started.connect(_on_cutscene_started)
	GameManager.cutscene_ended.connect(_on_cutscene_ended)


func _unhandled_input(event: InputEvent) -> void:
	if GameManager.current_car == null or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	var pressed_r := false
	if event is InputEventKey:
		var ke := event as InputEventKey
		pressed_r = ke.pressed and not ke.echo and (ke.physical_keycode == KEY_R or ke.keycode == KEY_R)
	if event.is_action_pressed("radio_next") or pressed_r:
		next_station()
		get_viewport().set_input_as_handled()


func _ensure_user_radio_dir() -> void:
	if not DirAccess.dir_exists_absolute(USER_RADIO_DIR):
		DirAccess.make_dir_recursive_absolute(USER_RADIO_DIR)


func rescan_stations() -> void:
	var station_map: Dictionary = {}
	_scan_root(RES_RADIO_DIR, station_map)
	_scan_root(USER_RADIO_DIR, station_map)

	var keys := station_map.keys()
	keys.sort()

	stations.clear()
	for k in keys:
		var tracks: Array = station_map[k]
		if tracks.is_empty():
			continue
		tracks.sort()
		var display_name: String = FRIENDLY_NAMES.get(k, str(k).replace("_", " "))
		stations.append({
			"id": str(k),
			"name": display_name,
			"tracks": tracks,
			"is_off": false,
		})

	stations.append({
		"id": "__OFF__",
		"name": FRIENDLY_NAMES["__OFF__"],
		"tracks": [],
		"is_off": true,
	})

	if current_station_idx >= stations.size():
		current_station_idx = 0


func _scan_root(root_path: String, station_map: Dictionary) -> void:
	var dir := DirAccess.open(root_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir() and not entry.begins_with("."):
			var sub_path := root_path.path_join(entry)
			var found_tracks := _scan_station_folder(sub_path)
			if not found_tracks.is_empty():
				if not station_map.has(entry):
					station_map[entry] = []
				var existing: Array = station_map[entry]
				for tr in found_tracks:
					if tr not in existing:
						existing.append(tr)
		entry = dir.get_next()
	dir.list_dir_end()


func _scan_station_folder(folder_path: String) -> Array[String]:
	var result: Array[String] = []
	var seen: Dictionary = {}
	var dir := DirAccess.open(folder_path)
	if dir == null:
		return result
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and not fname.begins_with("."):
			var clean_name := fname
			if clean_name.ends_with(".import"):
				clean_name = clean_name.trim_suffix(".import")
			elif clean_name.ends_with(".remap"):
				clean_name = clean_name.trim_suffix(".remap")
			var ext := clean_name.get_extension().to_lower()
			if ext in SUPPORTED_EXTS and not seen.has(clean_name):
				seen[clean_name] = true
				result.append(folder_path.path_join(clean_name))
		fname = dir.get_next()
	dir.list_dir_end()
	return result


func next_station() -> void:
	if stations.is_empty():
		return
	current_station_idx = (current_station_idx + 1) % stations.size()
	current_track_idx = 0
	if VoiceManager.has_method("play_ui_sfx"):
		VoiceManager.play_ui_sfx("ui_click", -5.0)
	_play_current_station(true)


func stop_and_reset() -> void:
	is_in_car = false
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null
	if _player != null:
		if _player.playing:
			_player.stop()
		_player.volume_db = RADIO_VOLUME_DB


func set_station(idx: int) -> void:
	if stations.is_empty():
		return
	current_station_idx = clampi(idx, 0, stations.size() - 1)
	current_track_idx = 0
	if is_in_car:
		_play_current_station(true)


func get_current_station_name() -> String:
	if stations.is_empty():
		return FRIENDLY_NAMES["__OFF__"]
	return str(stations[current_station_idx]["name"])


func get_current_track_name() -> String:
	if stations.is_empty():
		return ""
	var st := stations[current_station_idx]
	if bool(st.get("is_off", false)):
		return ""
	var tracks: Array = st.get("tracks", [])
	if tracks.is_empty():
		return ""
	var path := str(tracks[current_track_idx % tracks.size()])
	return _prettify_track_name(path)


func _on_player_entered_car(_car: Node3D) -> void:
	is_in_car = true
	if stations.is_empty():
		rescan_stations()
	_play_current_station(true)


func _on_player_exited_car(_car: Node3D) -> void:
	is_in_car = false
	_fade_out_and_stop()


func _on_cutscene_started(id: String) -> void:
	if is_in_car and _player.playing:
		var target_db := -80.0 if (id.begins_with("cs_ch") or id == "cs_8b") else DUCKED_VOLUME_DB
		_tween_volume(target_db, 0.3)


func _on_cutscene_ended(_id: String) -> void:
	if is_in_car and _player.playing and not _is_current_off():
		_tween_volume(RADIO_VOLUME_DB, 0.35)


func _is_current_off() -> bool:
	if stations.is_empty():
		return true
	return bool(stations[current_station_idx].get("is_off", false))


func _play_current_station(fade_in: bool) -> void:
	if stations.is_empty():
		station_changed.emit(FRIENDLY_NAMES["__OFF__"], "")
		return

	var st := stations[current_station_idx]
	var st_name := str(st["name"])
	if bool(st.get("is_off", false)):
		_fade_out_and_stop()
		station_changed.emit(st_name, "")
		return

	var tracks: Array = st.get("tracks", [])
	if tracks.is_empty():
		_fade_out_and_stop()
		station_changed.emit(st_name, "")
		return

	current_track_idx = current_track_idx % tracks.size()
	var track_path := str(tracks[current_track_idx])
	var stream := _load_radio_stream(track_path)
	if stream == null:
		push_warning("RadioManager: failed to load track %s" % track_path)
		return

	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()

	_player.stream = stream
	var target_db := DUCKED_VOLUME_DB if GameManager.in_cutscene else RADIO_VOLUME_DB
	if fade_in:
		_player.volume_db = -24.0
		_player.play()
		_tween_volume(target_db, 0.35)
	else:
		_player.volume_db = target_db
		_player.play()

	station_changed.emit(st_name, _prettify_track_name(track_path))


func _on_track_finished() -> void:
	if not is_in_car or _is_current_off():
		return
	var tracks: Array = stations[current_station_idx].get("tracks", [])
	if tracks.is_empty():
		return
	current_track_idx = (current_track_idx + 1) % tracks.size()
	_play_current_station(false)


func _fade_out_and_stop() -> void:
	if not _player.playing:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_player, "volume_db", -42.0, 0.42)
	_fade_tween.tween_callback(_player.stop)


func _tween_volume(target_db: float, duration: float) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_player, "volume_db", target_db, duration)


func _load_radio_stream(path: String) -> AudioStream:
	var stream: AudioStream = null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		stream = ResourceLoader.load(path) as AudioStream
	if stream == null and FileAccess.file_exists(path):
		var ext := path.get_extension().to_lower()
		if ext == "mp3":
			stream = AudioStreamMP3.load_from_file(path)
		elif ext == "ogg":
			stream = AudioStreamOggVorbis.load_from_file(path)
		elif ext == "wav":
			stream = AudioStreamWAV.load_from_file(path)
	return stream


func _prettify_track_name(path: String) -> String:
	var base := path.get_file().get_basename()
	# Убираем ведущие индексы вроде "01_" для красивого баннера
	if base.length() > 3 and base[0].is_valid_int() and base[1].is_valid_int() and base[2] == "_":
		base = base.substr(3)
	return base.replace("_", " ")
