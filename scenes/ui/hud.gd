extends CanvasLayer
## Главный игровой HUD «Барнаул: Смена окончена» (октябрь 2006).
## Строгая приземлённая типографика, матовые графитовые подложки, отдалённая 2D-миникарта,
## полоса HP с trailing damage bar, контекстное затухание и модальные окна.

const WEAPON_WHEEL_SCRIPT := preload("res://scenes/ui/weapon_wheel.gd")

const GLASS_BG := Color(0.059, 0.067, 0.075, 0.84)          # #0F1113
const GLASS_BG_MODAL := Color(0.059, 0.067, 0.075, 0.94)    # #0F1113
const GLASS_BG_SUBTLE := Color(0.090, 0.102, 0.114, 0.78)   # #171A1D
const GLASS_BORDER := Color(0.902, 0.890, 0.863, 0.14)      # 1px hairline

const COL_TEXT := Color("#E6E3DC")
const COL_MUTED := Color("#8A8E91")
const COL_CORAL := Color("#B53D32")
const COL_CYAN := Color("#D48A2C")
const COL_EMERALD := Color("#E6E3DC")
const COL_AMBER := Color("#D48A2C")
const COL_GOLD := Color("#D48A2C")
const COL_WP_CYAN := Color("#E6E3DC")
const COL_MINT := Color("#E6E3DC")
const COL_CRIMSON := Color("#B53D32")
const COL_POLICE_BLUE := Color("#3E638C")

const MINIMAP_W := 204.0
const MINIMAP_H := 136.0
const MINIMAP_WORLD_SPAN := 255.0
const WEAPON_HUD_AUTO_HIDE_SEC := 4.0

var _root: Control
var _combat_overlay: _CombatFeedbackOverlay
var _waypoint_overlay: _WaypointOverlay
var _top_right_box: VBoxContainer
var _bottom_left_box: VBoxContainer
var _bottom_right_box: VBoxContainer
var _top_left_box: VBoxContainer

# Верх-право (Frameless GTA 6 Minimalist: Деньги + Розыск + Приметы)
var _money_label: Label
var _stars_row: HBoxContainer
var _wanted_traits_icons: _WantedTraitsIcons
var _stars_labels: Array[Label] = []
var _wanted_status_label: Label
var _buff_label: Label

# Низ-лево (Миникарта 204x136 + полоса HP с trailing damage bar + стамина)
var _minimap_panel: PanelContainer
var _minimap_tex: TextureRect
var _minimap_overlay: _MinimapCanvas
var _hp_trail_bar: ProgressBar
var _hp_bar: ProgressBar
var _hp_fill_style: StyleBoxFlat
var _hp_trail_tween: Tween = null
var _last_hp_value: float = 100.0
var _stamina_bar: ProgressBar
var _partner_row: HBoxContainer
var _partner_lbl: Label
var _partner_hp_bar: ProgressBar
var _partner_fill_style: StyleBoxFlat
var _district_popup_panel: PanelContainer
var _district_popup_label: Label
var _district_popup_timer: float = 0.0
var _last_district_name: String = ""
var _money_highlight_timer: float = 0.0
var _pause_resume_btn: Button = null

# Верх-лево (FPS счётчик + Цель сюжетной миссии)
var _fps_label: Label
var _obj_box: VBoxContainer
var _obj_title: Label
var _obj_dist_label: Label
var _obj_desc: Label

# Низ-право (Frameless auto-hiding: оружие / спидометр)
var _weapon_hud_box: VBoxContainer
var _weapon_name_label: Label
var _ammo_label: Label
var _speed_box: VBoxContainer
var _speed_label: Label
var _speed_unit_label: Label

# Центр
var _crosshair_root: Control
var _cross_center_dot: ColorRect
var _cross_ticks: Array[ColorRect] = []
var _cross_ring: _ReticleRingControl
var _hitmarker_label: Label
var _prompt_panel: PanelContainer
var _prompt_key_lbl: Label
var _prompt_label: Label

# Верх-центр баннеры
var _radio_panel: PanelContainer
var _radio_label: Label
var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _robbery_panel: PanelContainer
var _robbery_label: Label
var _robbery_bar: ProgressBar
var _arrest_panel: PanelContainer
var _arrest_label: Label
var _arrest_bar: ProgressBar
var _notify_panel: PanelContainer
var _notify_label: Label

# Катсцена и субтитры
var _letterbox_top: ColorRect
var _letterbox_bot: ColorRect
var _letterbox_tween: Tween = null
var _hud_restore_tween: Tween = null
var _subtitle_panel: PanelContainer
var _subtitle_speaker: Label
var _subtitle_text: Label
var _skip_hint_panel: PanelContainer
var _skip_hint_label: Label
var _skip_progress_bar: ProgressBar

# Оверлей колеса оружия
var _weapon_wheel: WeaponWheelOverlay

# Фон и модалки
var _modal_backdrop: Control
var _modal_blur_bbc: BackBufferCopy
var _modal_blur_rect: ColorRect
var _sto_panel: PanelContainer
var _sto_car: Node3D = null
var _sto_garage_name: String = ""
var _sto_status_label: Label
var _sto_buttons_box: VBoxContainer

var _weapon_panel: PanelContainer
var _weapon_status_label: Label
var _weapon_list_box: VBoxContainer

var _pause_panel: PanelContainer
var _pause_weather_btn: Button
var _pause_quality_btn: Button
var _volume_value_labels: Dictionary = {}
var _wasted_panel: ColorRect
var _wasted_fade_rect: ColorRect
var _wasted_title_lbl: Label
var _wasted_sub_lbl: Label
var _victory_panel: PanelContainer

var _radio_timer: float = 0.0
var _banner_timer: float = 0.0
var _notify_timer: float = 0.0
var _hitmarker_timer: float = 0.0
var _blink_timer: float = 0.0
var _police_flash_timer: float = 0.0
var _wanted_blinking: bool = false
var _crosshair_spread: float = 8.0
var _weapon_hud_timer: float = WEAPON_HUD_AUTO_HIDE_SEC

var _local_custom_wp_active: bool = false
var _local_custom_wp_pos: Vector3 = Vector3.ZERO
var _low_hp_active: bool = false
var _low_hp_alert_cd: float = 0.0
var _minimap_refresh_accum: float = 0.085
var _mt_suffix: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	var threads := maxi(1, OS.get_processor_count())
	if ClassDB.class_exists("BarnaulNativeEngine"):
		_mt_suffix = "RUST %dT" % threads
	else:
		_mt_suffix = "MT %dT" % threads
	_build_ui()
	_connect_signals()
	GameManager.emit_all_hud()
	_sync_fps_visibility()
	_refresh_objective_visibility()


func _exit_tree() -> void:
	if Engine.time_scale != 1.0:
		Engine.time_scale = 1.0


func _connect_signals() -> void:
	GameManager.money_changed.connect(_on_money_changed)
	GameManager.hp_changed.connect(_on_hp_changed)
	GameManager.stamina_changed.connect(_on_stamina_changed)
	GameManager.wanted_level_changed.connect(_on_wanted_changed)
	GameManager.wanted_blinking_changed.connect(_on_wanted_blinking)
	if GameManager.has_signal("wanted_phase_changed"):
		GameManager.connect("wanted_phase_changed", _on_wanted_phase_changed)
	if GameManager.has_signal("wanted_traits_changed"):
		GameManager.connect("wanted_traits_changed", _on_wanted_traits_changed)
	if GameManager.has_signal("police_detection_changed"):
		GameManager.connect("police_detection_changed", _on_police_detection_changed)
	if GameManager.has_signal("lockdown_zone_changed"):
		GameManager.connect("lockdown_zone_changed", _on_lockdown_zone_changed)
	GameManager.weapon_changed.connect(_on_weapon_changed)
	GameManager.ammo_changed.connect(_on_ammo_changed)
	GameManager.interaction_prompt_changed.connect(_on_prompt_changed)
	GameManager.mission_objective_changed.connect(_on_objective_changed)
	GameManager.mission_banner_requested.connect(_on_mission_banner)
	GameManager.robbery_progress_changed.connect(_on_robbery_progress)
	GameManager.arrest_progress_changed.connect(_on_arrest_progress)
	GameManager.player_arrested.connect(_on_player_arrested)
	GameManager.shop_ui_requested.connect(_on_shop_ui_requested)
	GameManager.cutscene_started.connect(_on_cutscene_started)
	GameManager.cutscene_ended.connect(_on_cutscene_ended)
	GameManager.player_died.connect(_on_player_died)
	if GameManager.has_signal("player_damaged"):
		GameManager.connect("player_damaged", _on_player_damaged)
	if GameManager.has_signal("omon_deployed"):
		GameManager.connect("omon_deployed", _on_omon_deployed)
	GameManager.hitmarker_triggered.connect(_on_hitmarker)
	GameManager.speed_changed.connect(_on_speed_changed)
	GameManager.player_entered_car.connect(_on_entered_car)
	GameManager.player_exited_car.connect(_on_exited_car)
	GameManager.game_notification.connect(_on_game_notification)

	if GameManager.has_signal("search_zone_changed"):
		GameManager.connect("search_zone_changed", _on_search_zone_changed)
	if GameManager.has_signal("show_fps_changed"):
		GameManager.connect("show_fps_changed", _on_show_fps_changed)

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_signal("subtitle_changed"):
		vm.connect("subtitle_changed", _on_subtitle_changed)

	var rm := get_node_or_null("/root/RadioManager")
	if rm != null and rm.has_signal("station_changed"):
		rm.connect("station_changed", _on_radio_station_changed)

	var mm := get_node_or_null("/root/MissionManager")
	if mm != null and mm.has_signal("campaign_completed"):
		mm.connect("campaign_completed", _on_campaign_completed)

	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null:
		if wm.has_signal("weather_changed"):
			wm.connect("weather_changed", _on_weather_changed)
		if wm.has_signal("quality_changed"):
			wm.connect("quality_changed", _on_quality_changed)
	_sync_weather_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not GameManager.game_started or GameManager.in_cutscene:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_TAB or kc == KEY_Q or kc == KEY_1 or kc == KEY_2 or kc == KEY_3 or kc == KEY_4:
			_show_weapon_hud()
		if kc == KEY_ESCAPE:
			if is_instance_valid(_wasted_panel) and _wasted_panel.visible:
				get_viewport().set_input_as_handled()
				return
			if is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open:
				_weapon_wheel.close_wheel(false)
				get_viewport().set_input_as_handled()
			elif _sto_panel.visible or _weapon_panel.visible:
				_close_modals()
				get_viewport().set_input_as_handled()
			elif _victory_panel.visible:
				_victory_panel.visible = false
				_update_modal_backdrop()
				GameManager.set_ui_modal(false)
				get_viewport().set_input_as_handled()
			else:
				if _is_big_map_open():
					return
				_toggle_pause()
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var map_open := _is_big_map_open()
	if is_instance_valid(_root) and not GameManager.in_cutscene:
		var want_hud_vis := not map_open
		if _top_left_box.visible != (want_hud_vis and _top_left_box.get_child_count() > 0):
			_top_left_box.visible = want_hud_vis
			_top_right_box.visible = want_hud_vis
			_bottom_left_box.visible = want_hud_vis
			_bottom_right_box.visible = want_hud_vis
	if map_open:
		if is_instance_valid(_combat_overlay):
			_combat_overlay.visible = false
		if is_instance_valid(_waypoint_overlay):
			_waypoint_overlay.visible = false
		return
	elif not GameManager.in_cutscene and is_instance_valid(_combat_overlay) and not _combat_overlay.visible:
		_combat_overlay.visible = true
	_minimap_refresh_accum += delta
	if _minimap_refresh_accum >= 0.085:
		_minimap_refresh_accum = 0.0
		_update_minimap()
	_update_waypoint_overlay()
	_update_objective_distance()
	_update_buff_and_fps()
	_update_weapon_hud_autohide(delta)
	_update_crosshair(delta)
	_update_combat_feedback(delta)
	_update_timers(delta)
	_update_cutscene_skip_indicator(delta)


func _get_custom_waypoint() -> Dictionary:
	var gm_has_wp: Variant = GameManager.get("has_custom_waypoint")
	var gm_wp_pos: Variant = GameManager.get("custom_waypoint_pos")
	if bool(gm_has_wp) and gm_wp_pos is Vector3:
		return {"active": true, "pos": gm_wp_pos as Vector3}
	if _local_custom_wp_active:
		return {"active": true, "pos": _local_custom_wp_pos}
	return {"active": false, "pos": Vector3.ZERO}


func _update_waypoint_overlay() -> void:
	if not is_instance_valid(_waypoint_overlay):
		return
	if is_instance_valid(_partner_row):
		var prt := GameManager.partner_node as Node3D
		var show_prt := is_instance_valid(prt) and (int(prt.get("mode")) == 0 or int(prt.get("mode")) == 2 or int(prt.get("mode")) == 3)
		_partner_row.visible = show_prt and not GameManager.in_cutscene
		if show_prt:
			var phid := str(prt.get("hero_id"))
			var downed := bool(prt.get("is_downed"))
			var php := float(prt.get("hp"))
			var pmax := maxf(1.0, float(prt.get("max_hp")))
			_partner_hp_bar.max_value = pmax
			_partner_hp_bar.value = php
			_partner_lbl.text = ("%s !" % ("АЛЯ" if phid == "alya" else "ОЛЕГ")) if downed else ("АЛЯ" if phid == "alya" else "ОЛЕГ")
			if is_instance_valid(_partner_fill_style):
				if downed:
					_partner_fill_style.bg_color = Color(0.96, 0.24, 0.24, 0.95)
				elif phid == "alya":
					_partner_fill_style.bg_color = Color(0.98, 0.42, 0.72, 0.92)
				else:
					_partner_fill_style.bg_color = Color(0.32, 0.78, 0.98, 0.92)

	var custom_wp := _get_custom_waypoint()
	var custom_active: bool = bool(custom_wp["active"])
	var custom_pos: Vector3 = custom_wp["pos"] as Vector3
	var has_mission := GameManager.has_mission_target
	var show_wp := (
		GameManager.game_started
		and not GameManager.in_cutscene
		and not GameManager.ui_modal_open
		and (not is_instance_valid(_wasted_panel) or not _wasted_panel.visible)
		and (has_mission or custom_active)
	)
	_waypoint_overlay.visible = show_wp
	if not show_wp:
		return
	_waypoint_overlay.cam = get_viewport().get_camera_3d()
	_waypoint_overlay.player_pos = _get_player_pos()
	_waypoint_overlay.has_mission_target = has_mission
	_waypoint_overlay.mission_pos = GameManager.mission_objective_pos
	_waypoint_overlay.has_custom_waypoint = custom_active
	_waypoint_overlay.custom_pos = custom_pos
	_waypoint_overlay.queue_redraw()


func _update_objective_distance() -> void:
	if not is_instance_valid(_obj_dist_label):
		return
	if GameManager.has_mission_target:
		var dist_m := int(roundf(_get_player_pos().distance_to(GameManager.mission_objective_pos)))
		_obj_dist_label.text = "[%d м]" % dist_m
		_obj_dist_label.visible = true
	else:
		_obj_dist_label.text = ""
		_obj_dist_label.visible = false


func _update_minimap() -> void:
	if _minimap_tex.texture == null and is_instance_valid(GameManager.world_node):
		if GameManager.world_node.has_method("get_minimap_texture"):
			_minimap_tex.texture = GameManager.world_node.call("get_minimap_texture")

	var player_pos := _get_player_pos()
	var yaw := 0.0
	if is_instance_valid(GameManager.current_car):
		yaw = GameManager.current_car.rotation.y + PI
	elif is_instance_valid(GameManager.player_node):
		var vr := GameManager.player_node.get_node_or_null("VisualRoot") as Node3D
		if vr != null:
			yaw = vr.global_rotation.y

	if is_instance_valid(_partner_row):
		var prt := GameManager.partner_node as Node3D
		var show_prt := is_instance_valid(prt) and (int(prt.get("mode")) == 0 or int(prt.get("mode")) == 2 or int(prt.get("mode")) == 3)
		_partner_row.visible = show_prt and not GameManager.in_cutscene
		if show_prt:
			var phid := str(prt.get("hero_id"))
			var downed := bool(prt.get("is_downed"))
			var php := float(prt.get("hp"))
			var pmax := maxf(1.0, float(prt.get("max_hp")))
			_partner_hp_bar.max_value = pmax
			_partner_hp_bar.value = php
			_partner_lbl.text = ("%s !" % ("АЛЯ" if phid == "alya" else "ОЛЕГ")) if downed else ("АЛЯ" if phid == "alya" else "ОЛЕГ")
			if is_instance_valid(_partner_fill_style):
				if downed:
					_partner_fill_style.bg_color = Color(0.96, 0.24, 0.24, 0.95)
				elif phid == "alya":
					_partner_fill_style.bg_color = Color(0.98, 0.42, 0.72, 0.92)
				else:
					_partner_fill_style.bg_color = Color(0.32, 0.78, 0.98, 0.92)

	var custom_wp := _get_custom_waypoint()
	var custom_active: bool = bool(custom_wp["active"])
	var custom_pos: Vector3 = custom_wp["pos"] as Vector3

	if is_instance_valid(_minimap_overlay):
		_minimap_overlay.player_pos = player_pos
		_minimap_overlay.player_yaw = yaw
		_minimap_overlay.has_mission_target = GameManager.has_mission_target
		_minimap_overlay.mission_target_pos = GameManager.mission_objective_pos
		_minimap_overlay.has_custom_waypoint = custom_active
		_minimap_overlay.custom_waypoint_pos = custom_pos
		_minimap_overlay.police_flash_phase = ((Time.get_ticks_msec() / 220) % 2) == 0

		var enemies_xz := PackedVector2Array()
		for n in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(n) and n is Node3D and n.get("is_dead") != true:
				var p := (n as Node3D).global_position
				enemies_xz.append(Vector2(p.x, p.z))
		_minimap_overlay.enemy_positions = enemies_xz

		var police_xz := PackedVector2Array()
		for n in get_tree().get_nodes_in_group("police"):
			if is_instance_valid(n) and n is Node3D and n.get("is_dead") != true:
				var p := (n as Node3D).global_position
				police_xz.append(Vector2(p.x, p.z))
		_minimap_overlay.police_positions = police_xz

		var police_cars_xz := PackedVector2Array()
		for n in get_tree().get_nodes_in_group("vehicles"):
			if is_instance_valid(n) and n is Node3D and n.get("has_siren") == true and n.get("is_destroyed") != true:
				var p := (n as Node3D).global_position
				police_cars_xz.append(Vector2(p.x, p.z))
		_minimap_overlay.police_car_positions = police_cars_xz

		var police_helis_xz := PackedVector2Array()
		for n in get_tree().get_nodes_in_group("police_helicopters"):
			if is_instance_valid(n) and n is Node3D:
				var p := (n as Node3D).global_position
				police_helis_xz.append(Vector2(p.x, p.z))
		_minimap_overlay.police_heli_positions = police_helis_xz

		var home_car := GameManager.player_home_car
		if is_instance_valid(home_car) and home_car.get("is_destroyed") != true and home_car != GameManager.current_car:
			_minimap_overlay.has_home_car = true
			_minimap_overlay.home_car_pos = Vector2(home_car.global_position.x, home_car.global_position.z)
		else:
			_minimap_overlay.has_home_car = false

		var has_mcar := false
		var mcar_pos := Vector2.ZERO
		var mm := get_node_or_null("/root/MissionManager")
		if mm != null:
			var mcar_var: Variant = mm.get("_mission_car")
			if mcar_var is Node3D and is_instance_valid(mcar_var):
				var mcar := mcar_var as Node3D
				if mcar.get("is_destroyed") != true and mcar != GameManager.current_car and mcar != home_car:
					has_mcar = true
					mcar_pos = Vector2(mcar.global_position.x, mcar.global_position.z)
		_minimap_overlay.has_mission_car = has_mcar
		_minimap_overlay.mission_car_pos = mcar_pos

		var pois: Array = []
		var max_poi_d2 := 145.0 * 145.0
		var p2 := Vector2(player_pos.x, player_pos.z)
		for spec in [
			{"group": "sto_garages", "col": Color(0.98, 0.66, 0.16, 0.88)},
			{"group": "weapon_shops", "col": Color(0.36, 0.72, 1.0, 0.88)},
			{"group": "food_kiosks", "col": Color(0.34, 0.90, 0.46, 0.84)},
			{"group": "robbery_zones", "col": Color(0.96, 0.34, 0.30, 0.80)},
		]:
			for n in get_tree().get_nodes_in_group(spec["group"]):
				if is_instance_valid(n) and n is Node3D:
					var gp := (n as Node3D).global_position
					var pt := Vector2(gp.x, gp.z)
					if p2.distance_squared_to(pt) <= max_poi_d2:
						pois.append({"pos": pt, "col": spec["col"]})
		_minimap_overlay.poi_markers = pois

		# Активная зона поиска и зона красного оцепления (GTA 6 Lockdown)
		var sz_active := bool(GameManager.get("search_zone_active"))
		var sz_center_var: Variant = GameManager.get("search_zone_center")
		var sz_radius_var: Variant = GameManager.get("search_zone_radius")
		_minimap_overlay.search_zone_active = sz_active
		_minimap_overlay.search_zone_center = sz_center_var as Vector3 if sz_center_var is Vector3 else Vector3.ZERO
		_minimap_overlay.search_zone_radius = float(sz_radius_var) if sz_radius_var != null else 120.0

		var ld_active := bool(GameManager.get("lockdown_zone_active"))
		var ld_center_var: Variant = GameManager.get("lockdown_zone_center")
		var ld_radius_var: Variant = GameManager.get("lockdown_zone_radius")
		_minimap_overlay.lockdown_zone_active = ld_active
		_minimap_overlay.lockdown_zone_center = ld_center_var as Vector3 if ld_center_var is Vector3 else Vector3.ZERO
		_minimap_overlay.lockdown_zone_radius = float(ld_radius_var) if ld_radius_var != null else 160.0
		var rb_arr: Array[Dictionary] = []
		if GameManager.wanted_level > 0:
			var spawner := get_tree().get_first_node_in_group("police_spawner")
			if spawner != null and spawner.has_method("get_active_roadblocks"):
				for r_v in spawner.call("get_active_roadblocks"):
					if r_v is Dictionary:
						rb_arr.append(r_v as Dictionary)
		_minimap_overlay.police_roadblocks = rb_arr

		# Конусы обзора полиции в фазах поиска и оцепления (тактический стелс как в GTA 6)
		var cones: Array[Dictionary] = []
		if GameManager.wanted_level > 0 and GameManager.wanted_phase != GameManager.WantedPhase.ACTIVE_PURSUIT:
			for n in get_tree().get_nodes_in_group("police"):
				if is_instance_valid(n) and n is Node3D and n.get("is_dead") != true:
					var nd := n as Node3D
					var p3 := nd.global_position
					if Vector2(p3.x, p3.z).distance_squared_to(p2) <= 155.0 * 155.0:
						var fwd3 := -nd.global_transform.basis.z
						var d2 := Vector2(fwd3.x, fwd3.z)
						if d2.length_squared() > 0.001:
							cones.append({"pos": Vector2(p3.x, p3.z), "dir": d2.normalized(), "range": 38.0, "half_ang": 0.62})
			for n in get_tree().get_nodes_in_group("vehicles"):
				if is_instance_valid(n) and n is Node3D and n.get("has_siren") == true and n.get("is_destroyed") != true:
					var nd := n as Node3D
					var p3 := nd.global_position
					if Vector2(p3.x, p3.z).distance_squared_to(p2) <= 165.0 * 165.0:
						var fwd3 := nd.global_transform.basis.z
						var d2 := Vector2(fwd3.x, fwd3.z)
						if d2.length_squared() > 0.001:
							cones.append({"pos": Vector2(p3.x, p3.z), "dir": d2.normalized(), "range": 62.0, "half_ang": 0.68})
		_minimap_overlay.police_vision_cones = cones

		_minimap_overlay.queue_redraw()


func _update_buff_and_fps() -> void:
	if is_instance_valid(_buff_label):
		if GameManager.speed_buff_timer > 0.0:
			_buff_label.visible = true
			_buff_label.text = "УСКОРЕНИЕ  %dс" % int(ceilf(GameManager.speed_buff_timer))
		else:
			_buff_label.visible = false
	if is_instance_valid(_fps_label):
		var want_fps := bool(GameManager.get("show_fps"))
		_fps_label.visible = want_fps and not GameManager.in_cutscene
		if _fps_label.visible:
			_fps_label.text = "%d FPS  •  %s" % [int(Engine.get_frames_per_second()), _mt_suffix]
	# Проверка смены района для плавного титра «РАЙОН • 07:40»
	if GameManager.game_started and not GameManager.in_cutscene and is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_district_name"):
		var cur_d := str(GameManager.world_node.call("get_district_name", _get_player_pos()))
		if cur_d != "" and cur_d != _last_district_name:
			var had_prev := _last_district_name != ""
			_last_district_name = cur_d
			if had_prev:
				_show_district_popup(cur_d)


func _show_weapon_hud(duration: float = WEAPON_HUD_AUTO_HIDE_SEC) -> void:
	if GameManager.in_cutscene:
		if is_instance_valid(_weapon_hud_box):
			_weapon_hud_box.visible = false
		return
	_weapon_hud_timer = maxf(_weapon_hud_timer, duration)
	if is_instance_valid(_weapon_hud_box) and (GameManager.current_car == null or GameManager.is_drive_by_active):
		_weapon_hud_box.visible = true


func _update_weapon_hud_autohide(delta: float) -> void:
	if not is_instance_valid(_weapon_hud_box):
		return
	if GameManager.in_cutscene or (GameManager.current_car != null and not GameManager.is_drive_by_active):
		_weapon_hud_box.visible = false
		return
	var wheel_open := is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open
	if GameManager.is_drive_by_active or wheel_open or Input.is_action_pressed("aim") or Input.is_action_pressed("fire"):
		_weapon_hud_timer = WEAPON_HUD_AUTO_HIDE_SEC
		_weapon_hud_box.visible = true
	elif _weapon_hud_timer > 0.0:
		_weapon_hud_timer = maxf(0.0, _weapon_hud_timer - delta)

	var target_alpha := 1.0 if _weapon_hud_timer > 0.0 else 0.0
	_weapon_hud_box.modulate.a = lerpf(_weapon_hud_box.modulate.a, target_alpha, clampf(delta * 8.0, 0.0, 1.0))
	if target_alpha == 0.0 and _weapon_hud_box.modulate.a < 0.02:
		_weapon_hud_box.modulate.a = 0.0
		_weapon_hud_box.visible = false
	elif target_alpha > 0.0:
		_weapon_hud_box.visible = true


func _update_crosshair(delta: float) -> void:
	var wheel_open := is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open
	if wheel_open and _prompt_panel.visible:
		_prompt_panel.visible = false
	# Фаза 6 + GTA 6 настройки формы прицела (0=Точка, 1=Крест, 2=Динамический, 3=Выкл)
	var has_firearm := GameManager.current_weapon_id != "fists"
	var r_style := clampi(int(GameManager.get("reticle_style")), 0, 3)
	var can_aim_now := GameManager.current_car == null or GameManager.is_drive_by_active
	var show_cross := has_firearm and r_style != 3 and GameManager.game_started and not GameManager.in_cutscene and not GameManager.ui_modal_open and not wheel_open and can_aim_now and GameManager.hp > 0.0
	_crosshair_root.visible = show_cross
	if not show_cross:
		return

	# Живой прицел следует за реальным стволом (MuzzlePoint + отдача)
	var vp_center := get_viewport().get_visible_rect().size * 0.5
	var target_pos := vp_center
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("get_live_crosshair_pos"):
		target_pos = GameManager.player_node.call("get_live_crosshair_pos") as Vector2
	_crosshair_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_crosshair_root.position = _crosshair_root.position.lerp(target_pos, minf(1.0, 22.0 * delta))

	var target_spread := 8.0
	if Input.is_action_pressed("aim"):
		target_spread = 4.5
	elif Input.is_action_pressed("move_forward") or Input.is_action_pressed("move_backward") or Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right"):
		target_spread = 14.0
	if Input.is_action_pressed("fire"):
		target_spread += 7.0
	_crosshair_spread = lerpf(_crosshair_spread, target_spread, 14.0 * delta)
	var s := _crosshair_spread
	var show_ticks := (r_style == 1 or r_style == 2)
	for tick in _cross_ticks:
		tick.visible = show_ticks
	if is_instance_valid(_cross_center_dot):
		_cross_center_dot.visible = true
		var dot_sz := 3.0 if r_style == 0 else 2.0
		_cross_center_dot.size = Vector2(dot_sz, dot_sz)
		_cross_center_dot.position = Vector2(-dot_sz * 0.5, -dot_sz * 0.5)
	if show_ticks:
		_cross_ticks[0].position = Vector2(-1.0, -s - 7.0)
		_cross_ticks[1].position = Vector2(-1.0, s)
		_cross_ticks[2].position = Vector2(-s - 7.0, -1.0)
		_cross_ticks[3].position = Vector2(s, -1.0)
	if is_instance_valid(_cross_ring):
		_cross_ring.visible = (r_style == 2)
		if _cross_ring.visible:
			_cross_ring.ring_radius = s + 4.0
			_cross_ring.queue_redraw()


func _update_timers(delta: float) -> void:
	if _radio_timer > 0.0:
		_radio_timer -= delta
		if _radio_timer <= 0.0:
			_fade_out_panel(_radio_panel)

	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_fade_out_panel(_banner_panel)

	if _notify_timer > 0.0:
		_notify_timer -= delta
		if _notify_timer <= 0.0:
			_fade_out_panel(_notify_panel)

	if _district_popup_timer > 0.0:
		_district_popup_timer -= delta
		if _district_popup_timer <= 0.0:
			_fade_out_panel(_district_popup_panel)

	if _money_highlight_timer > 0.0:
		_money_highlight_timer = maxf(0.0, _money_highlight_timer - delta)

	# Мягкое контекстное затухание верхнего-правого блока в спокойной обстановке
	if is_instance_valid(_top_right_box) and not GameManager.in_cutscene:
		var active_state := GameManager.wanted_level > 0 or _money_highlight_timer > 0.0 or GameManager.speed_buff_timer > 0.0 or GameManager.current_car != null
		var target_tr_a := 1.0 if active_state else 0.52
		_top_right_box.modulate.a = lerpf(_top_right_box.modulate.a, target_tr_a, clampf(delta * 4.0, 0.0, 1.0))

	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0:
			_hitmarker_label.visible = false

	if GameManager.wanted_level > 0:
		if is_instance_valid(_stars_row) and not _stars_row.visible:
			_stars_row.visible = true
		if is_instance_valid(_wanted_traits_icons):
			_wanted_traits_icons.traits = GameManager.wanted_traits
			_wanted_traits_icons.queue_redraw()
		_police_flash_timer += delta * 4.4
		var phase := sin(_police_flash_timer * PI) > 0.0
		var flash_col := COL_CRIMSON if phase else COL_POLICE_BLUE
		var w_phase := int(GameManager.wanted_phase)
		var alpha_val := 1.0
		if w_phase == GameManager.WantedPhase.ACTIVE_SEARCH:
			_blink_timer += delta * 5.2
			alpha_val = 1.0 if sin(_blink_timer * PI) > 0.0 else 0.30
		elif w_phase == GameManager.WantedPhase.LOCKDOWN_PATROL:
			alpha_val = 0.56 + 0.14 * sin(_police_flash_timer * 0.9)
		elif _wanted_blinking:
			_blink_timer += delta * 5.5
			alpha_val = 1.0 if sin(_blink_timer * PI) > 0.0 else 0.25

		for i in range(_stars_labels.size()):
			var active := i < GameManager.wanted_level
			_stars_labels[i].visible = active
			if active:
				if w_phase == GameManager.WantedPhase.ACTIVE_PURSUIT or GameManager.police_seeing_player:
					_stars_labels[i].text = "★"
					_stars_labels[i].add_theme_color_override("font_color", Color(0.97, 0.97, 0.99) if phase else flash_col)
				elif w_phase == GameManager.WantedPhase.ACTIVE_SEARCH:
					_stars_labels[i].text = "★"
					_stars_labels[i].add_theme_color_override("font_color", COL_AMBER if phase else Color(0.95, 0.95, 0.97))
				else:
					# Фаза 3: Оцепление — звёзды полупрозрачные контурные
					_stars_labels[i].text = "☆"
					_stars_labels[i].add_theme_color_override("font_color", Color(0.92, 0.36, 0.34))
				_stars_labels[i].modulate.a = alpha_val

		if is_instance_valid(_wanted_status_label):
			_wanted_status_label.visible = true
			if w_phase == GameManager.WantedPhase.ACTIVE_PURSUIT or GameManager.police_seeing_player:
				if GameManager.wanted_level >= 4:
					_wanted_status_label.text = "ОМОН • ШТУРМ"
				else:
					_wanted_status_label.text = "ПОГОНЯ" if GameManager.wanted_level < 3 else "ПЕРЕХВАТ"
				_wanted_status_label.add_theme_color_override("font_color", flash_col)
				_wanted_status_label.modulate.a = 1.0
			elif w_phase == GameManager.WantedPhase.ACTIVE_SEARCH:
				var rem_sec := maxi(1, int(ceilf(GameManager.wanted_phase_timer)))
				_wanted_status_label.text = "АКТИВНЫЙ ПОИСК  %dс" % rem_sec
				_wanted_status_label.add_theme_color_override("font_color", COL_AMBER)
				_wanted_status_label.modulate.a = 1.0 if sin(_police_flash_timer * PI) > -0.2 else 0.50
			else:
				var rem_total := maxi(1, int(ceilf(GameManager.wanted_phase_timer)))
				var mins := int(rem_total / 60)
				var secs := rem_total % 60
				_wanted_status_label.text = "ОЦЕПЛЕНИЕ  %d:%02d" % [mins, secs]
				_wanted_status_label.add_theme_color_override("font_color", Color(0.92, 0.34, 0.32))
				_wanted_status_label.modulate.a = 0.85
	else:
		if is_instance_valid(_stars_row) and _stars_row.visible:
			_stars_row.visible = false
		if is_instance_valid(_wanted_status_label) and _wanted_status_label.visible:
			_wanted_status_label.visible = false


func _get_player_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return Vector3.ZERO


# ==============================================================================
# ПОСТРОЕНИЕ UI И СТИЛИ СТЕКЛА (GTA VI MINIMALIST GLASS)
# ==============================================================================
func _build_ui() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiGlass.get_shared_theme()
	add_child(_root)

	_combat_overlay = _CombatFeedbackOverlay.new()
	_combat_overlay.name = "CombatFeedbackOverlay"
	_combat_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combat_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_combat_overlay)

	_waypoint_overlay = _WaypointOverlay.new()
	_waypoint_overlay.name = "WaypointOverlay3D"
	_waypoint_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_waypoint_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waypoint_overlay.visible = false
	_root.add_child(_waypoint_overlay)

	_build_minimap()
	_build_top_left_objective()
	_build_top_right()
	_build_bottom_right()
	_build_center_and_banners()
	_build_cutscene_overlay()

	_build_modal_backdrop()
	_build_sto_modal()
	_build_weapon_modal()
	_build_pause_modal()
	_build_wasted_and_victory()

	_weapon_wheel = WEAPON_WHEEL_SCRIPT.new()
	_weapon_wheel.set_blocking_check(_has_blocking_modal_for_wheel)
	_root.add_child(_weapon_wheel)


func _make_glass_style(
	bg: Color = GLASS_BG,
	border: Color = GLASS_BORDER,
	radius: int = 2,
	border_w: int = 1,
	margin: int = 10,
	_shadow_sz: int = 0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(clampi(radius, 0, 2))
	sb.set_content_margin_all(margin)
	return sb


func _attach_glass_blur(_target: Control) -> void:
	_modal_blur_bbc = null
	_modal_blur_rect = null


func _style_glass_button(btn: Button, accent: Color = COL_AMBER, margin: int = 8) -> void:
	UiGlass.style_glass_button(btn, accent, false)
	for st_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := btn.get_theme_stylebox(st_name)
		if sb is StyleBoxFlat:
			var flat := sb as StyleBoxFlat
			flat.content_margin_top = float(margin)
			flat.content_margin_bottom = float(margin)
	_wire_button_sfx(btn)


func _wire_button_sfx(btn: Button) -> void:
	if not btn.mouse_entered.is_connected(_on_ui_btn_hover):
		btn.mouse_entered.connect(_on_ui_btn_hover)
	if not btn.pressed.is_connected(_on_ui_btn_click):
		btn.pressed.connect(_on_ui_btn_click)


func _on_ui_btn_hover() -> void:
	_play_ui_sfx("ui_hover", -8.0, 1.06)


func _on_ui_btn_click() -> void:
	_play_ui_sfx("ui_click", -5.0, 1.02)


func _play_ui_sfx(sfx_name: String, vol: float = -4.0, pitch: float = 1.0) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", sfx_name, vol, pitch)


func _tween_modal_open(panel: Control) -> void:
	panel.modulate.a = 0.0
	var base_top := panel.offset_top
	panel.offset_top = base_top + 10.0
	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.24)
	tw.tween_property(panel, "offset_top", base_top, 0.24)


func _fade_in_panel(panel: Control, duration: float = 0.22) -> void:
	if not is_instance_valid(panel):
		return
	panel.visible = true
	panel.modulate.a = 0.0
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, duration)


func _fade_out_panel(panel: Control, duration: float = 0.22) -> void:
	if not is_instance_valid(panel) or not panel.visible:
		return
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 0.0, duration)
	tw.tween_callback(func() -> void:
		if is_instance_valid(panel):
			panel.visible = false
	)


func _show_district_popup(district_name: String) -> void:
	if not is_instance_valid(_district_popup_panel) or not is_instance_valid(_district_popup_label):
		return
	var wm := get_node_or_null("/root/WeatherManager")
	var clock_str := str(wm.call("get_formatted_time")) if (wm != null and wm.has_method("get_formatted_time")) else "18:30"
	_district_popup_label.text = "%s  •  %s" % [district_name.to_upper(), clock_str]
	_fade_in_panel(_district_popup_panel, 0.26)
	_district_popup_timer = 3.2


func _apply_neon_shadow(lbl: Label, shadow_col: Color = Color(0.0, 0.0, 0.0, 0.78), offset_y: int = 1, outline_sz: int = 2) -> void:
	lbl.add_theme_color_override("font_shadow_color", shadow_col)
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", offset_y)
	lbl.add_theme_constant_override("shadow_outline_size", mini(outline_sz, 2))


# ------------------------------------------------------------------------------
# НИЗ-ЛЕВО: Минималистичный радар 204x136 + полоса HP (с trailing damage) и Stamina
# ------------------------------------------------------------------------------
func _build_minimap() -> void:
	_bottom_left_box = VBoxContainer.new()
	_bottom_left_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_bottom_left_box.offset_left = 24.0
	_bottom_left_box.offset_top = -(MINIMAP_H + 14.0 + 24.0)
	_bottom_left_box.offset_right = 24.0 + MINIMAP_W
	_bottom_left_box.offset_bottom = -24.0
	_bottom_left_box.add_theme_constant_override("separation", 5)
	_root.add_child(_bottom_left_box)

	_minimap_panel = PanelContainer.new()
	_minimap_panel.custom_minimum_size = Vector2(MINIMAP_W, MINIMAP_H)
	_minimap_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var mm_sb := StyleBoxFlat.new()
	mm_sb.bg_color = Color(0.055, 0.062, 0.082, 0.90)
	mm_sb.set_border_width_all(1)
	mm_sb.border_color = Color(1.0, 1.0, 1.0, 0.22)
	mm_sb.set_corner_radius_all(4)
	_minimap_panel.add_theme_stylebox_override("panel", mm_sb)
	_bottom_left_box.add_child(_minimap_panel)

	var map_holder := Control.new()
	map_holder.custom_minimum_size = Vector2(MINIMAP_W, MINIMAP_H)
	map_holder.clip_contents = true
	_minimap_panel.add_child(map_holder)

	_minimap_tex = TextureRect.new()
	_minimap_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_minimap_tex.visible = false
	map_holder.add_child(_minimap_tex)

	_minimap_overlay = _MinimapCanvas.new()
	_minimap_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_minimap_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_holder.add_child(_minimap_overlay)

	# Минималистичные тонкие (5px) полосы GTA 6 прямо под картой: HP (чистый белый / алый урон) + Stamina (коралл/синий)
	var bars_row := HBoxContainer.new()
	bars_row.custom_minimum_size = Vector2(MINIMAP_W, 5.0)
	bars_row.add_theme_constant_override("separation", 4)
	_bottom_left_box.add_child(bars_row)

	var hp_stack := Control.new()
	hp_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_stack.size_flags_stretch_ratio = 1.55
	hp_stack.custom_minimum_size = Vector2(0.0, 5.0)
	bars_row.add_child(hp_stack)

	var hp_bg := StyleBoxFlat.new()
	hp_bg.bg_color = Color(0.06, 0.068, 0.09, 0.86)
	hp_bg.set_border_width_all(0)
	hp_bg.set_corner_radius_all(2)

	var hp_trail_fill := StyleBoxFlat.new()
	hp_trail_fill.bg_color = Color(0.95, 0.34, 0.50, 0.85)
	hp_trail_fill.set_border_width_all(0)
	hp_trail_fill.set_corner_radius_all(2)

	_hp_trail_bar = ProgressBar.new()
	_hp_trail_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_trail_bar.max_value = 100.0
	_hp_trail_bar.value = 100.0
	_hp_trail_bar.show_percentage = false
	_hp_trail_bar.add_theme_stylebox_override("background", hp_bg)
	_hp_trail_bar.add_theme_stylebox_override("fill", hp_trail_fill)
	hp_stack.add_child(_hp_trail_bar)

	_hp_bar = ProgressBar.new()
	_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_fill_style = StyleBoxFlat.new()
	_hp_fill_style.bg_color = Color(0.96, 0.97, 0.99, 0.98)
	_hp_fill_style.set_border_width_all(0)
	_hp_fill_style.set_corner_radius_all(2)
	_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_hp_bar.add_theme_stylebox_override("fill", _hp_fill_style)
	hp_stack.add_child(_hp_bar)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stamina_bar.size_flags_stretch_ratio = 1.0
	_stamina_bar.custom_minimum_size = Vector2(0.0, 5.0)
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	var st_bg := StyleBoxFlat.new()
	st_bg.bg_color = Color(0.06, 0.068, 0.09, 0.86)
	st_bg.set_border_width_all(0)
	st_bg.set_corner_radius_all(2)
	var st_fill := StyleBoxFlat.new()
	st_fill.bg_color = Color(0.36, 0.72, 0.98, 0.92)
	st_fill.set_border_width_all(0)
	st_fill.set_corner_radius_all(2)
	_stamina_bar.add_theme_stylebox_override("background", st_bg)
	_stamina_bar.add_theme_stylebox_override("fill", st_fill)
	bars_row.add_child(_stamina_bar)

	# Компактный индикатор здоровья напарника (Аля / Олег), виден только при совместном боевом выходе
	_partner_row = HBoxContainer.new()
	_partner_row.custom_minimum_size = Vector2(MINIMAP_W, 13.0)
	_partner_row.add_theme_constant_override("separation", 6)
	_partner_row.visible = false
	_bottom_left_box.add_child(_partner_row)

	_partner_lbl = Label.new()
	_partner_lbl.text = "АЛЯ"
	_partner_lbl.add_theme_font_size_override("font_size", 10)
	_partner_lbl.add_theme_color_override("font_color", Color(0.98, 0.42, 0.72, 0.95))
	_partner_row.add_child(_partner_lbl)

	_partner_hp_bar = ProgressBar.new()
	_partner_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_partner_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_partner_hp_bar.custom_minimum_size = Vector2(0.0, 4.0)
	_partner_hp_bar.max_value = 120.0
	_partner_hp_bar.value = 120.0
	_partner_hp_bar.show_percentage = false
	_partner_fill_style = StyleBoxFlat.new()
	_partner_fill_style.bg_color = Color(0.98, 0.42, 0.72, 0.92)
	_partner_fill_style.set_border_width_all(0)
	_partner_fill_style.set_corner_radius_all(2)
	_partner_hp_bar.add_theme_stylebox_override("background", st_bg)
	_partner_hp_bar.add_theme_stylebox_override("fill", _partner_fill_style)
	_partner_row.add_child(_partner_hp_bar)


# ------------------------------------------------------------------------------
# ВЕРХ-ЛЕВО: Опциональный FPS + Безрамочная цель сюжетной миссии
# ------------------------------------------------------------------------------
func _build_top_left_objective() -> void:
	_top_left_box = VBoxContainer.new()
	_top_left_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_top_left_box.offset_left = 24.0
	_top_left_box.offset_top = 18.0
	_top_left_box.offset_right = 400.0
	_top_left_box.offset_bottom = 148.0
	_top_left_box.add_theme_constant_override("separation", 4)
	_top_left_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_top_left_box)

	_fps_label = Label.new()
	_fps_label.text = "60 FPS"
	_fps_label.visible = false
	_fps_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_fps_label.add_theme_font_size_override("font_size", 11)
	_fps_label.add_theme_color_override("font_color", COL_MUTED)
	_apply_neon_shadow(_fps_label, Color(0.0, 0.0, 0.0, 0.78), 1, 2)
	_top_left_box.add_child(_fps_label)

	_obj_box = VBoxContainer.new()
	_obj_box.visible = false
	_obj_box.add_theme_constant_override("separation", 2)
	_obj_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_left_box.add_child(_obj_box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	_obj_box.add_child(title_row)

	_obj_title = Label.new()
	_obj_title.text = ""
	_obj_title.add_theme_font_size_override("font_size", 13)
	_obj_title.add_theme_color_override("font_color", COL_AMBER)
	_apply_neon_shadow(_obj_title, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	title_row.add_child(_obj_title)

	_obj_dist_label = Label.new()
	_obj_dist_label.text = ""
	_obj_dist_label.visible = false
	_obj_dist_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_obj_dist_label.add_theme_font_size_override("font_size", 12)
	_obj_dist_label.add_theme_color_override("font_color", COL_MUTED)
	_apply_neon_shadow(_obj_dist_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	title_row.add_child(_obj_dist_label)

	_obj_desc = Label.new()
	_obj_desc.text = ""
	_obj_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj_desc.add_theme_font_size_override("font_size", 14)
	_obj_desc.add_theme_color_override("font_color", COL_TEXT)
	_apply_neon_shadow(_obj_desc, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	_obj_box.add_child(_obj_desc)


# ------------------------------------------------------------------------------
# ВЕРХ-ПРАВО: Деньги (моноширинный шрифт) + индикатор розыска (только при розыске)
# ------------------------------------------------------------------------------
func _build_top_right() -> void:
	var vbox := VBoxContainer.new()
	_top_right_box = vbox
	vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	vbox.offset_left = -320.0
	vbox.offset_top = 18.0
	vbox.offset_right = -24.0
	vbox.offset_bottom = 170.0
	vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	vbox.add_theme_constant_override("separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(vbox)

	_money_label = Label.new()
	_money_label.text = "500 ₽"
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_money_label.add_theme_font_size_override("font_size", 28)
	_money_label.add_theme_color_override("font_color", COL_TEXT)
	_apply_neon_shadow(_money_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	vbox.add_child(_money_label)

	_stars_row = HBoxContainer.new()
	_stars_row.visible = false
	_stars_row.alignment = BoxContainer.ALIGNMENT_END
	_stars_row.add_theme_constant_override("separation", 6)
	vbox.add_child(_stars_row)

	# Иконки примет подозреваемого (GTA 6: машина, оружие, убийство — слева от звёзд)
	_wanted_traits_icons = _WantedTraitsIcons.new()
	_wanted_traits_icons.custom_minimum_size = Vector2(96.0, 24.0)
	_wanted_traits_icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wanted_traits_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars_row.add_child(_wanted_traits_icons)

	for i in range(4):
		var st := Label.new()
		st.text = "★"
		st.visible = false
		st.add_theme_font_size_override("font_size", 20)
		st.add_theme_color_override("font_color", COL_CRIMSON)
		_apply_neon_shadow(st, Color(0.0, 0.0, 0.0, 0.85), 1, 2)
		_stars_row.add_child(st)
		_stars_labels.append(st)

	_wanted_status_label = Label.new()
	_wanted_status_label.text = ""
	_wanted_status_label.visible = false
	_wanted_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wanted_status_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_wanted_status_label.add_theme_font_size_override("font_size", 11)
	_wanted_status_label.add_theme_color_override("font_color", COL_AMBER)
	_apply_neon_shadow(_wanted_status_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	vbox.add_child(_wanted_status_label)

	_buff_label = Label.new()
	_buff_label.visible = false
	_buff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_buff_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_buff_label.add_theme_font_size_override("font_size", 12)
	_buff_label.add_theme_color_override("font_color", COL_AMBER)
	_apply_neon_shadow(_buff_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	vbox.add_child(_buff_label)


# ------------------------------------------------------------------------------
# НИЗ-ПРАВО: Безрамочные авто-скрываемые элементы (Спидометр в авто / Оружие пешком)
# ------------------------------------------------------------------------------
func _build_bottom_right() -> void:
	var vbox := VBoxContainer.new()
	_bottom_right_box = vbox
	vbox.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	vbox.offset_left = -280.0
	vbox.offset_top = -120.0
	vbox.offset_right = -24.0
	vbox.offset_bottom = -24.0
	vbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_theme_constant_override("separation", 2)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(vbox)

	# Спидометр — ТОЛЬКО в машине, строгие моноширинные цифры
	_speed_box = VBoxContainer.new()
	_speed_box.visible = false
	_speed_box.alignment = BoxContainer.ALIGNMENT_END
	_speed_box.add_theme_constant_override("separation", -4)
	vbox.add_child(_speed_box)

	_speed_label = Label.new()
	_speed_label.text = "0"
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_speed_label.add_theme_font_size_override("font_size", 42)
	_speed_label.add_theme_color_override("font_color", COL_TEXT)
	_apply_neon_shadow(_speed_label, Color(0.0, 0.0, 0.0, 0.85), 1, 2)
	_speed_box.add_child(_speed_label)

	_speed_unit_label = Label.new()
	_speed_unit_label.text = "КМ/Ч"
	_speed_unit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_unit_label.add_theme_font_size_override("font_size", 11)
	_speed_unit_label.add_theme_color_override("font_color", COL_MUTED)
	_apply_neon_shadow(_speed_unit_label, Color(0.0, 0.0, 0.0, 0.80), 1, 2)
	_speed_box.add_child(_speed_unit_label)

	# Оружие / патроны — без рамок, авто-скрытие через 4с спокойной ходьбы
	_weapon_hud_box = VBoxContainer.new()
	_weapon_hud_box.alignment = BoxContainer.ALIGNMENT_END
	_weapon_hud_box.add_theme_constant_override("separation", 1)
	vbox.add_child(_weapon_hud_box)

	_weapon_name_label = Label.new()
	_weapon_name_label.text = "КУЛАКИ"
	_weapon_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_name_label.add_theme_font_size_override("font_size", 12)
	_weapon_name_label.add_theme_color_override("font_color", COL_MUTED)
	_apply_neon_shadow(_weapon_name_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	_weapon_hud_box.add_child(_weapon_name_label)

	_ammo_label = Label.new()
	_ammo_label.text = "Ближний бой"
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_ammo_label.add_theme_font_size_override("font_size", 22)
	_ammo_label.add_theme_color_override("font_color", COL_TEXT)
	_apply_neon_shadow(_ammo_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	_weapon_hud_box.add_child(_ammo_label)


# ------------------------------------------------------------------------------
# ЦЕНТР И ВЕРХ-ЦЕНТР ПИЛЮЛИ
# ------------------------------------------------------------------------------
func _build_center_and_banners() -> void:
	_crosshair_root = Control.new()
	_crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_crosshair_root)

	_cross_center_dot = ColorRect.new()
	_cross_center_dot.size = Vector2(2.0, 2.0)
	_cross_center_dot.position = Vector2(-1.0, -1.0)
	_cross_center_dot.color = Color(1.0, 1.0, 1.0, 0.90)
	_cross_center_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(_cross_center_dot)

	_cross_ring = _ReticleRingControl.new()
	_cross_ring.visible = false
	_cross_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(_cross_ring)

	var tick_sizes: Array[Vector2] = [Vector2(2, 7), Vector2(2, 7), Vector2(7, 2), Vector2(7, 2)]
	for sz: Vector2 in tick_sizes:
		var tick := ColorRect.new()
		tick.size = sz
		tick.color = Color(1.0, 1.0, 1.0, 0.90)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair_root.add_child(tick)
		_cross_ticks.append(tick)

	_hitmarker_label = Label.new()
	_hitmarker_label.text = "✕"
	_hitmarker_label.visible = false
	_hitmarker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hitmarker_label.set_anchors_preset(Control.PRESET_CENTER)
	_hitmarker_label.offset_left = -12.0
	_hitmarker_label.offset_top = -14.0
	_hitmarker_label.offset_right = 12.0
	_hitmarker_label.offset_bottom = 14.0
	_hitmarker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hitmarker_label.add_theme_font_size_override("font_size", 22)
	_root.add_child(_hitmarker_label)

	# Подсказка [E] — строгая тёмная подложка 2006 с янтарной клавишей
	_prompt_panel = PanelContainer.new()
	_prompt_panel.visible = false
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -220.0
	_prompt_panel.offset_top = -212.0
	_prompt_panel.offset_right = 220.0
	_prompt_panel.offset_bottom = -172.0
	_prompt_panel.add_theme_stylebox_override("panel", _make_glass_style(GLASS_BG, GLASS_BORDER, 2, 1, 8, 0))
	_root.add_child(_prompt_panel)

	var p_row := HBoxContainer.new()
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	p_row.add_theme_constant_override("separation", 8)
	_prompt_panel.add_child(p_row)

	var key_badge := PanelContainer.new()
	key_badge.add_theme_stylebox_override("panel", _make_glass_style(Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.16), Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.65), 1, 1, 4, 0))
	p_row.add_child(key_badge)

	_prompt_key_lbl = Label.new()
	_prompt_key_lbl.text = "E"
	_prompt_key_lbl.add_theme_font_override("font", UiGlass.get_mono_font())
	_prompt_key_lbl.add_theme_font_size_override("font_size", 12)
	_prompt_key_lbl.add_theme_color_override("font_color", COL_AMBER)
	key_badge.add_child(_prompt_key_lbl)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", COL_TEXT)
	_apply_neon_shadow(_prompt_label, Color(0.0, 0.0, 0.0, 0.8), 1, 2)
	p_row.add_child(_prompt_label)

	# Плашка смены района (например: «ПРОМЗОНА • 18:45») в минималистичном стиле GTA 6
	_district_popup_panel = PanelContainer.new()
	_district_popup_panel.visible = false
	_district_popup_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_district_popup_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_district_popup_panel.offset_left = 24.0
	_district_popup_panel.offset_top = -(MINIMAP_H + 64.0)
	_district_popup_panel.offset_right = 340.0
	_district_popup_panel.offset_bottom = -(MINIMAP_H + 34.0)
	var dist_sb := StyleBoxFlat.new()
	dist_sb.bg_color = Color(0.055, 0.062, 0.082, 0.84)
	dist_sb.border_width_left = 2
	dist_sb.border_color = Color(0.96, 0.97, 0.99, 0.95)
	dist_sb.content_margin_left = 10.0
	dist_sb.content_margin_right = 10.0
	dist_sb.content_margin_top = 4.0
	dist_sb.content_margin_bottom = 4.0
	_district_popup_panel.add_theme_stylebox_override("panel", dist_sb)
	_root.add_child(_district_popup_panel)

	_district_popup_label = Label.new()
	_district_popup_label.text = ""
	_district_popup_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_district_popup_label.add_theme_font_size_override("font_size", 12)
	_district_popup_label.add_theme_color_override("font_color", COL_TEXT)
	_district_popup_panel.add_child(_district_popup_label)

	# Верх-центр стек строгих 2006 баннеров (Радио, Баннеры миссий, Взлом, Задержание, Тосты)
	var top_c := VBoxContainer.new()
	top_c.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_c.offset_left = -250.0
	top_c.offset_top = 20.0
	top_c.offset_right = 250.0
	top_c.offset_bottom = 260.0
	top_c.add_theme_constant_override("separation", 8)
	top_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top_c)

	_radio_panel = PanelContainer.new()
	_radio_panel.visible = false
	var rad_sb := _make_glass_style(GLASS_BG, GLASS_BORDER, 2, 1, 8, 0)
	rad_sb.border_width_left = 2
	rad_sb.border_color = COL_AMBER
	_radio_panel.add_theme_stylebox_override("panel", rad_sb)
	top_c.add_child(_radio_panel)
	_radio_label = Label.new()
	_radio_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radio_label.add_theme_font_size_override("font_size", 13)
	_radio_label.add_theme_color_override("font_color", COL_TEXT)
	_apply_neon_shadow(_radio_label, Color(0.0, 0.0, 0.0, 0.8), 1, 2)
	_radio_panel.add_child(_radio_label)

	_banner_panel = PanelContainer.new()
	_banner_panel.visible = false
	var ban_sb := _make_glass_style(GLASS_BG_MODAL, GLASS_BORDER, 2, 1, 12, 0)
	ban_sb.border_width_top = 2
	ban_sb.border_color = COL_AMBER
	_banner_panel.add_theme_stylebox_override("panel", ban_sb)
	top_c.add_child(_banner_panel)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 3)
	_banner_panel.add_child(bv)
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 19)
	_banner_title.add_theme_color_override("font_color", COL_AMBER)
	_apply_neon_shadow(_banner_title, Color(0.0, 0.0, 0.0, 0.85), 1, 2)
	bv.add_child(_banner_title)
	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 13)
	_banner_sub.add_theme_color_override("font_color", COL_TEXT)
	bv.add_child(_banner_sub)

	_robbery_panel = PanelContainer.new()
	_robbery_panel.visible = false
	_robbery_panel.add_theme_stylebox_override("panel", _make_glass_style(GLASS_BG, GLASS_BORDER, 2, 1, 10, 0))
	top_c.add_child(_robbery_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	_robbery_panel.add_child(rv)
	_robbery_label = Label.new()
	_robbery_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_robbery_label.add_theme_font_size_override("font_size", 12)
	_robbery_label.add_theme_color_override("font_color", COL_AMBER)
	rv.add_child(_robbery_label)
	_robbery_bar = ProgressBar.new()
	_robbery_bar.custom_minimum_size = Vector2(300.0, 6.0)
	_robbery_bar.max_value = 1.0
	_robbery_bar.show_percentage = false
	var rob_bg := StyleBoxFlat.new()
	rob_bg.bg_color = GLASS_BG_SUBTLE
	rob_bg.set_border_width_all(0)
	rob_bg.set_corner_radius_all(1)
	var rob_fill := StyleBoxFlat.new()
	rob_fill.bg_color = COL_AMBER
	rob_fill.set_border_width_all(0)
	rob_fill.set_corner_radius_all(1)
	_robbery_bar.add_theme_stylebox_override("background", rob_bg)
	_robbery_bar.add_theme_stylebox_override("fill", rob_fill)
	rv.add_child(_robbery_bar)

	_arrest_panel = PanelContainer.new()
	_arrest_panel.visible = false
	var arr_p_sb := _make_glass_style(Color(0.11, 0.05, 0.05, 0.90), COL_CRIMSON, 2, 1, 10, 0)
	_arrest_panel.add_theme_stylebox_override("panel", arr_p_sb)
	top_c.add_child(_arrest_panel)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 5)
	_arrest_panel.add_child(av)
	_arrest_label = Label.new()
	_arrest_label.text = "ЗАДЕРЖАНИЕ..."
	_arrest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrest_label.add_theme_font_size_override("font_size", 13)
	_arrest_label.add_theme_color_override("font_color", COL_CRIMSON)
	av.add_child(_arrest_label)
	_arrest_bar = ProgressBar.new()
	_arrest_bar.custom_minimum_size = Vector2(320.0, 7.0)
	_arrest_bar.max_value = 1.0
	_arrest_bar.show_percentage = false
	var arr_bg := StyleBoxFlat.new()
	arr_bg.bg_color = GLASS_BG_SUBTLE
	arr_bg.set_border_width_all(0)
	arr_bg.set_corner_radius_all(1)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = COL_CRIMSON
	fill_sb.set_border_width_all(0)
	fill_sb.set_corner_radius_all(1)
	_arrest_bar.add_theme_stylebox_override("background", arr_bg)
	_arrest_bar.add_theme_stylebox_override("fill", fill_sb)
	av.add_child(_arrest_bar)

	_notify_panel = PanelContainer.new()
	_notify_panel.visible = false
	_notify_panel.add_theme_stylebox_override("panel", _make_glass_style(GLASS_BG, GLASS_BORDER, 2, 1, 8, 0))
	top_c.add_child(_notify_panel)
	_notify_label = Label.new()
	_notify_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notify_label.add_theme_font_size_override("font_size", 13)
	_notify_label.add_theme_color_override("font_color", COL_TEXT)
	_apply_neon_shadow(_notify_label, Color(0.0, 0.0, 0.0, 0.8), 1, 2)
	_notify_panel.add_child(_notify_label)


# ------------------------------------------------------------------------------
# КАТСЦЕНА И СУБТИТРЫ
# ------------------------------------------------------------------------------
func _build_cutscene_overlay() -> void:
	_letterbox_top = ColorRect.new()
	_letterbox_top.color = Color.BLACK
	_letterbox_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_letterbox_top.offset_bottom = 0.0
	_letterbox_top.visible = false
	_letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_letterbox_top)

	_letterbox_bot = ColorRect.new()
	_letterbox_bot.color = Color.BLACK
	_letterbox_bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_letterbox_bot.offset_top = 0.0
	_letterbox_bot.visible = false
	_letterbox_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_letterbox_bot)

	_subtitle_panel = PanelContainer.new()
	_subtitle_panel.visible = false
	_subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitle_panel.offset_left = -410.0
	_subtitle_panel.offset_top = -150.0
	_subtitle_panel.offset_right = 410.0
	_subtitle_panel.offset_bottom = -86.0
	var sub_sb := _make_glass_style(Color(0.055, 0.062, 0.070, 0.86), Color(0.902, 0.890, 0.863, 0.16), 4, 1, 16, 8)
	sub_sb.border_width_bottom = 2
	sub_sb.border_color = Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.42)
	_subtitle_panel.add_theme_stylebox_override("panel", sub_sb)
	_root.add_child(_subtitle_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 3)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_panel.add_child(sv)
	_subtitle_speaker = Label.new()
	_subtitle_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_speaker.add_theme_font_size_override("font_size", 12)
	_subtitle_speaker.add_theme_color_override("font_color", COL_AMBER)
	_apply_neon_shadow(_subtitle_speaker, Color(0.0, 0.0, 0.0, 0.85), 1, 1)
	sv.add_child(_subtitle_speaker)

	_subtitle_text = Label.new()
	_subtitle_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_text.add_theme_font_size_override("font_size", 16)
	_subtitle_text.add_theme_color_override("font_color", COL_TEXT)
	_apply_neon_shadow(_subtitle_text, Color(0.0, 0.0, 0.0, 0.90), 1, 2)
	sv.add_child(_subtitle_text)

	_skip_hint_panel = PanelContainer.new()
	_skip_hint_panel.visible = false
	_skip_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_hint_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_hint_panel.offset_left = -286.0
	_skip_hint_panel.offset_top = -56.0
	_skip_hint_panel.offset_right = -24.0
	_skip_hint_panel.offset_bottom = -18.0
	_skip_hint_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.05, 0.055, 0.062, 0.72), Color(0.90, 0.89, 0.86, 0.14), 3, 1, 10, 5))
	_root.add_child(_skip_hint_panel)

	var skip_v := VBoxContainer.new()
	skip_v.add_theme_constant_override("separation", 4)
	skip_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_hint_panel.add_child(skip_v)

	_skip_hint_label = Label.new()
	_skip_hint_label.text = "Удерживайте [Пробел / Esc] — пропустить"
	_skip_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_hint_label.add_theme_font_size_override("font_size", 11)
	_skip_hint_label.add_theme_color_override("font_color", Color(COL_TEXT.r, COL_TEXT.g, COL_TEXT.b, 0.78))
	skip_v.add_child(_skip_hint_label)

	_skip_progress_bar = ProgressBar.new()
	_skip_progress_bar.custom_minimum_size = Vector2(240.0, 3.0)
	_skip_progress_bar.max_value = 1.0
	_skip_progress_bar.value = 0.0
	_skip_progress_bar.show_percentage = false
	var skip_bg := StyleBoxFlat.new()
	skip_bg.bg_color = Color(1.0, 1.0, 1.0, 0.12)
	skip_bg.set_corner_radius_all(1)
	var skip_fill := StyleBoxFlat.new()
	skip_fill.bg_color = COL_AMBER
	skip_fill.set_corner_radius_all(1)
	_skip_progress_bar.add_theme_stylebox_override("background", skip_bg)
	_skip_progress_bar.add_theme_stylebox_override("fill", skip_fill)
	skip_v.add_child(_skip_progress_bar)


# ------------------------------------------------------------------------------
# МОДАЛЬНЫЕ ОКНА (FROSTED GLASS)
# ------------------------------------------------------------------------------
func _build_modal_backdrop() -> void:
	_modal_backdrop = Control.new()
	_modal_backdrop.visible = false
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_modal_backdrop)

	_attach_glass_blur(_modal_backdrop)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.color = Color(0.02, 0.03, 0.06, 0.52)
	_modal_backdrop.add_child(dim)


func _update_modal_backdrop() -> void:
	var any_center := _sto_panel.visible or _weapon_panel.visible or _pause_panel.visible or _victory_panel.visible
	_modal_backdrop.visible = any_center
	var use_blur := any_center and GameManager.ui_blur_enabled
	if is_instance_valid(_modal_blur_bbc):
		_modal_blur_bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if use_blur else BackBufferCopy.COPY_MODE_DISABLED
		_modal_blur_bbc.visible = use_blur
	if is_instance_valid(_modal_blur_rect):
		_modal_blur_rect.visible = use_blur


func _style_gta6_modal_row(btn: Button, accent: Color = Color(0.95, 0.34, 0.50, 1.0)) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0.0, 40.0)
	var sb_norm := StyleBoxFlat.new()
	sb_norm.bg_color = Color(1.0, 1.0, 1.0, 0.05)
	sb_norm.border_width_bottom = 1
	sb_norm.border_color = Color(1.0, 1.0, 1.0, 0.10)
	sb_norm.corner_radius_top_left = 2
	sb_norm.corner_radius_top_right = 2
	sb_norm.corner_radius_bottom_left = 2
	sb_norm.corner_radius_bottom_right = 2
	sb_norm.content_margin_left = 14.0
	sb_norm.content_margin_right = 14.0
	sb_norm.content_margin_top = 8.0
	sb_norm.content_margin_bottom = 8.0

	var sb_hov := StyleBoxFlat.new()
	sb_hov.bg_color = Color(0.96, 0.97, 0.99, 0.98)
	sb_hov.border_width_left = 3
	sb_hov.border_color = accent
	sb_hov.corner_radius_top_left = 2
	sb_hov.corner_radius_top_right = 2
	sb_hov.corner_radius_bottom_left = 2
	sb_hov.corner_radius_bottom_right = 2
	sb_hov.content_margin_left = 14.0
	sb_hov.content_margin_right = 14.0
	sb_hov.content_margin_top = 8.0
	sb_hov.content_margin_bottom = 8.0

	var sb_dis := StyleBoxFlat.new()
	sb_dis.bg_color = Color(1.0, 1.0, 1.0, 0.02)
	sb_dis.border_width_bottom = 1
	sb_dis.border_color = Color(1.0, 1.0, 1.0, 0.05)
	sb_dis.content_margin_left = 14.0
	sb_dis.content_margin_right = 14.0
	sb_dis.content_margin_top = 8.0
	sb_dis.content_margin_bottom = 8.0

	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hov)
	btn.add_theme_stylebox_override("pressed", sb_hov)
	btn.add_theme_stylebox_override("disabled", sb_dis)
	btn.add_theme_color_override("font_color", Color(0.95, 0.96, 0.99, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(0.07, 0.08, 0.11, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.07, 0.08, 0.11, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.58, 0.65, 0.55))
	btn.add_theme_font_size_override("font_size", 14)


func _build_sto_modal() -> void:
	_sto_panel = PanelContainer.new()
	_sto_panel.visible = false
	_sto_panel.set_anchors_preset(Control.PRESET_CENTER)
	_sto_panel.offset_left = -350.0
	_sto_panel.offset_top = -300.0
	_sto_panel.offset_right = 350.0
	_sto_panel.offset_bottom = 300.0
	var sto_sb := StyleBoxFlat.new()
	sto_sb.bg_color = Color(0.055, 0.062, 0.082, 0.94)
	sto_sb.set_border_width_all(1)
	sto_sb.border_color = Color(1.0, 1.0, 1.0, 0.18)
	sto_sb.border_width_top = 2
	sto_sb.corner_radius_top_left = 4
	sto_sb.corner_radius_top_right = 4
	sto_sb.corner_radius_bottom_left = 4
	sto_sb.corner_radius_bottom_right = 4
	sto_sb.content_margin_left = 24.0
	sto_sb.content_margin_right = 24.0
	sto_sb.content_margin_top = 20.0
	sto_sb.content_margin_bottom = 18.0
	_sto_panel.add_theme_stylebox_override("panel", sto_sb)
	_root.add_child(_sto_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_sto_panel.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)

	var title := Label.new()
	title.text = "СТО «НА КОЛЕНКЕ»"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99, 1.0))
	hdr.add_child(title)

	var sub_tag := Label.new()
	sub_tag.text = "ТЮНИНГ И ПОКРАСКА"
	sub_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub_tag.add_theme_font_size_override("font_size", 12)
	sub_tag.add_theme_color_override("font_color", Color(0.95, 0.34, 0.50, 1.0))
	hdr.add_child(sub_tag)

	_sto_status_label = Label.new()
	_sto_status_label.add_theme_font_size_override("font_size", 13)
	_sto_status_label.add_theme_color_override("font_color", Color(0.70, 0.74, 0.82, 0.94))
	v.add_child(_sto_status_label)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 1.0)
	div.color = Color(1.0, 1.0, 1.0, 0.12)
	v.add_child(div)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	_sto_buttons_box = VBoxContainer.new()
	_sto_buttons_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sto_buttons_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_sto_buttons_box)

	var close_btn := Button.new()
	close_btn.text = "ВЫЕХАТЬ ИЗ СТО   [Esc]"
	_style_gta6_modal_row(close_btn, Color(0.95, 0.34, 0.50, 1.0))
	close_btn.pressed.connect(_close_modals)
	v.add_child(close_btn)


func _refresh_sto_modal() -> void:
	for c in _sto_buttons_box.get_children():
		c.queue_free()

	var t := GameManager.car_tuning
	_sto_status_label.text = "БАЛАНС: %d ₽   •   ДВИГАТЕЛЬ %d/3   •   БРОНЯ %d/3   •   РЕЗИНА: %s" % [
		GameManager.money, int(t["engine_level"]), int(t["armor_level"]),
		"ВНЕДОРОЖЬЕ" if str(t["tire_mode"]) == "offroad" else "ГОРОД"
	]

	var paint_lbl := Label.new()
	paint_lbl.text = "ПОКРАСКА КУЗОВА + РЕМОНТ 100% + СБРОС ОРИЕНТИРОВКИ (500 ₽)"
	paint_lbl.add_theme_font_size_override("font_size", 11)
	paint_lbl.add_theme_color_override("font_color", Color(0.95, 0.34, 0.50, 1.0))
	_sto_buttons_box.add_child(paint_lbl)

	var colors_grid := GridContainer.new()
	colors_grid.columns = 2
	colors_grid.add_theme_constant_override("h_separation", 8)
	colors_grid.add_theme_constant_override("v_separation", 6)
	_sto_buttons_box.add_child(colors_grid)

	for i in range(GameManager.CAR_COLORS.size()):
		var col_info: Dictionary = GameManager.CAR_COLORS[i]
		var swatch_col: Color = col_info["color"]
		var btn := Button.new()
		btn.text = "●  %s — 500 ₽" % str(col_info["name"])
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_gta6_modal_row(btn, swatch_col.lightened(0.20))
		btn.pressed.connect(_on_sto_buy_paint.bind(i))
		colors_grid.add_child(btn)

	var perf_lbl := Label.new()
	perf_lbl.text = "ТЕХНИЧЕСКИЙ ТЮНИНГ"
	perf_lbl.add_theme_font_size_override("font_size", 11)
	perf_lbl.add_theme_color_override("font_color", Color(0.95, 0.34, 0.50, 1.0))
	_sto_buttons_box.add_child(perf_lbl)

	# Двигатель
	var eng_lvl := int(t["engine_level"])
	var eng_prices := [1200, 2500, 4500]
	var eng_btn := Button.new()
	eng_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if eng_lvl < 3:
		var ep: int = eng_prices[eng_lvl]
		eng_btn.text = "Двигатель  →  Ур. %d   (%d ₽)" % [eng_lvl + 1, ep]
		eng_btn.pressed.connect(_on_sto_upgrade_engine.bind(eng_lvl + 1, ep))
	else:
		eng_btn.text = "Двигатель  —  Максимум (Ур. 3)"
		eng_btn.disabled = true
	_style_gta6_modal_row(eng_btn)
	_sto_buttons_box.add_child(eng_btn)

	# Броня
	var arm_lvl := int(t["armor_level"])
	var arm_prices := [1000, 2200, 4000]
	var arm_btn := Button.new()
	arm_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if arm_lvl < 3:
		var ap: int = arm_prices[arm_lvl]
		arm_btn.text = "Броня кузова  →  Ур. %d   (%d ₽)" % [arm_lvl + 1, ap]
		arm_btn.pressed.connect(_on_sto_upgrade_armor.bind(arm_lvl + 1, ap))
	else:
		arm_btn.text = "Броня кузова  —  Максимум (Ур. 3)"
		arm_btn.disabled = true
	_style_gta6_modal_row(arm_btn)
	_sto_buttons_box.add_child(arm_btn)

	# Подвеска / Резина
	var is_offroad := str(t["tire_mode"]) == "offroad"
	var tire_btn := Button.new()
	tire_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	tire_btn.text = "Резина  →  Внедорожная (1500 ₽)" if not is_offroad else "Резина  →  Городская (1500 ₽)"
	_style_gta6_modal_row(tire_btn)
	tire_btn.pressed.connect(_on_sto_toggle_tires)
	_sto_buttons_box.add_child(tire_btn)

	var sty_lbl := Label.new()
	sty_lbl.text = "СТАЙЛИНГ"
	sty_lbl.add_theme_font_size_override("font_size", 11)
	sty_lbl.add_theme_color_override("font_color", Color(0.95, 0.34, 0.50, 1.0))
	_sto_buttons_box.add_child(sty_lbl)

	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 6)
	_sto_buttons_box.add_child(style_row)

	var sp_btn := Button.new()
	sp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_btn.text = "Спойлер (900 ₽)" if not bool(t["spoiler"]) else "Спойлер ✓"
	sp_btn.disabled = bool(t["spoiler"])
	_style_gta6_modal_row(sp_btn)
	sp_btn.pressed.connect(_on_sto_buy_style.bind("spoiler", 900))
	style_row.add_child(sp_btn)

	var tint_btn := Button.new()
	tint_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tint_btn.text = "Тонировка (600 ₽)" if not bool(t["tint"]) else "Тонировка ✓"
	tint_btn.disabled = bool(t["tint"])
	_style_gta6_modal_row(tint_btn)
	tint_btn.pressed.connect(_on_sto_buy_style.bind("tint", 600))
	style_row.add_child(tint_btn)

	var alloy_btn := Button.new()
	alloy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	alloy_btn.text = "Диски (800 ₽)" if not bool(t["alloys"]) else "Диски ✓"
	alloy_btn.disabled = bool(t["alloys"])
	_style_gta6_modal_row(alloy_btn)
	alloy_btn.pressed.connect(_on_sto_buy_style.bind("alloys", 800))
	style_row.add_child(alloy_btn)


func _on_sto_buy_paint(color_idx: int) -> void:
	if not GameManager.spend_money(500):
		_play_ui_sfx("ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно 500 ₽")
		return
	GameManager.car_tuning["color_index"] = color_idx
	GameManager.clear_vehicle_trait()
	GameManager.clear_wanted()
	_apply_sto_to_car(true)
	GameManager.notify("Авто перекрашено, отремонтировано, розыск сброшен!")
	_refresh_sto_modal()


func _on_sto_upgrade_engine(next_lvl: int, cost: int) -> void:
	if not GameManager.spend_money(cost):
		_play_ui_sfx("ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно %d ₽" % cost)
		return
	GameManager.car_tuning["engine_level"] = next_lvl
	_apply_sto_to_car(false)
	GameManager.notify("Двигатель улучшен до Ур. %d!" % next_lvl)
	_refresh_sto_modal()


func _on_sto_upgrade_armor(next_lvl: int, cost: int) -> void:
	if not GameManager.spend_money(cost):
		_play_ui_sfx("ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно %d ₽" % cost)
		return
	GameManager.car_tuning["armor_level"] = next_lvl
	_apply_sto_to_car(true)
	GameManager.notify("Броня усилена до Ур. %d!" % next_lvl)
	_refresh_sto_modal()


func _on_sto_toggle_tires() -> void:
	if not GameManager.spend_money(1500):
		_play_ui_sfx("ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно 1500 ₽")
		return
	var cur := str(GameManager.car_tuning["tire_mode"])
	GameManager.car_tuning["tire_mode"] = "city" if cur == "offroad" else "offroad"
	_apply_sto_to_car(false)
	GameManager.notify("Резина установлена: %s" % ("Внедорожье" if GameManager.car_tuning["tire_mode"] == "offroad" else "Город"))
	_refresh_sto_modal()


func _on_sto_buy_style(key: String, cost: int) -> void:
	if not GameManager.spend_money(cost):
		_play_ui_sfx("ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег! Нужно %d ₽" % cost)
		return
	GameManager.car_tuning[key] = true
	_apply_sto_to_car(false)
	GameManager.notify("Стайлинг установлен!")
	_refresh_sto_modal()


func _apply_sto_to_car(full_repair: bool) -> void:
	var target: Node3D = _sto_car if is_instance_valid(_sto_car) else GameManager.player_home_car
	if is_instance_valid(target):
		if target.has_method("apply_tuning"):
			target.call("apply_tuning", GameManager.car_tuning)
		if full_repair:
			target.set("is_destroyed", false)
			target.set("hp", float(target.get("max_hp")))
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "repair_wrench", -3.0)
		vm.call("play_sfx", "cash_register")
	var mm := get_node_or_null("/root/MissionManager")
	if mm != null and mm.has_method("notify_sto_used"):
		mm.call("notify_sto_used", _sto_garage_name, target)


func _build_weapon_modal() -> void:
	_weapon_panel = PanelContainer.new()
	_weapon_panel.visible = false
	_weapon_panel.set_anchors_preset(Control.PRESET_CENTER)
	_weapon_panel.offset_left = -290.0
	_weapon_panel.offset_top = -205.0
	_weapon_panel.offset_right = 290.0
	_weapon_panel.offset_bottom = 205.0
	_weapon_panel.add_theme_stylebox_override("panel", _make_glass_style(GLASS_BG_MODAL, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.55), 16, 1, 18, 16))
	_root.add_child(_weapon_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_weapon_panel.add_child(v)

	var title := Label.new()
	title.text = "ЛАВКА ВАЛЕРЧИКА — ОРУЖЕЙНАЯ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", COL_CYAN)
	v.add_child(title)

	_weapon_status_label = Label.new()
	_weapon_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_status_label.add_theme_font_size_override("font_size", 14)
	_weapon_status_label.add_theme_color_override("font_color", COL_EMERALD)
	v.add_child(_weapon_status_label)

	_weapon_list_box = VBoxContainer.new()
	_weapon_list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_weapon_list_box.add_theme_constant_override("separation", 8)
	v.add_child(_weapon_list_box)

	var close_btn := Button.new()
	close_btn.text = "Закрыть [Esc]"
	_style_glass_button(close_btn, COL_CYAN, 9)
	close_btn.pressed.connect(_close_modals)
	v.add_child(close_btn)


func _refresh_weapon_modal() -> void:
	for c in _weapon_list_box.get_children():
		c.queue_free()
	_weapon_status_label.text = "Баланс: %d ₽" % GameManager.money

	for wid in ["pm", "shotgun", "aksu"]:
		var data: Dictionary = GameManager.WEAPON_DATA[wid]
		var state: Dictionary = GameManager.owned_weapons[wid]
		var unlocked: bool = (wid in GameManager.unlocked_shop_weapons) or GameManager.free_roam_mode
		var owned: bool = bool(state["owned"])

		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", _make_glass_style(Color(0.08, 0.11, 0.17, 0.72), GLASS_BORDER, 10, 1, 9, 0))
		_weapon_list_box.add_child(row_card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row_card.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s  •  Запас: %d" % [str(data["name"]), int(state["reserve"])] if owned else str(data["name"])
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", COL_TEXT)
		row.add_child(lbl)

		if not unlocked:
			var lock_btn := Button.new()
			lock_btn.text = "Откроется по сюжету (Миссия 4)"
			lock_btn.disabled = true
			_style_glass_button(lock_btn, COL_MUTED, 7)
			row.add_child(lock_btn)
		elif not owned:
			var buy_btn := Button.new()
			buy_btn.text = "Купить (%d ₽)" % int(data["price"])
			_style_glass_button(buy_btn, COL_EMERALD, 7)
			buy_btn.pressed.connect(_on_buy_weapon.bind(wid))
			row.add_child(buy_btn)
		else:
			var ammo_btn := Button.new()
			ammo_btn.text = "+%d патр. (%d ₽)" % [int(data["ammo_pack"]), int(data["ammo_price"])]
			_style_glass_button(ammo_btn, COL_CYAN, 7)
			ammo_btn.pressed.connect(_on_buy_ammo.bind(wid))
			row.add_child(ammo_btn)


func _on_buy_weapon(wid: String) -> void:
	var price: int = int(GameManager.WEAPON_DATA[wid]["price"])
	if not GameManager.spend_money(price):
		_play_ui_sfx("ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег!")
		return
	GameManager.grant_weapon(wid, int(GameManager.WEAPON_DATA[wid]["ammo_pack"]))
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "cash_register")
	_refresh_weapon_modal()


func _on_buy_ammo(wid: String) -> void:
	var price: int = int(GameManager.WEAPON_DATA[wid]["ammo_price"])
	var pack: int = int(GameManager.WEAPON_DATA[wid]["ammo_pack"])
	if not GameManager.spend_money(price):
		_play_ui_sfx("ui_error", -4.0, 1.0)
		GameManager.notify("Не хватает денег на патроны!")
		return
	GameManager.owned_weapons[wid]["reserve"] += pack
	var w: Dictionary = GameManager.owned_weapons[wid]
	GameManager.ammo_changed.emit(wid, int(w["clip"]), int(w["reserve"]))
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "cash_register")
	_refresh_weapon_modal()


func _build_pause_modal() -> void:
	_pause_panel = PanelContainer.new()
	_pause_panel.visible = false
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -255.0
	_pause_panel.offset_top = -325.0
	_pause_panel.offset_right = 255.0
	_pause_panel.offset_bottom = 325.0
	_pause_panel.add_theme_stylebox_override("panel", _make_glass_style(GLASS_BG_MODAL, GLASS_BORDER, 16, 1, 18, 16))
	_root.add_child(_pause_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	_pause_panel.add_child(v)

	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COL_TEXT)
	v.add_child(title)
	v.add_child(UiGlass.create_hairline(false, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.55)))

	var resume_btn := Button.new()
	_pause_resume_btn = resume_btn
	resume_btn.text = "ПРОДОЛЖИТЬ"
	_style_glass_button(resume_btn, COL_AMBER, 9)
	resume_btn.pressed.connect(_toggle_pause)
	v.add_child(resume_btn)

	var restart_btn := Button.new()
	restart_btn.text = "Перезапустить текущую миссию"
	_style_glass_button(restart_btn, COL_AMBER, 8)
	restart_btn.pressed.connect(func() -> void:
		_toggle_pause()
		var mm := get_node_or_null("/root/MissionManager")
		if mm != null:
			mm.call("restart_current_mission")
	)
	v.add_child(restart_btn)

	var freeroam_btn := Button.new()
	freeroam_btn.text = "Переключиться в Свободный режим"
	_style_glass_button(freeroam_btn, COL_CYAN, 8)
	freeroam_btn.pressed.connect(func() -> void:
		_toggle_pause()
		var mm := get_node_or_null("/root/MissionManager")
		if mm != null:
			mm.call("start_free_roam")
		GameManager.unlock_free_roam_loadout()
	)
	v.add_child(freeroam_btn)

	var save_btn := Button.new()
	save_btn.text = "Сохранить контрольную точку"
	_style_glass_button(save_btn, COL_CYAN, 8)
	save_btn.pressed.connect(func() -> void:
		if GameManager.save_checkpoint("manual"):
			GameManager.notify("Контрольная точка сохранена")
		_toggle_pause()
	)
	v.add_child(save_btn)

	var settings_card := PanelContainer.new()
	settings_card.add_theme_stylebox_override("panel", _make_glass_style(Color(0.07, 0.09, 0.14, 0.72), GLASS_BORDER, 12, 1, 10, 0))
	v.add_child(settings_card)

	var settings_v := VBoxContainer.new()
	settings_v.add_theme_constant_override("separation", 6)
	settings_card.add_child(settings_v)

	var settings_hdr := Label.new()
	settings_hdr.text = "НАСТРОЙКИ"
	settings_hdr.add_theme_font_size_override("font_size", 11)
	settings_hdr.add_theme_color_override("font_color", COL_MUTED)
	settings_v.add_child(settings_hdr)

	_add_bus_slider(settings_v, "Master", "Общая")
	_add_bus_slider(settings_v, "SFX", "Эффекты")
	_add_bus_slider(settings_v, "Radio", "Радио")
	_add_bus_slider(settings_v, "Voice", "Голос")

	# Чувствительность мыши
	var sens_row := HBoxContainer.new()
	sens_row.add_theme_constant_override("separation", 8)
	var sens_lbl := Label.new()
	sens_lbl.text = "Мышь"
	sens_lbl.custom_minimum_size = Vector2(74.0, 0.0)
	sens_lbl.add_theme_font_size_override("font_size", 12)
	sens_lbl.add_theme_color_override("font_color", COL_TEXT)
	sens_row.add_child(sens_lbl)
	var sens_slider := HSlider.new()
	sens_slider.min_value = 0.0008
	sens_slider.max_value = 0.0080
	sens_slider.step = 0.0002
	sens_slider.value = GameManager.mouse_sensitivity
	sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_slider.value_changed.connect(func(val: float) -> void:
		GameManager.mouse_sensitivity = val
		GameManager.save_settings()
	)
	sens_row.add_child(sens_slider)
	settings_v.add_child(sens_row)

	# Графика, VSync, Полный экран (без ручной смены погоды — погода динамическая!)
	var env_row := HBoxContainer.new()
	env_row.add_theme_constant_override("separation", 6)
	settings_v.add_child(env_row)

	_pause_quality_btn = Button.new()
	_pause_quality_btn.text = "Графика: Высокое"
	_pause_quality_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_glass_button(_pause_quality_btn, COL_CYAN, 7)
	_pause_quality_btn.pressed.connect(func() -> void:
		var wm := get_node_or_null("/root/WeatherManager")
		if wm != null and wm.has_method("cycle_graphics_quality"):
			wm.call("cycle_graphics_quality")
			if wm.get("graphics_quality") != null:
				GameManager.graphics_quality = str(wm.get("graphics_quality"))
		GameManager.save_settings()
		_sync_weather_ui()
	)
	env_row.add_child(_pause_quality_btn)

	var vsync_btn := Button.new()
	vsync_btn.text = "VSync: ВКЛ" if GameManager.vsync_enabled else "VSync: ВЫКЛ"
	vsync_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_glass_button(vsync_btn, COL_AMBER, 7)
	vsync_btn.pressed.connect(func() -> void:
		GameManager.vsync_enabled = not GameManager.vsync_enabled
		vsync_btn.text = "VSync: ВКЛ" if GameManager.vsync_enabled else "VSync: ВЫКЛ"
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_vsync_mode(
				DisplayServer.VSYNC_ENABLED if GameManager.vsync_enabled else DisplayServer.VSYNC_DISABLED
			)
		GameManager.save_settings()
	)
	env_row.add_child(vsync_btn)

	var fs_btn := Button.new()
	fs_btn.text = "Экран: Полный" if GameManager.fullscreen_enabled else "Экран: Окно"
	fs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_glass_button(fs_btn, COL_MUTED, 7)
	fs_btn.pressed.connect(func() -> void:
		GameManager.fullscreen_enabled = not GameManager.fullscreen_enabled
		fs_btn.text = "Экран: Полный" if GameManager.fullscreen_enabled else "Экран: Окно"
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_mode(
				DisplayServer.WINDOW_MODE_FULLSCREEN if GameManager.fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED
			)
		GameManager.save_settings()
	)
	env_row.add_child(fs_btn)

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	v.add_child(nav_row)

	var menu_btn := Button.new()
	menu_btn.text = "Главное меню"
	menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_glass_button(menu_btn, COL_MUTED, 8)
	menu_btn.pressed.connect(_return_to_main_menu)
	nav_row.add_child(menu_btn)

	var quit_btn := Button.new()
	quit_btn.text = "Выход из игры"
	quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_glass_button(quit_btn, COL_CRIMSON, 8)
	quit_btn.pressed.connect(func() -> void:
		get_tree().quit()
	)
	nav_row.add_child(quit_btn)

	var controls := Label.new()
	controls.text = "WASD — движение / руль • Shift — спринт • Пробел — прыжок / ручник • X — свич Олег/Аля\nTab / Q — оружие • R — перезарядка • N — радио • M — карта • E — действие • F6 — погода • F7 — графика"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_theme_font_size_override("font_size", 11)
	controls.add_theme_color_override("font_color", COL_MUTED)
	v.add_child(controls)


func _add_bus_slider(parent: VBoxContainer, bus_name: String, label_txt: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(78.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", COL_TEXT)
	row.add_child(lbl)

	var bus_idx := AudioServer.get_bus_index(bus_name)
	var cur_val := 0.85
	if bus_idx != -1:
		cur_val = 0.0 if AudioServer.is_bus_mute(bus_idx) else clampf(db_to_linear(AudioServer.get_bus_volume_db(bus_idx)), 0.0, 1.0)

	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = cur_val
	row.add_child(slider)

	var pct_lbl := Label.new()
	pct_lbl.text = "%d%%" % int(roundf(cur_val * 100.0))
	pct_lbl.custom_minimum_size = Vector2(38.0, 0.0)
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct_lbl.add_theme_font_size_override("font_size", 11)
	pct_lbl.add_theme_color_override("font_color", COL_CYAN)
	row.add_child(pct_lbl)
	_volume_value_labels[bus_name] = pct_lbl

	slider.value_changed.connect(func(val: float) -> void:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx != -1:
			AudioServer.set_bus_mute(idx, val <= 0.01)
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(0.001, val)))
		if _volume_value_labels.has(bus_name):
			(_volume_value_labels[bus_name] as Label).text = "%d%%" % int(roundf(val * 100.0))
	)


func _build_wasted_and_victory() -> void:
	_wasted_panel = ColorRect.new()
	_wasted_panel.visible = false
	_wasted_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wasted_panel.color = Color(0.24, 0.02, 0.04, 0.62)
	_root.add_child(_wasted_panel)

	var w_card := PanelContainer.new()
	w_card.set_anchors_preset(Control.PRESET_CENTER)
	w_card.offset_left = -240.0
	w_card.offset_top = -72.0
	w_card.offset_right = 240.0
	w_card.offset_bottom = 72.0
	w_card.add_theme_stylebox_override("panel", _make_glass_style(Color(0.08, 0.02, 0.03, 0.88), Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.72), 16, 1, 18, 16))
	_wasted_panel.add_child(w_card)

	var wv := VBoxContainer.new()
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	wv.add_theme_constant_override("separation", 6)
	w_card.add_child(wv)

	var wlbl := Label.new()
	wlbl.text = "ПОТРАЧЕНО"
	wlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wlbl.add_theme_font_size_override("font_size", 56)
	wlbl.add_theme_color_override("font_color", COL_CRIMSON)
	wv.add_child(wlbl)
	_wasted_title_lbl = wlbl

	var wsub := Label.new()
	wsub.text = "Доставка в Городскую больницу №1..."
	wsub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wsub.add_theme_font_size_override("font_size", 15)
	wsub.add_theme_color_override("font_color", COL_MUTED)
	wv.add_child(wsub)
	_wasted_sub_lbl = wsub

	_wasted_fade_rect = ColorRect.new()
	_wasted_fade_rect.visible = false
	_wasted_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wasted_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wasted_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_wasted_fade_rect.modulate.a = 0.0
	_root.add_child(_wasted_fade_rect)

	_victory_panel = PanelContainer.new()
	_victory_panel.visible = false
	_victory_panel.set_anchors_preset(Control.PRESET_CENTER)
	_victory_panel.offset_left = -290.0
	_victory_panel.offset_top = -150.0
	_victory_panel.offset_right = 290.0
	_victory_panel.offset_bottom = 150.0
	_victory_panel.add_theme_stylebox_override("panel", _make_glass_style(GLASS_BG_MODAL, Color(COL_EMERALD.r, COL_EMERALD.g, COL_EMERALD.b, 0.78), 16, 1, 20, 16))
	_root.add_child(_victory_panel)

	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 12)
	_victory_panel.add_child(vv)

	var vt := Label.new()
	vt.text = "СМЕНА ОКОНЧЕНА! ПОБЕДА!"
	vt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vt.add_theme_font_size_override("font_size", 24)
	vt.add_theme_color_override("font_color", COL_EMERALD)
	vv.add_child(vt)

	var vd := Label.new()
	vd.text = "Вы одолели Силикона, сорвали главный куш и прорвались через Новый мост.\nТеперь весь Барнаул открыт для свободной игры!"
	vd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vd.add_theme_font_size_override("font_size", 14)
	vd.add_theme_color_override("font_color", COL_TEXT)
	vv.add_child(vd)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vv.add_child(btn_row)

	var vbtn := Button.new()
	vbtn.text = "Продолжить в Свободном городе"
	vbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_glass_button(vbtn, COL_EMERALD, 9)
	vbtn.pressed.connect(func() -> void:
		_victory_panel.visible = false
		_update_modal_backdrop()
		GameManager.set_ui_modal(false)
	)
	btn_row.add_child(vbtn)

	var vmenu_btn := Button.new()
	vmenu_btn.text = "В главное меню"
	_style_glass_button(vmenu_btn, COL_MUTED, 9)
	vmenu_btn.pressed.connect(_return_to_main_menu)
	btn_row.add_child(vmenu_btn)


func _return_to_main_menu() -> void:
	if is_instance_valid(_victory_panel):
		_victory_panel.visible = false
	if is_instance_valid(_pause_panel):
		_pause_panel.visible = false
	_update_modal_backdrop()
	get_tree().paused = false
	Engine.time_scale = 1.0
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("stop_all_gameplay_audio"):
		vm.call("stop_all_gameplay_audio")
	var rm := get_node_or_null("/root/RadioManager")
	if rm != null and rm.has_method("stop_and_reset"):
		rm.call("stop_and_reset")
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("exit_to_main_menu_smooth"):
		GameManager.world_node.call("exit_to_main_menu_smooth")
		return
	GameManager.set_ui_modal(false)
	GameManager.game_started = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")


# ==============================================================================
# ОБРАБОТЧИКИ СИГНАЛОВ И КООРДИНАЦИЯ ОВЕРЛЕЕВ
# ==============================================================================
func _on_money_changed(new_money: int, delta_val: int) -> void:
	_money_label.text = "%d ₽" % new_money
	if delta_val != 0:
		_money_highlight_timer = 3.5


func _on_hp_changed(hp: float, max_hp: float) -> void:
	var prev_hp := _last_hp_value
	_last_hp_value = hp
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	if is_instance_valid(_hp_trail_bar):
		_hp_trail_bar.max_value = max_hp
		if hp < prev_hp:
			if is_instance_valid(_hp_trail_tween):
				_hp_trail_tween.kill()
			_hp_trail_tween = create_tween()
			_hp_trail_tween.tween_interval(0.18)
			_hp_trail_tween.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			_hp_trail_tween.tween_property(_hp_trail_bar, "value", hp, 0.55)
		else:
			if is_instance_valid(_hp_trail_tween):
				_hp_trail_tween.kill()
			_hp_trail_bar.value = hp
	var ratio := hp / maxf(1.0, max_hp)
	if _hp_fill_style != null:
		if ratio <= 0.30:
			_hp_fill_style.bg_color = COL_CRIMSON
		elif ratio <= 0.58:
			_hp_fill_style.bg_color = COL_AMBER
		else:
			_hp_fill_style.bg_color = COL_TEXT


func _on_player_damaged(amount: float, source_pos: Vector3, has_source: bool) -> void:
	if is_instance_valid(_combat_overlay):
		var strength := clampf(amount / 26.0, 0.28, 1.0)
		_combat_overlay.trigger_hit(strength, source_pos, has_source)


func _on_omon_deployed() -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "omon_arrival", 2.0, 1.0)
	if is_instance_valid(_combat_overlay):
		_combat_overlay.trigger_omon_arrival()
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.get("_shake_strength") != null:
		GameManager.player_node.set("_shake_strength", maxf(float(GameManager.player_node.get("_shake_strength")), 0.42))
	if is_instance_valid(GameManager.current_car) and GameManager.current_car.get("_cam_impact_shake") != null:
		GameManager.current_car.set("_cam_impact_shake", maxf(float(GameManager.current_car.get("_cam_impact_shake")), 0.38))
	_banner_title.text = "УРОВЕНЬ 4 • ВВЕДЁН ОМОН"
	_banner_sub.text = "Штурмовая группа выдвинулась в район • Усиленная броня"
	_banner_title.add_theme_color_override("font_color", COL_CRIMSON)
	var ban_sb := _make_glass_style(GLASS_BG_MODAL, COL_CRIMSON, 2, 2, 14, 0)
	ban_sb.border_width_top = 3
	ban_sb.border_color = COL_CRIMSON
	_banner_panel.add_theme_stylebox_override("panel", ban_sb)
	_fade_in_panel(_banner_panel, 0.16)
	_banner_timer = 4.6


func _update_combat_feedback(delta: float) -> void:
	if _low_hp_alert_cd > 0.0:
		_low_hp_alert_cd = maxf(0.0, _low_hp_alert_cd - delta)
	var ratio := GameManager.hp / maxf(1.0, GameManager.max_hp)
	var should_low_hp := (
		GameManager.game_started
		and not GameManager.in_cutscene
		and GameManager.hp > 0.0
		and ratio <= 0.30
	)
	var vm := get_node_or_null("/root/VoiceManager")
	if should_low_hp:
		if not _low_hp_active:
			_low_hp_active = true
			if _low_hp_alert_cd <= 0.0 and vm != null and vm.has_method("play_sfx"):
				vm.call("play_sfx", "low_hp_alert", -2.0, 1.0)
				_low_hp_alert_cd = 6.0
		var low_intensity := clampf((0.32 - ratio) / 0.27, 0.25, 1.0)
		if vm != null and vm.has_method("set_low_hp_heartbeat"):
			vm.call("set_low_hp_heartbeat", true, low_intensity)
		if is_instance_valid(_combat_overlay):
			_combat_overlay.set_low_hp(true, low_intensity)
	else:
		if _low_hp_active and (ratio >= 0.33 or GameManager.hp <= 0.0 or GameManager.in_cutscene or not GameManager.game_started):
			_low_hp_active = false
			if vm != null and vm.has_method("set_low_hp_heartbeat"):
				vm.call("set_low_hp_heartbeat", false, 0.0)
			if is_instance_valid(_combat_overlay):
				_combat_overlay.set_low_hp(false, 0.0)
	if is_instance_valid(_combat_overlay):
		var sprint_v := 0.0
		if not GameManager.in_cutscene and not GameManager.ui_modal_open and is_instance_valid(GameManager.player_node) and not is_instance_valid(GameManager.current_car):
			var pnode := GameManager.player_node
			var sp_val = pnode.get("sprint_cam_intensity")
			if sp_val is float:
				sprint_v = sp_val
		_combat_overlay.set_sprint_intensity(sprint_v)
		_combat_overlay.set_detection(
			GameManager.detection_active and not GameManager.in_cutscene and not GameManager.ui_modal_open,
			GameManager.detection_progress,
			GameManager.detection_source_pos
		)
		var edge_cops: Array = []
		if GameManager.wanted_level > 0 and not GameManager.in_cutscene and not GameManager.ui_modal_open:
			var spawner := get_tree().get_first_node_in_group("police_spawner")
			if spawner != null and spawner.has_method("get_nearby_police_positions"):
				edge_cops = spawner.call("get_nearby_police_positions", 125.0)
		_combat_overlay.set_nearby_police(edge_cops)
		_combat_overlay.cam = get_viewport().get_camera_3d()
		_combat_overlay.tick(delta)


func _on_stamina_changed(stamina: float, max_stamina: float) -> void:
	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina


func _on_wanted_changed(level: int) -> void:
	if is_instance_valid(_stars_row):
		_stars_row.visible = level > 0
	for i in range(_stars_labels.size()):
		var active := i < level
		_stars_labels[i].visible = active
		if active:
			_stars_labels[i].add_theme_color_override("font_color", COL_CRIMSON)
			_stars_labels[i].modulate.a = 1.0
	if is_instance_valid(_wanted_status_label):
		_wanted_status_label.visible = level > 0


func _on_wanted_blinking(is_blinking: bool) -> void:
	_wanted_blinking = is_blinking
	if not is_blinking:
		for st in _stars_labels:
			st.modulate.a = 1.0


func _on_wanted_phase_changed(_phase: int, _time_left: float, _total_time: float) -> void:
	if is_instance_valid(_wanted_traits_icons):
		_wanted_traits_icons.traits = GameManager.wanted_traits
		_wanted_traits_icons.queue_redraw()


func _on_wanted_traits_changed(traits: Dictionary) -> void:
	if is_instance_valid(_wanted_traits_icons):
		_wanted_traits_icons.traits = traits
		_wanted_traits_icons.queue_redraw()


func _on_police_detection_changed(active: bool, progress: float, source_pos: Vector3) -> void:
	if is_instance_valid(_combat_overlay):
		_combat_overlay.set_detection(active, progress, source_pos)


func _on_lockdown_zone_changed(_active: bool, _center: Vector3, _radius: float) -> void:
	_update_minimap()


func _on_search_zone_changed(_active: bool = false, _center: Vector3 = Vector3.ZERO, _radius: float = 0.0) -> void:
	_update_minimap()


func _on_show_fps_changed(enabled: bool = false) -> void:
	if is_instance_valid(_fps_label):
		_fps_label.visible = enabled and not GameManager.in_cutscene


func _sync_fps_visibility() -> void:
	if is_instance_valid(_fps_label):
		_fps_label.visible = bool(GameManager.get("show_fps")) and not GameManager.in_cutscene


func _on_weapon_changed(_slot: int, weapon_id: String, clip: int, reserve: int) -> void:
	var wname := "Кулаки" if weapon_id == "fists" else str(GameManager.WEAPON_DATA.get(weapon_id, {}).get("name", weapon_id))
	_weapon_name_label.text = wname
	if weapon_id == "fists":
		_ammo_label.text = "Ближний бой"
	else:
		_ammo_label.text = "%d / %d" % [clip, reserve]
	_show_weapon_hud()


func _on_ammo_changed(weapon_id: String, clip: int, reserve: int) -> void:
	if weapon_id == GameManager.current_weapon_id:
		if weapon_id == "fists":
			_ammo_label.text = "Ближний бой"
		else:
			_ammo_label.text = "%d / %d" % [clip, reserve]
		_show_weapon_hud()


func _on_prompt_changed(text: String, vis: bool) -> void:
	_prompt_panel.visible = vis and text != "" and not GameManager.in_cutscene and not GameManager.ui_modal_open
	var cleaned := text.strip_edges()
	if cleaned.begins_with("[E]"):
		_prompt_key_lbl.text = "E"
		cleaned = cleaned.substr(3).strip_edges()
	else:
		_prompt_key_lbl.text = "E"
	_prompt_label.text = cleaned


func _refresh_objective_visibility() -> void:
	if not is_instance_valid(_obj_box):
		return
	var t := _obj_title.text.strip_edges()
	var d := _obj_desc.text.strip_edges()
	var is_free_roam_text := GameManager.free_roam_mode or t == "Свободный город" or d.begins_with("Исследуйте Барнаул")
	_obj_box.visible = (not is_free_roam_text) and (t != "" or d != "") and not GameManager.in_cutscene


func _on_objective_changed(title: String, desc: String, _target_pos: Vector3, _has_target: bool) -> void:
	_obj_title.text = title
	_obj_desc.text = desc
	_refresh_objective_visibility()


func _on_mission_banner(title: String, subtitle: String, is_complete: bool) -> void:
	if GameManager.in_cutscene:
		return
	if GameManager.free_roam_mode and (title.to_upper().find("СВОБОДН") != -1 or subtitle.find("Барнаул") != -1):
		return
	_banner_title.text = title.to_upper()
	_banner_sub.text = subtitle
	var accent := COL_TEXT if is_complete else COL_AMBER
	_banner_title.add_theme_color_override("font_color", accent)
	var ban_sb := _make_glass_style(GLASS_BG_MODAL, GLASS_BORDER, 2, 1, 12, 0)
	ban_sb.border_width_top = 2
	ban_sb.border_color = accent
	_banner_panel.add_theme_stylebox_override("panel", ban_sb)
	_fade_in_panel(_banner_panel, 0.24)
	_banner_timer = 3.4


func _on_robbery_progress(active: bool, progress: float, label: String) -> void:
	_robbery_panel.visible = active and not GameManager.in_cutscene
	_robbery_bar.value = progress
	_robbery_label.text = label


func _on_arrest_progress(active: bool, progress: float, reason: String) -> void:
	if not is_instance_valid(_arrest_panel):
		return
	_arrest_panel.visible = active and not GameManager.in_cutscene and not GameManager.ui_modal_open
	_arrest_bar.value = clampf(progress, 0.0, 1.0)
	_arrest_label.text = reason if reason != "" else "ЗАДЕРЖАНИЕ..."


func _on_player_arrested(fine: int) -> void:
	if is_instance_valid(_arrest_panel):
		_arrest_panel.visible = false
	_banner_title.text = "ЗАДЕРЖАН ПОЛИЦИЕЙ"
	_banner_sub.text = "Штраф: %d ₽" % fine if fine > 0 else "Предупреждение и освобождение"
	_banner_title.add_theme_color_override("font_color", COL_CRIMSON)
	var arr_ban := _make_glass_style(Color(0.11, 0.05, 0.05, 0.92), GLASS_BORDER, 2, 1, 12, 0)
	arr_ban.border_width_top = 2
	arr_ban.border_color = COL_CRIMSON
	_banner_panel.add_theme_stylebox_override("panel", arr_ban)
	_fade_in_panel(_banner_panel, 0.22)
	_banner_timer = 3.6


func _on_radio_station_changed(station_name: String, track_name: String) -> void:
	if GameManager.in_cutscene:
		return
	_radio_label.text = "РАДИО  •  %s — %s" % [station_name.to_upper(), track_name] if track_name != "" else "РАДИО  •  %s" % station_name.to_upper()
	_fade_in_panel(_radio_panel, 0.20)
	_radio_timer = 2.8


func _on_hitmarker(is_kill: bool) -> void:
	if GameManager.in_cutscene:
		return
	_hitmarker_label.visible = true
	_hitmarker_label.add_theme_color_override("font_color", COL_CRIMSON if is_kill else COL_TEXT)
	_hitmarker_timer = 0.16
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", "hitmarker", -3.0, 1.12 if is_kill else 1.0)


func _on_speed_changed(kmh: float) -> void:
	_speed_label.text = "%d" % int(roundf(kmh))
	if is_instance_valid(_speed_unit_label):
		var gear_str := ""
		if is_instance_valid(GameManager.current_car) and GameManager.current_car.get("current_gear") != null:
			var g := int(GameManager.current_car.get("current_gear"))
			gear_str = "  •  R" if g < 0 else ("  •  %d" % clampi(g, 1, 5))
		_speed_unit_label.text = "КМ/Ч" + gear_str


func _on_entered_car(_car: Node3D) -> void:
	if is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open:
		_weapon_wheel.close_wheel(false)
	_speed_box.visible = not GameManager.in_cutscene
	_weapon_hud_box.visible = false


func _on_exited_car(_car: Node3D) -> void:
	_speed_box.visible = false
	if not GameManager.in_cutscene:
		_show_weapon_hud()


func _on_game_notification(text: String) -> void:
	if GameManager.in_cutscene:
		return
	_notify_label.text = text
	_fade_in_panel(_notify_panel, 0.20)
	_notify_timer = 3.2


func _on_subtitle_changed(speaker: String, text: String, vis: bool) -> void:
	var should_show := vis and text != "" and not GameManager.ui_modal_open
	var was_vis := _subtitle_panel.visible
	var changed := _subtitle_text.text != text or _subtitle_speaker.text != speaker
	_subtitle_panel.visible = should_show
	_subtitle_speaker.text = speaker
	_subtitle_speaker.visible = speaker.strip_edges() != ""
	_subtitle_text.text = text
	if should_show and (not was_vis or changed):
		_subtitle_panel.modulate.a = 0.0
		var stw := create_tween()
		stw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		stw.tween_property(_subtitle_panel, "modulate:a", 1.0, 0.18)


func _update_cutscene_skip_indicator(_delta: float) -> void:
	if not is_instance_valid(_skip_hint_panel) or not _skip_hint_panel.visible:
		return
	var prog := 0.0
	var cm := get_node_or_null("/root/CutsceneManager")
	if cm != null and cm.has_method("get_skip_progress"):
		prog = clampf(float(cm.call("get_skip_progress")), 0.0, 1.0)
	if is_instance_valid(_skip_progress_bar):
		_skip_progress_bar.value = prog
	_skip_hint_panel.modulate.a = lerpf(0.62, 1.0, clampf(prog * 2.5, 0.0, 1.0))


func _set_letterbox(active: bool, dur: float = 0.45) -> void:
	if is_instance_valid(_letterbox_tween):
		_letterbox_tween.kill()
		_letterbox_tween = null
	if not is_instance_valid(_letterbox_top) or not is_instance_valid(_letterbox_bot):
		return
	if active:
		_letterbox_top.visible = true
		_letterbox_bot.visible = true
		_letterbox_tween = create_tween().set_parallel(true)
		_letterbox_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_letterbox_tween.tween_property(_letterbox_top, "offset_bottom", 78.0, dur)
		_letterbox_tween.tween_property(_letterbox_bot, "offset_top", -78.0, dur)
	else:
		_letterbox_tween = create_tween().set_parallel(true)
		_letterbox_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_letterbox_tween.tween_property(_letterbox_top, "offset_bottom", 0.0, dur)
		_letterbox_tween.tween_property(_letterbox_bot, "offset_top", 0.0, dur)
		_letterbox_tween.chain().tween_callback(func() -> void:
			if not GameManager.in_cutscene:
				if is_instance_valid(_letterbox_top):
					_letterbox_top.offset_bottom = 0.0
					_letterbox_top.visible = false
				if is_instance_valid(_letterbox_bot):
					_letterbox_bot.offset_top = 0.0
					_letterbox_bot.visible = false
		)


func _on_cutscene_started(_id: String) -> void:
	_close_modals()
	if _is_big_map_open():
		var bm := _find_big_map()
		if bm != null and bm.has_method("toggle_map"):
			bm.call("toggle_map")
	if is_instance_valid(_hud_restore_tween):
		_hud_restore_tween.kill()
		_hud_restore_tween = null
	if is_instance_valid(_combat_overlay):
		_combat_overlay.visible = false
	if is_instance_valid(_waypoint_overlay):
		_waypoint_overlay.visible = false
	if is_instance_valid(_skip_progress_bar):
		_skip_progress_bar.value = 0.0
	_skip_hint_panel.visible = true
	_skip_hint_panel.modulate.a = 0.62
	_minimap_panel.visible = false
	_top_left_box.visible = false
	_top_right_box.visible = false
	_bottom_left_box.visible = false
	_bottom_right_box.visible = false
	_banner_panel.visible = false
	_prompt_panel.visible = false
	if is_instance_valid(_notify_panel):
		_notify_panel.visible = false
	if is_instance_valid(_district_popup_panel):
		_district_popup_panel.visible = false
	if is_instance_valid(_radio_panel):
		_radio_panel.visible = false
	if is_instance_valid(_robbery_panel):
		_robbery_panel.visible = false
	if is_instance_valid(_arrest_panel):
		_arrest_panel.visible = false
	if is_instance_valid(_crosshair_root):
		_crosshair_root.visible = false
	if is_instance_valid(_hitmarker_label):
		_hitmarker_label.visible = false
	if is_instance_valid(_speed_box):
		_speed_box.visible = false
	if is_instance_valid(_weapon_hud_box):
		_weapon_hud_box.visible = false
	_set_letterbox(true, 0.45)


func _on_cutscene_ended(_id: String) -> void:
	_skip_hint_panel.visible = false
	if is_instance_valid(_skip_progress_bar):
		_skip_progress_bar.value = 0.0
	if is_instance_valid(_combat_overlay):
		_combat_overlay.visible = true
	_minimap_panel.visible = true
	_top_left_box.visible = true
	_top_right_box.visible = true
	_bottom_left_box.visible = true
	_bottom_right_box.visible = true
	if is_instance_valid(_speed_box):
		_speed_box.visible = is_instance_valid(GameManager.current_car)
	_sync_fps_visibility()
	_refresh_objective_visibility()
	# Плавное возвращение HUD после окончания кат-сцены
	if is_instance_valid(_hud_restore_tween):
		_hud_restore_tween.kill()
	_hud_restore_tween = create_tween().set_parallel(true)
	_hud_restore_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for ctrl in [_top_left_box, _top_right_box, _bottom_left_box, _bottom_right_box]:
		if is_instance_valid(ctrl):
			ctrl.modulate.a = 0.0
			_hud_restore_tween.tween_property(ctrl, "modulate:a", 1.0, 0.42)
	_set_letterbox(false, 0.42)


func _on_shop_ui_requested(shop_type: String, context: Dictionary) -> void:
	_close_modals()
	_subtitle_panel.visible = false
	if shop_type == "sto":
		_sto_car = context.get("car", null) as Node3D
		_sto_garage_name = str(context.get("garage_name", "СТО"))
		_refresh_sto_modal()
		_sto_panel.visible = true
		_update_modal_backdrop()
		_tween_modal_open(_sto_panel)
		_play_ui_sfx("ui_open", -4.0, 1.0)
		GameManager.set_ui_modal(true)
	elif shop_type == "weapon":
		_refresh_weapon_modal()
		_weapon_panel.visible = true
		_update_modal_backdrop()
		_tween_modal_open(_weapon_panel)
		_play_ui_sfx("ui_open", -4.0, 1.0)
		GameManager.set_ui_modal(true)


func _close_modals() -> void:
	var had_open := _sto_panel.visible or _weapon_panel.visible or _pause_panel.visible
	_sto_panel.visible = false
	_weapon_panel.visible = false
	_pause_panel.visible = false
	if is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open:
		_weapon_wheel.close_wheel(false)
	_update_modal_backdrop()
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameManager.set_ui_modal(false)
	if had_open:
		_play_ui_sfx("ui_close", -5.0, 1.0)


func _toggle_pause() -> void:
	if is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open:
		_weapon_wheel.close_wheel(false)
	# Единое минималистичное меню GTA 6 (КАРТА / МАШИНА / НАСТРОЙКИ) вместо старой паузы
	var bm := _find_big_map()
	if bm != null and bm.has_method("open_menu"):
		if bool(bm.get("visible")):
			bm.call("close_menu")
		else:
			bm.call("open_menu", "settings")
		return
	var will_pause := not _pause_panel.visible
	_pause_panel.visible = will_pause
	_update_modal_backdrop()
	get_tree().paused = will_pause
	Engine.time_scale = 1.0
	GameManager.set_ui_modal(will_pause)
	if will_pause:
		_sync_weather_ui()
		_tween_modal_open(_pause_panel)
		_play_ui_sfx("ui_open", -4.0, 1.0)
		if is_instance_valid(_pause_resume_btn):
			_pause_resume_btn.grab_focus()
	else:
		_play_ui_sfx("ui_close", -5.0, 1.0)


func _sync_weather_ui() -> void:
	var wm := get_node_or_null("/root/WeatherManager")
	var w_name := "Алтайский закат"
	var q_name := "Высокое"
	if wm != null:
		if wm.has_method("get_weather_name"):
			w_name = str(wm.call("get_weather_name"))
		if wm.has_method("get_quality_name"):
			q_name = str(wm.call("get_quality_name"))
	if is_instance_valid(_pause_weather_btn):
		_pause_weather_btn.text = "[F6] Погода: %s" % w_name
	if is_instance_valid(_pause_quality_btn):
		_pause_quality_btn.text = "[F7] Графика: %s" % q_name


func _on_weather_changed(_weather_id: String, display_name: String, _icon: String) -> void:
	if is_instance_valid(_pause_weather_btn):
		_pause_weather_btn.text = "[F6] Погода: %s" % display_name


func _on_quality_changed(quality_name: String) -> void:
	if is_instance_valid(_pause_quality_btn):
		_pause_quality_btn.text = "[F7] Графика: %s" % quality_name


func _on_player_died() -> void:
	_close_modals()
	# Киношный GTA-эффект смерти: слоу-мо + басистый удар + вспышка + плавный уход в чёрный → больница
	Engine.time_scale = 0.28
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "wasted_boom", 2.0, 0.96)
	_wasted_panel.visible = true
	_wasted_panel.color = Color(0.55, 0.03, 0.05, 0.78)
	_wasted_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(_wasted_panel, "modulate:a", 1.0, 0.22)
	tw.tween_property(_wasted_panel, "color", Color(0.06, 0.04, 0.06, 0.72), 0.95)
	await get_tree().create_timer(2.3, true, false, true).timeout
	if not is_inside_tree():
		Engine.time_scale = 1.0
		return

	# Плавный fade-to-black перед выходом из больницы
	if is_instance_valid(_wasted_fade_rect):
		_wasted_fade_rect.visible = true
		_wasted_fade_rect.modulate.a = 0.0
		var fade_in := create_tween()
		fade_in.set_ignore_time_scale(true)
		fade_in.tween_property(_wasted_fade_rect, "modulate:a", 1.0, 0.65)
		await fade_in.finished

	Engine.time_scale = 1.0
	if not is_inside_tree():
		return
	_wasted_panel.visible = false
	if GameManager.free_roam_mode:
		var fee := mini(1000, int(roundf(float(GameManager.money) * 0.10)))
		if fee > 0:
			GameManager.spend_money(fee)
		GameManager.clear_wanted()
		if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("respawn_player_at_hospital"):
			GameManager.world_node.call("respawn_player_at_hospital")
		GameManager.notify("Городская больница №1 — выписка (-%d ₽)" % fee if fee > 0 else "Городская больница №1 — выписка")
	else:
		GameManager.clear_wanted()
		if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("respawn_player_at_hospital"):
			GameManager.world_node.call("respawn_player_at_hospital")
		var mm := get_node_or_null("/root/MissionManager")
		if mm != null:
			mm.call("restart_current_mission")
		GameManager.notify("Выписка из больницы — возврат на контрольную точку")

	# Плавный выход из темноты у дверей больницы
	if is_instance_valid(_wasted_fade_rect):
		await get_tree().create_timer(0.35, true, false, true).timeout
		if is_inside_tree() and is_instance_valid(_wasted_fade_rect):
			var fade_out := create_tween()
			fade_out.tween_property(_wasted_fade_rect, "modulate:a", 0.0, 0.95)
			await fade_out.finished
			if is_instance_valid(_wasted_fade_rect):
				_wasted_fade_rect.visible = false


func _on_campaign_completed() -> void:
	_close_modals()
	_victory_panel.visible = true
	_update_modal_backdrop()
	_tween_modal_open(_victory_panel)
	_play_ui_sfx("ui_open", -3.0, 1.05)
	GameManager.set_ui_modal(true)


func _has_blocking_modal_for_wheel() -> bool:
	return _sto_panel.visible or _weapon_panel.visible or _pause_panel.visible or _victory_panel.visible or _wasted_panel.visible or _is_big_map_open()


func _find_big_map() -> Node:
	if get_parent() != null:
		var bm := get_parent().get_node_or_null("BigMap")
		if bm != null:
			return bm
	if is_instance_valid(GameManager.world_node):
		return GameManager.world_node.get_node_or_null("BigMap")
	return null


func _is_big_map_open() -> bool:
	var bm := _find_big_map()
	return bm != null and bool(bm.get("visible"))


# ==============================================================================
# ВНУТРЕННИЙ КАНВАС МИНИКАРТЫ (GPS-ЛИНИИ, МЕТКИ, ВРАГИ, ДПС, АВТО, POI, ИГРОК)
# ==============================================================================
class _MinimapCanvas extends Control:
	var player_pos: Vector3 = Vector3.ZERO
	var player_yaw: float = 0.0
	var has_mission_target: bool = false
	var mission_target_pos: Vector3 = Vector3.ZERO
	var has_custom_waypoint: bool = false
	var custom_waypoint_pos: Vector3 = Vector3.ZERO
	var police_flash_phase: bool = false
	var enemy_positions: PackedVector2Array = PackedVector2Array()
	var police_positions: PackedVector2Array = PackedVector2Array()
	var police_car_positions: PackedVector2Array = PackedVector2Array()
	var police_heli_positions: PackedVector2Array = PackedVector2Array()
	var has_home_car: bool = false
	var home_car_pos: Vector2 = Vector2.ZERO
	var has_mission_car: bool = false
	var mission_car_pos: Vector2 = Vector2.ZERO
	var poi_markers: Array = []
	var search_zone_active: bool = false
	var search_zone_center: Vector3 = Vector3.ZERO
	var search_zone_radius: float = 120.0
	var lockdown_zone_active: bool = false
	var lockdown_zone_center: Vector3 = Vector3.ZERO
	var lockdown_zone_radius: float = 160.0
	var police_vision_cones: Array[Dictionary] = []
	var police_roadblocks: Array[Dictionary] = []
	var _world_data_loaded: bool = false
	var _roads: Array = []
	var _roundabouts: Array = []
	var _ob_west_bank: Array = []
	var _ob_east_bank: Array = []
	var _parks: Array = []
	var _buildings: Array = []
	var _bld_cells: Dictionary = {}

	func _ensure_world_data() -> void:
		if _world_data_loaded:
			return
		if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_minimap_world_data"):
			var d: Variant = GameManager.world_node.call("get_minimap_world_data")
			if d is Dictionary:
				var dd := d as Dictionary
				_roads = dd.get("roads", [])
				_roundabouts = dd.get("roundabouts", [])
				_ob_west_bank = dd.get("ob_west_bank", [])
				_ob_east_bank = dd.get("ob_east_bank", [])
				_parks = dd.get("parks", [])
				_buildings = dd.get("buildings", [])
				_bld_cells.clear()
				for br_var in _buildings:
					var br: Rect2 = br_var
					var ctr := br.get_center()
					var ck := Vector2i(floori(ctr.x / 200.0), floori(ctr.y / 200.0))
					if not _bld_cells.has(ck):
						_bld_cells[ck] = [br]
					else:
						(_bld_cells[ck] as Array).append(br)
				if not _roads.is_empty():
					_world_data_loaded = true

	func _world_xz_to_minimap(center: Vector2, px_per_m: float, world_xz: Vector2) -> Vector2:
		return center + Vector2(world_xz.x - player_pos.x, world_xz.y - player_pos.z) * px_per_m

	func _draw_2d_world_base(center: Vector2, px_per_m: float) -> void:
		_ensure_world_data()
		# 1. Матовый графитовый фон города (#0F1113)
		draw_rect(Rect2(Vector2.ZERO, size), Color("#0F1113"), true)
		var view_half_x := (size.x * 0.5) / px_per_m + 45.0
		var view_half_z := (size.y * 0.5) / px_per_m + 45.0
		var view_world := Rect2(player_pos.x - view_half_x, player_pos.z - view_half_z, view_half_x * 2.0, view_half_z * 2.0)

		# 2. Река Обь (дуга СВ -> В -> ЮВ)
		if _ob_west_bank.size() >= 2 and _ob_east_bank.size() == _ob_west_bank.size():
			var river_col := Color(0.09, 0.14, 0.19, 1.0)
			for i in range(_ob_west_bank.size() - 1):
				var wa := _ob_west_bank[i] as Vector2
				var wb := _ob_west_bank[i + 1] as Vector2
				var ea := _ob_east_bank[i] as Vector2
				var eb := _ob_east_bank[i + 1] as Vector2
				var poly := PackedVector2Array([
					_world_xz_to_minimap(center, px_per_m, wa),
					_world_xz_to_minimap(center, px_per_m, ea),
					_world_xz_to_minimap(center, px_per_m, eb),
					_world_xz_to_minimap(center, px_per_m, wb),
				])
				draw_colored_polygon(poly, river_col)

		for pk in _parks:
			var c: Vector2 = pk["center"]
			var sz: Vector2 = pk["size"]
			var park_r := Rect2(c - sz * 0.5, sz)
			if view_world.intersects(park_r):
				var p0 := _world_xz_to_minimap(center, px_per_m, park_r.position)
				draw_rect(Rect2(p0, park_r.size * px_per_m), Color(0.11, 0.15, 0.12, 1.0), true)

		# 3. Все реальные полилинии дорог (включая диагонали, пр. Ленина, Новый мост и Змеиногорский тракт)
		var road_col := Color(0.19, 0.21, 0.26, 1.0)
		var major_col := Color(0.28, 0.31, 0.37, 1.0)
		for r in _roads:
			var pts: Array = r["points"]
			var rw := float(r["width"])
			var col: Color = major_col if bool(r.get("major", false)) else road_col
			if bool(r.get("bridge", false)):
				col = Color(0.32, 0.35, 0.39, 1.0)
			var pts2 := PackedVector2Array()
			var any_vis := false
			for p2 in pts:
				var pv := p2 as Vector2
				if view_world.grow(280.0).has_point(pv):
					any_vis = true
				pts2.append(_world_xz_to_minimap(center, px_per_m, pv))
			if pts2.size() >= 2 and any_vis:
				draw_polyline(pts2, col, maxf(2.0, rw * px_per_m), true)

		# 3 кольцевые развязки
		for rb in _roundabouts:
			var c: Vector2 = rb["center"]
			var rad: float = float(rb["radius"])
			var rw: float = float(rb["width"])
			if view_world.intersects(Rect2(c - Vector2(rad + rw, rad + rw), Vector2((rad + rw) * 2.0, (rad + rw) * 2.0))):
				var rb_center := _world_xz_to_minimap(center, px_per_m, c)
				draw_arc(rb_center, rad * px_per_m, 0.0, TAU, 32, major_col, maxf(3.0, rw * px_per_m), true)
				draw_circle(rb_center, float(rb["island_r"]) * px_per_m, Color(0.11, 0.15, 0.12, 1.0))

		# 5. Реальные контуры зданий (с пространственным хэшем по чанкам 200м)
		var bld_fill := Color("#171A1D")
		var bld_edge := Color(0.34, 0.37, 0.40, 0.55)
		var gx0 := floori(view_world.position.x / 200.0) - 1
		var gx1 := floori(view_world.end.x / 200.0) + 1
		var gz0 := floori(view_world.position.y / 200.0) - 1
		var gz1 := floori(view_world.end.y / 200.0) + 1
		for gx in range(gx0, gx1 + 1):
			for gz in range(gz0, gz1 + 1):
				var bucket: Variant = _bld_cells.get(Vector2i(gx, gz), null)
				if bucket == null:
					continue
				for br_var in (bucket as Array):
					var br: Rect2 = br_var
					if view_world.intersects(br):
						var b0 := _world_xz_to_minimap(center, px_per_m, br.position)
						var bsz := br.size * px_per_m
						draw_rect(Rect2(b0, bsz), bld_fill, true)
						if bsz.x >= 4.0 and bsz.y >= 4.0:
							draw_rect(Rect2(b0, bsz), bld_edge, false, 1.0)

	func _draw() -> void:
		var center := size * 0.5
		var px_per_m := size.x / MINIMAP_WORLD_SPAN
		var clip_rect := Rect2(Vector2(4.0, 4.0), Vector2(maxf(8.0, size.x - 8.0), maxf(8.0, size.y - 8.0)))
		var dark_outline := Color(0.03, 0.05, 0.09, 0.95)

		_draw_2d_world_base(center, px_per_m)

		# 0. Зона красного оцепления (GTA 6 Lockdown) и зона активного поиска
		if lockdown_zone_active and lockdown_zone_radius > 1.0:
			var ld_pt := _world_xz_to_minimap(center, px_per_m, Vector2(lockdown_zone_center.x, lockdown_zone_center.z))
			var ld_r := lockdown_zone_radius * px_per_m
			var t_ld := Time.get_ticks_msec() * 0.0028
			var p_ld := 0.5 + 0.5 * sin(t_ld)
			draw_circle(ld_pt, ld_r, Color(0.86, 0.14, 0.14, 0.18 + 0.08 * p_ld))
			draw_arc(ld_pt, ld_r, 0.0, TAU, 56, Color(0.96, 0.22, 0.20, 0.82), 2.0, true)
		elif search_zone_active and search_zone_radius > 1.0:
			var sz_pt := _world_xz_to_minimap(center, px_per_m, Vector2(search_zone_center.x, search_zone_center.z))
			var sz_r := search_zone_radius * px_per_m
			var t_sec := Time.get_ticks_msec() * 0.0045
			var pulse := 0.5 + 0.5 * sin(t_sec)
			var sz_col := COL_CRIMSON.lerp(COL_POLICE_BLUE, pulse)
			draw_circle(sz_pt, sz_r, Color(sz_col.r, sz_col.g, sz_col.b, 0.16 + 0.08 * pulse))
			draw_arc(sz_pt, sz_r, 0.0, TAU, 48, Color(sz_col.r, sz_col.g, sz_col.b, 0.78), 1.8, true)

		if not police_roadblocks.is_empty():
			for rb in police_roadblocks:
				var rp: Vector3 = rb.get("pos", Vector3.ZERO)
				var rpt := _world_xz_to_minimap(center, px_per_m, Vector2(rp.x, rp.z))
				if rpt.x >= -10.0 and rpt.x <= size.x + 10.0 and rpt.y >= -10.0 and rpt.y <= size.y + 10.0:
					draw_rect(Rect2(rpt - Vector2(6, 3.5), Vector2(12, 7)), Color(0.10, 0.05, 0.05, 0.92), true)
					draw_rect(Rect2(rpt - Vector2(6, 3.5), Vector2(12, 7)), Color(1.0, 0.36, 0.18, 0.95), false, 1.5)
					draw_line(rpt - Vector2(4, 2), rpt + Vector2(4, 2), Color(1.0, 0.72, 0.24, 1.0), 1.5, true)

		# 0.5. Конусы обзора полиции в фазах поиска / оцепления
		for vc: Dictionary in police_vision_cones:
			var vpos: Vector2 = vc["pos"]
			var vdir: Vector2 = vc["dir"]
			var vrange: float = float(vc["range"]) * px_per_m
			var vhalf: float = float(vc["half_ang"])
			var cpt := _world_xz_to_minimap(center, px_per_m, vpos)
			if cpt.distance_to(center) > size.length() + vrange:
				continue
			var base_ang := atan2(vdir.y, vdir.x)
			var cpts := PackedVector2Array([cpt])
			for s_idx in range(9):
				var frac := float(s_idx) / 8.0
				var a := base_ang - vhalf + frac * (vhalf * 2.0)
				cpts.append(cpt + Vector2(cos(a), sin(a)) * vrange)
			draw_colored_polygon(cpts, Color(0.75, 0.86, 1.0, 0.15))
			draw_line(cpt, cpts[1], Color(0.85, 0.92, 1.0, 0.34), 1.0, true)
			draw_line(cpt, cpts[cpts.size() - 1], Color(0.85, 0.92, 1.0, 0.34), 1.0, true)

		# 1. Ближайшие POI (СТО, магазины, лавка, еда) — аккуратные приглушённые точки
		for entry in poi_markers:
			var pt := _world_xz_to_minimap(center, px_per_m, entry["pos"] as Vector2)
			if clip_rect.has_point(pt):
				var pcol: Color = entry["col"]
				draw_circle(pt, 3.2, dark_outline)
				draw_circle(pt, 2.2, pcol)

		# 2. GPS-линия и метка миссии (Кораллово-янтарный #FFA84C)
		if has_mission_target:
			_draw_gps_route(center, px_per_m, mission_target_pos, COL_AMBER, true)

		# 3. Пользовательская GPS-метка (Циановый #3DE0F5)
		if has_custom_waypoint:
			_draw_gps_route(center, px_per_m, custom_waypoint_pos, COL_CYAN, false)

		# 4. Домашнее авто игрока (мятно-зелёный квадрат) и миссионное авто
		if has_home_car:
			var hpt := _world_xz_to_minimap(center, px_per_m, home_car_pos)
			if clip_rect.has_point(hpt):
				draw_rect(Rect2(hpt - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), dark_outline, true)
				draw_rect(Rect2(hpt - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), COL_MINT, true)
		if has_mission_car:
			var mpt := _world_xz_to_minimap(center, px_per_m, mission_car_pos)
			if clip_rect.has_point(mpt):
				draw_rect(Rect2(mpt - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), dark_outline, true)
				draw_rect(Rect2(mpt - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), COL_GOLD, true)

		# 5. Живые враги (алые точки с тёмным контуром)
		for ep in enemy_positions:
			var pt := _world_xz_to_minimap(center, px_per_m, ep)
			if clip_rect.has_point(pt):
				draw_circle(pt, 4.3, dark_outline)
				draw_circle(pt, 3.1, COL_CRIMSON)

		# 6. Полиция и патрульные машины ДПС/ОМОН (мигающие сине-красные метки)
		var pol_col := COL_POLICE_BLUE if police_flash_phase else COL_CRIMSON
		var pol_alt := COL_CRIMSON if police_flash_phase else COL_POLICE_BLUE
		for pcp in police_car_positions:
			var pt := _world_xz_to_minimap(center, px_per_m, pcp)
			if clip_rect.has_point(pt):
				draw_circle(pt, 6.2, Color(pol_col.r, pol_col.g, pol_col.b, 0.28))
				draw_rect(Rect2(pt - Vector2(4.5, 3.0), Vector2(9.0, 6.0)), dark_outline, true)
				draw_rect(Rect2(pt - Vector2(3.5, 2.0), Vector2(3.5, 4.0)), pol_col, true)
				draw_rect(Rect2(pt + Vector2(0.0, -2.0), Vector2(3.5, 4.0)), pol_alt, true)
		for pp in police_positions:
			var pt := _world_xz_to_minimap(center, px_per_m, pp)
			if clip_rect.has_point(pt):
				draw_circle(pt, 4.4, dark_outline)
				draw_circle(pt, 3.2, pol_col)
		# Вертолёт полиции (вращающийся крест лопастей с подсветкой)
		var heli_ang := float(Time.get_ticks_msec()) * 0.012
		for hp2 in police_heli_positions:
			var pt := _world_xz_to_minimap(center, px_per_m, hp2)
			if clip_rect.has_point(pt):
				draw_circle(pt, 8.5, Color(pol_col.r, pol_col.g, pol_col.b, 0.25))
				var r1 := Vector2(cos(heli_ang), sin(heli_ang)) * 6.5
				var r2 := Vector2(-r1.y, r1.x)
				draw_line(pt - r1, pt + r1, dark_outline, 3.2)
				draw_line(pt - r2, pt + r2, dark_outline, 3.2)
				draw_line(pt - r1, pt + r1, Color(0.95, 0.96, 0.98, 0.95), 1.6)
				draw_line(pt - r2, pt + r2, pol_alt, 1.6)
				draw_circle(pt, 2.5, pol_col)

		# 7. Треугольник игрока в центре (чистый белый минимализм GTA 6)
		var fwd := Vector2(-sin(player_yaw), -cos(player_yaw)).normalized()
		var right := Vector2(-fwd.y, fwd.x)
		var tri := PackedVector2Array([
			center + fwd * 8.5,
			center - fwd * 5.5 + right * 6.0,
			center - fwd * 3.0,
			center - fwd * 5.5 - right * 6.0,
		])
		draw_colored_polygon(tri, Color(0.96, 0.97, 0.99, 1.0))
		var outline := PackedVector2Array([tri[0], tri[1], tri[2], tri[3], tri[0]])
		draw_polyline(outline, dark_outline, 1.8, true)

		# 8. Живые 24ч часы в правом нижнем углу миникарты (20 мин реального времени = сутки)
		var wm := get_node_or_null("/root/WeatherManager")
		var clock_str := str(wm.call("get_formatted_time")) if (wm != null and wm.has_method("get_formatted_time")) else "18:30"
		var pill_w := 44.0
		var pill_h := 17.0
		var pill_r := Rect2(size.x - pill_w - 6.0, size.y - pill_h - 5.0, pill_w, pill_h)
		draw_rect(pill_r, Color(0.055, 0.062, 0.082, 0.84), true)
		draw_rect(pill_r, Color(1.0, 1.0, 1.0, 0.16), false, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(pill_r.position.x, pill_r.position.y + 12.5), clock_str, HORIZONTAL_ALIGNMENT_CENTER, pill_w, 11, Color(0.95, 0.96, 0.99, 0.96))

		# Тонкая 1px светлая кромка радара GTA 6
		draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2(1.0, 1.0)), Color(1.0, 1.0, 1.0, 0.16), false, 1.0)

	func _draw_gps_route(center: Vector2, px_per_m: float, world_target: Vector3, col: Color, is_mission: bool) -> void:
		var delta_xz := Vector2(world_target.x - player_pos.x, world_target.z - player_pos.z)
		var dist_m := delta_xz.length()
		var raw_off := delta_xz * px_per_m
		var half_w := maxf(16.0, size.x * 0.5 - 12.0)
		var half_h := maxf(16.0, size.y * 0.5 - 12.0)
		var clamped_off := raw_off
		if absf(raw_off.x) > half_w or absf(raw_off.y) > half_h:
			var sx := half_w / maxf(absf(raw_off.x), 0.001)
			var sy := half_h / maxf(absf(raw_off.y), 0.001)
			clamped_off = raw_off * minf(sx, sy)

		var target_pt := center + clamped_off

		# Прокладываем реальный GPS-маршрут по дорожному графу (A* RoadGraph) на миникарте
		var route_2d := PackedVector2Array([center])
		if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
			var rg_var: Variant = GameManager.world_node.call("get_road_graph")
			if rg_var is RoadGraph:
				var route3: PackedVector3Array = (rg_var as RoadGraph).find_path(player_pos, world_target)
				for pt in route3:
					var pt_off := Vector2(pt.x - player_pos.x, pt.z - player_pos.z) * px_per_m
					var spt := Vector2(
						clampf(center.x + pt_off.x, 4.0, size.x - 4.0),
						clampf(center.y + pt_off.y, 4.0, size.y - 4.0)
					)
					if route_2d[route_2d.size() - 1].distance_squared_to(spt) > 4.0:
						route_2d.append(spt)
		if route_2d.size() < 2:
			route_2d.append(target_pt)

		if route_2d.size() >= 2 and clamped_off.length() > 8.0:
			var glow_col := Color(col.r, col.g, col.b, 0.30)
			draw_polyline(route_2d, glow_col, 6.0, true)
			draw_polyline(route_2d, Color(col.r, col.g, col.b, 0.94), 2.4, true)

		# Метка цели (ромб / круг с обводкой)
		if is_mission:
			draw_circle(target_pt, 7.0, Color(col.r, col.g, col.b, 0.32))
			draw_circle(target_pt, 4.5, col)
			draw_arc(target_pt, 4.5, 0.0, TAU, 16, Color(0.04, 0.05, 0.08, 0.95), 1.4, true)
		else:
			var d_pts := PackedVector2Array([
				target_pt + Vector2(0.0, -6.0),
				target_pt + Vector2(5.5, 0.0),
				target_pt + Vector2(0.0, 6.0),
				target_pt + Vector2(-5.5, 0.0),
			])
			draw_colored_polygon(d_pts, col)
			draw_polyline(PackedVector2Array([d_pts[0], d_pts[1], d_pts[2], d_pts[3], d_pts[0]]), Color(0.04, 0.05, 0.08, 0.95), 1.3, true)

		# Компактный индикатор дистанции в правом нижнем углу карты
		var font := ThemeDB.fallback_font
		var badge_y := size.y - 8.0 if is_mission else size.y - 21.0
		var dist_str := "%d м" % int(roundf(dist_m))
		draw_string(font, Vector2(size.x - 56.0, badge_y), dist_str, HORIZONTAL_ALIGNMENT_RIGHT, 48.0, 10, col)


# ==============================================================================
# 3D-ПРОЕКЦИЯ МАРКЕРОВ ЦЕЛИ МИССИИ И ПОЛЬЗОВАТЕЛЬСКОЙ МЕТКИ НА ЭКРАН
# ==============================================================================
class _WaypointOverlay extends Control:
	var cam: Camera3D = null
	var player_pos: Vector3 = Vector3.ZERO
	var has_mission_target: bool = false
	var mission_pos: Vector3 = Vector3.ZERO
	var has_custom_waypoint: bool = false
	var custom_pos: Vector3 = Vector3.ZERO

	func _draw() -> void:
		if not is_instance_valid(cam):
			return
		if has_custom_waypoint:
			_draw_marker(custom_pos, COL_WP_CYAN, "МЕТКА")
		if has_mission_target:
			_draw_marker(mission_pos, COL_GOLD, "ЦЕЛЬ")

	func _draw_marker(world_pos: Vector3, accent: Color, short_label: String) -> void:
		var vp_size := size
		if vp_size.x < 100.0 or vp_size.y < 100.0:
			return
		var proj_pos := world_pos + Vector3(0.0, 2.2, 0.0)
		var dist_m := int(roundf(player_pos.distance_to(world_pos)))
		var dist_str := "%d м" % dist_m
		var margin := 52.0
		var center := vp_size * 0.5

		var local_pt := cam.global_transform.affine_inverse() * proj_pos
		var is_behind := cam.is_position_behind(proj_pos) or local_pt.z >= -0.05
		var screen_pt := cam.unproject_position(proj_pos)
		var on_screen := (
			not is_behind
			and screen_pt.x >= margin
			and screen_pt.x <= vp_size.x - margin
			and screen_pt.y >= margin
			and screen_pt.y <= vp_size.y - margin
		)

		var font := ThemeDB.fallback_font
		var pill_text := "%s  %s" % [short_label, dist_str]
		var font_sz := 12
		var text_size := font.get_string_size(pill_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz)
		var pill_w := text_size.x + 16.0
		var pill_h := 22.0
		var dark_bg := Color(0.04, 0.06, 0.10, 0.80)
		var outline_col := Color(0.02, 0.03, 0.06, 0.95)

		if on_screen:
			var alpha_mult := clampf((float(dist_m) - 2.0) / 6.0, 0.48, 1.0)
			var col_a := Color(accent.r, accent.g, accent.b, alpha_mult)
			var glow_a := Color(accent.r, accent.g, accent.b, 0.26 * alpha_mult)
			var bg_a := Color(dark_bg.r, dark_bg.g, dark_bg.b, dark_bg.a * alpha_mult)
			var txt_a := Color(0.97, 0.98, 1.0, alpha_mult)

			# Ромб цели с мягким свечением
			var r_out := 13.0
			var r_in := 8.0
			var glow_pts := PackedVector2Array([
				screen_pt + Vector2(0.0, -r_out),
				screen_pt + Vector2(r_out, 0.0),
				screen_pt + Vector2(0.0, r_out),
				screen_pt + Vector2(-r_out, 0.0),
			])
			draw_colored_polygon(glow_pts, glow_a)

			var diam_pts := PackedVector2Array([
				screen_pt + Vector2(0.0, -r_in),
				screen_pt + Vector2(r_in, 0.0),
				screen_pt + Vector2(0.0, r_in),
				screen_pt + Vector2(-r_in, 0.0),
			])
			draw_colored_polygon(diam_pts, col_a)
			draw_polyline(
				PackedVector2Array([diam_pts[0], diam_pts[1], diam_pts[2], diam_pts[3], diam_pts[0]]),
				Color(outline_col.r, outline_col.g, outline_col.b, alpha_mult),
				1.8,
				true
			)
			draw_circle(screen_pt, 2.3, Color(1.0, 1.0, 1.0, 0.92 * alpha_mult))

			# Компактная плашка с подписью и дистанцией под ромбом
			var pill_pos := Vector2(
				clampf(screen_pt.x - pill_w * 0.5, 14.0, vp_size.x - pill_w - 14.0),
				clampf(screen_pt.y + r_in + 7.0, 14.0, vp_size.y - pill_h - 14.0)
			)
			var pill_rect := Rect2(pill_pos, Vector2(pill_w, pill_h))
			draw_rect(pill_rect, bg_a, true)
			draw_rect(pill_rect, Color(accent.r, accent.g, accent.b, 0.72 * alpha_mult), false, 1.2)
			draw_string(
				font,
				Vector2(pill_pos.x + 8.0, pill_pos.y + pill_h - 6.0),
				pill_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				font_sz,
				txt_a
			)
		else:
			# Точка за экраном или за спиной: фиксируем по рамке с отступом 52px + стрелка-шеврон
			var dir := Vector2.ZERO
			if is_behind:
				dir = Vector2(local_pt.x, -local_pt.y)
				if dir.length_squared() < 0.0001:
					dir = Vector2(0.0, 1.0)
			else:
				dir = screen_pt - center
				if dir.length_squared() < 0.0001:
					dir = Vector2(0.0, -1.0)
			var dir_norm := dir.normalized()

			var half_x := maxf(16.0, center.x - margin)
			var half_y := maxf(16.0, center.y - margin)
			var tx := half_x / maxf(absf(dir_norm.x), 0.0001)
			var ty := half_y / maxf(absf(dir_norm.y), 0.0001)
			var edge_pt := center + dir_norm * minf(tx, ty)

			# Направленный треугольник-шеврон
			var perp := Vector2(-dir_norm.y, dir_norm.x)
			var tip := edge_pt + dir_norm * 12.0
			var base_l := edge_pt - dir_norm * 7.0 + perp * 8.5
			var base_r := edge_pt - dir_norm * 7.0 - perp * 8.5
			var notch := edge_pt - dir_norm * 3.5

			draw_circle(edge_pt, 13.0, Color(accent.r, accent.g, accent.b, 0.22))
			var chev := PackedVector2Array([tip, base_l, notch, base_r])
			draw_colored_polygon(chev, accent)
			draw_polyline(PackedVector2Array([tip, base_l, notch, base_r, tip]), outline_col, 1.8, true)

			# Плашка с текстом, смещённая немного внутрь экрана от шеврона
			var inward := edge_pt - dir_norm * 26.0
			var pill_pos := Vector2(
				clampf(inward.x - pill_w * 0.5, 16.0, vp_size.x - pill_w - 16.0),
				clampf(inward.y - pill_h * 0.5, 16.0, vp_size.y - pill_h - 16.0)
			)
			var pill_rect := Rect2(pill_pos, Vector2(pill_w, pill_h))
			draw_rect(pill_rect, dark_bg, true)
			draw_rect(pill_rect, Color(accent.r, accent.g, accent.b, 0.78), false, 1.2)
			draw_string(
				font,
				Vector2(pill_pos.x + 8.0, pill_pos.y + pill_h - 6.0),
				pill_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				font_sz,
				Color(0.97, 0.98, 1.0, 0.96)
			)


class _CombatFeedbackOverlay extends Control:
	var cam: Camera3D = null
	var _damage_flash: float = 0.0
	var _low_hp_on: bool = false
	var _low_hp_intensity: float = 0.0
	var _low_hp_alpha: float = 0.0
	var _pulse_time: float = 0.0
	var _omon_timer: float = 0.0
	var _omon_duration: float = 3.8
	var _sprint_intensity: float = 0.0
	var _sprint_target: float = 0.0
	var _sprint_phase: float = 0.0
	var _hit_indicators: Array[Dictionary] = []
	var _detect_active: bool = false
	var _detect_progress: float = 0.0
	var _detect_smooth: float = 0.0
	var _detect_source_pos: Vector3 = Vector3.ZERO
	var _nearby_police: Array = []
	var _siren_edge_time: float = 0.0

	func set_detection(active: bool, progress: float, source_pos: Vector3) -> void:
		_detect_active = active
		_detect_progress = clampf(progress, 0.0, 1.0)
		_detect_source_pos = source_pos

	func set_nearby_police(entries: Array) -> void:
		_nearby_police = entries

	func trigger_hit(strength: float, source_pos: Vector3, has_source: bool) -> void:
		_damage_flash = clampf(_damage_flash + strength * 0.85, 0.32, 1.0)
		if has_source:
			_hit_indicators.append({
				"source_pos": source_pos,
				"timer": 1.35,
				"max_time": 1.35,
				"strength": clampf(strength, 0.45, 1.0),
			})
			if _hit_indicators.size() > 6:
				_hit_indicators.pop_front()
		queue_redraw()

	func set_low_hp(active: bool, intensity: float) -> void:
		_low_hp_on = active
		_low_hp_intensity = clampf(intensity, 0.0, 1.0)

	func trigger_omon_arrival() -> void:
		_omon_timer = _omon_duration
		queue_redraw()

	func set_sprint_intensity(val: float) -> void:
		_sprint_target = clampf(val, 0.0, 1.0)

	func tick(delta: float) -> void:
		var dirty := false
		if _damage_flash > 0.001:
			_damage_flash = maxf(0.0, _damage_flash - delta * 1.45)
			dirty = true
		var target_low := _low_hp_intensity if _low_hp_on else 0.0
		if absf(_low_hp_alpha - target_low) > 0.005 or _low_hp_alpha > 0.005:
			_low_hp_alpha = lerpf(_low_hp_alpha, target_low, clampf(delta * 4.0, 0.0, 1.0))
			_pulse_time += delta * (3.8 + _low_hp_alpha * 2.4)
			dirty = true
		if _omon_timer > 0.0:
			_omon_timer = maxf(0.0, _omon_timer - delta)
			dirty = true
		if absf(_sprint_intensity - _sprint_target) > 0.004 or _sprint_intensity > 0.004:
			_sprint_intensity = lerpf(_sprint_intensity, _sprint_target, clampf(delta * 8.0, 0.0, 1.0))
			if _sprint_intensity < 0.003 and _sprint_target <= 0.001:
				_sprint_intensity = 0.0
			_sprint_phase += delta * 14.0
			dirty = true
		for i in range(_hit_indicators.size() - 1, -1, -1):
			_hit_indicators[i]["timer"] = float(_hit_indicators[i]["timer"]) - delta
			if float(_hit_indicators[i]["timer"]) <= 0.0:
				_hit_indicators.remove_at(i)
			dirty = true
		var det_target := _detect_progress if _detect_active else 0.0
		if absf(_detect_smooth - det_target) > 0.004 or _detect_smooth > 0.004:
			_detect_smooth = lerpf(_detect_smooth, det_target, clampf(delta * 14.0, 0.0, 1.0))
			if _detect_smooth < 0.004 and not _detect_active:
				_detect_smooth = 0.0
			dirty = true
		if not _nearby_police.is_empty():
			_siren_edge_time += delta * 6.8
			dirty = true
		if dirty:
			queue_redraw()

	func _draw_vignette(vp: Vector2, col: Color, strength: float, depth_frac: float = 0.20) -> void:
		if strength <= 0.004:
			return
		var layers := 5
		var max_w := vp.x * depth_frac
		var max_h := vp.y * depth_frac
		for i in range(layers):
			var t := float(i + 1) / float(layers)
			var w := max_w * t
			var h := max_h * t
			var a := strength * pow(1.0 - float(i) / float(layers), 1.65) * 0.28
			var c := Color(col.r, col.g, col.b, a)
			draw_rect(Rect2(0.0, 0.0, vp.x, h), c, true)
			draw_rect(Rect2(0.0, vp.y - h, vp.x, h), c, true)
			draw_rect(Rect2(0.0, h, w, maxf(0.0, vp.y - h * 2.0)), c, true)
			draw_rect(Rect2(vp.x - w, h, w, maxf(0.0, vp.y - h * 2.0)), c, true)

	func _draw() -> void:
		var vp := size
		if vp.x <= 10.0 or vp.y <= 10.0:
			return

		# 0. Динамическая виньетка скорости на быстром беге (GTA 6 sprint feel)
		if _sprint_intensity > 0.015:
			_draw_vignette(vp, Color(0.02, 0.03, 0.05, 1.0), _sprint_intensity * 0.48, 0.16)
			if _sprint_intensity > 0.35:
				var streak_a := clampf((_sprint_intensity - 0.35) / 0.65, 0.0, 1.0) * 0.085
				var ctr := vp * 0.5
				var max_r := ctr.length()
				for k in range(12):
					var ang := (TAU * float(k) / 12.0) + sin(_sprint_phase * 0.35 + float(k)) * 0.05
					var dir_v := Vector2(cos(ang), sin(ang))
					var p_out := ctr + dir_v * max_r
					var p_in := ctr + dir_v * (max_r * lerpf(0.84, 0.74, _sprint_intensity))
					draw_line(p_in, p_out, Color(0.92, 0.94, 0.98, streak_a), 1.3, true)

		# 1. Краснеющий экран при попадании + пульсирующая виньетка при критическом HP
		var beat := 0.55 + 0.45 * pow(maxf(0.0, sin(_pulse_time)), 3.0)
		var red_alpha := clampf(_damage_flash * 0.85 + _low_hp_alpha * beat * 0.68, 0.0, 1.0)
		if red_alpha > 0.005:
			_draw_vignette(vp, Color(0.72, 0.05, 0.04, 1.0), red_alpha, 0.22)
			if _damage_flash > 0.15:
				draw_rect(Rect2(Vector2.ZERO, vp), Color(0.68, 0.04, 0.03, _damage_flash * 0.14), true)

		# 2. Эффект прибытия ОМОН (4 звезды): красно-синие стробы по краям + тактическая рамка
		if _omon_timer > 0.0:
			var t_norm := clampf(_omon_timer / _omon_duration, 0.0, 1.0)
			var env := sin(minf(1.0, (1.0 - t_norm) * 5.0) * PI * 0.5) * smoothstep(0.0, 0.35, t_norm)
			var strobe := sin((_omon_duration - _omon_timer) * 19.0)
			var left_col := Color(0.78, 0.09, 0.08, 1.0) if strobe >= 0.0 else Color(0.12, 0.34, 0.78, 1.0)
			var right_col := Color(0.12, 0.34, 0.78, 1.0) if strobe >= 0.0 else Color(0.78, 0.09, 0.08, 1.0)
			var band_w := vp.x * 0.14
			for k in range(4):
				var frac := float(k + 1) / 4.0
				var a := env * (1.0 - float(k) / 4.0) * 0.20
				draw_rect(Rect2(0.0, 0.0, band_w * frac, vp.y), Color(left_col.r, left_col.g, left_col.b, a), true)
				draw_rect(Rect2(vp.x - band_w * frac, 0.0, band_w * frac, vp.y), Color(right_col.r, right_col.g, right_col.b, a), true)
			# Тонкая тактическая рамка тревоги по периметру
			draw_rect(Rect2(8.0, 8.0, vp.x - 16.0, vp.y - 16.0), Color(0.82, 0.14, 0.12, env * 0.45), false, 2.0)

		# 2.5. Красивые красно-синие мигалки по граням экрана со стороны ближайших патрулей (GTA 6 style)
		if not _nearby_police.is_empty() and is_instance_valid(cam):
			_draw_police_edge_glows(vp)

		# 2.8. Направленная шкала опознания полиции (GTA 6 Detection Arc)
		if _detect_smooth > 0.008 and is_instance_valid(cam):
			_draw_detection_arc(vp)

		# 3. Направленные метки попадания вокруг центра экрана (откуда стреляли/ударили)
		if _hit_indicators.is_empty() or not is_instance_valid(cam):
			return
		var center := vp * 0.5
		var radius := minf(vp.x, vp.y) * 0.165
		var cam_fwd := -cam.global_transform.basis.z
		cam_fwd.y = 0.0
		if cam_fwd.length_squared() < 0.0001:
			cam_fwd = Vector3.FORWARD
		else:
			cam_fwd = cam_fwd.normalized()
		var cam_right := cam.global_transform.basis.x
		cam_right.y = 0.0
		if cam_right.length_squared() < 0.0001:
			cam_right = Vector3.RIGHT
		else:
			cam_right = cam_right.normalized()

		for ind in _hit_indicators:
			var src: Vector3 = ind["source_pos"]
			var rel := src - cam.global_position
			rel.y = 0.0
			if rel.length_squared() < 0.01:
				continue
			rel = rel.normalized()
			# screen_angle: 0 = вверх (спереди), +PI/2 = справа, PI = снизу (сзади), -PI/2 = слева
			var ang := atan2(rel.dot(cam_right), rel.dot(cam_fwd))
			var dir2 := Vector2(sin(ang), -cos(ang))
			var perp2 := Vector2(-dir2.y, dir2.x)
			var life := clampf(float(ind["timer"]) / maxf(0.01, float(ind["max_time"])), 0.0, 1.0)
			var alpha := clampf(life * 1.15 * float(ind["strength"]), 0.0, 0.96)
			var col_fill := Color(0.86, 0.12, 0.10, alpha)
			var col_edge := Color(1.0, 0.42, 0.36, alpha * 0.85)

			# Дуга + заострённый шеврон, указывающий направление угрозы
			var arc_center := center + dir2 * radius
			var tip := center + dir2 * (radius + 20.0)
			var wing_l := arc_center - dir2 * 6.0 + perp2 * 22.0
			var wing_r := arc_center - dir2 * 6.0 - perp2 * 22.0
			var inner := arc_center - dir2 * 2.0
			var poly := PackedVector2Array([tip, wing_l, inner, wing_r])
			draw_colored_polygon(poly, col_fill)
			draw_polyline(PackedVector2Array([wing_l, tip, wing_r]), col_edge, 2.0, true)

	func _draw_police_edge_glows(vp: Vector2) -> void:
		var cam_fwd := -cam.global_transform.basis.z
		cam_fwd.y = 0.0
		cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.0001 else Vector3.FORWARD
		var cam_right := cam.global_transform.basis.x
		cam_right.y = 0.0
		cam_right = cam_right.normalized() if cam_right.length_squared() > 0.0001 else Vector3.RIGHT

		var center := vp * 0.5
		var half_x := maxf(24.0, center.x)
		var half_y := maxf(24.0, center.y)
		var max_cops := mini(4, _nearby_police.size())
		for i in range(max_cops):
			var entry: Dictionary = _nearby_police[i]
			var cpos: Vector3 = entry.get("pos", Vector3.ZERO)
			var dist := float(entry.get("dist", 90.0))
			var prox := clampf(1.0 - dist / 125.0, 0.14, 1.0)
			var rel := cpos - cam.global_position
			rel.y = 0.0
			if rel.length_squared() < 0.04:
				continue
			rel = rel.normalized()
			var ang := atan2(rel.dot(cam_right), rel.dot(cam_fwd))
			var dir2 := Vector2(sin(ang), -cos(ang))
			var tx := half_x / maxf(absf(dir2.x), 0.0001)
			var ty := half_y / maxf(absf(dir2.y), 0.0001)
			var edge_pt := center + dir2 * minf(tx, ty)

			# Плавное переключение красный ↔ синий со сдвигом фазы по патрулю
			var strobe := sin(_siren_edge_time + float(i) * 1.9)
			var col_r := Color(0.95, 0.15, 0.16, 1.0)
			var col_b := Color(0.14, 0.48, 1.0, 1.0)
			var glow_col := col_r.lerp(col_b, clampf(0.5 + 0.5 * strobe, 0.0, 1.0))
			var pulse_amp := 0.72 + 0.28 * absf(strobe)
			var base_r := lerpf(58.0, 155.0, prox)
			var base_a := lerpf(0.14, 0.34, prox) * pulse_amp

			# Многослойное мягкое свечение по самой кромке экрана
			for layer_idx in range(4):
				var frac := float(layer_idx + 1) / 4.0
				var rad := base_r * frac
				var a := base_a * pow(1.0 - float(layer_idx) / 4.0, 1.75) * 0.58
				draw_circle(edge_pt, rad, Color(glow_col.r, glow_col.g, glow_col.b, a))
			# Яркий тонкий блик вдоль грани экрана
			var tangent := Vector2(-dir2.y, dir2.x)
			var span := lerpf(42.0, 118.0, prox)
			draw_line(
				edge_pt - tangent * span,
				edge_pt + tangent * span,
				Color(glow_col.r, glow_col.g, glow_col.b, base_a * 1.35),
				4.5,
				true
			)

	func _draw_detection_arc(vp: Vector2) -> void:
		var cam_fwd := -cam.global_transform.basis.z
		cam_fwd.y = 0.0
		cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.0001 else Vector3.FORWARD
		var cam_right := cam.global_transform.basis.x
		cam_right.y = 0.0
		cam_right = cam_right.normalized() if cam_right.length_squared() > 0.0001 else Vector3.RIGHT

		var rel := _detect_source_pos - cam.global_position
		rel.y = 0.0
		var ang := 0.0
		if rel.length_squared() > 0.01:
			rel = rel.normalized()
			ang = atan2(rel.dot(cam_right), rel.dot(cam_fwd))
		# В 2D canvas: угол 0 = вправо, -PI/2 = вверх (спереди от камеры)
		var canvas_ang := ang - PI * 0.5
		var center := vp * 0.5
		var radius := minf(vp.x, vp.y) * 0.195
		var max_half_span := deg_to_rad(28.0)

		# Цвет шкалы опознания: белый → янтарный → алый
		var c_white := Color(0.96, 0.97, 0.99, 1.0)
		var c_amber := Color(0.98, 0.72, 0.22, 1.0)
		var c_red := Color(0.96, 0.18, 0.16, 1.0)
		var fill_col := c_white.lerp(c_amber, clampf(_detect_smooth * 1.7, 0.0, 1.0)) if _detect_smooth < 0.6 else c_amber.lerp(c_red, clampf((_detect_smooth - 0.6) / 0.4, 0.0, 1.0))
		var fade_a := clampf(_detect_smooth * 4.5, 0.25, 0.96)

		# Тёмная подложка дуги
		draw_arc(center, radius, canvas_ang - max_half_span, canvas_ang + max_half_span, 24, Color(0.04, 0.05, 0.07, 0.62 * fade_a), 7.5, true)
		# Заполняющаяся шкала из центра дуги в обе стороны (светится со стороны копа!)
		var cur_half := max_half_span * clampf(_detect_smooth, 0.04, 1.0)
		draw_arc(center, radius, canvas_ang - cur_half, canvas_ang + cur_half, 24, Color(fill_col.r, fill_col.g, fill_col.b, 0.26 * fade_a), 12.0, true)
		draw_arc(center, radius, canvas_ang - cur_half, canvas_ang + cur_half, 24, Color(fill_col.r, fill_col.g, fill_col.b, fade_a), 4.2, true)

		# Направленный треугольник-указатель на вершине дуги
		var dir2 := Vector2(cos(canvas_ang), sin(canvas_ang))
		var perp2 := Vector2(-dir2.y, dir2.x)
		var tip := center + dir2 * (radius + 14.0)
		var bl := center + dir2 * (radius + 5.0) + perp2 * 6.5
		var br := center + dir2 * (radius + 5.0) - perp2 * 6.5
		draw_colored_polygon(PackedVector2Array([tip, bl, br]), Color(fill_col.r, fill_col.g, fill_col.b, fade_a))


# ==============================================================================
# ИКОНКИ ПРИМЕТ ПОДОЗРЕВАЕМОГО (GTA 6: АВТО, ОРУЖИЕ, УБИЙСТВО) ОКОЛО ЗВЁЗД
# ==============================================================================
class _WantedTraitsIcons extends Control:
	var traits: Dictionary = {}

	func _draw() -> void:
		if traits.is_empty():
			return
		var slots: Array[String] = []
		if bool(traits.get("vehicle_known", false)):
			slots.append("vehicle")
		if bool(traits.get("weapon_known", false)):
			slots.append("weapon")
		if bool(traits.get("lethal_crime", false)):
			slots.append("lethal")
		if slots.is_empty():
			return

		var badge_sz := 22.0
		var gap := 6.0
		var x := size.x - badge_sz
		var y := (size.y - badge_sz) * 0.5
		# Рисуем справа налево, прижимая к звёздам розыска
		for i in range(slots.size() - 1, -1, -1):
			var kind := slots[i]
			var rect := Rect2(x, y, badge_sz, badge_sz)
			var ctr := rect.get_center()
			match kind:
				"vehicle":
					var matched := bool(traits.get("vehicle_matched", false))
					var ccol: Color = traits.get("vehicle_color", Color(0.90, 0.90, 0.92)) as Color
					var bg_a := 0.82 if matched else 0.42
					var fg_a := 0.98 if matched else 0.36
					draw_rect(rect, Color(0.06, 0.07, 0.09, bg_a), true)
					draw_rect(rect, Color(ccol.r, ccol.g, ccol.b, 0.85 if matched else 0.30), false, 1.2)
					# Минималистичный силуэт машины (кузов + крыша + колёса)
					var ic := Color(ccol.r, ccol.g, ccol.b, fg_a).lightened(0.28)
					draw_rect(Rect2(ctr.x - 7.0, ctr.y - 1.0, 14.0, 5.0), ic, true)
					var roof := PackedVector2Array([
						Vector2(ctr.x - 4.5, ctr.y - 1.0),
						Vector2(ctr.x - 3.0, ctr.y - 5.0),
						Vector2(ctr.x + 3.0, ctr.y - 5.0),
						Vector2(ctr.x + 4.5, ctr.y - 1.0),
					])
					draw_colored_polygon(roof, ic)
					draw_circle(Vector2(ctr.x - 4.2, ctr.y + 4.5), 2.0, Color(0.95, 0.95, 0.97, fg_a))
					draw_circle(Vector2(ctr.x + 4.2, ctr.y + 4.5), 2.0, Color(0.95, 0.95, 0.97, fg_a))
					if not matched:
						draw_line(rect.position + Vector2(3, 19), rect.position + Vector2(19, 3), Color(0.65, 0.68, 0.72, 0.65), 1.4, true)
				"weapon":
					var vis := bool(traits.get("weapon_visible_now", false))
					var bg_a := 0.82 if vis else 0.42
					var fg_a := 0.96 if vis else 0.36
					draw_rect(rect, Color(0.06, 0.07, 0.09, bg_a), true)
					draw_rect(rect, Color(0.95, 0.76, 0.28, 0.82 if vis else 0.28), false, 1.2)
					var ic := Color(0.96, 0.96, 0.98, fg_a)
					# Минималистичный силуэт пистолета/автомата
					draw_rect(Rect2(ctr.x - 6.5, ctr.y - 3.5, 13.0, 3.2), ic, true)
					draw_rect(Rect2(ctr.x - 5.5, ctr.y - 0.5, 3.5, 6.0), ic, true)
					if not vis:
						draw_line(rect.position + Vector2(3, 19), rect.position + Vector2(19, 3), Color(0.65, 0.68, 0.72, 0.65), 1.4, true)
				"lethal":
					draw_rect(rect, Color(0.24, 0.04, 0.05, 0.90), true)
					draw_rect(rect, Color(0.96, 0.22, 0.20, 0.92), false, 1.3)
					# Минималистичный череп / знак особо опасного преступника
					var ic := Color(0.98, 0.92, 0.92, 0.96)
					draw_circle(Vector2(ctr.x, ctr.y - 1.5), 5.0, ic)
					draw_rect(Rect2(ctr.x - 3.0, ctr.y + 2.0, 6.0, 3.5), ic, true)
					draw_circle(Vector2(ctr.x - 2.0, ctr.y - 1.5), 1.3, Color(0.18, 0.02, 0.03, 1.0))
					draw_circle(Vector2(ctr.x + 2.0, ctr.y - 1.5), 1.3, Color(0.18, 0.02, 0.03, 1.0))
			x -= (badge_sz + gap)


class _ReticleRingControl extends Control:
	var ring_radius: float = 12.0

	func _draw() -> void:
		draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.42), 1.3, true)
