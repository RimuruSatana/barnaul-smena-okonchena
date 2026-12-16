extends Node
## Динамический менеджер музыки GTA 6 («Барнаул: Смена окончена»).
## Использует 100% реальную библиотеку из 51 трека Justice — Grand Theft Auto VI: Original Score
## в res://assets/audio/music/, многочастные сюиты (I-V / Finale), динамический low-pass фильтр
## и 4 режима подачи (FILTERED_CUTSCENE, DRIVING_TENSION, FULL_DROP, DUCKED_DIALOGUE),
## а также синхронные слои розыска (Precinct I / II / III).

signal track_changed(track_key: String, display_name: String, variation: String)

const MUSIC_DIR := "res://assets/audio/music/"

const VAR_FILTERED_CUTSCENE := "FILTERED_CUTSCENE"
const VAR_DRIVING_TENSION := "DRIVING_TENSION"
const VAR_FULL_DROP := "FULL_DROP"
const VAR_DUCKED_DIALOGUE := "DUCKED_DIALOGUE"

const GTA6_TRACKS := {
	"prologue": "Justice, Grand Theft Auto VI - Prologue (SPOTISAVER).mp3",
	"starting_from_zero": "Justice, Michael McDonald, Grand Theft Auto VI - Starting From Zero (feat. Michael McDonald) (SPOTISAVER).mp3",
	"flower_in_hurricane": "Justice, Tame Impala, SZA - Flower In A Hurricane (feat. Tame Impala, SZA, King Gizzard & the Lizard Wizard) (SPOTISAVER).mp3",
	"my_only_vice": "Justice, The Weeknd, Grand Theft Auto VI - My Only Vice (feat. The Weeknd) (SPOTISAVER).mp3",
	"nights_coming": "Justice, Djo, Grand Theft Auto VI - The Night's Coming (feat. Djo) (SPOTISAVER).mp3",
	"pusher": "Justice, Gesaffelstein, Grand Theft Auto VI - Pusher (feat. Gesaffelstein) (SPOTISAVER).mp3",
	"checked_in": "Justice, Grand Theft Auto VI - Checked In (SPOTISAVER).mp3",
	"checked_out": "Justice, Boys Noize, Grand Theft Auto VI - Checked Out (feat. Boys Noize) (SPOTISAVER).mp3",
	"party_down": "Justice, Grand Theft Auto VI - Party Down (SPOTISAVER).mp3",
	"party_hard": "Justice, Grand Theft Auto VI - Party Hard (SPOTISAVER).mp3",
	"ambulance_ride": "Justice, Grand Theft Auto VI - Ambulance Ride (SPOTISAVER).mp3",
	"trauma_room": "Justice, Grand Theft Auto VI - The Trauma Room (SPOTISAVER).mp3",
	"eyes_down_1": "Justice, Grand Theft Auto VI - Eyes Down Hands Up (I) (SPOTISAVER).mp3",
	"eyes_down_2": "Justice, Grand Theft Auto VI - Eyes Down Hands Up (II) (SPOTISAVER).mp3",
	"eyes_down_3": "Justice, Grand Theft Auto VI - Eyes Down Hands Up (III) (SPOTISAVER).mp3",
	"eyes_down_4": "Justice, Grand Theft Auto VI - Eyes Down Hands Up (IV) (SPOTISAVER).mp3",
	"eyes_down_5": "Justice, Grand Theft Auto VI - Eyes Down Hands Up (V) (SPOTISAVER).mp3",
	"bird_in_hand_1": "Justice, Grand Theft Auto VI - Bird In The Hand (I) (SPOTISAVER).mp3",
	"bird_in_hand_2": "Justice, Grand Theft Auto VI - Bird In The Hand (II) (SPOTISAVER).mp3",
	"bird_in_hand_3": "Justice, Grand Theft Auto VI - Bird In The Hand (III) (SPOTISAVER).mp3",
	"precinct_1": "Justice, Grand Theft Auto VI - Precinct (I) (SPOTISAVER).mp3",
	"precinct_2": "Justice, Grand Theft Auto VI - Precinct (II) (SPOTISAVER).mp3",
	"precinct_3": "Justice, Grand Theft Auto VI - Precinct (III) (SPOTISAVER).mp3",
	"cartel_heist_1": "Justice, Grand Theft Auto VI - Cartel Heist (I) (SPOTISAVER).mp3",
	"cartel_heist_2": "Justice, Grand Theft Auto VI - Cartel Heist (II) (SPOTISAVER).mp3",
	"penthouse_1": "Justice, King Gizzard & The Lizard Wizard, Grand Theft Auto VI - Penthouse (I) (SPOTISAVER).mp3",
	"penthouse_2": "Justice, King Gizzard & The Lizard Wizard, Grand Theft Auto VI - Penthouse (II) (SPOTISAVER).mp3",
	"penthouse_3": "Justice, King Gizzard & The Lizard Wizard, Grand Theft Auto VI - Penthouse (III) (SPOTISAVER).mp3",
	"penthouse_finale": "Justice, King Gizzard & The Lizard Wizard, Grand Theft Auto VI - Penthouse (Finale) (SPOTISAVER).mp3",
	"death_ambush": "Justice, Grand Theft Auto VI - Death Ambush (SPOTISAVER).mp3",
	"emergency_landing": "Justice, Grand Theft Auto VI - Emergency Landing (SPOTISAVER).mp3",
	"escort": "Justice, Grand Theft Auto VI - Escort (SPOTISAVER).mp3",
	"from_the_vault": "Justice, Grand Theft Auto VI - From The Vault (SPOTISAVER).mp3",
	"getaway_driver": "Justice, Grand Theft Auto VI - Getaway Driver (SPOTISAVER).mp3",
	"good_cop_bad_cop": "Justice, Grand Theft Auto VI - Good Cop Bad Cop (SPOTISAVER).mp3",
	"heavy_lifting": "Justice, Grand Theft Auto VI - Heavy Lifting (SPOTISAVER).mp3",
	"kidnap": "Justice, Grand Theft Auto VI - Kidnap (SPOTISAVER).mp3",
	"la_mano_de_la_suerte": "Justice, Grand Theft Auto VI - La Mano De La Suerte (SPOTISAVER).mp3",
	"megamundo": "Justice, Grand Theft Auto VI - Megamundo (SPOTISAVER).mp3",
	"payday_4": "Justice, Grand Theft Auto VI - Payday (IV) (SPOTISAVER).mp3",
	"pilot_pete": "Justice, Grand Theft Auto VI - Pilot Pete (SPOTISAVER).mp3",
	"pineapples": "Justice, Grand Theft Auto VI - Pineapples (SPOTISAVER).mp3",
	"rafa": "Justice, Grand Theft Auto VI - Rafa (SPOTISAVER).mp3",
	"savage_glory": "Justice, Grand Theft Auto VI - Savage Glory (SPOTISAVER).mp3",
	"security_check": "Justice, Grand Theft Auto VI - Security Check (SPOTISAVER).mp3",
	"speedboat_sunset": "Justice, Grand Theft Auto VI - Speedboat Sunset (SPOTISAVER).mp3",
	"train_wreck": "Justice, Grand Theft Auto VI - Train Wreck (SPOTISAVER).mp3",
	"vcia_takedown": "Justice, Grand Theft Auto VI - VCIA Takedown (SPOTISAVER).mp3",
	"wake_up": "Justice, Grand Theft Auto VI - Wake Up (SPOTISAVER).mp3",
	"we_run_this_town": "Justice, Grand Theft Auto VI - We Run This Town (SPOTISAVER).mp3",
	"wheelchair": "Justice, Grand Theft Auto VI - Wheelchair (SPOTISAVER).mp3",
}

const SUITES := {
	"eyes_down": ["eyes_down_1", "eyes_down_2", "eyes_down_3", "eyes_down_4", "eyes_down_5"],
	"bird_in_hand": ["bird_in_hand_1", "bird_in_hand_2", "bird_in_hand_3"],
	"precinct": ["precinct_1", "precinct_2", "precinct_3"],
	"cartel_heist": ["cartel_heist_1", "cartel_heist_2"],
	"penthouse": ["penthouse_1", "penthouse_2", "penthouse_3", "penthouse_finale"],
	"checked": ["checked_in", "checked_out"],
	"party": ["party_down", "party_hard"],
	"ambulance": ["ambulance_ride", "trauma_room"],
}

const LEGACY_ALIASES := {
	"menu": "prologue",
	"intro": "prologue",
	"chase": "getaway_driver",
	"combat": "savage_glory",
	"combat_fallback": "heavy_lifting",
	"finale": "penthouse_finale",
	"wanted_active": "precinct_1",
	"wanted_evade": "precinct_2",
	"wanted_omon": "precinct_3",
}

const VARIATION_PROFILES := {
	VAR_FILTERED_CUTSCENE: {"db": -14.0, "cutoff": 1450.0, "resonance": 0.45},
	VAR_DRIVING_TENSION: {"db": -10.5, "cutoff": 18500.0, "resonance": 0.50},
	VAR_FULL_DROP: {"db": -7.5, "cutoff": 20500.0, "resonance": 0.50},
	VAR_DUCKED_DIALOGUE: {"db": -18.5, "cutoff": 4200.0, "resonance": 0.45},
}

var _player_a: AudioStreamPlayer
var _player_b: AudioStreamPlayer
var _active_is_a: bool = true
var _current_track: String = ""
var _current_variation: String = VAR_DRIVING_TENSION
var _stream_cache: Dictionary = {}
var _check_timer: float = 0.0
var _manual_override: String = ""
var _mission_track: String = ""
var _mission_variation: String = VAR_DRIVING_TENSION
var _is_ducked: bool = false
var _duck_tween: Tween = null
var _fade_in_tween: Tween = null
var _fade_out_tween: Tween = null
var _filter_tween: Tween = null
var _lowpass: AudioEffectLowPassFilter = null
var _created_music_bus: bool = false

# Синхронные слои розыска (Precinct I: активная погоня / Precinct II: поиск / Precinct III: ОМОН 4★)
var _wanted_active_player: AudioStreamPlayer
var _wanted_evade_player: AudioStreamPlayer
var _wanted_omon_player: AudioStreamPlayer
var _wanted_layers_enabled: bool = false
var _wanted_master_weight: float = 0.0
var _wanted_seen_weight: float = 1.0
var _wanted_omon_weight: float = 0.0
var _effective_police_seen: bool = true
var _seen_hysteresis_timer: float = 0.0
var _sync_check_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_music_bus()
	_player_a = _make_music_player("MusicPlayerA")
	_player_b = _make_music_player("MusicPlayerB")
	_wanted_active_player = _make_music_player("WantedActiveLayer")
	_wanted_evade_player = _make_music_player("WantedEvadeLayer")
	_wanted_omon_player = _make_music_player("WantedOmonLayer")


func _make_music_player(node_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = "Music"
	p.volume_db = -80.0
	add_child(p)
	return p


func _exit_tree() -> void:
	for tw in [_duck_tween, _fade_in_tween, _fade_out_tween, _filter_tween]:
		if is_instance_valid(tw):
			tw.kill()
	_duck_tween = null
	_fade_in_tween = null
	_fade_out_tween = null
	_filter_tween = null

	for p in [_player_a, _player_b, _wanted_active_player, _wanted_evade_player, _wanted_omon_player]:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_stream_cache.clear()
	_current_track = ""
	_lowpass = null

	var idx := AudioServer.get_bus_index("Music")
	if _created_music_bus and idx > 0:
		AudioServer.remove_bus(idx)
	_created_music_bus = false


func _ensure_music_bus() -> void:
	var idx := AudioServer.get_bus_index("Music")
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")
		_created_music_bus = true

	_lowpass = null
	for i in range(AudioServer.get_bus_effect_count(idx)):
		var eff := AudioServer.get_bus_effect(idx, i)
		if eff is AudioEffectLowPassFilter:
			_lowpass = eff as AudioEffectLowPassFilter
			break
	if _lowpass == null:
		_lowpass = AudioEffectLowPassFilter.new()
		_lowpass.cutoff_hz = 20500.0
		_lowpass.resonance = 0.5
		AudioServer.add_bus_effect(idx, _lowpass)


func _process(delta: float) -> void:
	_update_wanted_layers(delta)
	_check_timer -= delta
	if _check_timer > 0.0:
		return
	_check_timer = 0.25
	_update_dynamic_music()


func get_all_gta6_track_keys() -> Array[String]:
	var keys: Array[String] = []
	for k in GTA6_TRACKS.keys():
		keys.append(str(k))
	keys.sort()
	return keys


func get_track_display_name(track_key: String) -> String:
	var resolved := _resolve_key(track_key)
	if not GTA6_TRACKS.has(resolved):
		return track_key
	var fname: String = str(GTA6_TRACKS[resolved])
	fname = fname.replace(" (SPOTISAVER).mp3", "")
	var dash_idx := fname.find(" - ")
	if dash_idx != -1:
		return "Justice — " + fname.substr(dash_idx + 3)
	return fname


func get_current_track_key() -> String:
	return _current_track


func get_current_variation() -> String:
	return _current_variation


func stop_music(fade_sec: float = 0.65) -> void:
	_manual_override = ""
	_mission_track = ""
	_set_wanted_layers_enabled(false)
	play_track("", fade_sec)


func set_music_override(track_key: String, variation: String = VAR_DRIVING_TENSION, fade_sec: float = 1.0) -> void:
	_manual_override = track_key
	if track_key == "":
		_update_dynamic_music()
	else:
		_set_wanted_layers_enabled(false)
		play_gta6_track(track_key, variation, fade_sec)


func set_mission_music(track_key: String, variation: String = VAR_DRIVING_TENSION, fade_sec: float = 1.1) -> void:
	_mission_track = track_key
	_mission_variation = variation
	if _manual_override != "":
		return
	if track_key == "":
		_update_dynamic_music()
		return
	_set_wanted_layers_enabled(false)
	play_gta6_track(track_key, variation, fade_sec)


func clear_mission_music(fade_sec: float = 1.2) -> void:
	_mission_track = ""
	if _manual_override == "":
		if GameManager.wanted_level <= 0:
			play_track("", fade_sec)
		_update_dynamic_music()


func play_suite_stage(suite_id: String, stage_index: int, variation: String = VAR_DRIVING_TENSION, fade_sec: float = 1.0, as_mission: bool = true) -> void:
	if not SUITES.has(suite_id):
		return
	var arr: Array = SUITES[suite_id]
	if arr.is_empty():
		return
	var idx := clampi(stage_index, 0, arr.size() - 1)
	var tkey := str(arr[idx])
	if as_mission:
		set_mission_music(tkey, variation, fade_sec)
	else:
		play_gta6_track(tkey, variation, fade_sec)


func play_gta6_track(track_key: String, variation: String = VAR_DRIVING_TENSION, fade_sec: float = 1.1) -> void:
	var resolved := _resolve_key(track_key)
	set_music_variation(variation, minf(0.75, fade_sec))
	play_track(resolved, fade_sec)


func set_music_variation(variation: String, tween_sec: float = 0.55) -> void:
	var v := variation if VARIATION_PROFILES.has(variation) else VAR_DRIVING_TENSION
	_current_variation = v
	var prof: Dictionary = VARIATION_PROFILES[v]
	var target_cutoff := float(prof["cutoff"])
	var target_res := float(prof["resonance"])

	if _lowpass != null:
		if is_instance_valid(_filter_tween):
			_filter_tween.kill()
		if not is_inside_tree() or tween_sec <= 0.02:
			_lowpass.cutoff_hz = target_cutoff
			_lowpass.resonance = target_res
		else:
			_filter_tween = create_tween()
			_filter_tween.tween_property(_lowpass, "cutoff_hz", target_cutoff, tween_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_lowpass.resonance = target_res

	var active := _player_a if _active_is_a else _player_b
	if is_instance_valid(active) and active.playing and not _wanted_layers_enabled:
		var target_db := _compute_target_db()
		if is_instance_valid(_duck_tween):
			_duck_tween.kill()
		if not is_inside_tree() or tween_sec <= 0.02:
			active.volume_db = target_db
		else:
			_duck_tween = create_tween()
			_duck_tween.tween_property(active, "volume_db", target_db, tween_sec)


func set_dialogue_duck(ducked: bool) -> void:
	_duck_active(ducked)


func _compute_target_db() -> float:
	var prof: Dictionary = VARIATION_PROFILES.get(_current_variation, VARIATION_PROFILES[VAR_DRIVING_TENSION])
	var base_db := float(prof["db"])
	if _is_ducked and _current_variation != VAR_DUCKED_DIALOGUE:
		return base_db - 9.0
	return base_db


func _update_dynamic_music() -> void:
	if _manual_override != "":
		_set_wanted_layers_enabled(false)
		play_track(_resolve_key(_manual_override))
		return

	if not GameManager.game_started:
		_set_wanted_layers_enabled(false)
		play_track("")
		return

	var cm := get_node_or_null("/root/CutsceneManager")
	var in_cs := (cm != null and bool(cm.call("is_playing")))
	if in_cs:
		# Во время диалоговых кат-сцен мягко приглушаем музыку (-9 dB), если миссия не держит полный дроп титра
		var is_title_drop: bool = (cm.get("_chapter_title_active") == true)
		_duck_active(not is_title_drop)
		if _mission_track != "":
			_set_wanted_layers_enabled(false)
			play_track(_resolve_key(_mission_track), 0.9)
		return
	_duck_active(false)

	# Если активная миссия задала свой трек GTA 6 — держим его (даже во время сюжетного розыска!)
	if _mission_track != "":
		_set_wanted_layers_enabled(false)
		play_track(_resolve_key(_mission_track), 1.0)
		return

	# В свободном режиме при розыске 1–4★ работают синхронные слои Precinct (I / II / III)
	if GameManager.wanted_level >= 1:
		_set_wanted_layers_enabled(true)
		return

	_set_wanted_layers_enabled(false)

	if GameManager.mission_combat_blocks_robbery:
		set_music_variation(VAR_FULL_DROP, 0.5)
		play_track("savage_glory")
		return

	play_track("")


func _set_wanted_layers_enabled(enabled: bool) -> void:
	if _wanted_layers_enabled == enabled:
		return
	_wanted_layers_enabled = enabled
	if enabled:
		set_music_variation(VAR_DRIVING_TENSION, 0.4)
		play_track("", 0.9)
		_current_track = "wanted_dynamic"
		var start_seen := GameManager.police_seeing_player or GameManager.wanted_decay_timer >= GameManager.wanted_decay_duration - 1.5
		_effective_police_seen = start_seen
		_wanted_seen_weight = 1.0 if start_seen else 0.0
		_wanted_omon_weight = 1.0 if (GameManager.wanted_level >= 4 and start_seen) else 0.0
		_start_wanted_layer_streams()
	else:
		if _current_track == "wanted_dynamic":
			_current_track = ""


func _start_wanted_layer_streams() -> void:
	var st_active := _load_track_stream("precinct_1")
	var st_evade := _load_track_stream("precinct_2")
	var st_omon := _load_track_stream("precinct_3")
	if st_active == null:
		st_active = _load_track_stream("getaway_driver")
	if st_evade == null:
		st_evade = st_active
	if st_omon == null:
		st_omon = st_active

	var already_playing := is_instance_valid(_wanted_active_player) and _wanted_active_player.playing
	var sync_pos := _wanted_active_player.get_playback_position() if already_playing else 0.0

	for pair in [
		[_wanted_active_player, st_active],
		[_wanted_evade_player, st_evade],
		[_wanted_omon_player, st_omon],
	]:
		var p: AudioStreamPlayer = pair[0]
		var st: AudioStream = pair[1]
		if not is_instance_valid(p) or st == null:
			continue
		_enable_stream_loop(st)
		if p.stream != st:
			p.stream = st
		if not p.playing:
			var slen := st.get_length()
			p.volume_db = -80.0
			p.play(fmod(sync_pos, slen) if slen > 0.1 else 0.0)


func _update_wanted_layers(delta: float) -> void:
	if not _wanted_layers_enabled and _wanted_master_weight <= 0.001:
		return

	var target_master := 1.0 if _wanted_layers_enabled else 0.0
	var fade_speed := 0.85 if _wanted_layers_enabled else 0.65
	_wanted_master_weight = move_toward(_wanted_master_weight, target_master, fade_speed * delta)

	if not _wanted_layers_enabled and _wanted_master_weight <= 0.001:
		for p in [_wanted_active_player, _wanted_evade_player, _wanted_omon_player]:
			if is_instance_valid(p) and p.playing:
				p.stop()
				p.volume_db = -80.0
		return

	var raw_seen := GameManager.police_seeing_player
	if raw_seen != _effective_police_seen:
		_seen_hysteresis_timer += delta
		var threshold := 0.25 if raw_seen else 0.65
		if _seen_hysteresis_timer >= threshold:
			_effective_police_seen = raw_seen
			_seen_hysteresis_timer = 0.0
	else:
		_seen_hysteresis_timer = 0.0

	var target_seen := 1.0 if _effective_police_seen else 0.0
	var target_omon := 1.0 if (_effective_police_seen and GameManager.wanted_level >= 4) else 0.0

	_wanted_seen_weight = move_toward(_wanted_seen_weight, target_seen, 0.82 * delta)
	_wanted_omon_weight = move_toward(_wanted_omon_weight, target_omon, 0.65 * delta)

	var base_db := -21.0 if _is_ducked else -9.5
	var base_lin := db_to_linear(base_db) * _wanted_master_weight

	var evade_lin := base_lin * cos(_wanted_seen_weight * PI * 0.5)
	var seen_lin := base_lin * sin(_wanted_seen_weight * PI * 0.5)
	var active_lin := seen_lin * cos(_wanted_omon_weight * PI * 0.5)
	var omon_lin := seen_lin * sin(_wanted_omon_weight * PI * 0.5)

	if is_instance_valid(_wanted_evade_player):
		_wanted_evade_player.volume_db = linear_to_db(maxf(evade_lin, 0.0001))
	if is_instance_valid(_wanted_active_player):
		_wanted_active_player.volume_db = linear_to_db(maxf(active_lin, 0.0001))
	if is_instance_valid(_wanted_omon_player):
		_wanted_omon_player.volume_db = linear_to_db(maxf(omon_lin, 0.0001))

	_sync_check_timer += delta
	if _sync_check_timer >= 1.5:
		_sync_check_timer = 0.0
		_sync_silent_wanted_layers()


func _sync_silent_wanted_layers() -> void:
	if not is_instance_valid(_wanted_active_player) or not is_instance_valid(_wanted_evade_player):
		return
	if not _wanted_active_player.playing or not _wanted_evade_player.playing:
		return
	var pos_a := _wanted_active_player.get_playback_position()
	var pos_e := _wanted_evade_player.get_playback_position()
	var len_a := _wanted_active_player.stream.get_length() if _wanted_active_player.stream != null else 0.0
	var len_e := _wanted_evade_player.stream.get_length() if _wanted_evade_player.stream != null else 0.0
	if len_a <= 1.0 or len_e <= 1.0:
		return
	if _wanted_evade_player.volume_db < -45.0:
		var target_e := fmod(pos_a, len_e)
		if absf(pos_e - target_e) > 0.045:
			_wanted_evade_player.seek(target_e)
	elif _wanted_active_player.volume_db < -45.0:
		var target_a := fmod(pos_e, len_a)
		if absf(pos_a - target_a) > 0.045:
			_wanted_active_player.seek(target_a)
	if is_instance_valid(_wanted_omon_player) and _wanted_omon_player.playing and _wanted_omon_player.volume_db < -45.0:
		var len_o := _wanted_omon_player.stream.get_length() if _wanted_omon_player.stream != null else 0.0
		if len_o > 1.0:
			var ref_pos := pos_a if _wanted_seen_weight >= 0.5 else pos_e
			var target_o := fmod(ref_pos, len_o)
			if absf(_wanted_omon_player.get_playback_position() - target_o) > 0.06:
				_wanted_omon_player.seek(target_o)


func _enable_stream_loop(stream: AudioStream) -> void:
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true


func _duck_active(ducked: bool) -> void:
	if _is_ducked == ducked:
		return
	_is_ducked = ducked
	var active := _player_a if _active_is_a else _player_b
	if not is_instance_valid(active) or not active.playing:
		return
	if is_instance_valid(_duck_tween):
		_duck_tween.kill()
	if is_instance_valid(_fade_in_tween):
		_fade_in_tween.kill()
		_fade_in_tween = null
	var target_db := _compute_target_db()
	_duck_tween = create_tween()
	_duck_tween.tween_property(active, "volume_db", target_db, 0.45)


func play_track(track_key: String, fade_sec: float = 1.2) -> void:
	var resolved := _resolve_key(track_key)
	if resolved == _current_track:
		return
	_current_track = resolved

	if is_instance_valid(_duck_tween):
		_duck_tween.kill()
		_duck_tween = null
	if is_instance_valid(_fade_in_tween):
		_fade_in_tween.kill()
		_fade_in_tween = null
	if is_instance_valid(_fade_out_tween):
		_fade_out_tween.kill()
		_fade_out_tween = null

	var outgoing := _player_a if _active_is_a else _player_b
	var incoming := _player_b if _active_is_a else _player_a
	_active_is_a = not _active_is_a

	if is_instance_valid(outgoing) and outgoing.playing:
		_fade_out_tween = create_tween()
		_fade_out_tween.tween_property(outgoing, "volume_db", -50.0, maxf(0.15, fade_sec))
		_fade_out_tween.tween_callback(outgoing.stop)

	if resolved == "":
		track_changed.emit("", "", _current_variation)
		return

	var stream := _load_track_stream(resolved)
	if stream == null:
		return
	_enable_stream_loop(stream)

	var target_db := _compute_target_db()
	incoming.stream = stream
	incoming.volume_db = -42.0
	incoming.play()
	_fade_in_tween = create_tween()
	_fade_in_tween.tween_property(incoming, "volume_db", target_db, maxf(0.15, fade_sec))
	track_changed.emit(resolved, get_track_display_name(resolved), _current_variation)


func _resolve_key(track_key: String) -> String:
	if track_key == "":
		return ""
	if GTA6_TRACKS.has(track_key):
		return track_key
	if LEGACY_ALIASES.has(track_key):
		return str(LEGACY_ALIASES[track_key])
	return track_key


func _load_track_stream(track_key: String) -> AudioStream:
	var resolved := _resolve_key(track_key)
	if _stream_cache.has(resolved):
		return _stream_cache[resolved] as AudioStream
	if GTA6_TRACKS.has(resolved):
		var full_path: String = MUSIC_DIR + str(GTA6_TRACKS[resolved])
		if ResourceLoader.exists(full_path):
			var st := load(full_path) as AudioStream
			if st != null:
				_stream_cache[resolved] = st
				return st
	for ext: String in [".mp3", ".ogg", ".wav"]:
		var path: String = MUSIC_DIR + resolved + ext
		if ResourceLoader.exists(path):
			var st := load(path) as AudioStream
			if st != null:
				_stream_cache[resolved] = st
				return st
	return null
