extends Node
## Легкий фасад (Autoload) состояния игры: делегирует логику сервисам в scripts/core/ и связывает EventBus.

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

const PlayerStatsService := preload("res://scripts/core/player_stats_service.gd")
const WantedService := preload("res://scripts/core/wanted_service.gd")
const AudioAndTimeService := preload("res://scripts/core/audio_and_time_service.gd")
const SaveService := preload("res://scripts/core/save_service.gd")
const HomeCarService := preload("res://scripts/core/home_car_service.gd")
const UiSessionService := preload("res://scripts/core/ui_session_service.gd")
const EventBusBridge := preload("res://scripts/core/event_bus_bridge.gd")

const SETTINGS_PATH := SaveService.SETTINGS_PATH
const SAVEGAME_PATH := SaveService.SAVEGAME_PATH
enum WeaponSlot { MELEE = 1, PISTOL = 2, SHOTGUN = 3, RIFLE = 4 }
const WEAPON_DATA := PlayerStatsService.WEAPON_DATA
const CAR_COLORS := PlayerStatsService.CAR_COLORS
const HP_REGEN_DELAY := PlayerStatsService.HP_REGEN_DELAY
const HP_REGEN_RATE := PlayerStatsService.HP_REGEN_RATE
const MAX_WANTED_LEVEL := WantedService.MAX_WANTED_LEVEL
const WANTED_HEAT_THRESHOLDS := WantedService.WANTED_HEAT_THRESHOLDS
enum WantedPhase { NONE = 0, ACTIVE_PURSUIT = 1, ACTIVE_SEARCH = 2, LOCKDOWN_PATROL = 3 }
const ACTIVE_SEARCH_DURATION := WantedService.ACTIVE_SEARCH_DURATION
const LOCKDOWN_DURATIONS := WantedService.LOCKDOWN_DURATIONS
const LOCKDOWN_RADII := WantedService.LOCKDOWN_RADII

var stats_service: PlayerStatsService = PlayerStatsService.new()
var wanted_service: WantedService = WantedService.new()
var audio_service: AudioAndTimeService = AudioAndTimeService.new()
var save_service: SaveService = SaveService.new()
var _ui_session: UiSessionService = UiSessionService.new()
var _bus_bridge: EventBusBridge = EventBusBridge.new()

# Мировые и сессионные ссылки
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
var pending_entry_cam_data: Dictionary = {}
var pending_menu_cam_data: Dictionary = {}

var current_objective_title: String = ""
var current_objective_desc: String = ""
var current_target_pos: Vector3 = Vector3.ZERO
var mission_objective_pos: Vector3:
	get: return current_target_pos
var has_mission_target: bool = false
var custom_waypoint_pos: Vector3 = Vector3.ZERO
var has_custom_waypoint: bool = false

# Проброс свойств PlayerStatsService
var money: int:
	get: return stats_service.money
	set(v): stats_service.money = v
var hp: float:
	get: return stats_service.hp
	set(v): stats_service.hp = v
var max_hp: float:
	get: return stats_service.max_hp
	set(v): stats_service.max_hp = v
var stamina: float:
	get: return stats_service.stamina
	set(v): stats_service.stamina = v
var max_stamina: float:
	get: return stats_service.max_stamina
	set(v): stats_service.max_stamina = v
var speed_buff_timer: float:
	get: return stats_service.speed_buff_timer
	set(v): stats_service.speed_buff_timer = v
var god_mode: bool:
	get: return stats_service.god_mode
	set(v): stats_service.god_mode = v
var active_hero_id: String:
	get: return stats_service.active_hero_id
	set(v): stats_service.active_hero_id = v
var partner_node: Node3D:
	get: return stats_service.partner_node
	set(v): stats_service.partner_node = v
var hero_switch_locked: bool:
	get: return stats_service.hero_switch_locked
	set(v): stats_service.hero_switch_locked = v
var is_drive_by_active: bool:
	get: return stats_service.is_drive_by_active
	set(v): stats_service.is_drive_by_active = v
var current_weapon_id: String:
	get: return stats_service.current_weapon_id
	set(v): stats_service.current_weapon_id = v
var owned_weapons: Dictionary:
	get: return stats_service.owned_weapons
	set(v): stats_service.owned_weapons = v
var unlocked_shop_weapons: Array[String]:
	get: return stats_service.unlocked_shop_weapons
	set(v): stats_service.unlocked_shop_weapons = v
var car_tuning: Dictionary:
	get: return stats_service.car_tuning
	set(v): stats_service.car_tuning = v

# Проброс свойств WantedService
var wanted_level: int:
	get: return wanted_service.wanted_level
	set(v): wanted_service.wanted_level = v
var wanted_heat: float:
	get: return wanted_service.wanted_heat
	set(v): wanted_service.wanted_heat = v
var wanted_phase: int:
	get: return wanted_service.wanted_phase
	set(v): wanted_service.wanted_phase = v
var wanted_phase_timer: float:
	get: return wanted_service.wanted_phase_timer
	set(v): wanted_service.wanted_phase_timer = v
var wanted_phase_total: float:
	get: return wanted_service.wanted_phase_total
	set(v): wanted_service.wanted_phase_total = v
var wanted_decay_timer: float:
	get: return wanted_service.wanted_decay_timer
	set(v): wanted_service.wanted_decay_timer = v
var wanted_decay_duration: float:
	get: return wanted_service.wanted_decay_duration
	set(v): wanted_service.wanted_decay_duration = v
var wanted_blinking: bool:
	get: return wanted_service.wanted_blinking
	set(v): wanted_service.wanted_blinking = v
var last_known_crime_pos: Vector3:
	get: return wanted_service.last_known_crime_pos
	set(v): wanted_service.last_known_crime_pos = v
var search_zone_active: bool:
	get: return wanted_service.search_zone_active
	set(v): wanted_service.search_zone_active = v
var search_zone_center: Vector3:
	get: return wanted_service.search_zone_center
	set(v): wanted_service.search_zone_center = v
var search_zone_radius: float:
	get: return wanted_service.search_zone_radius
	set(v): wanted_service.search_zone_radius = v
var lockdown_zone_active: bool:
	get: return wanted_service.lockdown_zone_active
	set(v): wanted_service.lockdown_zone_active = v
var lockdown_zone_center: Vector3:
	get: return wanted_service.lockdown_zone_center
	set(v): wanted_service.lockdown_zone_center = v
var lockdown_zone_radius: float:
	get: return wanted_service.lockdown_zone_radius
	set(v): wanted_service.lockdown_zone_radius = v
var police_seeing_player: bool:
	get: return wanted_service.police_seeing_player
	set(v): wanted_service.police_seeing_player = v
var police_armed_escalation: bool:
	get: return wanted_service.police_armed_escalation
	set(v): wanted_service.police_armed_escalation = v
var wanted_locked_by_mission: bool:
	get: return wanted_service.wanted_locked_by_mission
	set(v): wanted_service.wanted_locked_by_mission = v
var mission_police_grace_timer: float:
	get: return wanted_service.mission_police_grace_timer
	set(v): wanted_service.mission_police_grace_timer = v
var wanted_traits: Dictionary:
	get: return wanted_service.traits_tracker.wanted_traits
	set(v): wanted_service.traits_tracker.wanted_traits = v
var detection_active: bool:
	get: return wanted_service.traits_tracker.detection_active
	set(v): wanted_service.traits_tracker.detection_active = v
var detection_progress: float:
	get: return wanted_service.traits_tracker.detection_progress
	set(v): wanted_service.traits_tracker.detection_progress = v
var detection_source_pos: Vector3:
	get: return wanted_service.traits_tracker.detection_source_pos
	set(v): wanted_service.traits_tracker.detection_source_pos = v
var arrest_progress: float:
	get: return wanted_service.arrest_progress
	set(v): wanted_service.arrest_progress = v

# Проброс свойств SaveService и AudioAndTimeService
var loaded_mission_id: int:
	get: return save_service.loaded_mission_id
	set(v): save_service.loaded_mission_id = v
var loaded_from_save: bool:
	get: return save_service.loaded_from_save
	set(v): save_service.loaded_from_save = v
var has_pending_save_load: bool:
	get: return save_service.has_pending_save_load
	set(v): save_service.has_pending_save_load = v
var last_checkpoint_data: Dictionary:
	get: return save_service.last_checkpoint_data
	set(v): save_service.last_checkpoint_data = v
var vol_master: float:
	get: return audio_service.vol_master
	set(v): audio_service.vol_master = v
var vol_radio: float:
	get: return audio_service.vol_radio
	set(v): audio_service.vol_radio = v
var vol_voice: float:
	get: return audio_service.vol_voice
	set(v): audio_service.vol_voice = v
var vol_sfx: float:
	get: return audio_service.vol_sfx
	set(v): audio_service.vol_sfx = v
var show_fps: bool:
	get: return audio_service.show_fps
	set(v): audio_service.show_fps = v
var ui_blur_enabled: bool:
	get: return audio_service.ui_blur_enabled
	set(v): audio_service.ui_blur_enabled = v
var vsync_enabled: bool:
	get: return audio_service.vsync_enabled
	set(v): audio_service.vsync_enabled = v
var fullscreen_enabled: bool:
	get: return audio_service.fullscreen_enabled
	set(v): audio_service.fullscreen_enabled = v
var graphics_quality: String:
	get: return audio_service.graphics_quality
	set(v): audio_service.graphics_quality = v
var mouse_sensitivity: float:
	get: return audio_service.mouse_sensitivity
	set(v): audio_service.mouse_sensitivity = v
var default_weather: String:
	get: return audio_service.default_weather
	set(v): audio_service.default_weather = v
var reticle_style: int:
	get: return audio_service.reticle_style
	set(v): audio_service.reticle_style = v
var sprint_camera_fx: bool:
	get: return audio_service.sprint_camera_fx
	set(v): audio_service.sprint_camera_fx = v


func _init() -> void:
	stats_service.name = "PlayerStatsService"
	wanted_service.name = "WantedService"
	audio_service.name = "AudioAndTimeService"
	save_service.name = "SaveService"
	stats_service.setup(self)
	wanted_service.setup(self, stats_service)
	audio_service.setup(self)
	save_service.setup(self, stats_service, wanted_service, audio_service)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(stats_service)
	add_child(wanted_service)
	add_child(audio_service)
	add_child(save_service)
	_bus_bridge.bind(EventBus, self)
	audio_service.ensure_audio_buses()
	save_service.load_settings()


func _process(delta: float) -> void:
	stats_service.tick(delta, game_started, in_cutscene, ui_modal_open)
	wanted_service.tick(delta, in_cutscene, ui_modal_open)


func reset_new_game(start_free_roam: bool = false) -> void:
	audio_service.reset_time_scale()
	save_service.reset_for_new_game()
	stats_service.reset_for_new_game(start_free_roam)
	wanted_service.reset_for_new_game()
	in_cutscene = false
	ui_modal_open = false
	free_roam_mode = start_free_roam
	mission_combat_blocks_robbery = false
	game_started = true
	current_car = null
	player_home_car = null
	_ui_session.reset_for_new_game(self)
	emit_all_hud()


func emit_all_hud() -> void:
	stats_service.emit_stats_hud()
	wanted_service.emit_wanted_hud()


# Делегирование методов в сервисы
func ensure_audio_buses() -> void: audio_service.ensure_audio_buses()
func reset_time_scale() -> void: audio_service.reset_time_scale()
func trigger_kill_slowmo(duration_sec: float = 1.05, scale: float = 0.34) -> void: audio_service.trigger_kill_slowmo(duration_sec, scale, stats_service.hp)
func set_show_fps(enabled: bool) -> void: audio_service.set_show_fps(enabled)
func apply_audio_settings() -> void: audio_service.apply_audio_settings()
func set_map_menu_audio_isolation(active: bool, duration: float = 0.65) -> void: audio_service.set_map_menu_audio_isolation(active, duration)

func give_all_weapons_and_armor() -> void: stats_service.give_all_weapons_and_armor()
func get_hero_profile(hero_id: String = "") -> Dictionary: return stats_service.get_hero_profile(hero_id)
func add_money(amount: int) -> void: stats_service.add_money(amount)
func spend_money(amount: int) -> bool: return stats_service.spend_money(amount)
func set_hp(new_hp: float) -> void: stats_service.set_hp(new_hp)
func heal_player(amount: float) -> void: stats_service.heal_player(amount)
func damage_player(amount: float, source_pos: Vector3 = Vector3.ZERO) -> void: stats_service.damage_player(amount, source_pos)
func set_stamina(val: float) -> void: stats_service.set_stamina(val)
func select_weapon_by_slot(slot: int) -> bool: return stats_service.select_weapon_by_slot(slot)
func select_weapon(wid: String) -> bool: return stats_service.select_weapon(wid)
func grant_weapon(wid: String, extra_ammo: int = 0) -> void: stats_service.grant_weapon(wid, extra_ammo)
func unlock_free_roam_loadout() -> void: stats_service.unlock_free_roam_loadout()

func set_mission_police_grace(seconds: float) -> void: wanted_service.set_mission_police_grace(seconds)
func set_mission_wanted_lock(locked: bool, clear_existing: bool = true) -> void: wanted_service.set_mission_wanted_lock(locked, clear_existing)
func set_mission_wanted(stars: int, reason: String = "", crime_pos: Vector3 = Vector3.ZERO) -> void: wanted_service.set_mission_wanted(stars, reason, crime_pos)
func set_search_zone(active: bool, center: Vector3 = Vector3.ZERO, radius: float = 95.0) -> void: wanted_service.set_search_zone(active, center, radius)
func add_wanted_heat(points: float, max_level_cap: int = MAX_WANTED_LEVEL, crime_pos: Vector3 = Vector3.ZERO, reason: String = "") -> void: wanted_service.add_wanted_heat(points, max_level_cap, crime_pos, reason)
func raise_wanted(min_level: int, crime_pos: Vector3 = Vector3.ZERO, reason: String = "") -> void: wanted_service.raise_wanted(min_level, crime_pos, reason)
func clear_wanted() -> void: wanted_service.clear_wanted()
func capture_suspect_traits() -> void: wanted_service.capture_suspect_traits()
func mark_lethal_crime() -> void: wanted_service.mark_lethal_crime()
func clear_vehicle_trait() -> void: wanted_service.clear_vehicle_trait()
func get_stealth_detection_profile() -> Dictionary: return wanted_service.get_stealth_detection_profile()
func update_police_detection(spotting: bool, fill_rate: float, source_pos: Vector3, delta: float) -> void: wanted_service.update_police_detection(spotting, fill_rate, source_pos, delta)
func notify_armed_resistance(crime_pos: Vector3, reason: String = "Вооружённое сопротивление!") -> void: wanted_service.notify_armed_resistance(crime_pos, reason)
func set_arrest_progress(active: bool, val: float, reason: String = "ЗАДЕРЖАНИЕ") -> void: wanted_service.set_arrest_progress(active, val, reason)
func arrest_player(fine_amount: int = 500) -> void: wanted_service.arrest_player(fine_amount)
func _refresh_live_trait_matching() -> void: wanted_service.traits_tracker.refresh_live_matching(current_car, stats_service.current_weapon_id, wanted_service.wanted_level, wanted_service.wanted_phase == WantedPhase.ACTIVE_PURSUIT)

func deliver_home_car_nearby() -> bool: return HomeCarService.deliver_home_car_nearby(self, stats_service)
func recover_home_car_uncle_kolya(cost: int = 300) -> bool: return HomeCarService.recover_home_car_uncle_kolya(self, stats_service, cost)

func has_savegame() -> bool: return save_service.has_savegame()
func save_checkpoint(reason: String = "auto", override_chapter: int = -1) -> bool: return save_service.save_checkpoint(reason, override_chapter)
func load_savegame_file() -> Dictionary: return save_service.load_savegame_file()
func prepare_continue_game() -> bool: return save_service.prepare_continue_game()
func apply_saved_state(data: Dictionary = {}) -> void: save_service.apply_saved_state(data)
func save_settings() -> void: save_service.save_settings()
func load_settings() -> void: save_service.load_settings()

# UI, подсказки и цели миссии
func set_interaction_prompt(source_id: String, text: String, visible: bool, priority: int = 0) -> void: _ui_session.set_interaction_prompt(source_id, text, visible, priority)
func clear_interaction_prompts() -> void: _ui_session.clear_interaction_prompts()
func has_active_prompt_above(priority: int) -> bool: return _ui_session.has_active_prompt_above(priority)
func set_mission_objective(title: String, desc: String, target_pos: Vector3 = Vector3.ZERO, has_target: bool = false) -> void: _ui_session.set_mission_objective(self, title, desc, target_pos, has_target)
func notify(text: String) -> void: EventBus.game_notification.emit(text)
func set_ui_modal(open: bool) -> void: _ui_session.set_ui_modal(self, open)
func set_custom_waypoint(pos: Vector3) -> void: _ui_session.set_custom_waypoint(self, pos)
func clear_custom_waypoint() -> void: _ui_session.clear_custom_waypoint(self)
