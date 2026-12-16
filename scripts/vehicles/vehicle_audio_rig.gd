extends Node
## 4-слойный синтез звука двигателя (Idle/Mid/High + шуршание шин), визг заноса и сирена ДПС.

var engine_audio: AudioStreamPlayer3D = null
var engine_mid_audio: AudioStreamPlayer3D = null
var engine_high_audio: AudioStreamPlayer3D = null
var tire_roll_audio: AudioStreamPlayer3D = null
var siren_audio: AudioStreamPlayer3D = null
var screech_audio: AudioStreamPlayer3D = null

var _loaded_engine_audio_level: int = -1
var _tire_roll_wet_mode: bool = false
var _burnout_sfx_cd: float = 0.0
var _car: VehicleBody3D = null


func setup(car: VehicleBody3D) -> void:
	_car = car
	_setup_players()


func _load_looping_wav(wav_path: String) -> AudioStream:
	if not ResourceLoader.exists(wav_path):
		return null
	var loaded := load(wav_path)
	if loaded is AudioStreamOggVorbis:
		var ogg := (loaded as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	if loaded is AudioStreamWAV:
		var wav := (loaded as AudioStreamWAV).duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
		return wav
	if loaded is AudioStream:
		return loaded as AudioStream
	return null


func _setup_players() -> void:
	engine_audio = _make_p3d("EngineIdleAudio", Vector3(0.0, 0.7, 1.4), -80.0, 6.5, 52.0)
	engine_audio.pitch_scale = 0.90
	engine_audio.finished.connect(_on_engine_audio_finished)

	engine_mid_audio = _make_p3d("EngineMidAudio", Vector3(0.0, 0.65, 1.2), -80.0, 7.0, 58.0)
	engine_high_audio = _make_p3d("EngineHighAudio", Vector3(0.0, 0.55, -1.6), -80.0, 7.5, 62.0)
	refresh_engine_audio_stream(str(_car.get("car_id")), int(_car.get("engine_level")))

	tire_roll_audio = _make_p3d("TireRollAudio", Vector3(0.0, 0.22, 0.0), -80.0, 5.5, 36.0)
	tire_roll_audio.stream = _load_looping_wav("res://assets/audio/sfx/tire_roll_asphalt_loop.wav")

	siren_audio = _make_p3d("SirenAudio", Vector3(0.0, 1.9, 0.15), -3.0, 14.0, 110.0)
	siren_audio.pitch_scale = randf_range(0.98, 1.02)
	siren_audio.stream = _load_looping_wav("res://assets/audio/sfx/siren_loop.ogg")
	siren_audio.finished.connect(_on_siren_audio_finished)

	screech_audio = _make_p3d("ScreechAudio", Vector3(0.0, 0.2, -1.35), -10.5, 6.5, 48.0)
	var new_scr := _load_looping_wav("res://assets/audio/sfx/tire_screech_loop.wav")
	screech_audio.stream = new_scr if new_scr != null else _load_looping_wav("res://assets/audio/sfx/tire_screech_loop.ogg")


func _make_p3d(pname: String, pos: Vector3, vol_db: float, unit_sz: float, max_d: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = pname
	p.bus = "SFX"
	p.position = pos
	p.volume_db = vol_db
	p.unit_size = unit_sz
	p.max_distance = max_d
	add_child(p)
	return p


func refresh_engine_audio_stream(car_id: String, engine_level: int) -> void:
	if not is_instance_valid(engine_audio):
		return
	var lvl := clampi(engine_level, 0, 3)
	if _loaded_engine_audio_level == lvl and engine_audio.stream != null:
		return
	var is_v8 := car_id in ["suv", "omon", "gazelle"]
	var idle_path := "res://assets/audio/sfx/car_engine_v8_loop.wav" if is_v8 else "res://assets/audio/sfx/car_engine_idle_loop.wav"
	var new_stream := _load_looping_wav(idle_path)
	if new_stream == null:
		new_stream = _load_looping_wav("res://assets/audio/sfx/car_engine_lvl%d.ogg" % lvl)
	if new_stream == null:
		new_stream = _load_looping_wav("res://assets/audio/sfx/car_engine_loop.ogg")
	if new_stream == null:
		return
	engine_audio.stream = new_stream
	if is_instance_valid(engine_mid_audio):
		engine_mid_audio.stream = _load_looping_wav("res://assets/audio/sfx/car_engine_mid_loop.wav")
	if is_instance_valid(engine_high_audio):
		engine_high_audio.stream = _load_looping_wav("res://assets/audio/sfx/car_engine_high_loop.wav")
	_loaded_engine_audio_level = lvl


func _on_engine_audio_finished() -> void:
	if not is_instance_valid(_car) or bool(_car.get("is_destroyed")) or not is_instance_valid(engine_audio) or engine_audio.stream == null:
		return
	if bool(_car.get("player_driving")) or (bool(_car.get("ai_controlled")) and float(_car.get("_last_speed_mps")) > 1.0):
		engine_audio.play()


func _on_siren_audio_finished() -> void:
	if not is_instance_valid(_car):
		return
	if bool(_car.get("_siren_active")) and not bool(_car.get("is_destroyed")) and is_instance_valid(siren_audio) and siren_audio.stream != null:
		siren_audio.play()


func update_engine_audio(delta: float, speed_kmh: float, throttle: float, st: Dictionary) -> void:
	if not is_instance_valid(engine_audio):
		return
	if _burnout_sfx_cd > 0.0:
		_burnout_sfx_cd = maxf(0.0, _burnout_sfx_cd - delta)
	var is_destroyed := bool(st.get("is_destroyed", false))
	if is_destroyed or engine_audio.stream == null:
		stop_engine_layers()
		return

	var car_id := str(st.get("car_id", "sedan"))
	var rpm_t := clampf(float(st.get("rpm_norm", 0.0)), 0.0, 1.0)
	var lvl_f := float(st.get("engine_level", 0))
	var is_heavy := car_id in ["suv", "omon", "gazelle"]
	var pitch_bias := 0.84 if is_heavy else (1.06 if car_id == "dps" else 1.0)
	var player_driving := bool(st.get("player_driving", false))
	var ai_controlled := bool(st.get("ai_controlled", false))

	if player_driving:
		engine_audio.unit_size = 18.0
		if is_instance_valid(engine_mid_audio): engine_mid_audio.unit_size = 18.0
		if is_instance_valid(engine_high_audio): engine_high_audio.unit_size = 18.0
		var shift_dip := -2.8 if float(st.get("gear_shift_timer", 0.0)) > 0.0 else 0.0
		var load_db := lerpf(-2.0, 3.2, absf(throttle)) + lvl_f * 0.75 + shift_dip
		var w_idle := clampf(1.0 - maxf(0.0, (rpm_t - 0.14) / 0.44), 0.0, 1.0)
		var w_mid := clampf(minf((rpm_t - 0.06) / 0.26, 1.0 - maxf(0.0, (rpm_t - 0.70) / 0.30)), 0.0, 1.0)
		var w_high := clampf((rpm_t - 0.40) / 0.48, 0.0, 1.0)

		_drive_layer(engine_audio, w_idle, lerpf(0.84, 1.44, rpm_t) * pitch_bias, -4.5 + load_db * 0.55, delta)
		_drive_layer(engine_mid_audio, w_mid, lerpf(0.72, 1.40, rpm_t) * pitch_bias, -1.8 + load_db, delta)
		_drive_layer(engine_high_audio, w_high, lerpf(0.78, 1.38, rpm_t) * pitch_bias, -0.8 + load_db, delta)
		_update_tire_roll(delta, speed_kmh, float(st.get("weather_grip", 1.0)), bool(st.get("any_wheel_contact", false)))
	elif ai_controlled and speed_kmh > 3.0:
		engine_audio.unit_size = 7.0
		var ai_ratio := clampf(speed_kmh / maxf(1.0, float(st.get("top_speed_kmh", 140.0))), 0.0, 1.0)
		_drive_layer(engine_audio, 1.0 - ai_ratio * 0.5, lerpf(0.85, 1.45, ai_ratio) * pitch_bias, -17.0, delta)
		_drive_layer(engine_mid_audio, ai_ratio, lerpf(0.75, 1.32, ai_ratio) * pitch_bias, -15.5, delta)
		_drive_layer(engine_high_audio, 0.0, 1.0, -80.0, delta)
		if is_instance_valid(tire_roll_audio) and tire_roll_audio.playing:
			tire_roll_audio.stop()
	else:
		stop_engine_layers()


func _update_tire_roll(delta: float, speed_kmh: float, weather_grip: float, any_wheel_contact: bool) -> void:
	if not is_instance_valid(tire_roll_audio):
		return
	tire_roll_audio.unit_size = 14.0
	var is_wet := weather_grip < 0.92
	if is_wet != _tire_roll_wet_mode:
		_tire_roll_wet_mode = is_wet
		var roll_path := "res://assets/audio/sfx/tire_roll_wet_loop.wav" if is_wet else "res://assets/audio/sfx/tire_roll_asphalt_loop.wav"
		var rst := _load_looping_wav(roll_path)
		if rst != null:
			tire_roll_audio.stream = rst
	var roll_norm := clampf((speed_kmh - 10.0) / 110.0, 0.0, 1.0)
	if roll_norm > 0.02 and any_wheel_contact:
		var roll_db := lerpf(-26.0, -6.5 if is_wet else -9.0, roll_norm)
		tire_roll_audio.volume_db = lerpf(tire_roll_audio.volume_db, roll_db, clampf(8.0 * delta, 0.0, 1.0))
		tire_roll_audio.pitch_scale = lerpf(0.74, 1.48, roll_norm)
		if tire_roll_audio.stream != null and not tire_roll_audio.playing:
			tire_roll_audio.play()
	else:
		tire_roll_audio.volume_db = lerpf(tire_roll_audio.volume_db, -80.0, clampf(10.0 * delta, 0.0, 1.0))
		if tire_roll_audio.volume_db < -65.0 and tire_roll_audio.playing:
			tire_roll_audio.stop()


func update_screech(sliding: bool, launch_spin: bool, abs_slip: float, handbrake: bool, player_driving: bool) -> void:
	if not is_instance_valid(screech_audio):
		return
	if sliding or launch_spin:
		var slip_int := clampf(abs_slip * 1.45 + (0.45 if handbrake else 0.0) + (0.35 if launch_spin else 0.0), 0.2, 1.0)
		screech_audio.volume_db = lerpf(-22.0, -7.5, slip_int)
		screech_audio.pitch_scale = lerpf(0.84, 1.24, slip_int)
		if screech_audio.stream != null and not screech_audio.playing:
			screech_audio.play()
		if launch_spin and player_driving and _burnout_sfx_cd <= 0.0:
			_burnout_sfx_cd = 1.8
			play_sfx("tire_burnout", _car.global_position)
	else:
		screech_audio.stop()


func _drive_layer(player_3d: AudioStreamPlayer3D, weight: float, target_pitch: float, base_db: float, delta: float) -> void:
	if not is_instance_valid(player_3d) or player_3d.stream == null:
		return
	if weight <= 0.02:
		player_3d.volume_db = lerpf(player_3d.volume_db, -80.0, clampf(10.0 * delta, 0.0, 1.0))
		if player_3d.volume_db < -68.0 and player_3d.playing:
			player_3d.stop()
		return
	var target_db := base_db + linear_to_db(clampf(weight, 0.05, 1.0))
	player_3d.pitch_scale = lerpf(player_3d.pitch_scale, clampf(target_pitch, 0.55, 2.2), clampf(12.0 * delta, 0.0, 1.0))
	player_3d.volume_db = lerpf(player_3d.volume_db, clampf(target_db, -60.0, 3.0), clampf(10.0 * delta, 0.0, 1.0))
	if not player_3d.playing:
		player_3d.play()


func stop_engine_layers() -> void:
	for p in [engine_audio, engine_mid_audio, engine_high_audio, tire_roll_audio]:
		if is_instance_valid(p):
			p.volume_db = -80.0
			if p.playing:
				p.stop()


func stop_all_audio() -> void:
	if is_instance_valid(siren_audio): siren_audio.stop()
	if is_instance_valid(screech_audio): screech_audio.stop()
	stop_engine_layers()


func set_player_driving_audio(active: bool, is_destroyed: bool) -> void:
	if not is_instance_valid(engine_audio):
		return
	if active and not is_destroyed and engine_audio.stream != null:
		engine_audio.volume_db = -18.0
		engine_audio.pitch_scale = 0.80
		if not engine_audio.playing:
			engine_audio.play()
	else:
		engine_audio.volume_db = -80.0
		if engine_audio.playing:
			engine_audio.stop()


func set_cutscene_engine_audio(active: bool, speed_kmh: float, throttle: float, delta: float) -> void:
	if not is_instance_valid(engine_audio) or engine_audio.stream == null:
		return
	if not active:
		engine_audio.volume_db = -80.0
		if engine_audio.playing:
			engine_audio.stop()
		return
	var ratio := clampf(speed_kmh / 120.0, 0.0, 1.0)
	var target_pitch := lerpf(0.74, 1.46, ratio) + clampf(throttle, 0.0, 1.0) * 0.12
	var target_vol := lerpf(-22.0, -13.5, clampf(ratio * 0.65 + clampf(throttle, 0.0, 1.0) * 0.35, 0.0, 1.0))
	engine_audio.pitch_scale = lerpf(engine_audio.pitch_scale, target_pitch, clampf(delta * 8.0, 0.0, 1.0))
	engine_audio.volume_db = lerpf(engine_audio.volume_db, target_vol, clampf(delta * 8.0, 0.0, 1.0))
	if not engine_audio.playing:
		engine_audio.play()


func set_siren_audio_active(active: bool) -> void:
	if is_instance_valid(siren_audio):
		if active:
			if siren_audio.stream != null and not siren_audio.playing:
				siren_audio.play()
		else:
			siren_audio.stop()


func set_siren_audio_volume_db(vol_db: float) -> void:
	if is_instance_valid(siren_audio):
		siren_audio.volume_db = vol_db


func play_sfx(sfx_name: String, pos: Vector3) -> void:
	var vm := _car.get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	if pos != Vector3.ZERO and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", sfx_name, pos)
	elif vm.has_method("play_sfx"):
		vm.call("play_sfx", sfx_name)
