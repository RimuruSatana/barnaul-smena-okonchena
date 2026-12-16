class_name AudioAndTimeService
extends Node
## Сервис аудио-шин, громкости, настроек отображения/управления и замедления времени (slow-mo).

var mouse_sensitivity: float = 0.0026
var ui_blur_enabled: bool = false
var show_fps: bool = false
var default_weather: String = "GOLDEN_SUNSET"
var vol_master: float = 1.0
var vol_radio: float = 0.85
var vol_voice: float = 1.0
var vol_sfx: float = 0.9
var vsync_enabled: bool = true
var fullscreen_enabled: bool = false
var graphics_quality: String = "MEDIUM"
var reticle_style: int = 1
var sprint_camera_fx: bool = true

var _menu_audio_isolated: bool = false
var _menu_audio_duck: float = 0.0
var _menu_audio_tween: Tween = null
var _slowmo_token: int = 0
var _gm: Node = null


func setup(gm: Node) -> void:
	_gm = gm


func _exit_tree() -> void:
	if _menu_audio_tween != null and _menu_audio_tween.is_valid():
		_menu_audio_tween.kill()
		_menu_audio_tween = null


func ensure_audio_buses() -> void:
	for bus_name in ["SFX", "Radio", "Music", "Voice", "UI", "MenuAudio", "Ambience", "Ambient"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")

	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx != -1:
		var has_limiter := false
		for i in range(AudioServer.get_bus_effect_count(master_idx)):
			if AudioServer.get_bus_effect(master_idx, i) is AudioEffectLimiter:
				has_limiter = true
				break
		if not has_limiter:
			var limiter := AudioEffectLimiter.new()
			limiter.ceiling_db = -0.5
			AudioServer.add_bus_effect(master_idx, limiter)


func reset_time_scale() -> void:
	_slowmo_token += 1
	Engine.time_scale = 1.0


func trigger_kill_slowmo(duration_sec: float = 1.05, scale: float = 0.34, hp: float = 100.0) -> void:
	var in_cutscene := bool(_gm.get("in_cutscene")) if _gm != null else false
	var ui_modal := bool(_gm.get("ui_modal_open")) if _gm != null else false
	if in_cutscene or ui_modal or hp <= 0.0:
		return
	_slowmo_token += 1
	var tok := _slowmo_token
	Engine.time_scale = clampf(scale, 0.2, 0.8)
	if _gm != null:
		var vm := _gm.get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_sfx"):
			vm.call("play_sfx", "wasted_boom", -8.0, 1.28)
	var tree := _gm.get_tree() if _gm != null else get_tree()
	if tree == null:
		return
	var timer := tree.create_timer(duration_sec, true, false, true)
	timer.timeout.connect(func() -> void:
		if _slowmo_token == tok:
			Engine.time_scale = 1.0
	)


func set_show_fps(enabled: bool) -> void:
	if show_fps != enabled:
		show_fps = enabled
		EventBus.show_fps_changed.emit(show_fps)


func _apply_bus_linear_volume(bus_name: String, linear_val: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped := clampf(linear_val, 0.0, 1.5)
	if clamped <= 0.001:
		AudioServer.set_bus_mute(idx, true)
		AudioServer.set_bus_volume_db(idx, -80.0)
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(clamped))


func apply_audio_settings() -> void:
	ensure_audio_buses()
	_apply_bus_linear_volume("Master", vol_master)
	_apply_bus_linear_volume("MenuAudio", 1.0)
	_apply_bus_linear_volume("UI", 1.0)
	_apply_gameplay_buses_with_duck(_menu_audio_duck)


func _apply_gameplay_buses_with_duck(duck_weight: float) -> void:
	var scale := clampf(1.0 - duck_weight, 0.0, 1.0)
	var gain := scale * scale * scale
	_apply_bus_linear_volume("Radio", vol_radio * gain)
	_apply_bus_linear_volume("Music", vol_radio * gain)
	_apply_bus_linear_volume("Voice", vol_voice * gain)
	_apply_bus_linear_volume("SFX", vol_sfx * gain)
	_apply_bus_linear_volume("Ambience", vol_sfx * gain)
	_apply_bus_linear_volume("Ambient", vol_sfx * gain)


func set_map_menu_audio_isolation(active: bool, duration: float = 0.65) -> void:
	_menu_audio_isolated = active
	if _menu_audio_tween != null and _menu_audio_tween.is_valid():
		_menu_audio_tween.kill()
	var target_duck := 1.0 if active else 0.0
	if not is_inside_tree() or duration <= 0.01:
		_menu_audio_duck = target_duck
		_apply_gameplay_buses_with_duck(_menu_audio_duck)
		return
	_menu_audio_tween = create_tween()
	_menu_audio_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_menu_audio_tween.tween_method(func(w: float) -> void:
		_menu_audio_duck = w
		_apply_gameplay_buses_with_duck(w)
	, _menu_audio_duck, target_duck, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
