extends Node
## Боевой HUD: прицел, хитмаркер, авто-скрытие слота оружия/патронов и связь с CombatFeedbackOverlay.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")
const WEAPON_HUD_AUTO_HIDE_SEC := 4.0

var weapon_hud_box: VBoxContainer
var crosshair_root: Control
var hitmarker_label: Label

var _weapon_name_label: Label
var _ammo_label: Label
var _cross_center_dot: ColorRect
var _cross_ticks: Array[ColorRect] = []
var _cross_ring: _ReticleRingControl

var _crosshair_spread: float = 8.0
var _weapon_hud_timer: float = WEAPON_HUD_AUTO_HIDE_SEC
var _hitmarker_timer: float = 0.0
var _low_hp_active: bool = false
var _low_hp_alert_cd: float = 0.0


func build_weapon_box(bottom_right_box: VBoxContainer) -> void:
	weapon_hud_box = VBoxContainer.new()
	weapon_hud_box.alignment = BoxContainer.ALIGNMENT_END
	weapon_hud_box.add_theme_constant_override("separation", 1)
	bottom_right_box.add_child(weapon_hud_box)

	_weapon_name_label = Label.new()
	_weapon_name_label.text = "КУЛАКИ"
	_weapon_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_name_label.add_theme_font_size_override("font_size", 12)
	_weapon_name_label.add_theme_color_override("font_color", HudStyle.COL_MUTED)
	HudStyle.apply_neon_shadow(_weapon_name_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	weapon_hud_box.add_child(_weapon_name_label)

	_ammo_label = Label.new()
	_ammo_label.text = "Ближний бой"
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_ammo_label.add_theme_font_size_override("font_size", 22)
	_ammo_label.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	HudStyle.apply_neon_shadow(_ammo_label, Color(0.0, 0.0, 0.0, 0.82), 1, 2)
	weapon_hud_box.add_child(_ammo_label)


func build_crosshair(root: Control) -> void:
	crosshair_root = Control.new()
	crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(crosshair_root)

	_cross_center_dot = ColorRect.new()
	_cross_center_dot.size = Vector2(2.0, 2.0)
	_cross_center_dot.position = Vector2(-1.0, -1.0)
	_cross_center_dot.color = Color(1.0, 1.0, 1.0, 0.90)
	_cross_center_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_root.add_child(_cross_center_dot)

	_cross_ring = _ReticleRingControl.new()
	_cross_ring.visible = false
	_cross_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_root.add_child(_cross_ring)

	for sz: Vector2 in [Vector2(2, 7), Vector2(2, 7), Vector2(7, 2), Vector2(7, 2)]:
		var tick := ColorRect.new()
		tick.size = sz
		tick.color = Color(1.0, 1.0, 1.0, 0.90)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crosshair_root.add_child(tick)
		_cross_ticks.append(tick)

	hitmarker_label = Label.new()
	hitmarker_label.text = "✕"
	hitmarker_label.visible = false
	hitmarker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitmarker_label.set_anchors_preset(Control.PRESET_CENTER)
	hitmarker_label.offset_left = -12.0
	hitmarker_label.offset_top = -14.0
	hitmarker_label.offset_right = 12.0
	hitmarker_label.offset_bottom = 14.0
	hitmarker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hitmarker_label.add_theme_font_size_override("font_size", 22)
	root.add_child(hitmarker_label)


func show_weapon_hud(duration: float = WEAPON_HUD_AUTO_HIDE_SEC) -> void:
	if GameManager.in_cutscene:
		if is_instance_valid(weapon_hud_box):
			weapon_hud_box.visible = false
		return
	_weapon_hud_timer = maxf(_weapon_hud_timer, duration)
	if is_instance_valid(weapon_hud_box) and (GameManager.current_car == null or GameManager.is_drive_by_active):
		weapon_hud_box.visible = true


func tick(delta: float, wheel_open: bool, combat_overlay: Control, prompt_panel: Control) -> void:
	_update_weapon_hud_autohide(delta, wheel_open)
	_update_crosshair(delta, wheel_open, prompt_panel)
	_update_combat_feedback(delta, combat_overlay)
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0 and is_instance_valid(hitmarker_label):
			hitmarker_label.visible = false


func _update_weapon_hud_autohide(delta: float, wheel_open: bool) -> void:
	if not is_instance_valid(weapon_hud_box):
		return
	if GameManager.in_cutscene or (GameManager.current_car != null and not GameManager.is_drive_by_active):
		weapon_hud_box.visible = false
		return
	if GameManager.is_drive_by_active or wheel_open or Input.is_action_pressed("aim") or Input.is_action_pressed("fire"):
		_weapon_hud_timer = WEAPON_HUD_AUTO_HIDE_SEC
		weapon_hud_box.visible = true
	elif _weapon_hud_timer > 0.0:
		_weapon_hud_timer = maxf(0.0, _weapon_hud_timer - delta)

	var target_alpha := 1.0 if _weapon_hud_timer > 0.0 else 0.0
	weapon_hud_box.modulate.a = lerpf(weapon_hud_box.modulate.a, target_alpha, clampf(delta * 8.0, 0.0, 1.0))
	if target_alpha == 0.0 and weapon_hud_box.modulate.a < 0.02:
		weapon_hud_box.modulate.a = 0.0
		weapon_hud_box.visible = false
	elif target_alpha > 0.0:
		weapon_hud_box.visible = true


func _update_crosshair(delta: float, wheel_open: bool, prompt_panel: Control) -> void:
	if wheel_open and is_instance_valid(prompt_panel) and prompt_panel.visible:
		prompt_panel.visible = false
	var has_firearm := GameManager.current_weapon_id != "fists"
	var r_style := clampi(int(GameManager.get("reticle_style")), 0, 3)
	var can_aim_now := GameManager.current_car == null or GameManager.is_drive_by_active
	var show_cross := has_firearm and r_style != 3 and GameManager.game_started and not GameManager.in_cutscene and not GameManager.ui_modal_open and not wheel_open and can_aim_now and GameManager.hp > 0.0
	crosshair_root.visible = show_cross
	if not show_cross:
		return

	var target_pos := get_viewport().get_visible_rect().size * 0.5
	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("get_live_crosshair_pos"):
		target_pos = GameManager.player_node.call("get_live_crosshair_pos") as Vector2
	crosshair_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	crosshair_root.position = crosshair_root.position.lerp(target_pos, minf(1.0, 22.0 * delta))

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
	for t in _cross_ticks:
		t.visible = show_ticks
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


func _update_combat_feedback(delta: float, combat_overlay: Control) -> void:
	if _low_hp_alert_cd > 0.0:
		_low_hp_alert_cd = maxf(0.0, _low_hp_alert_cd - delta)
	var ratio := GameManager.hp / maxf(1.0, GameManager.max_hp)
	var should_low_hp := GameManager.game_started and not GameManager.in_cutscene and GameManager.hp > 0.0 and ratio <= 0.30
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
		if is_instance_valid(combat_overlay):
			combat_overlay.call("set_low_hp", true, low_intensity)
	elif _low_hp_active and (ratio >= 0.33 or GameManager.hp <= 0.0 or GameManager.in_cutscene or not GameManager.game_started):
		_low_hp_active = false
		if vm != null and vm.has_method("set_low_hp_heartbeat"):
			vm.call("set_low_hp_heartbeat", false, 0.0)
		if is_instance_valid(combat_overlay):
			combat_overlay.call("set_low_hp", false, 0.0)

	if not is_instance_valid(combat_overlay):
		return
	var sprint_v := 0.0
	if not GameManager.in_cutscene and not GameManager.ui_modal_open and is_instance_valid(GameManager.player_node) and not is_instance_valid(GameManager.current_car):
		var sp_val: Variant = GameManager.player_node.get("sprint_cam_intensity")
		if sp_val is float:
			sprint_v = sp_val
	combat_overlay.call("set_sprint_intensity", sprint_v)
	combat_overlay.call("set_detection", GameManager.detection_active and not GameManager.in_cutscene and not GameManager.ui_modal_open, GameManager.detection_progress, GameManager.detection_source_pos)
	var edge_cops: Array = []
	if GameManager.wanted_level > 0 and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		var spawner := get_tree().get_first_node_in_group("police_spawner")
		if spawner != null and spawner.has_method("get_nearby_police_positions"):
			edge_cops = spawner.call("get_nearby_police_positions", 125.0)
	combat_overlay.call("set_nearby_police", edge_cops)
	combat_overlay.set("cam", get_viewport().get_camera_3d())
	combat_overlay.call("tick", delta)


func on_weapon_changed(_slot: int, weapon_id: String, clip: int, reserve: int) -> void:
	_weapon_name_label.text = "Кулаки" if weapon_id == "fists" else str(GameManager.WEAPON_DATA.get(weapon_id, {}).get("name", weapon_id))
	_ammo_label.text = "Ближний бой" if weapon_id == "fists" else ("%d / %d" % [clip, reserve])
	show_weapon_hud()


func on_ammo_changed(weapon_id: String, clip: int, reserve: int) -> void:
	if weapon_id == GameManager.current_weapon_id:
		_ammo_label.text = "Ближний бой" if weapon_id == "fists" else ("%d / %d" % [clip, reserve])
		show_weapon_hud()


func on_hitmarker(is_kill: bool) -> void:
	if GameManager.in_cutscene:
		return
	hitmarker_label.visible = true
	hitmarker_label.add_theme_color_override("font_color", HudStyle.COL_CRIMSON if is_kill else HudStyle.COL_TEXT)
	_hitmarker_timer = 0.16
	HudStyle.play_ui_sfx(self, "hitmarker", -3.0, 1.12 if is_kill else 1.0)


class _ReticleRingControl extends Control:
	var ring_radius: float = 12.0

	func _draw() -> void:
		draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.42), 1.3, true)
