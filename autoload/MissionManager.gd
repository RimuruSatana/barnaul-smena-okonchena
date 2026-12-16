extends Node
## Координатор сюжетных миссий (MissionRunner): Главы I-IV (1-32), 3D-маяки, каталог 40 миссий и свободный режим.

signal mission_started(mission_id: int, title: String)
signal mission_completed(mission_id: int, title: String)
signal campaign_completed()

const MissionCatalogScript := preload("res://scripts/missions/mission_catalog.gd")
const MissionBeaconServiceScript := preload("res://scripts/missions/mission_beacon_service.gd")
const Chapter1MissionsScript := preload("res://scripts/missions/chapter1_missions.gd")
const Chapter2MissionsScript := preload("res://scripts/missions/chapter2_missions.gd")
const Chapter3MissionsScript := preload("res://scripts/missions/chapter3_missions.gd")
const Chapter4MissionsScript := preload("res://scripts/missions/chapter4_missions.gd")

const TOTAL_CHAPTERS: int = MissionCatalogScript.TOTAL_CHAPTERS
const MISSION_TITLES: Dictionary = MissionCatalogScript.MISSION_TITLES
const STORY_40_CATALOG: Array[Dictionary] = MissionCatalogScript.STORY_40_CATALOG

var current_mission_id: int = 0
var current_step: int = 0
var mission_active: bool = false
var campaign_finished: bool = false
var next_story_mission_id: int = 0

var _step_busy: bool = false
var _mission_run_token: int = 0
var _watched_cs_1a: bool = false
var _arrested_during_step: bool = false

var _ch1: Chapter1MissionsScript = null
var _ch2: Chapter2MissionsScript = null
var _ch3: Chapter3MissionsScript = null
var _ch4: Chapter4MissionsScript = null
var _beacons: MissionBeaconServiceScript = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_beacons = MissionBeaconServiceScript.new()
	_beacons.setup(self)
	add_child(_beacons)

	_ch1 = Chapter1MissionsScript.new() as Chapter1MissionsScript
	_ch1.setup(self)
	_ch2 = Chapter2MissionsScript.new() as Chapter2MissionsScript
	_ch2.setup(self)
	_ch3 = Chapter3MissionsScript.new() as Chapter3MissionsScript
	_ch3.setup(self)
	_ch4 = Chapter4MissionsScript.new() as Chapter4MissionsScript
	_ch4.setup(self)

	GameManager.mission_objective_changed.connect(_on_objective_changed)
	GameManager.player_arrested.connect(_on_player_arrested)
	GameManager.cutscene_started.connect(_on_cutscene_started)
	GameManager.cutscene_ended.connect(_on_cutscene_ended)


func _exit_tree() -> void:
	_cleanup_chapters()
	if _beacons != null:
		_beacons.clear_story_beacon()
	if GameManager != null:
		if GameManager.mission_objective_changed.is_connected(_on_objective_changed):
			GameManager.mission_objective_changed.disconnect(_on_objective_changed)
		if GameManager.player_arrested.is_connected(_on_player_arrested):
			GameManager.player_arrested.disconnect(_on_player_arrested)
		if GameManager.cutscene_started.is_connected(_on_cutscene_started):
			GameManager.cutscene_started.disconnect(_on_cutscene_started)
		if GameManager.cutscene_ended.is_connected(_on_cutscene_ended):
			GameManager.cutscene_ended.disconnect(_on_cutscene_ended)


func _cleanup_chapters() -> void:
	for ch in [_ch1, _ch2, _ch3, _ch4]:
		if ch != null:
			ch.cleanup()


func _active_chapter() -> Variant:
	for ch in [_ch1, _ch2, _ch3, _ch4]:
		if ch != null and ch.is_handling(current_mission_id):
			return ch
	return null


func _unhandled_input(event: InputEvent) -> void:
	if mission_active:
		var ch: Variant = _active_chapter()
		if ch != null and ch.handle_unhandled_input(event):
			get_viewport().set_input_as_handled()


func _on_cutscene_started(_cutscene_id: String) -> void:
	if _beacons != null:
		_beacons.set_cutscene_hidden(true)


func _on_cutscene_ended(_cutscene_id: String) -> void:
	if _beacons != null:
		_beacons.set_cutscene_hidden(false)


func _on_objective_changed(title: String, desc: String, target_pos: Vector3, has_target: bool) -> void:
	if _beacons != null:
		_beacons.on_objective_changed(title, desc, target_pos, has_target)


func _on_player_arrested(_fine: int) -> void:
	if mission_active:
		_arrested_during_step = true


func _process(delta: float) -> void:
	if _beacons != null:
		_beacons.update_beacon_visual(delta)

	if not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open or GameManager.hp <= 0.0:
		return

	if not mission_active:
		if _beacons != null:
			_beacons.tick_story_beacon(delta)
		return
	if _step_busy:
		return

	var ch: Variant = _active_chapter()
	if ch != null:
		ch.process(delta)


func start_campaign() -> void:
	campaign_finished = false
	_watched_cs_1a = false
	GameManager.free_roam_mode = false
	start_mission(1)


func resume_from_checkpoint(mission_id: int) -> void:
	campaign_finished = false
	GameManager.free_roam_mode = false
	var target_id := clampi(mission_id, 1, TOTAL_CHAPTERS)
	_watched_cs_1a = true
	start_mission(target_id, false)


func start_free_roam() -> void:
	_mission_run_token += 1
	_cleanup_mission_entities()
	_clear_story_beacon()
	next_story_mission_id = 0
	_cleanup_chapters()
	_step_busy = false
	_arrested_during_step = false
	mission_active = false
	current_mission_id = 0
	current_step = 0
	GameManager.free_roam_mode = true
	GameManager.hero_switch_locked = false
	GameManager.set_mission_wanted_lock(false)
	var mmus := get_node_or_null("/root/MusicManager")
	if mmus != null and mmus.has_method("clear_mission_music"):
		mmus.call("clear_mission_music")
	var csm := get_node_or_null("/root/CharacterSwitchManager")
	if csm != null and csm.has_method("ensure_partner_in_safehouse"):
		csm.call("ensure_partner_in_safehouse", true)
	GameManager.robbery_progress_changed.emit(false, 0.0, "")
	GameManager.set_mission_objective(
		"Свободный город",
		"Исследуйте Барнаул, грабьте магазины, тюнингуйте авто на СТО и катайтесь по Новому мосту.",
		Vector3.ZERO,
		false
	)
	GameManager.mission_banner_requested.emit("СВОБОДНЫЙ РЕЖИМ", "Весь Барнаул и арсенал открыты", false)


func restart_current_mission() -> void:
	if current_mission_id >= 1 and current_mission_id <= 40:
		start_mission(current_mission_id)
	else:
		start_free_roam()


func start_mission(mission_id: int, auto_save: bool = true) -> void:
	_mission_run_token += 1
	_cleanup_mission_entities()
	_clear_story_beacon()
	next_story_mission_id = 0
	_cleanup_chapters()
	_step_busy = false
	_arrested_during_step = false

	current_mission_id = clampi(mission_id, 1, 40)
	current_step = 0
	mission_active = true
	GameManager.set_mission_wanted_lock(true)
	GameManager.robbery_progress_changed.emit(false, 0.0, "")
	if auto_save:
		GameManager.save_checkpoint("chapter_%d" % current_mission_id)

	var title := MissionCatalogScript.get_title(current_mission_id)
	mission_started.emit(current_mission_id, title)
	if not (current_mission_id == 1 and not _watched_cs_1a):
		GameManager.mission_banner_requested.emit(title, "Миссия начата", false)
		var vm_s := get_node_or_null("/root/VoiceManager")
		if vm_s != null and vm_s.has_method("play_sfx"):
			vm_s.call("play_sfx", "mission_start", -3.5)

	var ch: Variant = _active_chapter()
	if ch != null:
		ch.start_mission(current_mission_id, _mission_run_token)


func notify_robbery_completed(_shop_name: String, _pos: Vector3) -> void:
	pass


func notify_sto_used(_garage_name: String, _car: Node3D) -> void:
	pass


func _cleanup_mission_entities() -> void:
	GameManager.mission_combat_blocks_robbery = false
	GameManager.set_interaction_prompt("mission_kolya", "", false, 15)
	GameManager.set_interaction_prompt("mission_exit_car", "", false, 50)


func get_40_mission_catalog() -> Array[Dictionary]:
	return STORY_40_CATALOG


func start_story_mission_40(mission_num: int) -> void:
	var idx := clampi(mission_num, 1, STORY_40_CATALOG.size()) - 1
	var entry: Dictionary = STORY_40_CATALOG[idx]
	GameManager.free_roam_mode = false
	GameManager.set_mission_wanted_lock(true)

	if mission_num >= 1 and mission_num <= 32:
		_watched_cs_1a = (mission_num != 1)
		start_mission(mission_num, false)
	else:
		_mission_run_token += 1
		_cleanup_mission_entities()
		mission_active = true
		current_mission_id = mission_num
		current_step = 1
		var poi_key := str(entry.get("poi", "oleg_spawn"))
		var target_pos: Vector3 = BarnaulMapLayout.POIS.get(poi_key, BarnaulMapLayout.POIS["oleg_spawn"])
		if is_instance_valid(GameManager.player_node):
			if GameManager.player_node.has_method("force_exit_car") and bool(GameManager.player_node.get("is_in_car")):
				GameManager.player_node.call("force_exit_car")
			GameManager.player_node.global_position = target_pos + Vector3(0.0, 0.5, 0.0)
		GameManager.set_mission_objective(str(entry["title"]), "Локация миссии готова (Глава %d)" % int(entry["ch"]), target_pos, true)
		GameManager.mission_banner_requested.emit(str(entry["title"]), "Глава %d" % int(entry["ch"]), false)

	var mmus := get_node_or_null("/root/MusicManager")
	if mmus != null and mmus.has_method("set_mission_music"):
		mmus.call("set_mission_music", str(entry.get("track", "eyes_down_1")), "DRIVING_TENSION", 0.7)


func get_safe_world_pos(pos: Vector3, min_clearance: float = 2.8) -> Vector3:
	return _beacons.get_safe_world_pos(pos, min_clearance) if _beacons != null else pos


func _spawn_story_beacon(mission_id: int) -> void:
	if _beacons != null:
		_beacons.spawn_story_beacon(mission_id)


func _clear_story_beacon() -> void:
	if _beacons != null:
		_beacons.clear_story_beacon()


func on_modular_mission_completed(completed_id: int, reward: int) -> void:
	var title := MissionCatalogScript.get_title(completed_id)
	mission_completed.emit(completed_id, title)
	GameManager.mission_banner_requested.emit("МИССИЯ ПРОЙДЕНА", "%s  •  +%d ₽" % [title, reward], false)

	_step_busy = false
	mission_active = false
	current_mission_id = 0
	current_step = 0
	GameManager.free_roam_mode = true
	GameManager.hero_switch_locked = false
	GameManager.set_mission_wanted_lock(false, true)
	var csm := get_node_or_null("/root/CharacterSwitchManager")
	if csm != null and csm.has_method("ensure_partner_in_safehouse"):
		csm.call("ensure_partner_in_safehouse", true)

	if completed_id < 32:
		_spawn_story_beacon(completed_id + 1)
		var next_title := MissionCatalogScript.get_title(completed_id + 1)
		GameManager.notify("Сюжетная точка открыта: «%s» (розовый маяк на карте или [F9])" % next_title)
	else:
		next_story_mission_id = 0
		GameManager.set_mission_objective("Свободный город", "Глава IV завершена! Отдохните в Убежище или выберите миссию в [F9].", Vector3.ZERO, false)
		GameManager.notify("Глава IV завершена! Можно отдохнуть в Квартире Олега или запустить любую миссию через [F9].")


func jump_to_mission_stage(stage_idx: int) -> void:
	if not mission_active:
		GameManager.notify("Нет активной миссии для перескока этапа")
		return
	var ch: Variant = _active_chapter()
	if ch != null:
		ch.jump_stage(stage_idx)
		return
	current_step = clampi(stage_idx + 1, 1, 5)
	if is_instance_valid(GameManager.player_node) and GameManager.has_mission_target:
		if GameManager.player_node.has_method("force_exit_car") and bool(GameManager.player_node.get("is_in_car")):
			GameManager.player_node.call("force_exit_car")
		GameManager.player_node.global_position = get_safe_world_pos(GameManager.mission_target_pos, 3.0) + Vector3(0.0, 0.35, 0.0)
	GameManager.notify("Перескок на этап %d миссии #%d" % [current_step, current_mission_id])


func _get_world() -> Node3D:
	if is_instance_valid(GameManager.world_node):
		return GameManager.world_node
	return get_tree().current_scene as Node3D
