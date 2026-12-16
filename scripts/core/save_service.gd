class_name SaveService
extends Node
## Сервис сохранений (user://savegame.json) и пользовательских настроек (user://settings.cfg).

const PlayerStatsService := preload("res://scripts/core/player_stats_service.gd")
const WantedService := preload("res://scripts/core/wanted_service.gd")
const AudioAndTimeService := preload("res://scripts/core/audio_and_time_service.gd")

const SETTINGS_PATH := "user://settings.cfg"
const SAVEGAME_PATH := "user://savegame.json"

var has_pending_save_load: bool = false
var _loaded_save_data: Dictionary = {}
var last_checkpoint_data: Dictionary = {}
var loaded_mission_id: int = 0
var loaded_from_save: bool = false

var _gm: Node = null
var _stats: PlayerStatsService = null
var _wanted: WantedService = null
var _audio: AudioAndTimeService = null


func setup(gm: Node, stats: PlayerStatsService, wanted: WantedService, audio: AudioAndTimeService) -> void:
	_gm = gm
	_stats = stats
	_wanted = wanted
	_audio = audio


func reset_for_new_game() -> void:
	loaded_mission_id = 0
	loaded_from_save = false


func has_savegame() -> bool:
	return FileAccess.file_exists(SAVEGAME_PATH)


func save_checkpoint(reason: String = "auto", override_chapter: int = -1) -> bool:
	if _gm == null or _stats == null:
		return false
	var mm := _gm.get_node_or_null("/root/MissionManager")
	var chapter_id := 1
	if override_chapter >= 1:
		chapter_id = override_chapter
	elif mm != null and mm.get("current_mission_id") != null:
		chapter_id = maxi(1, int(mm.get("current_mission_id")))

	var cur_car := _gm.get("current_car") as Node3D
	var pnode := _gm.get("player_node") as Node3D
	var home_car := _gm.get("player_home_car") as Node3D

	var ppos := Vector3(-120.0, 0.5, -476.0)
	if is_instance_valid(cur_car):
		ppos = cur_car.global_position + Vector3(2.8, 0.45, 0.0)
	elif is_instance_valid(pnode):
		ppos = pnode.global_position
	var cpos := ppos + Vector3(5.5, 0.45, 0.0)
	if is_instance_valid(home_car):
		cpos = home_car.global_position

	var data := {
		"version": 2,
		"reason": reason,
		"chapter": chapter_id,
		"free_roam_mode": bool(_gm.get("free_roam_mode")),
		"money": _stats.money,
		"hp": maxf(_stats.hp, 100.0),
		"current_weapon_id": _stats.current_weapon_id,
		"owned_weapons": _stats.owned_weapons.duplicate(true),
		"unlocked_shop_weapons": _stats.unlocked_shop_weapons.duplicate(),
		"car_tuning": _stats.car_tuning.duplicate(true),
		"player_pos": [ppos.x, ppos.y, ppos.z],
		"car_pos": [cpos.x, cpos.y, cpos.z],
		"time_of_day_hours": float(WeatherManager.time_of_day_hours) if WeatherManager != null else 18.6,
	}
	last_checkpoint_data = data.duplicate(true)

	var f := FileAccess.open(SAVEGAME_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.flush()
	f.close()
	return true


func load_savegame_file() -> Dictionary:
	if not FileAccess.file_exists(SAVEGAME_PATH):
		return {}
	var f := FileAccess.open(SAVEGAME_PATH, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func prepare_continue_game() -> bool:
	var data := load_savegame_file()
	if data.is_empty():
		return false
	if _gm != null and _gm.has_method("reset_new_game"):
		_gm.call("reset_new_game", bool(data.get("free_roam_mode", false)))
	_loaded_save_data = data
	last_checkpoint_data = data.duplicate(true)
	has_pending_save_load = true
	return true


func apply_saved_state(data: Dictionary = {}) -> void:
	var src := data if not data.is_empty() else _loaded_save_data
	if src.is_empty():
		has_pending_save_load = false
		return
	has_pending_save_load = false
	loaded_from_save = true
	loaded_mission_id = clampi(int(src.get("chapter", src.get("mission_id", 1))), 1, 40)
	if _gm != null:
		_gm.set("free_roam_mode", bool(src.get("free_roam_mode", false)))
	if _stats != null:
		_stats.money = maxi(0, int(src.get("money", 500)))
		_stats.hp = clampf(float(src.get("hp", 100.0)), 25.0, _stats.max_hp)
		_stats.stamina = _stats.max_stamina
		var ow: Variant = src.get("owned_weapons", {})
		if ow is Dictionary:
			for wid in _stats.owned_weapons.keys():
				if (ow as Dictionary).has(wid):
					var entry: Dictionary = (ow as Dictionary)[wid]
					_stats.owned_weapons[wid] = {
						"owned": bool(entry.get("owned", wid == "fists")),
						"clip": int(entry.get("clip", 0)),
						"reserve": int(entry.get("reserve", 0)),
					}
		var usw: Variant = src.get("unlocked_shop_weapons", [])
		if usw is Array:
			_stats.unlocked_shop_weapons.clear()
			for w in usw:
				_stats.unlocked_shop_weapons.append(str(w))
		_stats.current_weapon_id = str(src.get("current_weapon_id", "fists"))
		if not _stats.owned_weapons.get(_stats.current_weapon_id, {}).get("owned", false):
			_stats.current_weapon_id = "fists"
		var ct: Variant = src.get("car_tuning", {})
		if ct is Dictionary:
			for k in _stats.car_tuning.keys():
				if (ct as Dictionary).has(k):
					_stats.car_tuning[k] = (ct as Dictionary)[k]

	var home_car := _gm.get("player_home_car") as Node3D if _gm != null else null
	var pnode := _gm.get("player_node") as Node3D if _gm != null else null
	if is_instance_valid(home_car) and home_car.has_method("apply_tuning") and _stats != null:
		home_car.call("apply_tuning", _stats.car_tuning)
	var p_arr: Variant = src.get("player_pos", [])
	if p_arr is Array and (p_arr as Array).size() == 3 and is_instance_valid(pnode):
		var pos := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		if pnode.has_method("revive_at"):
			pnode.call("revive_at", pos)
		else:
			pnode.global_position = pos
	var c_arr: Variant = src.get("car_pos", [])
	if c_arr is Array and (c_arr as Array).size() == 3 and is_instance_valid(home_car):
		var cpos := Vector3(float(c_arr[0]), float(c_arr[1]), float(c_arr[2]))
		if home_car.has_method("teleport_to"):
			home_car.call("teleport_to", cpos, 0.0)
	if src.has("time_of_day_hours") and _gm != null:
		var wm := _gm.get_node_or_null("/root/WeatherManager")
		if wm != null and wm.has_method("set_time_of_day"):
			wm.call("set_time_of_day", float(src["time_of_day_hours"]))
	if _wanted != null:
		_wanted.clear_wanted()
	if _gm != null and _gm.has_method("emit_all_hud"):
		_gm.call("emit_all_hud")
	EventBus.game_notification.emit("Прогресс загружен (контрольная точка)")


func save_settings() -> void:
	if _audio == null:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "vol_master", _audio.vol_master)
	cfg.set_value("audio", "vol_radio", _audio.vol_radio)
	cfg.set_value("audio", "vol_voice", _audio.vol_voice)
	cfg.set_value("audio", "vol_sfx", _audio.vol_sfx)
	cfg.set_value("display", "show_fps", _audio.show_fps)
	cfg.set_value("display", "ui_blur_enabled", _audio.ui_blur_enabled)
	cfg.set_value("display", "vsync_enabled", _audio.vsync_enabled)
	cfg.set_value("display", "fullscreen_enabled", _audio.fullscreen_enabled)
	cfg.set_value("display", "graphics_quality", _audio.graphics_quality)
	cfg.set_value("gameplay", "mouse_sensitivity", _audio.mouse_sensitivity)
	cfg.set_value("gameplay", "default_weather", _audio.default_weather)
	cfg.set_value("gameplay", "reticle_style", _audio.reticle_style)
	cfg.set_value("gameplay", "sprint_camera_fx", _audio.sprint_camera_fx)
	cfg.save(SETTINGS_PATH)
	_audio.apply_audio_settings()
	EventBus.show_fps_changed.emit(_audio.show_fps)


func load_settings() -> void:
	if _audio == null:
		return
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_PATH)
	if err == OK:
		_audio.vol_master = clampf(float(cfg.get_value("audio", "vol_master", _audio.vol_master)), 0.0, 1.5)
		_audio.vol_radio = clampf(float(cfg.get_value("audio", "vol_radio", _audio.vol_radio)), 0.0, 1.5)
		_audio.vol_voice = clampf(float(cfg.get_value("audio", "vol_voice", _audio.vol_voice)), 0.0, 1.5)
		_audio.vol_sfx = clampf(float(cfg.get_value("audio", "vol_sfx", _audio.vol_sfx)), 0.0, 1.5)
		_audio.show_fps = bool(cfg.get_value("display", "show_fps", _audio.show_fps))
		_audio.ui_blur_enabled = bool(cfg.get_value("display", "ui_blur_enabled", _audio.ui_blur_enabled))
		_audio.vsync_enabled = bool(cfg.get_value("display", "vsync_enabled", _audio.vsync_enabled))
		_audio.fullscreen_enabled = bool(cfg.get_value("display", "fullscreen_enabled", _audio.fullscreen_enabled))
		_audio.graphics_quality = str(cfg.get_value("display", "graphics_quality", _audio.graphics_quality))
		_audio.mouse_sensitivity = clampf(float(cfg.get_value("gameplay", "mouse_sensitivity", _audio.mouse_sensitivity)), 0.0005, 0.015)
		_audio.default_weather = str(cfg.get_value("gameplay", "default_weather", _audio.default_weather))
		_audio.reticle_style = clampi(int(cfg.get_value("gameplay", "reticle_style", _audio.reticle_style)), 0, 3)
		_audio.sprint_camera_fx = bool(cfg.get_value("gameplay", "sprint_camera_fx", _audio.sprint_camera_fx))

	_audio.apply_audio_settings()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if _audio.vsync_enabled else DisplayServer.VSYNC_DISABLED
		)
		if err == OK and _audio.fullscreen_enabled:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	if _gm != null:
		var wm := _gm.get_node_or_null("/root/WeatherManager")
		if wm != null and wm.has_method("set_quality") and _audio.graphics_quality in ["ULTRA", "HIGH", "MEDIUM", "LOW"]:
			wm.call_deferred("set_quality", _audio.graphics_quality)
	EventBus.show_fps_changed.emit(_audio.show_fps)
