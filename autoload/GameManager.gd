extends Node
## Центральный Autoload-синглтон состояния игры и шины сигналов.

signal money_changed(new_money: int, delta: int)
signal hp_changed(hp: float, max_hp: float)
signal stamina_changed(stamina: float, max_stamina: float)
signal wanted_level_changed(new_level: int)
signal wanted_blinking_changed(is_blinking: bool)
signal wanted_phase_changed(phase: int, time_left: float, total_time: float)
signal wanted_traits_changed(traits: Dictionary)
signal police_detection_changed(active: bool, progress: float, source_pos: Vector3)
signal lockdown_zone_changed(active: bool, center: Vector3, radius: float)
signal player_entered_car(car: Node3D)
signal player_exited_car(car: Node3D)
signal crime_committed(severity: int, pos: Vector3, description: String)
signal weapon_changed(slot: int, weapon_id: String, clip: int, reserve: int)
signal ammo_changed(weapon_id: String, clip: int, reserve: int)
signal interaction_prompt_changed(text: String, visible: bool)
signal mission_objective_changed(title: String, description: String, target_pos: Vector3, has_target: bool)
signal mission_banner_requested(title: String, subtitle: String, is_complete: bool)
signal robbery_progress_changed(active: bool, progress: float, label: String)
signal arrest_progress_changed(active: bool, progress: float, reason: String)
signal player_arrested(fine: int)
signal shop_ui_requested(shop_type: String, context: Dictionary)
signal cutscene_started(cutscene_id: String)
signal cutscene_ended(cutscene_id: String)
signal wanted_lock_changed(locked: bool)
signal active_hero_changed(hero_id: String)
signal drive_by_state_changed(active: bool, hero_id: String)
signal chapter_title_requested(roman: String, subtitle: String, duration: float)
signal player_died()
signal player_damaged(amount: float, source_pos: Vector3, has_source: bool)
signal omon_deployed()
signal hitmarker_triggered(is_kill: bool)
signal speed_changed(kmh: float)
signal game_notification(text: String)
signal custom_waypoint_changed(active: bool, pos: Vector3)
signal search_zone_changed(active: bool, center: Vector3, radius: float)
signal show_fps_changed(enabled: bool)

const SETTINGS_PATH := "user://settings.cfg"
const SAVEGAME_PATH := "user://savegame.json"

var has_pending_save_load: bool = false
var _loaded_save_data: Dictionary = {}
var last_checkpoint_data: Dictionary = {}

enum WeaponSlot { MELEE = 1, PISTOL = 2, SHOTGUN = 3, RIFLE = 4 }

const WEAPON_DATA := {
	"fists": {
		"name": "Кулаки",
		"slot": 1,
		"damage": 32.0,
		"fire_rate": 0.45,
		"range": 2.4,
		"clip_size": 0,
		"pellets": 1,
		"spread": 0.0,
		"recoil": 0.01,
		"auto": false,
		"price": 0,
		"ammo_price": 0,
		"ammo_pack": 0,
	},
	"pm": {
		"name": "Пистолет ПМ",
		"slot": 2,
		"class": "pistol",
		"scene": "res://scenes/weapons/weapon_pm.tscn",
		"damage": 38.0,
		"fire_rate": 0.26,
		"reload_time": 1.35,
		"reload_empty_time": 1.50,
		"range": 75.0,
		"clip_size": 8,
		"pellets": 1,
		"spread": 0.012,
		"recoil": 0.035,
		"auto": false,
		"price": 1000,
		"ammo_price": 250,
		"ammo_pack": 24,
	},
	"shotgun": {
		"name": "Обрез БМ-16",
		"slot": 3,
		"class": "shotgun",
		"scene": "res://scenes/weapons/weapon_shotgun.tscn",
		"damage": 24.0,
		"fire_rate": 0.85,
		"reload_time": 1.55,
		"reload_empty_time": 1.90,
		"range": 38.0,
		"clip_size": 2,
		"pellets": 7,
		"spread": 0.085,
		"recoil": 0.11,
		"auto": false,
		"price": 3200,
		"ammo_price": 400,
		"ammo_pack": 12,
	},
	"aksu": {
		"name": "АКС-74У",
		"slot": 4,
		"class": "rifle",
		"scene": "res://scenes/weapons/weapon_aksu.tscn",
		"damage": 28.0,
		"fire_rate": 0.105,
		"reload_time": 1.65,
		"reload_empty_time": 1.85,
		"range": 95.0,
		"clip_size": 30,
		"pellets": 1,
		"spread": 0.025,
		"recoil": 0.028,
		"auto": true,
		"price": 6500,
		"ammo_price": 600,
		"ammo_pack": 60,
	},
}

const CAR_COLORS := [
	{"name": "Белый (завод)", "color": Color(0.88, 0.88, 0.86)},
	{"name": "Вишнёвый металлик", "color": Color(0.55, 0.08, 0.12)},
	{"name": "Чёрный бумер", "color": Color(0.09, 0.09, 0.11)},
	{"name": "Баклажан", "color": Color(0.28, 0.10, 0.30)},
	{"name": "Синий космос", "color": Color(0.10, 0.25, 0.58)},
	{"name": "Такси жёлтый", "color": Color(0.92, 0.72, 0.10)},
	{"name": "Хаки Алтай", "color": Color(0.22, 0.34, 0.20)},
]

var money: int = 500
var loaded_mission_id: int = 0
var loaded_from_save: bool = false
var pending_entry_cam_data: Dictionary = {}
var pending_menu_cam_data: Dictionary = {}
var hp: float = 100.0
var max_hp: float = 100.0
var _time_since_damage: float = 99.0
const HP_REGEN_DELAY: float = 3.0
const HP_REGEN_RATE: float = 10.0
var stamina: float = 100.0
var max_stamina: float = 100.0
var speed_buff_timer: float = 0.0

const MAX_WANTED_LEVEL: int = 4
const WANTED_HEAT_THRESHOLDS: Array[float] = [0.0, 45.0, 140.0, 255.0, 385.0]
enum WantedPhase { NONE = 0, ACTIVE_PURSUIT = 1, ACTIVE_SEARCH = 2, LOCKDOWN_PATROL = 3 }
const ACTIVE_SEARCH_DURATION: float = 30.0
const LOCKDOWN_DURATIONS: Array[float] = [0.0, 90.0, 135.0, 195.0, 240.0]
const LOCKDOWN_RADII: Array[float] = [0.0, 145.0, 200.0, 265.0, 330.0]

var wanted_level: int = 0
var wanted_heat: float = 0.0
var wanted_phase: int = WantedPhase.NONE
var wanted_phase_timer: float = 0.0
var wanted_phase_total: float = ACTIVE_SEARCH_DURATION
var _last_heat_crime_ms: int = 0
var mission_police_grace_timer: float = 0.0
var wanted_locked_by_mission: bool = false
var _script_wanted_bypass: bool = false
var god_mode: bool = false
var active_hero_id: String = "oleg" # "oleg" | "alya"
var partner_node: Node3D = null
var hero_switch_locked: bool = false
var is_drive_by_active: bool = false
var wanted_decay_timer: float = 0.0
var wanted_decay_duration: float = 30.0
var wanted_blinking: bool = false
var last_known_crime_pos: Vector3 = Vector3.ZERO
var search_zone_active: bool = false
var search_zone_center: Vector3 = Vector3.ZERO
var search_zone_radius: float = 95.0
var lockdown_zone_active: bool = false
var lockdown_zone_center: Vector3 = Vector3.ZERO
var lockdown_zone_radius: float = 160.0
var police_seeing_player: bool = false
var police_armed_escalation: bool = false

# Приметы подозреваемого (GTA 6: машина, оружие, убийство — обновляются на HUD)
var wanted_traits: Dictionary = {
	"vehicle_known": false,
	"vehicle_id": "",
	"vehicle_name": "",
	"vehicle_color": Color(0.86, 0.86, 0.84),
	"vehicle_instance_id": 0,
	"vehicle_matched": false,
	"weapon_known": false,
	"weapon_class": "",
	"weapon_visible_now": false,
	"lethal_crime": false,
}

# Шкала опознания в поле зрения полиции (GTA 6 Detection Arc)
var detection_active: bool = false
var detection_progress: float = 0.0
var detection_source_pos: Vector3 = Vector3.ZERO
var _last_det_emit_prog: float = -1.0
var _last_det_emit_active: bool = false
var _phase_emit_accum: float = 0.0

# Новые пользовательские настройки (меню GTA 6)
var reticle_style: int = 1 # 0=Точка, 1=Крест, 2=Динамический, 3=Выкл
var sprint_camera_fx: bool = true

var arrest_progress: float = 0.0
var _last_arrest_active: bool = false
var _last_arrest_progress: float = -1.0
var _last_arrest_reason: String = ""

var current_weapon_id: String = "fists"
var owned_weapons: Dictionary = {
	"fists": {"owned": true, "clip": 0, "reserve": 0},
	"pm": {"owned": false, "clip": 8, "reserve": 24},
	"shotgun": {"owned": false, "clip": 2, "reserve": 12},
	"aksu": {"owned": false, "clip": 30, "reserve": 60},
}
var unlocked_shop_weapons: Array[String] = ["pm"]

var player_node: Node3D = null
var current_car: Node3D = null
var player_home_car: Node3D = null
var world_node: Node3D = null
var safehouse_node: Node3D = null

var in_cutscene: bool = false
var ui_modal_open: bool = false
var game_started: bool = false
var free_roam_mode: bool = false
var mission_combat_blocks_robbery: bool = false

var current_objective_title: String = ""
var current_objective_desc: String = ""
var current_target_pos: Vector3 = Vector3.ZERO
var mission_objective_pos: Vector3:
	get:
		return current_target_pos
var has_mission_target: bool = false
var custom_waypoint_pos: Vector3 = Vector3.ZERO
var has_custom_waypoint: bool = false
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

var _active_prompts: Dictionary = {} # source_id -> {"text": String, "priority": int}
var _last_prompt_text: String = ""
var _last_prompt_visible: bool = false

## Глобальный тюнинг машин игрока (применяется к текущей/домашней машине)
var car_tuning: Dictionary = {
	"color_index": 0,
	"engine_level": 0,      # 0..3
	"armor_level": 0,       # 0..3
	"tire_mode": "city",    # "city" или "offroad"
	"spoiler": false,
	"tint": false,
	"alloys": false,
}


var _menu_audio_isolated: bool = false
var _menu_audio_duck: float = 0.0
var _menu_audio_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_audio_buses()
	load_settings()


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


func _process(delta: float) -> void:
	if speed_buff_timer > 0.0:
		speed_buff_timer = maxf(0.0, speed_buff_timer - delta)
	if mission_police_grace_timer > 0.0 and not in_cutscene and not ui_modal_open:
		mission_police_grace_timer = maxf(0.0, mission_police_grace_timer - delta)

	# Пассивная регенерация HP через 3 секунды без получения урона
	if game_started and not in_cutscene and not ui_modal_open and hp > 0.0:
		_time_since_damage += delta
		if _time_since_damage >= HP_REGEN_DELAY and hp < max_hp:
			hp = minf(max_hp, hp + HP_REGEN_RATE * delta)
			hp_changed.emit(hp, max_hp)

	if wanted_level == 0 and wanted_heat > 0.0 and not in_cutscene and not ui_modal_open:
		wanted_heat = maxf(0.0, wanted_heat - 4.5 * delta)

	if wanted_level > 0 and not in_cutscene and not ui_modal_open:
		_refresh_live_trait_matching()
		_phase_emit_accum += delta
		if police_seeing_player:
			if wanted_phase != WantedPhase.ACTIVE_PURSUIT:
				_set_wanted_phase(WantedPhase.ACTIVE_PURSUIT, 0.0, ACTIVE_SEARCH_DURATION)
				capture_suspect_traits()
			wanted_decay_timer = ACTIVE_SEARCH_DURATION
			if wanted_blinking:
				wanted_blinking = false
				wanted_blinking_changed.emit(false)
		else:
			if wanted_phase == WantedPhase.ACTIVE_PURSUIT or wanted_phase == WantedPhase.NONE:
				# Полиция только что потеряла игрока — 30 секунд активного поиска!
				_set_wanted_phase(WantedPhase.ACTIVE_SEARCH, ACTIVE_SEARCH_DURATION, ACTIVE_SEARCH_DURATION)
				wanted_decay_timer = ACTIVE_SEARCH_DURATION
				if not wanted_blinking:
					wanted_blinking = true
					wanted_blinking_changed.emit(true)
			elif wanted_phase == WantedPhase.ACTIVE_SEARCH:
				wanted_phase_timer = maxf(0.0, wanted_phase_timer - delta)
				wanted_decay_timer = wanted_phase_timer
				if not wanted_blinking:
					wanted_blinking = true
					wanted_blinking_changed.emit(true)
				if _phase_emit_accum >= 0.2:
					_phase_emit_accum = 0.0
					wanted_phase_changed.emit(wanted_phase, wanted_phase_timer, wanted_phase_total)
				if wanted_phase_timer <= 0.0:
					# 30 сек истекли -> переходим в многоминутное ОЦЕПЛЕНИЕ РАЙОНА (красная зона + патрули!)
					var dur := _compute_lockdown_duration()
					var rad := _compute_lockdown_radius()
					var ctr := last_known_crime_pos if last_known_crime_pos != Vector3.ZERO else (search_zone_center if search_zone_active else Vector3.ZERO)
					_set_lockdown_zone(true, ctr, rad)
					_set_wanted_phase(WantedPhase.LOCKDOWN_PATROL, dur, dur)
					wanted_decay_timer = dur
					wanted_blinking = false
					wanted_blinking_changed.emit(false)
					_play_wanted_sfx("wanted_lockdown_shift", -2.5)
					notify("Полиция оцепила район — патрули ищут вас по приметам!")
			elif wanted_phase == WantedPhase.LOCKDOWN_PATROL:
				var rate := 1.0
				var ref_node: Node3D = current_car if is_instance_valid(current_car) else player_node
				if is_instance_valid(ref_node) and lockdown_zone_active:
					var hdist := Vector2(ref_node.global_position.x - lockdown_zone_center.x, ref_node.global_position.z - lockdown_zone_center.z).length()
					if hdist > lockdown_zone_radius:
						rate = 1.65
						if not bool(wanted_traits.get("vehicle_matched", false)) and not bool(wanted_traits.get("weapon_visible_now", false)):
							rate = 2.3
				wanted_phase_timer = maxf(0.0, wanted_phase_timer - delta * rate)
				wanted_decay_timer = wanted_phase_timer
				if _phase_emit_accum >= 0.25:
					_phase_emit_accum = 0.0
					wanted_phase_changed.emit(wanted_phase, wanted_phase_timer, wanted_phase_total)
				if wanted_phase_timer <= 0.0:
					clear_wanted()
					notify("Ориентировка снята — полиция прекратила поиски")
	elif detection_active or detection_progress > 0.001:
		update_police_detection(false, 0.0, Vector3.ZERO, delta)


func reset_new_game(start_free_roam: bool = false) -> void:
	reset_time_scale()
	loaded_mission_id = 0
	loaded_from_save = false
	money = 500 if not start_free_roam else 5000
	hp = 100.0
	max_hp = 100.0
	stamina = 100.0
	speed_buff_timer = 0.0
	wanted_level = 0
	wanted_heat = 0.0
	wanted_phase = WantedPhase.NONE
	wanted_phase_timer = 0.0
	wanted_phase_total = ACTIVE_SEARCH_DURATION
	_last_heat_crime_ms = 0
	wanted_decay_timer = 0.0
	wanted_blinking = false
	last_known_crime_pos = Vector3.ZERO
	search_zone_active = false
	search_zone_center = Vector3.ZERO
	search_zone_radius = 95.0
	search_zone_changed.emit(false, Vector3.ZERO, 95.0)
	_set_lockdown_zone(false, Vector3.ZERO, 160.0)
	_reset_wanted_traits()
	_reset_detection_state()
	police_seeing_player = false
	police_armed_escalation = false
	wanted_locked_by_mission = false
	_script_wanted_bypass = false
	god_mode = false
	active_hero_id = "oleg"
	partner_node = null
	hero_switch_locked = false
	is_drive_by_active = false
	arrest_progress = 0.0
	_last_arrest_active = false
	_last_arrest_progress = -1.0
	_last_arrest_reason = ""
	arrest_progress_changed.emit(false, 0.0, "")
	in_cutscene = false
	ui_modal_open = false
	free_roam_mode = start_free_roam
	mission_combat_blocks_robbery = false
	game_started = true
	current_car = null
	player_home_car = null
	current_objective_title = ""
	current_objective_desc = ""
	current_target_pos = Vector3.ZERO
	has_mission_target = false
	custom_waypoint_pos = Vector3.ZERO
	has_custom_waypoint = false
	custom_waypoint_changed.emit(false, Vector3.ZERO)
	_active_prompts.clear()
	_last_prompt_text = ""
	_last_prompt_visible = false
	interaction_prompt_changed.emit("", false)
	current_weapon_id = "fists"
	owned_weapons = {
		"fists": {"owned": true, "clip": 0, "reserve": 0},
		"pm": {"owned": start_free_roam, "clip": 8, "reserve": 40},
		"shotgun": {"owned": start_free_roam, "clip": 2, "reserve": 18},
		"aksu": {"owned": start_free_roam, "clip": 30, "reserve": 90},
	}
	if start_free_roam:
		unlocked_shop_weapons.assign(["pm", "shotgun", "aksu"])
	else:
		unlocked_shop_weapons.assign(["pm"])
	car_tuning = {
		"color_index": 0,
		"engine_level": 0,
		"armor_level": 0,
		"tire_mode": "city",
		"spoiler": false,
		"tint": false,
		"alloys": false,
	}
	emit_all_hud()


var _slowmo_token: int = 0

func reset_time_scale() -> void:
	_slowmo_token += 1
	Engine.time_scale = 1.0


func trigger_kill_slowmo(duration_sec: float = 1.05, scale: float = 0.34) -> void:
	if in_cutscene or ui_modal_open or hp <= 0.0:
		return
	_slowmo_token += 1
	var tok := _slowmo_token
	Engine.time_scale = clampf(scale, 0.2, 0.8)
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "wasted_boom", -8.0, 1.28)
	var timer := get_tree().create_timer(duration_sec, true, false, true)
	timer.timeout.connect(func() -> void:
		if _slowmo_token == tok:
			Engine.time_scale = 1.0
	)


func set_mission_police_grace(seconds: float) -> void:
	mission_police_grace_timer = maxf(0.0, seconds)


func set_mission_wanted_lock(locked: bool, clear_existing: bool = true) -> void:
	wanted_locked_by_mission = locked
	if locked and clear_existing and wanted_level > 0:
		clear_wanted()
	elif locked and clear_existing:
		wanted_heat = 0.0
	wanted_lock_changed.emit(wanted_locked_by_mission)


func set_mission_wanted(stars: int, reason: String = "", crime_pos: Vector3 = Vector3.ZERO) -> void:
	## Скриптовая выдача/снятие розыска внутри миссии — единственная точка, обходящая Mission Wanted Lock.
	var clamped := clampi(stars, 0, MAX_WANTED_LEVEL)
	if clamped <= 0:
		clear_wanted()
		return
	_script_wanted_bypass = true
	if wanted_level > clamped:
		clear_wanted()
	raise_wanted(clamped, crime_pos, reason)
	_script_wanted_bypass = false


func give_all_weapons_and_armor() -> void:
	max_hp = 150.0
	hp = max_hp
	stamina = max_stamina
	hp_changed.emit(hp, max_hp)
	stamina_changed.emit(stamina, max_stamina)
	var loadout := {
		"pm": {"clip": 8, "reserve": 120},
		"shotgun": {"clip": 2, "reserve": 64},
		"aksu": {"clip": 30, "reserve": 300},
	}
	for wid in loadout.keys():
		owned_weapons[wid] = {
			"owned": true,
			"clip": loadout[wid]["clip"],
			"reserve": loadout[wid]["reserve"],
		}
		if wid not in unlocked_shop_weapons:
			unlocked_shop_weapons.append(wid)
	select_weapon_by_slot(4)
	emit_all_hud()


func get_hero_profile(hero_id: String = "") -> Dictionary:
	var hid := hero_id if hero_id != "" else active_hero_id
	if hid == "alya":
		return {
			"id": "alya",
			"name": "Алина «Аля» Громова",
			"short_name": "Аля",
			"perk_name": "Форсаж и взлом",
			"model_path": "res://assets/blender/characters/char_alya.glb",
			"recoil_mult": 1.0,
			"drive_by_spread_mult": 0.55,
			"hack_speed_mult": 1.45,
			"drift_control_bonus": 1.28,
			"melee_damage_mult": 0.90,
		}
	return {
		"id": "oleg",
		"name": "Олег Соколов",
		"short_name": "Олег",
		"perk_name": "Стальной хват",
		"model_path": "res://assets/blender/characters/char_oleg.glb",
		"recoil_mult": 0.72,
		"drive_by_spread_mult": 0.90,
		"hack_speed_mult": 1.0,
		"drift_control_bonus": 1.0,
		"melee_damage_mult": 1.35,
	}


func emit_all_hud() -> void:
	money_changed.emit(money, 0)
	hp_changed.emit(hp, max_hp)
	stamina_changed.emit(stamina, max_stamina)
	wanted_level_changed.emit(wanted_level)
	wanted_blinking_changed.emit(wanted_blinking)
	wanted_phase_changed.emit(wanted_phase, wanted_phase_timer, wanted_phase_total)
	wanted_traits_changed.emit(wanted_traits.duplicate())
	lockdown_zone_changed.emit(lockdown_zone_active, lockdown_zone_center, lockdown_zone_radius)
	var w: Dictionary = owned_weapons.get(current_weapon_id, {"clip": 0, "reserve": 0})
	var slot: int = WEAPON_DATA[current_weapon_id]["slot"]
	weapon_changed.emit(slot, current_weapon_id, w["clip"], w["reserve"])


func add_money(amount: int) -> void:
	money = maxi(0, money + amount)
	money_changed.emit(money, amount)


func spend_money(amount: int) -> bool:
	if money < amount:
		return false
	money -= amount
	money_changed.emit(money, -amount)
	return true


func set_hp(new_hp: float) -> void:
	var prev := hp
	hp = clampf(new_hp, 0.0, max_hp)
	if hp < prev - 0.01:
		_time_since_damage = 0.0
	hp_changed.emit(hp, max_hp)
	if prev > 0.0 and hp <= 0.0:
		player_died.emit()


func heal_player(amount: float) -> void:
	set_hp(hp + amount)


func damage_player(amount: float, source_pos: Vector3 = Vector3.ZERO) -> void:
	if god_mode or in_cutscene or hp <= 0.0 or amount <= 0.0:
		return
	player_damaged.emit(amount, source_pos, source_pos != Vector3.ZERO)
	set_hp(hp - amount)


func set_stamina(val: float) -> void:
	stamina = clampf(val, 0.0, max_stamina)
	stamina_changed.emit(stamina, max_stamina)


func set_search_zone(active: bool, center: Vector3 = Vector3.ZERO, radius: float = 95.0) -> void:
	search_zone_active = active
	search_zone_center = center if active else Vector3.ZERO
	search_zone_radius = maxf(25.0, radius)
	search_zone_changed.emit(search_zone_active, search_zone_center, search_zone_radius)


func _heat_to_wanted_level(heat_val: float) -> int:
	var lvl := 0
	for i in range(1, WANTED_HEAT_THRESHOLDS.size()):
		if heat_val >= WANTED_HEAT_THRESHOLDS[i]:
			lvl = i
	return clampi(lvl, 0, MAX_WANTED_LEVEL)


func add_wanted_heat(points: float, max_level_cap: int = MAX_WANTED_LEVEL, crime_pos: Vector3 = Vector3.ZERO, reason: String = "") -> void:
	if in_cutscene or points <= 0.0:
		return
	if wanted_locked_by_mission and not _script_wanted_bypass:
		return
	var now_ms := Time.get_ticks_msec()
	var scale := 0.45 if (now_ms - _last_heat_crime_ms < 1400) else 1.0
	_last_heat_crime_ms = now_ms
	var cap_lvl := clampi(max_level_cap, 1, MAX_WANTED_LEVEL)
	var cap_heat: float = WANTED_HEAT_THRESHOLDS[cap_lvl]
	wanted_heat = minf(cap_heat, wanted_heat + points * scale)
	var target_lvl := _heat_to_wanted_level(wanted_heat)
	if target_lvl > wanted_level:
		raise_wanted(target_lvl, crime_pos, reason)
	elif wanted_level > 0:
		wanted_decay_timer = wanted_decay_duration + float(wanted_level) * 3.5
		if crime_pos != Vector3.ZERO:
			last_known_crime_pos = crime_pos
			set_search_zone(true, last_known_crime_pos, 85.0 + float(wanted_level) * 15.0)


func raise_wanted(min_level: int, crime_pos: Vector3 = Vector3.ZERO, reason: String = "") -> void:
	if wanted_locked_by_mission and not _script_wanted_bypass:
		return
	var prev := wanted_level
	wanted_level = clampi(maxi(wanted_level, min_level), 0, MAX_WANTED_LEVEL)
	wanted_heat = maxf(wanted_heat, WANTED_HEAT_THRESHOLDS[wanted_level])
	wanted_decay_timer = ACTIVE_SEARCH_DURATION
	wanted_blinking = false
	if crime_pos != Vector3.ZERO:
		last_known_crime_pos = crime_pos
	elif is_instance_valid(player_node):
		last_known_crime_pos = player_node.global_position
	if wanted_level > 0:
		set_search_zone(true, last_known_crime_pos, 90.0 + float(wanted_level) * 18.0)
		capture_suspect_traits()
		# Если преступление совершено рядом с полицией (<50м), полиция сразу замечает вас (ACTIVE_PURSUIT)!
		var near_cop := police_seeing_player
		if not near_cop and is_inside_tree():
			var ref_p := last_known_crime_pos
			for n in get_tree().get_nodes_in_group("police"):
				if is_instance_valid(n) and n is Node3D and n.get("is_dead") != true:
					if (n as Node3D).global_position.distance_to(ref_p) <= 50.0:
						near_cop = true
						break
			if not near_cop:
				for n in get_tree().get_nodes_in_group("vehicles"):
					if is_instance_valid(n) and n is Node3D and n.get("has_siren") == true and n.get("is_destroyed") != true:
						if (n as Node3D).global_position.distance_to(ref_p) <= 55.0:
							near_cop = true
							break
		if near_cop:
			police_seeing_player = true
		if wanted_phase == WantedPhase.NONE or wanted_phase == WantedPhase.LOCKDOWN_PATROL or near_cop:
			_set_wanted_phase(WantedPhase.ACTIVE_PURSUIT if near_cop else WantedPhase.ACTIVE_SEARCH, ACTIVE_SEARCH_DURATION, ACTIVE_SEARCH_DURATION)
		if lockdown_zone_active:
			_set_lockdown_zone(true, last_known_crime_pos, _compute_lockdown_radius())
	wanted_blinking_changed.emit(false)
	if wanted_level != prev:
		wanted_level_changed.emit(wanted_level)
		# Жёсткий кинематографичный саб-басс при выдаче / повышении звезды (GTA 6 style)!
		_play_wanted_sfx("wanted_star_bass", -1.5, lerpf(0.95, 1.08, float(wanted_level) / 4.0))
		if wanted_level == MAX_WANTED_LEVEL and prev < MAX_WANTED_LEVEL:
			omon_deployed.emit()
	if reason != "":
		crime_committed.emit(wanted_level, last_known_crime_pos, reason)


func clear_wanted() -> void:
	var had_state := wanted_level > 0 or wanted_heat > 0.0 or police_armed_escalation or arrest_progress > 0.0 or _last_arrest_active or search_zone_active or lockdown_zone_active or wanted_phase != WantedPhase.NONE
	wanted_level = 0
	wanted_heat = 0.0
	wanted_phase = WantedPhase.NONE
	wanted_phase_timer = 0.0
	wanted_phase_total = ACTIVE_SEARCH_DURATION
	_last_heat_crime_ms = 0
	wanted_decay_timer = 0.0
	wanted_blinking = false
	police_seeing_player = false
	police_armed_escalation = false
	wanted_locked_by_mission = false
	_script_wanted_bypass = false
	god_mode = false
	active_hero_id = "oleg"
	partner_node = null
	hero_switch_locked = false
	is_drive_by_active = false
	set_search_zone(false)
	_set_lockdown_zone(false, Vector3.ZERO, 160.0)
	_reset_wanted_traits()
	_reset_detection_state()
	set_arrest_progress(false, 0.0)
	if had_state:
		wanted_blinking_changed.emit(false)
		wanted_phase_changed.emit(WantedPhase.NONE, 0.0, ACTIVE_SEARCH_DURATION)
		wanted_level_changed.emit(0)


func _set_wanted_phase(new_phase: int, time_left: float, total_time: float) -> void:
	wanted_phase = new_phase
	wanted_phase_timer = maxf(0.0, time_left)
	wanted_phase_total = maxf(1.0, total_time)
	_phase_emit_accum = 0.0
	wanted_phase_changed.emit(wanted_phase, wanted_phase_timer, wanted_phase_total)


func _set_lockdown_zone(active: bool, center: Vector3, radius: float) -> void:
	lockdown_zone_active = active
	lockdown_zone_center = center if active else Vector3.ZERO
	lockdown_zone_radius = maxf(90.0, radius)
	lockdown_zone_changed.emit(lockdown_zone_active, lockdown_zone_center, lockdown_zone_radius)


func _compute_lockdown_duration() -> float:
	var idx := clampi(wanted_level, 0, LOCKDOWN_DURATIONS.size() - 1)
	var base: float = LOCKDOWN_DURATIONS[idx]
	if bool(wanted_traits.get("lethal_crime", false)):
		base += 45.0
	return maxf(60.0, base)


func _compute_lockdown_radius() -> float:
	var idx := clampi(wanted_level, 0, LOCKDOWN_RADII.size() - 1)
	var rad: float = LOCKDOWN_RADII[idx]
	if bool(wanted_traits.get("lethal_crime", false)):
		rad += 45.0
	return rad


func _reset_wanted_traits() -> void:
	wanted_traits = {
		"vehicle_known": false,
		"vehicle_id": "",
		"vehicle_name": "",
		"vehicle_color": Color(0.86, 0.86, 0.84),
		"vehicle_instance_id": 0,
		"vehicle_matched": false,
		"weapon_known": false,
		"weapon_class": "",
		"weapon_visible_now": false,
		"lethal_crime": false,
	}
	wanted_traits_changed.emit(wanted_traits.duplicate())


func capture_suspect_traits() -> void:
	var changed := false
	if is_instance_valid(current_car):
		var cid := current_car.get_instance_id()
		var car_col: Color = Color(0.86, 0.86, 0.84)
		var dpc: Variant = current_car.get("default_paint_color")
		if dpc is Color:
			car_col = dpc
		var cname := str(current_car.get("display_name"))
		var car_type := str(current_car.get("car_id"))
		if not bool(wanted_traits["vehicle_known"]) or int(wanted_traits["vehicle_instance_id"]) != cid:
			wanted_traits["vehicle_known"] = true
			wanted_traits["vehicle_id"] = car_type
			wanted_traits["vehicle_name"] = cname
			wanted_traits["vehicle_color"] = car_col
			wanted_traits["vehicle_instance_id"] = cid
			wanted_traits["vehicle_matched"] = true
			changed = true
	if current_weapon_id != "fists" and current_weapon_id != "" and not is_instance_valid(current_car):
		var wclass := str(WEAPON_DATA.get(current_weapon_id, {}).get("class", "pistol"))
		if not bool(wanted_traits["weapon_known"]) or str(wanted_traits["weapon_class"]) != wclass:
			wanted_traits["weapon_known"] = true
			wanted_traits["weapon_class"] = wclass
			wanted_traits["weapon_visible_now"] = true
			changed = true
	if changed:
		wanted_traits_changed.emit(wanted_traits.duplicate())


func mark_lethal_crime() -> void:
	if not bool(wanted_traits.get("lethal_crime", false)):
		wanted_traits["lethal_crime"] = true
		wanted_traits_changed.emit(wanted_traits.duplicate())
		if lockdown_zone_active:
			_set_lockdown_zone(true, lockdown_zone_center, _compute_lockdown_radius())


func clear_vehicle_trait() -> void:
	if bool(wanted_traits.get("vehicle_known", false)):
		wanted_traits["vehicle_known"] = false
		wanted_traits["vehicle_matched"] = false
		wanted_traits["vehicle_instance_id"] = 0
		wanted_traits_changed.emit(wanted_traits.duplicate())
		if wanted_level > 0:
			notify("Машина перекрашена — ориентировка на транспорт сброшена!")


func get_stealth_detection_profile() -> Dictionary:
	## Честная матрица заметности игрока для полиции в фазах ACTIVE_SEARCH и LOCKDOWN_PATROL:
	## - Машина в ориентировке: узнают издалека (66 м)
	## - Оружие в руках: палят сразу (60 м)
	## - Чистая/сменённая/перекрашенная машина: НЕ узнают издалека! Только в упор (13.5 м) на посту/у окна!
	## - Пешком без оружия: 26 м (можно реально прятаться по дворам и проскальзывать мимо патрулей)
	var v_known := bool(wanted_traits.get("vehicle_known", false))
	var v_matched := bool(wanted_traits.get("vehicle_matched", false))
	var w_vis := bool(wanted_traits.get("weapon_visible_now", false))
	var lethal := bool(wanted_traits.get("lethal_crime", false))
	var in_car := is_instance_valid(current_car)

	var max_dist := 26.0
	var cone_dot := 0.42
	var near_360 := 6.0
	var fill_rate := 0.44
	var tag := "ON_FOOT_UNARMED"

	if v_matched:
		max_dist = 66.0
		cone_dot = 0.22
		near_360 = 18.0
		fill_rate = 1.05
		tag = "WANTED_CAR"
	elif w_vis:
		max_dist = 60.0
		cone_dot = 0.25
		near_360 = 16.0
		fill_rate = 1.12
		tag = "ARMED"
	elif in_car and (not v_matched):
		# Внутри ЧИСТОЙ машины (пересел в другую, угнал новую, перекрасил свою, либо авто не засвечено!)
		max_dist = 13.5 if v_known else 16.5
		cone_dot = 0.46
		near_360 = 6.5
		fill_rate = 0.34 if v_known else 0.40
		tag = "CLEAN_CAR"

	if lethal:
		max_dist = minf(max_dist * 1.16, 15.0 if tag == "CLEAN_CAR" else 76.0)
		fill_rate *= 1.18

	return {
		"max_dist": max_dist,
		"cone_dot": cone_dot,
		"near_360_dist": near_360,
		"fill_rate": fill_rate,
		"high_profile": (tag == "WANTED_CAR" or tag == "ARMED"),
		"tag": tag,
	}


var _notified_clean_car_id: int = 0


func _refresh_live_trait_matching() -> void:
	var v_match := false
	var v_known := bool(wanted_traits.get("vehicle_known", false))
	if v_known and is_instance_valid(current_car):
		v_match = (current_car.get_instance_id() == int(wanted_traits.get("vehicle_instance_id", -1)))
		if not v_match and wanted_level > 0 and wanted_phase != WantedPhase.ACTIVE_PURSUIT:
			var cid := current_car.get_instance_id()
			if cid != _notified_clean_car_id:
				_notified_clean_car_id = cid
				notify("Вы сменили транспорт — полиция ищет старую машину!")
	elif not is_instance_valid(current_car):
		_notified_clean_car_id = 0
	var w_vis := (current_weapon_id != "fists" and current_weapon_id != "" and not is_instance_valid(current_car))
	if v_match != bool(wanted_traits.get("vehicle_matched", false)) or w_vis != bool(wanted_traits.get("weapon_visible_now", false)):
		wanted_traits["vehicle_matched"] = v_match
		wanted_traits["weapon_visible_now"] = w_vis
		wanted_traits_changed.emit(wanted_traits.duplicate())


func _reset_detection_state() -> void:
	detection_active = false
	detection_progress = 0.0
	detection_source_pos = Vector3.ZERO
	_last_det_emit_prog = -1.0
	_last_det_emit_active = false
	police_detection_changed.emit(false, 0.0, Vector3.ZERO)
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("set_detection_whoosh"):
		vm.call("set_detection_whoosh", false, 0.0)


func update_police_detection(spotting: bool, fill_rate: float, source_pos: Vector3, delta: float) -> void:
	if wanted_level <= 0 or in_cutscene or ui_modal_open or wanted_phase == WantedPhase.ACTIVE_PURSUIT:
		if detection_active or detection_progress > 0.001:
			_reset_detection_state()
		return

	if spotting:
		detection_active = true
		detection_source_pos = source_pos
		detection_progress = clampf(detection_progress + maxf(0.15, fill_rate) * delta, 0.0, 1.0)
		if detection_progress >= 1.0:
			# Полиция опознала игрока! Мощный бас-удар и срыв обратно в погоню!
			_reset_detection_state()
			police_seeing_player = true
			var ref_node: Node3D = current_car if is_instance_valid(current_car) else player_node
			if is_instance_valid(ref_node):
				last_known_crime_pos = ref_node.global_position
				set_search_zone(true, last_known_crime_pos, 95.0 + float(wanted_level) * 18.0)
			capture_suspect_traits()
			_set_wanted_phase(WantedPhase.ACTIVE_PURSUIT, 0.0, ACTIVE_SEARCH_DURATION)
			wanted_blinking = false
			wanted_blinking_changed.emit(false)
			_play_wanted_sfx("wanted_spotted_bass", -1.0, 1.0)
			notify("Полиция опознала вас! Уходите от погони!")
			return
	else:
		detection_progress = maxf(0.0, detection_progress - 0.55 * delta)
		detection_active = detection_progress > 0.005

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("set_detection_whoosh"):
		vm.call("set_detection_whoosh", detection_active, detection_progress)

	if detection_active != _last_det_emit_active or absf(detection_progress - _last_det_emit_prog) >= 0.015:
		_last_det_emit_active = detection_active
		_last_det_emit_prog = detection_progress
		police_detection_changed.emit(detection_active, detection_progress, detection_source_pos)


func _play_wanted_sfx(sfx_name: String, volume_db: float = -2.0, pitch: float = 1.0) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", sfx_name, volume_db, pitch)


func notify_armed_resistance(crime_pos: Vector3, reason: String = "Вооружённое сопротивление!") -> void:
	if wanted_locked_by_mission and not _script_wanted_bypass:
		return
	police_armed_escalation = true
	var add_pts := 58.0 if wanted_level < 2 else 46.0
	add_wanted_heat(add_pts, MAX_WANTED_LEVEL, crime_pos, reason)


func set_arrest_progress(active: bool, val: float, reason: String = "ЗАДЕРЖАНИЕ") -> void:
	var clamped := clampf(val, 0.0, 1.0) if active else 0.0
	arrest_progress = clamped
	var changed := (active != _last_arrest_active) or (active and (not is_equal_approx(clamped, _last_arrest_progress) or reason != _last_arrest_reason))
	if changed:
		_last_arrest_active = active
		_last_arrest_progress = clamped
		_last_arrest_reason = reason
		arrest_progress_changed.emit(active, clamped, reason)


func arrest_player(fine_amount: int = 500) -> void:
	if in_cutscene or hp <= 0.0:
		return
	var actual_fine := mini(money, maxi(0, fine_amount))
	if actual_fine > 0:
		spend_money(actual_fine)
	clear_wanted()
	set_hp(maxf(hp, 65.0))
	set_stamina(max_stamina)
	if is_instance_valid(player_node) and is_instance_valid(current_car) and player_node.has_method("force_exit_car"):
		player_node.call("force_exit_car")
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "handcuff", -2.0)
	if is_instance_valid(world_node):
		if world_node.has_method("respawn_player_arrested"):
			world_node.call("respawn_player_arrested", actual_fine)
		elif world_node.has_method("respawn_player_at_hospital"):
			world_node.call("respawn_player_at_hospital")
	player_arrested.emit(actual_fine)


func select_weapon_by_slot(slot: int) -> bool:
	for wid in WEAPON_DATA.keys():
		if WEAPON_DATA[wid]["slot"] == slot and owned_weapons.get(wid, {}).get("owned", false):
			current_weapon_id = wid
			var w: Dictionary = owned_weapons[wid]
			weapon_changed.emit(slot, wid, w["clip"], w["reserve"])
			return true
	return false


func select_weapon(wid: String) -> bool:
	if not WEAPON_DATA.has(wid):
		return false
	return select_weapon_by_slot(int(WEAPON_DATA[wid]["slot"]))


func grant_weapon(wid: String, extra_ammo: int = 0) -> void:
	if not owned_weapons.has(wid):
		return
	owned_weapons[wid]["owned"] = true
	if extra_ammo > 0:
		owned_weapons[wid]["reserve"] += extra_ammo
	if wid not in unlocked_shop_weapons:
		unlocked_shop_weapons.append(wid)
	select_weapon_by_slot(WEAPON_DATA[wid]["slot"])


func unlock_free_roam_loadout() -> void:
	free_roam_mode = true
	money = maxi(money, 5000)
	var free_roam_ammo := {
		"pm": 40,
		"shotgun": 18,
		"aksu": 90,
	}
	if owned_weapons.has("fists"):
		owned_weapons["fists"]["owned"] = true
	for wid in ["pm", "shotgun", "aksu"]:
		if owned_weapons.has(wid):
			owned_weapons[wid]["owned"] = true
			if int(owned_weapons[wid].get("reserve", 0)) <= 0:
				owned_weapons[wid]["reserve"] = free_roam_ammo[wid]
			if int(owned_weapons[wid].get("clip", 0)) <= 0:
				owned_weapons[wid]["clip"] = int(WEAPON_DATA[wid]["clip_size"])
		if wid not in unlocked_shop_weapons:
			unlocked_shop_weapons.append(wid)
	emit_all_hud()


func set_interaction_prompt(source_id: String, text: String, visible: bool, priority: int = 0) -> void:
	if visible and text != "":
		_active_prompts[source_id] = {"text": text, "priority": priority}
	else:
		_active_prompts.erase(source_id)
	_refresh_interaction_prompt()


func clear_interaction_prompts() -> void:
	if _active_prompts.is_empty() and not _last_prompt_visible and _last_prompt_text == "":
		return
	_active_prompts.clear()
	_refresh_interaction_prompt()


func has_active_prompt_above(priority: int) -> bool:
	for entry in _active_prompts.values():
		if int(entry.get("priority", 0)) > priority:
			return true
	return false


func _refresh_interaction_prompt() -> void:
	var best_text := ""
	var best_vis := false
	var best_prio := -2147483648
	for entry_var in _active_prompts.values():
		var entry: Dictionary = entry_var
		var text := str(entry.get("text", ""))
		if text == "":
			continue
		var prio := int(entry.get("priority", 0))
		if not best_vis or prio > best_prio or (prio == best_prio and text > best_text):
			best_prio = prio
			best_text = text
			best_vis = true
	if best_text != _last_prompt_text or best_vis != _last_prompt_visible:
		_last_prompt_text = best_text
		_last_prompt_visible = best_vis
		interaction_prompt_changed.emit(best_text, best_vis)


func set_mission_objective(title: String, desc: String, target_pos: Vector3 = Vector3.ZERO, has_target: bool = false) -> void:
	current_objective_title = title
	current_objective_desc = desc
	current_target_pos = target_pos
	has_mission_target = has_target
	mission_objective_changed.emit(title, desc, target_pos, has_target)


func notify(text: String) -> void:
	game_notification.emit(text)


func set_ui_modal(open: bool) -> void:
	ui_modal_open = open
	if open:
		clear_interaction_prompts()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif game_started and not in_cutscene:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_custom_waypoint(pos: Vector3) -> void:
	custom_waypoint_pos = pos
	has_custom_waypoint = true
	custom_waypoint_changed.emit(true, pos)
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", "ui_click", -4.0)


func clear_custom_waypoint() -> void:
	var had := has_custom_waypoint
	has_custom_waypoint = false
	custom_waypoint_pos = Vector3.ZERO
	custom_waypoint_changed.emit(false, Vector3.ZERO)
	if had:
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_ui_sfx"):
			vm.call("play_ui_sfx", "ui_click", -5.0)


func deliver_home_car_nearby() -> bool:
	if not is_instance_valid(player_node):
		return false
	if is_instance_valid(current_car) and current_car == player_home_car:
		notify("Вы уже за рулём своей ВАЗ-2109!")
		return false

	var mm := get_node_or_null("/root/MissionManager")
	var is_m1_active := mm != null and bool(mm.get("mission_active")) and int(mm.get("current_mission_id")) == 1
	var car_missing_or_far := (
		not is_instance_valid(player_home_car)
		or player_home_car.is_queued_for_deletion()
		or bool(player_home_car.get("is_destroyed"))
		or player_home_car.global_position.distance_to(player_node.global_position) > 120.0
	)
	var is_free := is_m1_active or (money < 200 and car_missing_or_far)
	var charged := 0
	if not is_free:
		if not spend_money(200):
			notify("Недостаточно средств (нужно 200 ₽)")
			return false
		charged = 200

	var facing_yaw_var: Variant = player_node.get("_yaw")
	var facing_yaw: float = float(facing_yaw_var) if (typeof(facing_yaw_var) == TYPE_FLOAT or typeof(facing_yaw_var) == TYPE_INT) else player_node.rotation.y
	var forward := Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	else:
		forward = forward.normalized()

	var target_xz := player_node.global_position + forward * 6.0
	var ground_y := player_node.global_position.y + 0.65
	var used_road := false
	if is_instance_valid(world_node) and world_node.has_method("get_road_graph"):
		var rg: Variant = world_node.call("get_road_graph")
		if rg is RoadGraph:
			var road_pt: Vector3 = (rg as RoadGraph).get_nearest_road_point(player_node.global_position)
			var road_dist := Vector2(road_pt.x - player_node.global_position.x, road_pt.z - player_node.global_position.z).length()
			if road_dist >= 5.0 and road_dist <= 45.0:
				target_xz = road_pt
				ground_y = road_pt.y + 0.65
				used_road = true
			elif road_dist < 5.0:
				var shifted_pt: Vector3 = (rg as RoadGraph).get_nearest_road_point(player_node.global_position + forward * 7.5)
				if Vector2(shifted_pt.x - player_node.global_position.x, shifted_pt.z - player_node.global_position.z).length() >= 4.5:
					target_xz = shifted_pt
					ground_y = shifted_pt.y + 0.65
					used_road = true
	var w3d := player_node.get_world_3d()
	if not used_road and w3d != null and w3d.direct_space_state != null:
		var space := w3d.direct_space_state
		var right := Vector3(-forward.z, 0.0, forward.x)
		var offsets: Array[Vector3] = [
			forward * 6.0,
			forward * 8.5,
			right * 6.0,
			-right * 6.0,
			-forward * 6.5,
		]
		var sphere := SphereShape3D.new()
		sphere.radius = 1.55
		for off in offsets:
			var cand := player_node.global_position + off
			var ray := PhysicsRayQueryParameters3D.create(
				Vector3(cand.x, player_node.global_position.y + 10.0, cand.z),
				Vector3(cand.x, player_node.global_position.y - 25.0, cand.z),
				1
			)
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				continue
			var hy := (hit["position"] as Vector3).y
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = sphere
			sq.transform = Transform3D(Basis.IDENTITY, Vector3(cand.x, hy + 1.85, cand.z))
			sq.collision_mask = 1
			if space.intersect_shape(sq, 1).is_empty():
				target_xz = cand
				ground_y = hy + 0.65
				break

	var need_spawn := not is_instance_valid(player_home_car) or player_home_car.is_queued_for_deletion()
	if not need_spawn and bool(player_home_car.get("is_destroyed")):
		player_home_car.queue_free()
		need_spawn = true

	if need_spawn:
		var packed := load("res://scenes/entities/car_2109.tscn") as PackedScene
		if packed == null:
			if charged > 0:
				add_money(charged)
			return false
		var spawned := packed.instantiate() as Node3D
		spawned.name = "OlegVaz2109"
		spawned.set("is_player_home_car", true)
		var parent_node: Node = world_node if is_instance_valid(world_node) else get_tree().current_scene
		if parent_node == null:
			if charged > 0:
				add_money(charged)
			spawned.queue_free()
			return false
		parent_node.add_child(spawned)
		player_home_car = spawned
		if player_home_car.has_method("apply_tuning"):
			player_home_car.call("apply_tuning", car_tuning)

	var spawn_pos := Vector3(target_xz.x, ground_y, target_xz.z)
	var yaw_deg := rad_to_deg(facing_yaw) + 90.0
	if player_home_car.has_method("teleport_to"):
		player_home_car.call("teleport_to", spawn_pos, yaw_deg)
	else:
		if player_home_car is RigidBody3D:
			var rb := player_home_car as RigidBody3D
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
		player_home_car.global_position = spawn_pos
		player_home_car.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	if is_free:
		notify("Дядя Коля бесплатно доставил вашу ВАЗ-2109!")
	else:
		notify("Дядя Коля доставил вашу ВАЗ-2109!")
	return true


func recover_home_car_uncle_kolya(cost: int = 300) -> bool:
	if not is_instance_valid(player_node):
		return false
	if is_instance_valid(current_car) and current_car == player_home_car and not bool(player_home_car.get("is_destroyed")):
		notify("Вы уже за рулём целой ВАЗ-2109!")
		return false
	var actual_cost := cost if money >= cost else 0
	if actual_cost > 0:
		spend_money(actual_cost)
	# Находим ближайшую дорогу через RoadGraph (или точку перед Олегом)
	var spawn_pos := player_node.global_position + Vector3(4.5, 0.65, 0.0)
	if is_instance_valid(world_node) and world_node.has_method("get_road_graph"):
		var rg: Variant = world_node.call("get_road_graph")
		if rg is RoadGraph:
			var road_pt: Vector3 = (rg as RoadGraph).get_nearest_road_point(player_node.global_position)
			if road_pt.distance_to(player_node.global_position) <= 65.0:
				spawn_pos = road_pt + Vector3(0.0, 0.65, 0.0)

	if is_instance_valid(player_home_car) and not player_home_car.is_queued_for_deletion():
		if bool(player_home_car.get("is_destroyed")):
			player_home_car.queue_free()
			player_home_car = null

	if not is_instance_valid(player_home_car):
		var packed := load("res://scenes/entities/car_2109.tscn") as PackedScene
		if packed == null:
			if actual_cost > 0:
				add_money(actual_cost)
			return false
		var spawned := packed.instantiate() as Node3D
		spawned.name = "OlegVaz2109"
		spawned.set("is_player_home_car", true)
		var parent_node: Node = world_node if is_instance_valid(world_node) else get_tree().current_scene
		if parent_node == null:
			spawned.queue_free()
			return false
		parent_node.add_child(spawned)
		player_home_car = spawned

	if player_home_car.has_method("apply_tuning"):
		player_home_car.call("apply_tuning", car_tuning)
	if player_home_car.has_method("repair_and_restore"):
		player_home_car.call("repair_and_restore")
	if player_home_car.has_method("teleport_to"):
		player_home_car.call("teleport_to", spawn_pos, 0.0)
	else:
		player_home_car.global_position = spawn_pos

	notify("Дядя Коля восстановил и пригнал вашу ВАЗ-2109 (%s)!" % (("-%d ₽" % actual_cost) if actual_cost > 0 else "в долг по-соседски"))
	return true


func has_savegame() -> bool:
	return FileAccess.file_exists(SAVEGAME_PATH)


func save_checkpoint(reason: String = "auto", override_chapter: int = -1) -> bool:
	var mm := get_node_or_null("/root/MissionManager")
	var chapter_id := 1
	if override_chapter >= 1:
		chapter_id = override_chapter
	elif mm != null and mm.get("current_mission_id") != null:
		chapter_id = maxi(1, int(mm.get("current_mission_id")))
	var ppos := Vector3(-120.0, 0.5, -476.0)
	if is_instance_valid(current_car):
		ppos = current_car.global_position + Vector3(2.8, 0.45, 0.0)
	elif is_instance_valid(player_node):
		ppos = player_node.global_position
	var cpos := ppos + Vector3(5.5, 0.45, 0.0)
	if is_instance_valid(player_home_car):
		cpos = player_home_car.global_position

	var data := {
		"version": 2,
		"reason": reason,
		"chapter": chapter_id,
		"free_roam_mode": free_roam_mode,
		"money": money,
		"hp": maxf(hp, 100.0),
		"current_weapon_id": current_weapon_id,
		"owned_weapons": owned_weapons.duplicate(true),
		"unlocked_shop_weapons": unlocked_shop_weapons.duplicate(),
		"car_tuning": car_tuning.duplicate(true),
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
	reset_new_game(bool(data.get("free_roam_mode", false)))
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
	free_roam_mode = bool(src.get("free_roam_mode", false))
	money = maxi(0, int(src.get("money", 500)))
	hp = clampf(float(src.get("hp", 100.0)), 25.0, max_hp)
	stamina = max_stamina
	var ow: Variant = src.get("owned_weapons", {})
	if ow is Dictionary:
		for wid in owned_weapons.keys():
			if (ow as Dictionary).has(wid):
				var entry: Dictionary = (ow as Dictionary)[wid]
				owned_weapons[wid] = {
					"owned": bool(entry.get("owned", wid == "fists")),
					"clip": int(entry.get("clip", 0)),
					"reserve": int(entry.get("reserve", 0)),
				}
	var usw: Variant = src.get("unlocked_shop_weapons", [])
	if usw is Array:
		unlocked_shop_weapons.clear()
		for w in usw:
			unlocked_shop_weapons.append(str(w))
	current_weapon_id = str(src.get("current_weapon_id", "fists"))
	if not owned_weapons.get(current_weapon_id, {}).get("owned", false):
		current_weapon_id = "fists"
	var ct: Variant = src.get("car_tuning", {})
	if ct is Dictionary:
		for k in car_tuning.keys():
			if (ct as Dictionary).has(k):
				car_tuning[k] = (ct as Dictionary)[k]
	if is_instance_valid(player_home_car) and player_home_car.has_method("apply_tuning"):
		player_home_car.call("apply_tuning", car_tuning)
	var p_arr: Variant = src.get("player_pos", [])
	if p_arr is Array and (p_arr as Array).size() == 3 and is_instance_valid(player_node):
		var pos := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		if player_node.has_method("revive_at"):
			player_node.call("revive_at", pos)
		else:
			player_node.global_position = pos
	var c_arr: Variant = src.get("car_pos", [])
	if c_arr is Array and (c_arr as Array).size() == 3 and is_instance_valid(player_home_car):
		var cpos := Vector3(float(c_arr[0]), float(c_arr[1]), float(c_arr[2]))
		if player_home_car.has_method("teleport_to"):
			player_home_car.call("teleport_to", cpos, 0.0)
	if src.has("time_of_day_hours"):
		var wm := get_node_or_null("/root/WeatherManager")
		if wm != null and wm.has_method("set_time_of_day"):
			wm.call("set_time_of_day", float(src["time_of_day_hours"]))
	clear_wanted()
	emit_all_hud()
	notify("Прогресс загружен (контрольная точка)")


func set_show_fps(enabled: bool) -> void:
	if show_fps != enabled:
		show_fps = enabled
		show_fps_changed.emit(show_fps)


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
	# Экспоненциальная кривая затухания для идеально плавного ухода в полную тишину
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


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "vol_master", vol_master)
	cfg.set_value("audio", "vol_radio", vol_radio)
	cfg.set_value("audio", "vol_voice", vol_voice)
	cfg.set_value("audio", "vol_sfx", vol_sfx)
	cfg.set_value("display", "show_fps", show_fps)
	cfg.set_value("display", "ui_blur_enabled", ui_blur_enabled)
	cfg.set_value("display", "vsync_enabled", vsync_enabled)
	cfg.set_value("display", "fullscreen_enabled", fullscreen_enabled)
	cfg.set_value("display", "graphics_quality", graphics_quality)
	cfg.set_value("gameplay", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("gameplay", "default_weather", default_weather)
	cfg.set_value("gameplay", "reticle_style", reticle_style)
	cfg.set_value("gameplay", "sprint_camera_fx", sprint_camera_fx)
	cfg.save(SETTINGS_PATH)
	apply_audio_settings()
	show_fps_changed.emit(show_fps)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_PATH)
	if err == OK:
		vol_master = clampf(float(cfg.get_value("audio", "vol_master", vol_master)), 0.0, 1.5)
		vol_radio = clampf(float(cfg.get_value("audio", "vol_radio", vol_radio)), 0.0, 1.5)
		vol_voice = clampf(float(cfg.get_value("audio", "vol_voice", vol_voice)), 0.0, 1.5)
		vol_sfx = clampf(float(cfg.get_value("audio", "vol_sfx", vol_sfx)), 0.0, 1.5)
		show_fps = bool(cfg.get_value("display", "show_fps", show_fps))
		ui_blur_enabled = bool(cfg.get_value("display", "ui_blur_enabled", ui_blur_enabled))
		vsync_enabled = bool(cfg.get_value("display", "vsync_enabled", vsync_enabled))
		fullscreen_enabled = bool(cfg.get_value("display", "fullscreen_enabled", fullscreen_enabled))
		graphics_quality = str(cfg.get_value("display", "graphics_quality", graphics_quality))
		mouse_sensitivity = clampf(float(cfg.get_value("gameplay", "mouse_sensitivity", mouse_sensitivity)), 0.0005, 0.015)
		default_weather = str(cfg.get_value("gameplay", "default_weather", default_weather))
		reticle_style = clampi(int(cfg.get_value("gameplay", "reticle_style", reticle_style)), 0, 3)
		sprint_camera_fx = bool(cfg.get_value("gameplay", "sprint_camera_fx", sprint_camera_fx))

	apply_audio_settings()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
		)
		if err == OK and fullscreen_enabled:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null and wm.has_method("set_quality") and graphics_quality in ["ULTRA", "HIGH", "MEDIUM", "LOW"]:
		wm.call_deferred("set_quality", graphics_quality)
	show_fps_changed.emit(show_fps)
