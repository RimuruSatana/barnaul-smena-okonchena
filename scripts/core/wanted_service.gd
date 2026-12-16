class_name WantedService
extends Node
## Сервис розыска GTA 6: 3 фазы (Погоня -> Поиск -> Оцепление), Mission Wanted Lock и задержание.

const PlayerStatsService := preload("res://scripts/core/player_stats_service.gd")
const WantedTraitsTracker := preload("res://scripts/core/wanted_traits_tracker.gd")

enum WantedPhase { NONE = 0, ACTIVE_PURSUIT = 1, ACTIVE_SEARCH = 2, LOCKDOWN_PATROL = 3 }

const MAX_WANTED_LEVEL: int = 4
const WANTED_HEAT_THRESHOLDS: Array[float] = [0.0, 45.0, 140.0, 255.0, 385.0]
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

var arrest_progress: float = 0.0
var _last_arrest_active: bool = false
var _last_arrest_progress: float = -1.0
var _last_arrest_reason: String = ""
var _phase_emit_accum: float = 0.0

var traits_tracker: WantedTraitsTracker = WantedTraitsTracker.new()
var _gm: Node = null
var _stats: PlayerStatsService = null


func setup(gm: Node, stats: PlayerStatsService) -> void:
	_gm = gm
	_stats = stats


func tick(delta: float, in_cutscene: bool, ui_modal_open: bool) -> void:
	if mission_police_grace_timer > 0.0 and not in_cutscene and not ui_modal_open:
		mission_police_grace_timer = maxf(0.0, mission_police_grace_timer - delta)
	if wanted_level == 0 and wanted_heat > 0.0 and not in_cutscene and not ui_modal_open:
		wanted_heat = maxf(0.0, wanted_heat - 4.5 * delta)
	if wanted_level > 0 and not in_cutscene and not ui_modal_open:
		_tick_active_wanted(delta)
	elif traits_tracker.detection_active or traits_tracker.detection_progress > 0.001:
		update_police_detection(false, 0.0, Vector3.ZERO, delta)


func _tick_active_wanted(delta: float) -> void:
	var car := _gm.get("current_car") as Node3D if _gm != null else null
	var wid := _stats.current_weapon_id if _stats != null else "fists"
	traits_tracker.refresh_live_matching(car, wid, wanted_level, wanted_phase == WantedPhase.ACTIVE_PURSUIT)
	_phase_emit_accum += delta
	if police_seeing_player:
		if wanted_phase != WantedPhase.ACTIVE_PURSUIT:
			_set_wanted_phase(WantedPhase.ACTIVE_PURSUIT, 0.0, ACTIVE_SEARCH_DURATION)
			capture_suspect_traits()
		wanted_decay_timer = ACTIVE_SEARCH_DURATION
		if wanted_blinking:
			wanted_blinking = false
			EventBus.wanted_blinking_changed.emit(false)
		return

	if wanted_phase == WantedPhase.ACTIVE_PURSUIT or wanted_phase == WantedPhase.NONE:
		_set_wanted_phase(WantedPhase.ACTIVE_SEARCH, ACTIVE_SEARCH_DURATION, ACTIVE_SEARCH_DURATION)
		wanted_decay_timer = ACTIVE_SEARCH_DURATION
		if not wanted_blinking:
			wanted_blinking = true
			EventBus.wanted_blinking_changed.emit(true)
	elif wanted_phase == WantedPhase.ACTIVE_SEARCH:
		wanted_phase_timer = maxf(0.0, wanted_phase_timer - delta)
		wanted_decay_timer = wanted_phase_timer
		if not wanted_blinking:
			wanted_blinking = true
			EventBus.wanted_blinking_changed.emit(true)
		if _phase_emit_accum >= 0.2:
			_phase_emit_accum = 0.0
			EventBus.wanted_phase_changed.emit(wanted_phase, wanted_phase_timer, wanted_phase_total)
		if wanted_phase_timer <= 0.0:
			var dur := _compute_lockdown_duration()
			var rad := _compute_lockdown_radius()
			var ctr := last_known_crime_pos if last_known_crime_pos != Vector3.ZERO else (search_zone_center if search_zone_active else Vector3.ZERO)
			_set_lockdown_zone(true, ctr, rad)
			_set_wanted_phase(WantedPhase.LOCKDOWN_PATROL, dur, dur)
			wanted_decay_timer = dur
			wanted_blinking = false
			EventBus.wanted_blinking_changed.emit(false)
			_play_wanted_sfx("wanted_lockdown_shift", -2.5)
			EventBus.game_notification.emit("Полиция оцепила район — патрули ищут вас по приметам!")
	elif wanted_phase == WantedPhase.LOCKDOWN_PATROL:
		var rate := 1.0
		var ref_node: Node3D = car if is_instance_valid(car) else (_gm.get("player_node") as Node3D if _gm != null else null)
		if is_instance_valid(ref_node) and lockdown_zone_active:
			var hdist := Vector2(ref_node.global_position.x - lockdown_zone_center.x, ref_node.global_position.z - lockdown_zone_center.z).length()
			if hdist > lockdown_zone_radius:
				rate = 1.65
				if not bool(traits_tracker.wanted_traits.get("vehicle_matched", false)) and not bool(traits_tracker.wanted_traits.get("weapon_visible_now", false)):
					rate = 2.3
		wanted_phase_timer = maxf(0.0, wanted_phase_timer - delta * rate)
		wanted_decay_timer = wanted_phase_timer
		if _phase_emit_accum >= 0.25:
			_phase_emit_accum = 0.0
			EventBus.wanted_phase_changed.emit(wanted_phase, wanted_phase_timer, wanted_phase_total)
		if wanted_phase_timer <= 0.0:
			clear_wanted()
			EventBus.game_notification.emit("Ориентировка снята — полиция прекратила поиски")


func reset_for_new_game() -> void:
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
	EventBus.search_zone_changed.emit(false, Vector3.ZERO, 95.0)
	_set_lockdown_zone(false, Vector3.ZERO, 160.0)
	traits_tracker.reset_traits()
	traits_tracker.reset_detection(_gm)
	police_seeing_player = false
	police_armed_escalation = false
	wanted_locked_by_mission = false
	_script_wanted_bypass = false
	arrest_progress = 0.0
	_last_arrest_active = false
	_last_arrest_progress = -1.0
	_last_arrest_reason = ""
	EventBus.arrest_progress_changed.emit(false, 0.0, "")


func emit_wanted_hud() -> void:
	EventBus.wanted_level_changed.emit(wanted_level)
	EventBus.wanted_blinking_changed.emit(wanted_blinking)
	EventBus.wanted_phase_changed.emit(wanted_phase, wanted_phase_timer, wanted_phase_total)
	EventBus.wanted_traits_changed.emit(traits_tracker.wanted_traits.duplicate())
	EventBus.lockdown_zone_changed.emit(lockdown_zone_active, lockdown_zone_center, lockdown_zone_radius)


func set_mission_police_grace(seconds: float) -> void:
	mission_police_grace_timer = maxf(0.0, seconds)


func set_mission_wanted_lock(locked: bool, clear_existing: bool = true) -> void:
	wanted_locked_by_mission = locked
	if locked and clear_existing and wanted_level > 0:
		clear_wanted()
	elif locked and clear_existing:
		wanted_heat = 0.0
	EventBus.wanted_lock_changed.emit(wanted_locked_by_mission)


func set_mission_wanted(stars: int, reason: String = "", crime_pos: Vector3 = Vector3.ZERO) -> void:
	var clamped := clampi(stars, 0, MAX_WANTED_LEVEL)
	if clamped <= 0:
		clear_wanted()
		return
	_script_wanted_bypass = true
	if wanted_level > clamped:
		clear_wanted()
	raise_wanted(clamped, crime_pos, reason)
	_script_wanted_bypass = false


func set_search_zone(active: bool, center: Vector3 = Vector3.ZERO, radius: float = 95.0) -> void:
	search_zone_active = active
	search_zone_center = center if active else Vector3.ZERO
	search_zone_radius = maxf(25.0, radius)
	EventBus.search_zone_changed.emit(search_zone_active, search_zone_center, search_zone_radius)


func _heat_to_wanted_level(heat_val: float) -> int:
	var lvl := 0
	for i in range(1, WANTED_HEAT_THRESHOLDS.size()):
		if heat_val >= WANTED_HEAT_THRESHOLDS[i]:
			lvl = i
	return clampi(lvl, 0, MAX_WANTED_LEVEL)


func add_wanted_heat(points: float, max_level_cap: int = MAX_WANTED_LEVEL, crime_pos: Vector3 = Vector3.ZERO, reason: String = "") -> void:
	var in_cutscene := bool(_gm.get("in_cutscene")) if _gm != null else false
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
	var pnode := _gm.get("player_node") as Node3D if _gm != null else null
	if crime_pos != Vector3.ZERO:
		last_known_crime_pos = crime_pos
	elif is_instance_valid(pnode):
		last_known_crime_pos = pnode.global_position
	if wanted_level > 0:
		set_search_zone(true, last_known_crime_pos, 90.0 + float(wanted_level) * 18.0)
		capture_suspect_traits()
		var near_cop := police_seeing_player or _has_nearby_police(last_known_crime_pos)
		if near_cop:
			police_seeing_player = true
		if wanted_phase == WantedPhase.NONE or wanted_phase == WantedPhase.LOCKDOWN_PATROL or near_cop:
			_set_wanted_phase(WantedPhase.ACTIVE_PURSUIT if near_cop else WantedPhase.ACTIVE_SEARCH, ACTIVE_SEARCH_DURATION, ACTIVE_SEARCH_DURATION)
		if lockdown_zone_active:
			_set_lockdown_zone(true, last_known_crime_pos, _compute_lockdown_radius())
	EventBus.wanted_blinking_changed.emit(false)
	if wanted_level != prev:
		EventBus.wanted_level_changed.emit(wanted_level)
		_play_wanted_sfx("wanted_star_bass", -1.5, lerpf(0.95, 1.08, float(wanted_level) / 4.0))
		if wanted_level == MAX_WANTED_LEVEL and prev < MAX_WANTED_LEVEL:
			EventBus.omon_deployed.emit()
	if reason != "":
		EventBus.crime_committed.emit(wanted_level, last_known_crime_pos, reason)


func _has_nearby_police(ref_p: Vector3) -> bool:
	if _gm == null or not _gm.is_inside_tree():
		return false
	var tree := _gm.get_tree()
	for n in tree.get_nodes_in_group("police"):
		if is_instance_valid(n) and n is Node3D and n.get("is_dead") != true:
			if (n as Node3D).global_position.distance_to(ref_p) <= 50.0:
				return true
	for n in tree.get_nodes_in_group("vehicles"):
		if is_instance_valid(n) and n is Node3D and n.get("has_siren") == true and n.get("is_destroyed") != true:
			if (n as Node3D).global_position.distance_to(ref_p) <= 55.0:
				return true
	return false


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
	if _stats != null:
		_stats.god_mode = false
		_stats.active_hero_id = "oleg"
		_stats.partner_node = null
		_stats.hero_switch_locked = false
		_stats.is_drive_by_active = false
	set_search_zone(false)
	_set_lockdown_zone(false, Vector3.ZERO, 160.0)
	traits_tracker.reset_traits()
	traits_tracker.reset_detection(_gm)
	set_arrest_progress(false, 0.0)
	if had_state:
		EventBus.wanted_blinking_changed.emit(false)
		EventBus.wanted_phase_changed.emit(WantedPhase.NONE, 0.0, ACTIVE_SEARCH_DURATION)
		EventBus.wanted_level_changed.emit(0)


func _set_wanted_phase(new_phase: int, time_left: float, total_time: float) -> void:
	wanted_phase = new_phase
	wanted_phase_timer = maxf(0.0, time_left)
	wanted_phase_total = maxf(1.0, total_time)
	_phase_emit_accum = 0.0
	EventBus.wanted_phase_changed.emit(wanted_phase, wanted_phase_timer, wanted_phase_total)


func _set_lockdown_zone(active: bool, center: Vector3, radius: float) -> void:
	lockdown_zone_active = active
	lockdown_zone_center = center if active else Vector3.ZERO
	lockdown_zone_radius = maxf(90.0, radius)
	EventBus.lockdown_zone_changed.emit(lockdown_zone_active, lockdown_zone_center, lockdown_zone_radius)


func _compute_lockdown_duration() -> float:
	var idx := clampi(wanted_level, 0, LOCKDOWN_DURATIONS.size() - 1)
	var base: float = LOCKDOWN_DURATIONS[idx]
	if bool(traits_tracker.wanted_traits.get("lethal_crime", false)):
		base += 45.0
	return maxf(60.0, base)


func _compute_lockdown_radius() -> float:
	var idx := clampi(wanted_level, 0, LOCKDOWN_RADII.size() - 1)
	var rad: float = LOCKDOWN_RADII[idx]
	if bool(traits_tracker.wanted_traits.get("lethal_crime", false)):
		rad += 45.0
	return rad


func capture_suspect_traits() -> void:
	var car := _gm.get("current_car") as Node3D if _gm != null else null
	var wid := _stats.current_weapon_id if _stats != null else "fists"
	traits_tracker.capture_suspect_traits(car, wid)


func mark_lethal_crime() -> void:
	if traits_tracker.mark_lethal_crime() and lockdown_zone_active:
		_set_lockdown_zone(true, lockdown_zone_center, _compute_lockdown_radius())


func clear_vehicle_trait() -> void:
	traits_tracker.clear_vehicle_trait(wanted_level)


func get_stealth_detection_profile() -> Dictionary:
	var car := _gm.get("current_car") as Node3D if _gm != null else null
	return traits_tracker.get_stealth_detection_profile(car)


func update_police_detection(spotting: bool, fill_rate: float, source_pos: Vector3, delta: float) -> void:
	var in_cutscene := bool(_gm.get("in_cutscene")) if _gm != null else false
	var ui_modal := bool(_gm.get("ui_modal_open")) if _gm != null else false
	if wanted_level <= 0 or in_cutscene or ui_modal or wanted_phase == WantedPhase.ACTIVE_PURSUIT:
		if traits_tracker.detection_active or traits_tracker.detection_progress > 0.001:
			traits_tracker.reset_detection(_gm)
		return
	if traits_tracker.step_detection(_gm, spotting, fill_rate, source_pos, delta):
		police_seeing_player = true
		var car := _gm.get("current_car") as Node3D if _gm != null else null
		var pnode := _gm.get("player_node") as Node3D if _gm != null else null
		var ref_node: Node3D = car if is_instance_valid(car) else pnode
		if is_instance_valid(ref_node):
			last_known_crime_pos = ref_node.global_position
			set_search_zone(true, last_known_crime_pos, 95.0 + float(wanted_level) * 18.0)
		capture_suspect_traits()
		_set_wanted_phase(WantedPhase.ACTIVE_PURSUIT, 0.0, ACTIVE_SEARCH_DURATION)
		wanted_blinking = false
		EventBus.wanted_blinking_changed.emit(false)
		_play_wanted_sfx("wanted_spotted_bass", -1.0, 1.0)
		EventBus.game_notification.emit("Полиция опознала вас! Уходите от погони!")


func _play_wanted_sfx(sfx_name: String, volume_db: float = -2.0, pitch: float = 1.0) -> void:
	if _gm == null:
		return
	var vm := _gm.get_node_or_null("/root/VoiceManager")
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
		EventBus.arrest_progress_changed.emit(active, clamped, reason)


func arrest_player(fine_amount: int = 500) -> void:
	var in_cutscene := bool(_gm.get("in_cutscene")) if _gm != null else false
	if in_cutscene or _stats == null or _stats.hp <= 0.0:
		return
	var actual_fine := mini(_stats.money, maxi(0, fine_amount))
	if actual_fine > 0:
		_stats.spend_money(actual_fine)
	clear_wanted()
	_stats.set_hp(maxf(_stats.hp, 65.0))
	_stats.set_stamina(_stats.max_stamina)
	var pnode := _gm.get("player_node") as Node3D if _gm != null else null
	var car := _gm.get("current_car") as Node3D if _gm != null else null
	var wnode := _gm.get("world_node") as Node3D if _gm != null else null
	if is_instance_valid(pnode) and is_instance_valid(car) and pnode.has_method("force_exit_car"):
		pnode.call("force_exit_car")
	_play_wanted_sfx("handcuff", -2.0)
	if is_instance_valid(wnode):
		if wnode.has_method("respawn_player_arrested"):
			wnode.call("respawn_player_arrested", actual_fine)
		elif wnode.has_method("respawn_player_at_hospital"):
			wnode.call("respawn_player_at_hospital")
	EventBus.player_arrested.emit(actual_fine)
