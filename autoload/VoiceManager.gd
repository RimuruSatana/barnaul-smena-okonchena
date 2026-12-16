extends Node
## Менеджер озвучки (TTS-реплики, субтитры, пространственные реплики NPC и пул SFX).

signal subtitle_changed(speaker: String, text: String, visible: bool)
signal voice_finished(voice_id: String)

const SUBTITLES_PATH := "res://assets/audio/voice/subtitles.json"
const VOICE_DIR := "res://assets/audio/voice/"
const SFX_DIR := "res://assets/audio/sfx/"
const SFX_POOL_SIZE := 12
const SFX_3D_POOL_SIZE := 20
const UI_SFX_POOL_SIZE := 4
const SFX_3D_MIN_INTERVAL_MS := 45
const UI_HOVER_MIN_INTERVAL_MS := 50
const BARK_3D_MAX_DIST := 42.0

const BARK_ALIASES := {
	"police_radio": ["dps_1", "dps_2"],
	"police_shout": ["dps_1"],
	"police_megaphone": ["dps_mega_1", "dps_mega_2", "dps_mega_5", "dps_mega_6"],
	"police_megaphone_lethal": ["dps_mega_3", "dps_mega_4", "dps_mega_6"],
	"pedestrian_panic": ["civ_1", "civ_2", "civ_3"],
	"enemy_taunt": ["m7_band1", "civ_2"],
	"kolya_sto": ["sto_greet"],
	"oleg_eat": ["shop_food"],
	"valerchik_1": ["m3_val1"],
}

const SFX_ALIASES := {
	"shot_pm": "pm_shot",
	"shot_shotgun": "shotgun_shot",
	"shot_aksu": "aksu_shot",
	"gunshot_distant_echo": ["gunshot_distant_echo_1", "gunshot_distant_echo_2"],
	"omon_arrival": "omon_arrival",
	"low_hp_alert": "low_hp_alert",
	"heartbeat_loop": "heartbeat_loop",
	"melee_hit": "punch",
	"melee_swing": "punch",
	"car_door": "door_car",
	"player_hurt": "punch",
	"ui_error": "ui_error",
	"sky_wind_loop": "sky_wind_loop",
	"car_horn": "car_horn",
	"eat_drink": "eat_drink",
	"footstep_asphalt": ["footstep_asphalt_1", "footstep_asphalt_2", "footstep_asphalt_3"],
	"footstep_grass": ["footstep_grass_1", "footstep_grass_2", "footstep_grass_3", "footstep_grass_4"],
	"footstep_gravel": ["footstep_gravel_1", "footstep_gravel_2", "footstep_gravel_3"],
	"footstep_concrete": ["footstep_concrete_1", "footstep_concrete_2"],
	"footstep_metal": ["footstep_metal_1", "footstep_metal_2", "footstep_metal_3"],
	"wanted_star_bass": "wanted_star_bass",
	"wanted_spotted_bass": "wanted_spotted_bass",
	"wanted_lockdown_shift": "wanted_lockdown_shift",
	"detection_whoosh_loop": "detection_whoosh_loop",
	"gear_shift_clunk": "gear_shift_clunk",
	"gear_shift_exhaust_pop": "gear_shift_exhaust_pop",
	"tire_burnout": "tire_burnout",
	"shell_casing": "shell_casing",
	"bullet_impact_concrete": "bullet_impact_concrete",
	"bullet_impact_metal": "bullet_impact_metal",
	"bullet_impact_flesh": "bullet_impact_flesh",
	"ui_tab": "ui_tab",
	"ui_waypoint": "ui_waypoint",
	"ui_map_open": "ui_map_open",
	"ui_map_close": "ui_map_close",
	"ambience_interior": "ambience_interior",
	"jump": "jump",
	"land": "land",
	"weapon_switch": "weapon_switch",
	"car_impact_light": "car_impact_light",
	"car_impact_heavy": "car_impact_heavy",
	"glass_break": "glass_break",
	"suspension_bump": "suspension_bump",
	"ui_hover": "ui_hover",
	"ui_open": "ui_open",
	"ui_close": "ui_close",
	"repair_wrench": "repair_wrench",
	"pickup_cash": "pickup_cash",
	"baton_hit": "baton_hit",
	"handcuff": "handcuff",
	"factory_horn": "factory_horn",
	"car_start": "car_start",
	"wasted_boom": "wasted_boom",
	"mission_start": "mission_start",
	"mission_step": "mission_step",
	"ambience_birds_park": "ambience_birds_park",
	"ambience_night_crickets": "ambience_night_crickets",
	"ambience_wind_storm": "ambience_wind_storm",
	"ambience_traffic_distant": "ambience_traffic_distant",
	"ambience_river_ob": "ambience_river_ob",
	"ambience_industrial_hum": "ambience_industrial_hum",
	"ambience_rain_heavy": "ambience_rain_heavy",
	"ambience_park_wind": "ambience_park_wind",
	"ambience_city_day": "ambience_city_day",
}

var subtitles: Dictionary = {}

var _voice_player: AudioStreamPlayer
var _bark_player: AudioStreamPlayer
var _bark_player_3d: AudioStreamPlayer3D
var _ambience_player: AudioStreamPlayer
var _weather_ambience_player: AudioStreamPlayer
var _traffic_ambience_player: AudioStreamPlayer
var _heartbeat_player: AudioStreamPlayer
var _detection_whoosh_player: AudioStreamPlayer
var _current_weather_amb_id: String = ""
var _amb_poll_timer: float = 0.0
var _ambience_active: bool = false
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_idx: int = 0
var _sfx_3d_pool: Array[AudioStreamPlayer3D] = []
var _sfx_3d_pool_idx: int = 0
var _ui_sfx_pool: Array[AudioStreamPlayer] = []
var _ui_sfx_pool_idx: int = 0

var _voice_cache: Dictionary = {}
var _sfx_cache: Dictionary = {}
var _bark_cooldowns: Dictionary = {}
var _last_bark_time_ms: int = 0
var _sfx_3d_last_play_ms: Dictionary = {}
var _last_ui_hover_ms: int = -100000

var _current_voice_id: String = ""
var _voice_token: int = 0
var _bark_token: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_players()
	_load_subtitles()


func _setup_players() -> void:
	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "VoicePlayer"
	_voice_player.bus = "Voice"
	_voice_player.volume_db = 1.0
	_voice_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_voice_player.finished.connect(_on_voice_player_finished)
	add_child(_voice_player)

	_bark_player = AudioStreamPlayer.new()
	_bark_player.name = "BarkPlayer2D"
	_bark_player.bus = "Voice"
	_bark_player.volume_db = -1.5
	_bark_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_bark_player.finished.connect(_on_bark_finished)
	add_child(_bark_player)

	_bark_player_3d = AudioStreamPlayer3D.new()
	_bark_player_3d.name = "BarkPlayer3D"
	_bark_player_3d.bus = "Voice"
	_bark_player_3d.volume_db = 0.0
	_bark_player_3d.unit_size = 7.0
	_bark_player_3d.max_distance = 45.0
	_bark_player_3d.process_mode = Node.PROCESS_MODE_PAUSABLE
	_bark_player_3d.finished.connect(_on_bark_finished)
	add_child(_bark_player_3d)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "AmbiencePlayer"
	_ambience_player.bus = "Ambience"
	_ambience_player.volume_db = -12.0
	_ambience_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_ambience_player)

	_weather_ambience_player = AudioStreamPlayer.new()
	_weather_ambience_player.name = "WeatherAmbiencePlayer"
	_weather_ambience_player.bus = "Ambience"
	_weather_ambience_player.volume_db = -7.5
	_weather_ambience_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_weather_ambience_player)

	_traffic_ambience_player = AudioStreamPlayer.new()
	_traffic_ambience_player.name = "TrafficAmbiencePlayer"
	_traffic_ambience_player.bus = "Ambience"
	_traffic_ambience_player.volume_db = -12.5
	_traffic_ambience_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_traffic_ambience_player)

	_heartbeat_player = AudioStreamPlayer.new()
	_heartbeat_player.name = "HeartbeatPlayer"
	_heartbeat_player.bus = "SFX"
	_heartbeat_player.volume_db = -80.0
	_heartbeat_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_heartbeat_player)

	_detection_whoosh_player = AudioStreamPlayer.new()
	_detection_whoosh_player.name = "DetectionWhooshPlayer"
	_detection_whoosh_player.bus = "SFX"
	_detection_whoosh_player.volume_db = -80.0
	_detection_whoosh_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_detection_whoosh_player)

	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		p.bus = "SFX"
		p.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(p)
		_sfx_pool.append(p)

	for i in range(SFX_3D_POOL_SIZE):
		var p3d := AudioStreamPlayer3D.new()
		p3d.name = "SFXPlayer3D_%d" % i
		p3d.bus = "SFX"
		p3d.unit_size = 6.0
		p3d.max_distance = 55.0
		p3d.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(p3d)
		_sfx_3d_pool.append(p3d)

	for i in range(UI_SFX_POOL_SIZE):
		var up := AudioStreamPlayer.new()
		up.name = "UISFXPlayer_%d" % i
		up.bus = "UI"
		up.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(up)
		_ui_sfx_pool.append(up)


func _load_subtitles() -> void:
	if not FileAccess.file_exists(SUBTITLES_PATH):
		push_warning("VoiceManager: subtitles.json not found at %s" % SUBTITLES_PATH)
		return
	var text := FileAccess.get_file_as_string(SUBTITLES_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) == TYPE_DICTIONARY:
		subtitles = parsed
	else:
		push_warning("VoiceManager: failed to parse subtitles.json")


func play_voice(voice_id: String, fallback_speaker: String = "", fallback_text: String = "") -> float:
	_voice_token += 1
	var token := _voice_token
	_bark_token += 1

	if _bark_player.playing:
		_bark_player.stop()
	if _bark_player_3d.playing:
		_bark_player_3d.stop()
	if _voice_player.playing:
		_voice_player.stop()

	_current_voice_id = voice_id
	var entry: Dictionary = subtitles.get(voice_id, {})
	var speaker: String = str(entry.get("speaker", fallback_speaker))
	if speaker == "" and fallback_speaker != "":
		speaker = fallback_speaker
	var line_text: String = str(entry.get("text", fallback_text))
	if line_text == "" and fallback_text != "":
		line_text = fallback_text
	var file_path: String = str(entry.get("file", VOICE_DIR + voice_id + ".mp3"))

	var stream := _load_voice_stream(file_path)
	var duration := float(entry.get("duration", 0.0))
	if stream != null:
		var stream_len := stream.get_length()
		if stream_len > 0.05:
			duration = stream_len
	if duration <= 0.05:
		duration = maxf(1.8, float(line_text.length()) * 0.065 + 0.6)

	if line_text != "":
		subtitle_changed.emit(speaker, line_text, true)

	if stream != null:
		_voice_player.stream = stream
		_voice_player.play()
		# Застрахованный таймер на случай, если звук не выдаст finished
		_schedule_voice_timeout(token, voice_id, duration + 0.35)
	else:
		_schedule_voice_timeout(token, voice_id, duration)

	return duration


func stop_voice() -> void:
	_voice_token += 1
	_bark_token += 1
	if _voice_player != null and _voice_player.playing:
		_voice_player.stop()
	if _bark_player != null and _bark_player.playing:
		_bark_player.stop()
	if _bark_player_3d != null and _bark_player_3d.playing:
		_bark_player_3d.stop()
	var prev_id := _current_voice_id
	_current_voice_id = ""
	subtitle_changed.emit("", "", false)
	if prev_id != "":
		voice_finished.emit(prev_id)


func stop_all_gameplay_audio() -> void:
	stop_voice()
	stop_city_ambience()
	for p in _sfx_pool:
		if is_instance_valid(p) and p.playing:
			p.stop()
	for p3d in _sfx_3d_pool:
		if is_instance_valid(p3d) and p3d.playing:
			p3d.stop()
	_sfx_3d_last_play_ms.clear()
	_bark_cooldowns.clear()


func play_bark(voice_id: String, pos: Vector3 = Vector3.ZERO, min_cooldown: float = 4.5) -> bool:
	if GameManager.in_cutscene or _voice_player.playing:
		return false
	if _bark_player.playing or _bark_player_3d.playing:
		return false

	if pos != Vector3.ZERO:
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_to(pos) > BARK_3D_MAX_DIST:
			return false

	var resolved_id := voice_id
	if voice_id == "police_megaphone":
		var lvl := int(GameManager.wanted_level)
		var pool: Array = BARK_ALIASES["police_megaphone_lethal"] if (lvl >= 3 or GameManager.police_armed_escalation) else BARK_ALIASES["police_megaphone"]
		resolved_id = str(pool[randi() % pool.size()])
	elif voice_id == "police_shout":
		var lvl := int(GameManager.wanted_level)
		resolved_id = "dps_4" if lvl >= 4 else ("dps_3" if (lvl >= 3 or GameManager.police_armed_escalation) else "dps_1")
	elif BARK_ALIASES.has(voice_id):
		var candidates: Array = BARK_ALIASES[voice_id]
		if not candidates.is_empty():
			resolved_id = str(candidates[randi() % candidates.size()])

	# Строгая привязка фраз полиции к реальному уровню розыска и положению игрока:
	# - на 1-2★ НИКОГДА не упоминаем ОМОН (dps_4) и «вооружён и особо опасен» (dps_3), если нет эскалации!
	# - пешком НИКОГДА не воспроизводим «Водитель, прижмитесь к обочине!»
	var w_lvl := int(GameManager.wanted_level)
	if resolved_id == "dps_4" and w_lvl < 4:
		resolved_id = "dps_3" if w_lvl >= 3 else "dps_1"
	if resolved_id == "dps_3" and w_lvl < 3 and not GameManager.police_armed_escalation:
		resolved_id = "dps_2" if is_instance_valid(GameManager.current_car) else "dps_1"
	if not is_instance_valid(GameManager.current_car):
		if resolved_id == "dps_2" or resolved_id.begins_with("dps_mega_"):
			resolved_id = "dps_3" if (w_lvl >= 3 or GameManager.police_armed_escalation) else "dps_1"

	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_bark_time_ms < 1600:
		return false
	var last_id_ms: int = int(_bark_cooldowns.get(voice_id, -100000))
	if float(now_ms - last_id_ms) / 1000.0 < min_cooldown:
		return false

	var entry: Dictionary = subtitles.get(resolved_id, {})
	var file_path: String = str(entry.get("file", VOICE_DIR + resolved_id + ".mp3"))
	var stream := _load_voice_stream(file_path)
	if stream == null:
		return false

	_last_bark_time_ms = now_ms
	_bark_cooldowns[voice_id] = now_ms
	_bark_token += 1
	var b_token := _bark_token

	var speaker: String = str(entry.get("speaker", ""))
	var line_text: String = str(entry.get("text", ""))
	if line_text != "":
		subtitle_changed.emit(speaker, line_text, true)

	if pos != Vector3.ZERO:
		_bark_player_3d.global_position = pos
		_bark_player_3d.stream = stream
		_bark_player_3d.play()
	else:
		_bark_player.stream = stream
		_bark_player.play()

	var dur := stream.get_length()
	if dur <= 0.05:
		dur = float(entry.get("duration", 2.5))
	get_tree().create_timer(dur + 0.15, false, false, true).timeout.connect(func() -> void:
		if _bark_token == b_token and not _voice_player.playing:
			subtitle_changed.emit("", "", false)
	)
	return true


func play_sfx(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	_play_pooled_sfx(_sfx_pool, false, sfx_name, volume_db, pitch)


func play_ui_sfx(sfx_name: String, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	if sfx_name == "ui_hover":
		var now_ms := Time.get_ticks_msec()
		if now_ms - _last_ui_hover_ms < UI_HOVER_MIN_INTERVAL_MS:
			return
		_last_ui_hover_ms = now_ms
	_play_pooled_sfx(_ui_sfx_pool, true, sfx_name, volume_db, pitch)


func _play_pooled_sfx(pool: Array[AudioStreamPlayer], is_ui: bool, sfx_name: String, volume_db: float, pitch: float) -> void:
	var stream := _load_sfx_stream(sfx_name)
	if stream == null or pool.is_empty():
		return
	if stream is AudioStreamWAV and (stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED:
		var one_shot_wav := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		one_shot_wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		stream = one_shot_wav

	var chosen: AudioStreamPlayer = null
	for p in pool:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		if is_ui:
			chosen = pool[_ui_sfx_pool_idx]
			_ui_sfx_pool_idx = (_ui_sfx_pool_idx + 1) % pool.size()
		else:
			chosen = pool[_sfx_pool_idx]
			_sfx_pool_idx = (_sfx_pool_idx + 1) % pool.size()

	chosen.stream = stream
	chosen.volume_db = volume_db
	var final_pitch := pitch
	if not is_ui and absf(pitch - 1.0) < 0.001 and (
		sfx_name.begins_with("footstep") or sfx_name.begins_with("shot") or sfx_name.ends_with("_shot")
		or sfx_name.begins_with("bullet_impact") or sfx_name == "punch" or sfx_name == "melee_hit" or sfx_name == "shell_casing"
	):
		final_pitch = randf_range(0.94, 1.06)
	chosen.pitch_scale = clampf(final_pitch, 0.25, 3.0)
	chosen.play()


func set_low_hp_heartbeat(active: bool, intensity: float = 1.0) -> void:
	if not is_instance_valid(_heartbeat_player):
		return
	if not active:
		if _heartbeat_player.playing:
			_heartbeat_player.stop()
		return
	var clamped := clampf(intensity, 0.0, 1.0)
	_heartbeat_player.volume_db = lerpf(-11.0, -2.5, clamped)
	_heartbeat_player.pitch_scale = lerpf(0.95, 1.24, clamped)
	if not _heartbeat_player.playing:
		var st := _load_sfx_stream("heartbeat_loop")
		if st != null:
			_heartbeat_player.stream = _make_loopable(st)
			_heartbeat_player.play()


func play_sfx_3d(sfx_name: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0, max_dist: float = 55.0) -> void:
	if _sfx_3d_pool.is_empty():
		return
	var is_gunshot := sfx_name.begins_with("shot_") or sfx_name.ends_with("_shot")
	var eff_max_dist := maxf(max_dist, 195.0) if is_gunshot else max_dist
	var cam := get_viewport().get_camera_3d()
	var cam_dist := cam.global_position.distance_to(pos) if cam != null else 0.0
	if cam != null and cam_dist > eff_max_dist * 1.05:
		return

	var now_ms := Time.get_ticks_msec()
	var last_ms: int = int(_sfx_3d_last_play_ms.get(sfx_name, -100000))
	if now_ms - last_ms < SFX_3D_MIN_INTERVAL_MS:
		return
	_sfx_3d_last_play_ms[sfx_name] = now_ms

	var stream := _load_sfx_stream(sfx_name)
	if stream == null:
		return
	if stream is AudioStreamWAV and (stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED:
		var one_shot_wav := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		one_shot_wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		stream = one_shot_wav

	var chosen: AudioStreamPlayer3D = null
	for p3d in _sfx_3d_pool:
		if not p3d.playing:
			chosen = p3d
			break
	if chosen == null:
		chosen = _sfx_3d_pool[_sfx_3d_pool_idx]
		_sfx_3d_pool_idx = (_sfx_3d_pool_idx + 1) % _sfx_3d_pool.size()
		if chosen.playing:
			chosen.stop()

	chosen.global_position = pos
	chosen.stream = stream
	chosen.volume_db = volume_db
	var final_pitch := pitch
	if absf(pitch - 1.0) < 0.001 and (
		sfx_name.begins_with("footstep") or is_gunshot
		or sfx_name.begins_with("bullet_impact") or sfx_name == "punch" or sfx_name == "melee_hit" or sfx_name == "shell_casing"
	):
		final_pitch = randf_range(0.94, 1.06)
	chosen.pitch_scale = clampf(final_pitch, 0.25, 3.0)
	chosen.max_distance = eff_max_dist
	chosen.unit_size = 11.0 if is_gunshot else 6.0
	chosen.play()

	# Городское эхо далёких выстрелов полиции/перестрелок (> 16м от камеры)
	if is_gunshot and cam != null and cam_dist >= 16.0:
		var echo_stream := _load_sfx_stream("gunshot_distant_echo")
		if echo_stream != null:
			var echo_p: AudioStreamPlayer3D = null
			for p3d in _sfx_3d_pool:
				if not p3d.playing and p3d != chosen:
					echo_p = p3d
					break
			if echo_p == null:
				_sfx_3d_pool_idx = (_sfx_3d_pool_idx + 1) % _sfx_3d_pool.size()
				echo_p = _sfx_3d_pool[_sfx_3d_pool_idx]
				if echo_p.playing:
					echo_p.stop()
			var dist_t := clampf((cam_dist - 16.0) / 55.0, 0.0, 1.0)
			echo_p.global_position = pos
			echo_p.stream = echo_stream
			echo_p.volume_db = lerpf(-9.5, 2.0, dist_t)
			echo_p.pitch_scale = randf_range(0.91, 1.07)
			echo_p.max_distance = 225.0
			echo_p.unit_size = 28.0
			echo_p.play()


func _process(delta: float) -> void:
	if not _ambience_active:
		return
	_update_ambience_ducking(delta)
	_amb_poll_timer -= delta
	if _amb_poll_timer <= 0.0:
		_amb_poll_timer = 1.5
		_update_weather_ambience()


func _update_ambience_ducking(delta: float) -> void:
	## Мягкий ducking шины Ambience: эмбиент НИКОГДА не обрывается музыкой/радио, а лишь чуть приглушается!
	var amb_idx := AudioServer.get_bus_index("Ambience")
	if amb_idx == -1:
		return
	var target_db := 0.0
	if is_instance_valid(_voice_player) and _voice_player.playing:
		target_db = -7.0 # Голос / информатор трамвая всегда чётко слышны
	else:
		var music_playing := false
		var mm := get_node_or_null("/root/MusicManager")
		if mm != null and str(mm.get("_current_track")) != "":
			music_playing = true
		var rm := get_node_or_null("/root/RadioManager")
		if rm != null:
			var rp: Variant = rm.get("_player")
			if rp is AudioStreamPlayer and (rp as AudioStreamPlayer).playing:
				music_playing = true
		if music_playing:
			target_db = -2.5 # Мягкий ducking: эмбиенты отчётливо слышны и не тонут в музыке!
	var cur_db := AudioServer.get_bus_volume_db(amb_idx)
	AudioServer.set_bus_volume_db(amb_idx, lerpf(cur_db, target_db, minf(1.0, 4.0 * delta)))


func _make_loopable(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		if wav.mix_rate > 0:
			wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	return stream


func _update_weather_ambience() -> void:
	if _weather_ambience_player == null:
		return
	var desired := "ambience_city_day"
	var target_db := -19.5
	var wm := get_node_or_null("/root/WeatherManager")
	var rain_v := 0.0
	var night_v := 0.0
	if wm != null:
		rain_v = float(wm.get("rain_intensity")) if wm.get("rain_intensity") != null else 0.0
		night_v = float(wm.get("night_factor")) if wm.get("night_factor") != null else 0.0

	var ppos := Vector3.ZERO
	if is_instance_valid(GameManager.current_car):
		ppos = GameManager.current_car.global_position
	elif is_instance_valid(GameManager.player_node):
		ppos = GameManager.player_node.global_position

	if rain_v > 0.25:
		desired = "ambience_rain_heavy"
		target_db = -5.5
	elif night_v > 0.52:
		desired = "ambience_night_crickets"
		target_db = -7.0
	elif ppos.z > 520.0:
		desired = "ambience_river_ob"
		target_db = -6.5
	elif ppos.x < -300.0 and ppos.z < -520.0:
		desired = "ambience_industrial_hum"
		target_db = -8.0
	elif (ppos.x > -360.0 and ppos.x < -275.0 and ppos.z > -375.0 and ppos.z < -280.0) or (ppos.x > -140.0 and ppos.x < -75.0 and ppos.z > -15.0 and ppos.z < 40.0):
		desired = "ambience_park_wind"
		target_db = -7.0
	else:
		desired = "ambience_birds_park" if absf(ppos.x) > 45.0 else "ambience_city_day"
		target_db = -8.5

	if desired != _current_weather_amb_id or not _weather_ambience_player.playing:
		var st := _load_sfx_stream(desired)
		if st != null:
			_current_weather_amb_id = desired
			_weather_ambience_player.stream = _make_loopable(st)
			_weather_ambience_player.volume_db = target_db
			_weather_ambience_player.play()


func start_city_ambience() -> void:
	_ambience_active = true
	if _ambience_player != null and not _ambience_player.playing:
		var stream := _load_sfx_stream("city_ambience_loop")
		if stream != null:
			_ambience_player.stream = _make_loopable(stream)
			_ambience_player.play()
	if _traffic_ambience_player != null and not _traffic_ambience_player.playing:
		var tst := _load_sfx_stream("ambience_traffic_distant")
		if tst != null:
			_traffic_ambience_player.stream = _make_loopable(tst)
			_traffic_ambience_player.play()
	_update_weather_ambience()


func stop_city_ambience() -> void:
	_ambience_active = false
	_current_weather_amb_id = ""
	if _ambience_player != null and _ambience_player.playing:
		_ambience_player.stop()
	if _weather_ambience_player != null and _weather_ambience_player.playing:
		_weather_ambience_player.stop()
	if _traffic_ambience_player != null and _traffic_ambience_player.playing:
		_traffic_ambience_player.stop()


func get_sfx_stream(sfx_name: String) -> AudioStream:
	return _load_sfx_stream(sfx_name)


func set_detection_whoosh(active: bool, progress: float) -> void:
	## Динамический нарастающий whoosh / tension riser по мере заполнения шкалы опознания GTA 6.
	if not is_instance_valid(_detection_whoosh_player):
		return
	var p := clampf(progress, 0.0, 1.0)
	if not active or p <= 0.015:
		if _detection_whoosh_player.playing:
			_detection_whoosh_player.stop()
		_detection_whoosh_player.volume_db = -80.0
		return
	if _detection_whoosh_player.stream == null:
		var st := _load_sfx_stream("detection_whoosh_loop")
		if st != null:
			_detection_whoosh_player.stream = _make_loopable(st)
	if _detection_whoosh_player.stream == null:
		return
	_detection_whoosh_player.volume_db = lerpf(-26.0, -2.5, pow(p, 0.72))
	_detection_whoosh_player.pitch_scale = lerpf(0.76, 1.52, p)
	if not _detection_whoosh_player.playing:
		_detection_whoosh_player.play()


func _schedule_voice_timeout(token: int, voice_id: String, wait_sec: float) -> void:
	get_tree().create_timer(wait_sec, false, false, true).timeout.connect(func() -> void:
		if _voice_token != token:
			return
		if _voice_player.playing:
			_voice_player.stop()
		_finish_voice(voice_id)
	)


func _on_voice_player_finished() -> void:
	if _current_voice_id == "":
		return
	var finished_id := _current_voice_id
	_finish_voice(finished_id)


func _finish_voice(voice_id: String) -> void:
	_voice_token += 1
	_current_voice_id = ""
	subtitle_changed.emit("", "", false)
	voice_finished.emit(voice_id)


func _on_bark_finished() -> void:
	if not _voice_player.playing:
		subtitle_changed.emit("", "", false)


func _load_voice_stream(file_path: String) -> AudioStream:
	if _voice_cache.has(file_path):
		return _voice_cache[file_path] as AudioStream
	var stream: AudioStream = null
	if ResourceLoader.exists(file_path):
		stream = ResourceLoader.load(file_path) as AudioStream
	if stream == null and file_path.ends_with(".mp3") and FileAccess.file_exists(file_path):
		stream = AudioStreamMP3.load_from_file(file_path)
	if stream != null:
		_voice_cache[file_path] = stream
	return stream


func _load_sfx_stream(sfx_name: String) -> AudioStream:
	var alias_val: Variant = SFX_ALIASES.get(sfx_name, sfx_name)
	var resolved_name: String
	if alias_val is Array:
		var variants: Array = alias_val
		if variants.is_empty():
			return null
		resolved_name = str(variants[randi() % variants.size()])
	else:
		resolved_name = str(alias_val)
	var path := resolved_name
	if not path.begins_with("res://") and not path.begins_with("user://"):
		if not path.ends_with(".wav") and not path.ends_with(".ogg") and not path.ends_with(".mp3"):
			var ogg_cand := SFX_DIR + path + ".ogg"
			if ResourceLoader.exists(ogg_cand) or FileAccess.file_exists(ogg_cand):
				path = ogg_cand
			else:
				path = SFX_DIR + path + ".wav"
		else:
			path = SFX_DIR + path

	if _sfx_cache.has(path):
		return _sfx_cache[path] as AudioStream

	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = ResourceLoader.load(path) as AudioStream
	if stream == null and FileAccess.file_exists(path):
		if path.ends_with(".wav"):
			stream = AudioStreamWAV.load_from_file(path)
		elif path.ends_with(".mp3"):
			stream = AudioStreamMP3.load_from_file(path)
		elif path.ends_with(".ogg"):
			stream = AudioStreamOggVorbis.load_from_file(path)

	if stream != null:
		_sfx_cache[path] = stream
	return stream
