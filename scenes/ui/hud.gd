extends CanvasLayer
## Тонкий координатор игрового HUD: собирает виджеты из widgets/ и модалки из modals/.

const WEAPON_WHEEL_SCRIPT := preload("res://scenes/ui/weapon_wheel.gd")
const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")
const CombatFeedbackScript := preload("res://scenes/ui/widgets/combat_feedback_overlay.gd")
const WaypointOverlayScript := preload("res://scenes/ui/widgets/waypoint_overlay.gd")
const MinimapWidgetScript := preload("res://scenes/ui/widgets/minimap_widget.gd")
const WantedWidgetScript := preload("res://scenes/ui/widgets/wanted_hud_widget.gd")
const CombatWidgetScript := preload("res://scenes/ui/widgets/combat_hud_widget.gd")
const VehicleWidgetScript := preload("res://scenes/ui/widgets/vehicle_hud_widget.gd")
const NotifyWidgetScript := preload("res://scenes/ui/widgets/notification_widget.gd")
const CutsceneWidgetScript := preload("res://scenes/ui/widgets/cutscene_overlay_widget.gd")
const StoModalScript := preload("res://scenes/ui/modals/sto_modal.gd")
const WeaponShopModalScript := preload("res://scenes/ui/modals/weapon_shop_modal.gd")
const PauseModalScript := preload("res://scenes/ui/modals/pause_modal.gd")

var _root: Control
var _combat_overlay: Control
var _waypoint_overlay: Control
var _bottom_right_box: VBoxContainer
var _modal_backdrop: Control
var _weapon_wheel: WeaponWheelOverlay

# Совместимость со старыми тестами (get("_..."))
var _top_left_box: VBoxContainer
var _top_right_box: VBoxContainer
var _bottom_left_box: VBoxContainer
var _minimap_panel: PanelContainer
var _minimap_overlay: Control
var _partner_row: HBoxContainer
var _wanted_traits_icons: Control
var _letterbox_top: ColorRect
var _letterbox_bot: ColorRect

var _w_minimap: MinimapWidgetScript
var _w_wanted: WantedWidgetScript
var _w_combat: CombatWidgetScript
var _w_vehicle: VehicleWidgetScript
var _w_notify: NotifyWidgetScript
var _w_cutscene: CutsceneWidgetScript
var _m_sto: StoModalScript
var _m_weapon: WeaponShopModalScript
var _m_pause: PauseModalScript

var _local_custom_wp_active: bool = false
var _local_custom_wp_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build_ui()
	_connect_signals()
	GameManager.emit_all_hud()
	_w_notify.sync_fps_visibility()
	_w_notify.refresh_objective_visibility()


func _exit_tree() -> void:
	if Engine.time_scale != 1.0:
		Engine.time_scale = 1.0


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiGlass.get_shared_theme()
	add_child(_root)

	_combat_overlay = CombatFeedbackScript.new()
	_combat_overlay.name = "CombatFeedbackOverlay"
	_combat_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combat_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_combat_overlay)

	_waypoint_overlay = WaypointOverlayScript.new()
	_waypoint_overlay.name = "WaypointOverlay3D"
	_waypoint_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_waypoint_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waypoint_overlay.visible = false
	_root.add_child(_waypoint_overlay)

	_w_minimap = MinimapWidgetScript.new()
	_w_wanted = WantedWidgetScript.new()
	_w_combat = CombatWidgetScript.new()
	_w_vehicle = VehicleWidgetScript.new()
	_w_notify = NotifyWidgetScript.new()
	_w_cutscene = CutsceneWidgetScript.new()
	_m_sto = StoModalScript.new()
	_m_weapon = WeaponShopModalScript.new()
	_m_pause = PauseModalScript.new()
	for child_mod in [_w_minimap, _w_wanted, _w_combat, _w_vehicle, _w_notify, _w_cutscene, _m_sto, _m_weapon, _m_pause]:
		add_child(child_mod)

	_w_minimap.build(_root)
	_w_notify.build_top_left(_root)
	_w_wanted.build(_root)

	_bottom_right_box = VBoxContainer.new()
	_bottom_right_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_bottom_right_box.offset_left = -280.0
	_bottom_right_box.offset_top = -120.0
	_bottom_right_box.offset_right = -24.0
	_bottom_right_box.offset_bottom = -24.0
	_bottom_right_box.alignment = BoxContainer.ALIGNMENT_END
	_bottom_right_box.add_theme_constant_override("separation", 2)
	_bottom_right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bottom_right_box)

	_w_vehicle.build_speedometer(_bottom_right_box)
	_w_combat.build_weapon_box(_bottom_right_box)
	_w_combat.build_crosshair(_root)
	_w_notify.build_center_banners(_root)
	_w_vehicle.build_radio_banner(_w_notify.top_c)
	_w_notify.build_banner_stack()
	_w_cutscene.build(_root)

	_build_modal_backdrop()
	_m_sto.build(_root)
	_m_weapon.build(_root)
	_m_pause.build(_root)

	_weapon_wheel = WEAPON_WHEEL_SCRIPT.new()
	_weapon_wheel.set_blocking_check(_has_blocking_modal_for_wheel)
	_root.add_child(_weapon_wheel)

	_top_left_box = _w_notify.top_left_box
	_top_right_box = _w_wanted.top_right_box
	_bottom_left_box = _w_minimap.bottom_left_box
	_minimap_panel = _w_minimap.minimap_panel
	_minimap_overlay = _w_minimap.minimap_overlay
	_partner_row = _w_minimap.partner_row
	_wanted_traits_icons = _w_wanted.wanted_traits_icons
	_letterbox_top = _w_cutscene.letterbox_top
	_letterbox_bot = _w_cutscene.letterbox_bot


func _build_modal_backdrop() -> void:
	_modal_backdrop = Control.new()
	_modal_backdrop.visible = false
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_modal_backdrop)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.color = Color(0.02, 0.03, 0.06, 0.52)
	_modal_backdrop.add_child(dim)


func _update_modal_backdrop() -> void:
	var any_center := _m_sto.sto_panel.visible or _m_weapon.weapon_panel.visible or _m_pause.pause_panel.visible or _w_cutscene.victory_panel.visible
	_modal_backdrop.visible = any_center


func _connect_signals() -> void:
	EventBus.money_changed.connect(_w_wanted.on_money_changed)
	EventBus.hp_changed.connect(_w_minimap.on_hp_changed)
	EventBus.stamina_changed.connect(_w_minimap.on_stamina_changed)
	EventBus.wanted_level_changed.connect(_w_wanted.on_wanted_changed)
	EventBus.wanted_blinking_changed.connect(_w_wanted.on_wanted_blinking)
	EventBus.wanted_phase_changed.connect(func(_p: int, _tl: float, _tt: float) -> void: _w_wanted.on_wanted_traits_changed(GameManager.wanted_traits))
	EventBus.wanted_traits_changed.connect(_w_wanted.on_wanted_traits_changed)
	EventBus.police_detection_changed.connect(func(a: bool, p: float, sp: Vector3) -> void:
		if is_instance_valid(_combat_overlay): _combat_overlay.call("set_detection", a, p, sp)
	)
	EventBus.lockdown_zone_changed.connect(func(_a: bool, _c: Vector3, _r: float) -> void: _w_minimap.update_minimap(_get_player_pos(), _get_custom_waypoint()))
	EventBus.search_zone_changed.connect(func(_a: bool, _c: Vector3, _r: float) -> void: _w_minimap.update_minimap(_get_player_pos(), _get_custom_waypoint()))
	EventBus.show_fps_changed.connect(func(enabled: bool) -> void:
		if is_instance_valid(_w_notify._fps_label): _w_notify._fps_label.visible = enabled and not GameManager.in_cutscene
	)
	EventBus.weapon_changed.connect(_w_combat.on_weapon_changed)
	EventBus.ammo_changed.connect(_w_combat.on_ammo_changed)
	EventBus.interaction_prompt_changed.connect(_w_notify.on_prompt_changed)
	EventBus.mission_objective_changed.connect(_w_notify.on_objective_changed)
	EventBus.mission_banner_requested.connect(_w_notify.on_mission_banner)
	EventBus.robbery_progress_changed.connect(_w_notify.on_robbery_progress)
	EventBus.arrest_progress_changed.connect(_w_notify.on_arrest_progress)
	EventBus.player_arrested.connect(_w_notify.on_player_arrested)
	EventBus.shop_ui_requested.connect(_on_shop_ui_requested)
	EventBus.cutscene_started.connect(_on_cutscene_started)
	EventBus.cutscene_ended.connect(_on_cutscene_ended)
	EventBus.player_died.connect(_w_cutscene.on_player_died)
	EventBus.player_damaged.connect(func(amount: float, sp: Vector3, has_s: bool) -> void:
		if is_instance_valid(_combat_overlay): _combat_overlay.call("trigger_hit", clampf(amount / 26.0, 0.28, 1.0), sp, has_s)
	)
	EventBus.omon_deployed.connect(_on_omon_deployed)
	EventBus.hitmarker_triggered.connect(_w_combat.on_hitmarker)
	EventBus.speed_changed.connect(_w_vehicle.on_speed_changed)
	EventBus.player_entered_car.connect(_on_entered_car)
	EventBus.player_exited_car.connect(_on_exited_car)
	EventBus.game_notification.connect(_w_notify.on_game_notification)

	_m_sto.close_requested.connect(_close_modals)
	_m_weapon.close_requested.connect(_close_modals)
	_m_pause.toggle_requested.connect(_toggle_pause)
	_m_pause.return_menu_requested.connect(_w_cutscene.return_to_main_menu)
	_w_cutscene.modal_backdrop_needed.connect(_update_modal_backdrop)
	_w_cutscene.close_modals_needed.connect(_close_modals)

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_signal("subtitle_changed"):
		vm.connect("subtitle_changed", _w_cutscene.on_subtitle_changed)
	var rm := get_node_or_null("/root/RadioManager")
	if rm != null and rm.has_signal("station_changed"):
		rm.connect("station_changed", _w_vehicle.on_radio_station_changed)
	var mm := get_node_or_null("/root/MissionManager")
	if mm != null and mm.has_signal("campaign_completed"):
		mm.connect("campaign_completed", _w_cutscene.on_campaign_completed)
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null:
		if wm.has_signal("weather_changed"): wm.connect("weather_changed", _m_pause.on_weather_changed)
		if wm.has_signal("quality_changed"): wm.connect("quality_changed", _m_pause.on_quality_changed)
	_m_pause.sync_weather_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not GameManager.game_started or GameManager.in_cutscene:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc in [KEY_TAB, KEY_Q, KEY_1, KEY_2, KEY_3, KEY_4]:
			_w_combat.show_weapon_hud()
		if kc == KEY_ESCAPE:
			if is_instance_valid(_w_cutscene.wasted_panel) and _w_cutscene.wasted_panel.visible:
				get_viewport().set_input_as_handled()
				return
			if is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open:
				_weapon_wheel.close_wheel(false)
				get_viewport().set_input_as_handled()
			elif _m_sto.sto_panel.visible or _m_weapon.weapon_panel.visible:
				_close_modals()
				get_viewport().set_input_as_handled()
			elif _w_cutscene.victory_panel.visible:
				_w_cutscene.victory_panel.visible = false
				_update_modal_backdrop()
				GameManager.set_ui_modal(false)
				get_viewport().set_input_as_handled()
			elif not _is_big_map_open():
				_toggle_pause()
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var map_open := _is_big_map_open()
	if is_instance_valid(_root) and not GameManager.in_cutscene:
		var want_hud_vis := not map_open
		if _top_left_box.visible != (want_hud_vis and _top_left_box.get_child_count() > 0):
			for box in [_top_left_box, _top_right_box, _bottom_left_box, _bottom_right_box]:
				box.visible = want_hud_vis
	if map_open:
		if is_instance_valid(_combat_overlay): _combat_overlay.visible = false
		if is_instance_valid(_waypoint_overlay): _waypoint_overlay.visible = false
		return
	elif not GameManager.in_cutscene and is_instance_valid(_combat_overlay) and not _combat_overlay.visible:
		_combat_overlay.visible = true

	var ppos := _get_player_pos()
	var custom_wp := _get_custom_waypoint()
	_w_minimap.tick(delta, ppos, custom_wp)
	_update_waypoint_overlay(ppos, custom_wp)
	_w_notify.tick(delta, ppos)
	_w_wanted.tick(delta)
	_w_vehicle.tick(delta)
	_w_combat.tick(delta, is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open, _combat_overlay, _w_notify.prompt_panel)
	_w_cutscene.tick_skip_indicator()


func _update_waypoint_overlay(ppos: Vector3, custom_wp: Dictionary) -> void:
	if not is_instance_valid(_waypoint_overlay):
		return
	_w_minimap.refresh_partner_row()
	var custom_active := bool(custom_wp["active"])
	var has_mission := GameManager.has_mission_target
	var show_wp := GameManager.game_started and not GameManager.in_cutscene and not GameManager.ui_modal_open and (not is_instance_valid(_w_cutscene.wasted_panel) or not _w_cutscene.wasted_panel.visible) and (has_mission or custom_active)
	_waypoint_overlay.visible = show_wp
	if not show_wp:
		return
	_waypoint_overlay.set("cam", get_viewport().get_camera_3d())
	_waypoint_overlay.set("player_pos", ppos)
	_waypoint_overlay.set("has_mission_target", has_mission)
	_waypoint_overlay.set("mission_pos", GameManager.mission_objective_pos)
	_waypoint_overlay.set("has_custom_waypoint", custom_active)
	_waypoint_overlay.set("custom_pos", custom_wp["pos"] as Vector3)
	_waypoint_overlay.queue_redraw()


func _get_custom_waypoint() -> Dictionary:
	var gm_has_wp: Variant = GameManager.get("has_custom_waypoint")
	var gm_wp_pos: Variant = GameManager.get("custom_waypoint_pos")
	if bool(gm_has_wp) and gm_wp_pos is Vector3:
		return {"active": true, "pos": gm_wp_pos as Vector3}
	if _local_custom_wp_active:
		return {"active": true, "pos": _local_custom_wp_pos}
	return {"active": false, "pos": Vector3.ZERO}


func _get_player_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car): return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node): return GameManager.player_node.global_position
	return Vector3.ZERO


func _on_omon_deployed() -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"): vm.call("play_sfx", "omon_arrival", 2.0, 1.0)
	if is_instance_valid(_combat_overlay): _combat_overlay.call("trigger_omon_arrival")
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.get("_shake_strength") != null:
		GameManager.player_node.set("_shake_strength", maxf(float(GameManager.player_node.get("_shake_strength")), 0.42))
	if is_instance_valid(GameManager.current_car) and GameManager.current_car.get("_cam_impact_shake") != null:
		GameManager.current_car.set("_cam_impact_shake", maxf(float(GameManager.current_car.get("_cam_impact_shake")), 0.38))
	_w_notify.on_omon_banner()


func _on_entered_car(_car: Node3D) -> void:
	if is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open: _weapon_wheel.close_wheel(false)
	_w_vehicle.on_entered_car()
	_w_combat.weapon_hud_box.visible = false


func _on_exited_car(_car: Node3D) -> void:
	_w_vehicle.on_exited_car()
	if not GameManager.in_cutscene: _w_combat.show_weapon_hud()


func _on_cutscene_started(_id: String) -> void:
	_close_modals()
	if _is_big_map_open():
		var bm := _find_big_map()
		if bm != null and bm.has_method("toggle_map"): bm.call("toggle_map")
	_w_cutscene.kill_restore_tween()
	if is_instance_valid(_combat_overlay): _combat_overlay.visible = false
	if is_instance_valid(_waypoint_overlay): _waypoint_overlay.visible = false
	_w_cutscene.skip_hint_panel.visible = true
	_w_cutscene.skip_hint_panel.modulate.a = 0.62
	_w_minimap.on_cutscene_started()
	for ctrl in [_top_left_box, _top_right_box, _bottom_right_box, _w_notify.banner_panel, _w_notify.prompt_panel, _w_notify.notify_panel, _w_vehicle.radio_panel, _w_notify.robbery_panel, _w_notify.arrest_panel, _w_combat.crosshair_root, _w_combat.hitmarker_label, _w_vehicle.speed_box, _w_combat.weapon_hud_box]:
		if is_instance_valid(ctrl): ctrl.visible = false
	_w_cutscene.set_letterbox(true, 0.45)


func _on_cutscene_ended(_id: String) -> void:
	_w_cutscene.skip_hint_panel.visible = false
	if is_instance_valid(_combat_overlay): _combat_overlay.visible = true
	_w_minimap.on_cutscene_ended()
	for ctrl in [_top_left_box, _top_right_box, _bottom_right_box]:
		ctrl.visible = true
	if is_instance_valid(_w_vehicle.speed_box): _w_vehicle.speed_box.visible = is_instance_valid(GameManager.current_car)
	_w_notify.sync_fps_visibility()
	_w_notify.refresh_objective_visibility()
	_w_cutscene.play_hud_restore_tween([_top_left_box, _top_right_box, _bottom_left_box, _bottom_right_box])
	_w_cutscene.set_letterbox(false, 0.42)


func _on_shop_ui_requested(shop_type: String, context: Dictionary) -> void:
	_close_modals()
	_w_cutscene.subtitle_panel.visible = false
	if shop_type == "sto":
		_m_sto.open(context)
		_update_modal_backdrop()
		GameManager.set_ui_modal(true)
	elif shop_type == "weapon":
		_m_weapon.open()
		_update_modal_backdrop()
		GameManager.set_ui_modal(true)


func _close_modals() -> void:
	var had_open := _m_sto.sto_panel.visible or _m_weapon.weapon_panel.visible or _m_pause.pause_panel.visible
	_m_sto.sto_panel.visible = false
	_m_weapon.weapon_panel.visible = false
	_m_pause.pause_panel.visible = false
	if is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open: _weapon_wheel.close_wheel(false)
	_update_modal_backdrop()
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameManager.set_ui_modal(false)
	if had_open: HudStyle.play_ui_sfx(self, "ui_close", -5.0, 1.0)


func _toggle_pause() -> void:
	if is_instance_valid(_weapon_wheel) and _weapon_wheel.is_open: _weapon_wheel.close_wheel(false)
	var bm := _find_big_map()
	if bm != null and bm.has_method("open_menu"):
		if bool(bm.get("visible")): bm.call("close_menu")
		else: bm.call("open_menu", "settings")
		return
	var will_pause := not _m_pause.pause_panel.visible
	_m_pause.pause_panel.visible = will_pause
	_update_modal_backdrop()
	get_tree().paused = will_pause
	Engine.time_scale = 1.0
	GameManager.set_ui_modal(will_pause)
	if will_pause:
		_m_pause.sync_weather_ui()
		HudStyle.tween_modal_open(self, _m_pause.pause_panel)
		HudStyle.play_ui_sfx(self, "ui_open", -4.0, 1.0)
		if is_instance_valid(_m_pause.pause_resume_btn): _m_pause.pause_resume_btn.grab_focus()
	else:
		HudStyle.play_ui_sfx(self, "ui_close", -5.0, 1.0)


func _has_blocking_modal_for_wheel() -> bool:
	return _m_sto.sto_panel.visible or _m_weapon.weapon_panel.visible or _m_pause.pause_panel.visible or _w_cutscene.victory_panel.visible or _w_cutscene.wasted_panel.visible or _is_big_map_open()


func _find_big_map() -> Node:
	if get_parent() != null:
		var bm := get_parent().get_node_or_null("BigMap")
		if bm != null: return bm
	if is_instance_valid(GameManager.world_node): return GameManager.world_node.get_node_or_null("BigMap")
	return null


func _is_big_map_open() -> bool:
	var bm := _find_big_map()
	return bm != null and bool(bm.get("visible"))
