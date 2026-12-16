extends Node
## Центральная шина событий (Autoload) без бизнес-логики.

# Игрок и экономика
signal money_changed(new_money: int, delta: int)
signal hp_changed(hp: float, max_hp: float)
signal stamina_changed(stamina: float, max_stamina: float)
signal player_died()
signal player_damaged(amount: float, source_pos: Vector3, has_source: bool)
signal active_hero_changed(hero_id: String)

# Транспорт и Drive-By
signal player_entered_car(car: Node3D)
signal player_exited_car(car: Node3D)
signal drive_by_state_changed(active: bool, hero_id: String)
signal speed_changed(kmh: float)

# Оружие и бой
signal weapon_changed(slot: int, weapon_id: String, clip: int, reserve: int)
signal ammo_changed(weapon_id: String, clip: int, reserve: int)
signal hitmarker_triggered(is_kill: bool)

# Розыск и полиция
signal wanted_level_changed(new_level: int)
signal wanted_blinking_changed(is_blinking: bool)
signal wanted_phase_changed(phase: int, time_left: float, total_time: float)
signal wanted_traits_changed(traits: Dictionary)
signal wanted_lock_changed(locked: bool)
signal police_detection_changed(active: bool, progress: float, source_pos: Vector3)
signal search_zone_changed(active: bool, center: Vector3, radius: float)
signal lockdown_zone_changed(active: bool, center: Vector3, radius: float)
signal crime_committed(severity: int, pos: Vector3, description: String)
signal arrest_progress_changed(active: bool, progress: float, reason: String)
signal player_arrested(fine: int)
signal omon_deployed()

# Миссии, кат-сцены и UI
signal interaction_prompt_changed(text: String, visible: bool)
signal mission_objective_changed(title: String, description: String, target_pos: Vector3, has_target: bool)
signal mission_banner_requested(title: String, subtitle: String, is_complete: bool)
signal robbery_progress_changed(active: bool, progress: float, label: String)
signal shop_ui_requested(shop_type: String, context: Dictionary)
signal cutscene_started(cutscene_id: String)
signal cutscene_ended(cutscene_id: String)
signal chapter_title_requested(roman: String, subtitle: String, duration: float)
signal game_notification(text: String)
signal custom_waypoint_changed(active: bool, pos: Vector3)
signal show_fps_changed(enabled: bool)
