extends Node
## Фоновый пролет камеры над Барнаулом, SubViewport и бесшовный переход в игровой мир.

const MenuStyle := preload("res://scenes/menu/menu_style.gd")

const WORLD_SCENE_PATH := "res://scenes/world/barnaul_world.tscn"
const DEFAULT_SPAWN_POS := BarnaulMapLayout.POIS["oleg_spawn"]

signal launch_started()

var fly_vp: SubViewport = null
var fly_world: Node3D = null
var cam: Camera3D = null
var launching: bool = false

var _hover_time: float = 0.0
var _mouse_parallax: Vector2 = Vector2.ZERO
var _entry_blend_active: bool = false
var _entry_blend_t: float = 0.0
var _entry_from_pos: Vector3 = Vector3.ZERO
var _entry_from_look: Vector3 = Vector3.ZERO

var _launch_cam_from_pos: Vector3 = Vector3.ZERO
var _launch_cam_from_look: Vector3 = Vector3.ZERO
var _launch_cam_to_pos: Vector3 = Vector3.ZERO
var _launch_cam_to_look: Vector3 = Vector3.ZERO
var _launch_target_pos: Vector3 = DEFAULT_SPAWN_POS
var _launch_fly_t: float = 0.0
var _launch_fly_dur: float = 1.65
var _launch_progress: float = 0.0
var _launch_load_requested: bool = false
var _launch_promote_fly_world: bool = false
var _launch_switched: bool = false

var _loading_overlay: Control = null
var _loading_spinner: Control = null
var _loading_title_lbl: Label = null
var _loading_sub_lbl: Label = null


func build_viewport_and_loading(root: Control) -> void:
	var vpc := SubViewportContainer.new()
	vpc.name = "CityHoverViewportContainer"
	vpc.set_anchors_preset(Control.PRESET_FULL_RECT)
	vpc.stretch = true
	root.add_child(vpc)

	fly_vp = SubViewport.new()
	fly_vp.name = "CityHoverViewport"
	fly_vp.size = Vector2i(1280, 720)
	fly_vp.own_world_3d = true
	fly_vp.msaa_3d = Viewport.MSAA_DISABLED
	fly_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vpc.add_child(fly_vp)

	cam = Camera3D.new()
	cam.name = "MenuHoverCamera"
	cam.fov = 52.0
	cam.near = 0.5
	cam.far = 1400.0
	cam.current = true
	fly_vp.add_child(cam)
	var pose := _compute_hover_pose(0.0)
	cam.look_at_from_position(pose["pos"], pose["look"], Vector3.UP)
	if DisplayServer.get_name() != "headless":
		call_deferred("_deferred_spawn_hover_world", fly_vp)


func build_loading_overlay(root: Control) -> void:
	_loading_overlay = Control.new()
	_loading_overlay.name = "LoadingOverlay"
	_loading_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_overlay.visible = false
	_loading_overlay.modulate.a = 0.0
	root.add_child(_loading_overlay)

	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	box.offset_left = -360.0
	box.offset_right = -40.0
	box.offset_top = -104.0
	box.offset_bottom = -34.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.06, 0.08, 0.84)
	sb.border_width_left = 2
	sb.border_color = MenuStyle.COL_WHITE
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	box.add_theme_stylebox_override("panel", sb)
	_loading_overlay.add_child(box)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	box.add_child(hb)

	_loading_spinner = _LoadingRingSpinner.new()
	_loading_spinner.custom_minimum_size = Vector2(34.0, 34.0)
	_loading_spinner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(_loading_spinner)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(vb)

	_loading_title_lbl = Label.new()
	_loading_title_lbl.text = "ЗАГРУЗКА..."
	_loading_title_lbl.add_theme_font_size_override("font_size", 15)
	_loading_title_lbl.add_theme_color_override("font_color", MenuStyle.COL_WHITE)
	vb.add_child(_loading_title_lbl)

	_loading_sub_lbl = Label.new()
	_loading_sub_lbl.text = "Переход к точке сохранения"
	_loading_sub_lbl.add_theme_font_size_override("font_size", 12)
	_loading_sub_lbl.add_theme_color_override("font_color", MenuStyle.COL_MUTED)
	vb.add_child(_loading_sub_lbl)


func apply_entry_blend(mdata: Dictionary) -> void:
	if bool(mdata.get("active", false)) and DisplayServer.get_name() != "headless":
		_entry_blend_active = true
		_entry_blend_t = 0.0
		_entry_from_pos = mdata.get("cam_pos", Vector3(0.0, 165.0, 80.0))
		_entry_from_look = mdata.get("look_pos", Vector3.ZERO)
		if is_instance_valid(cam):
			cam.look_at_from_position(_entry_from_pos, _entry_from_look, Vector3.UP)


func _deferred_spawn_hover_world(vp: SubViewport) -> void:
	if not is_instance_valid(vp) or launching or fly_world != null:
		return
	if ResourceLoader.exists(WORLD_SCENE_PATH):
		var packed := load(WORLD_SCENE_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				inst.set("menu_flyover_mode", true)
				vp.add_child(inst)
				fly_world = inst
				if is_instance_valid(cam):
					var pose := _compute_hover_pose(_hover_time)
					cam.look_at_from_position(pose["pos"], pose["look"], Vector3.UP)


func tick(delta: float, vp_size: Vector2, mouse_pos: Vector2, main_menu_node: Control) -> void:
	_hover_time += delta
	var target_px := Vector2.ZERO
	if vp_size.x > 1.0 and vp_size.y > 1.0 and not launching:
		target_px = Vector2(
			clampf((mouse_pos.x / vp_size.x) * 2.0 - 1.0, -1.0, 1.0),
			clampf((mouse_pos.y / vp_size.y) * 2.0 - 1.0, -1.0, 1.0)
		)
	_mouse_parallax = _mouse_parallax.lerp(target_px, minf(1.0, delta * 2.2))

	if launching:
		_process_launch_transition(delta, main_menu_node)
		return

	if is_instance_valid(cam):
		var pose := _compute_hover_pose(_hover_time)
		var pos: Vector3 = pose["pos"]
		var look: Vector3 = pose["look"]
		if _entry_blend_active:
			_entry_blend_t += delta / 2.6
			if _entry_blend_t >= 1.0:
				_entry_blend_active = false
			else:
				var e := _entry_blend_t * _entry_blend_t * (3.0 - 2.0 * _entry_blend_t)
				pos = _entry_from_pos.lerp(pos, e)
				look = _entry_from_look.lerp(look, e)
		var side := (look - pos).cross(Vector3.UP)
		side.y = 0.0
		side = side.normalized() if side.length_squared() > 0.001 else Vector3.RIGHT
		pos += side * (_mouse_parallax.x * 6.5) + Vector3(0.0, -_mouse_parallax.y * 3.0, 0.0)
		cam.look_at_from_position(pos, look, Vector3.UP)


func _compute_hover_pose(t: float) -> Dictionary:
	var a := t * 0.028
	var ok: Vector3 = BarnaulMapLayout.POIS["oktyabrya"]
	return {
		"pos": Vector3(ok.x + 120.0 + sin(a) * 320.0 + cos(a * 0.55) * 90.0, 215.0 + sin(a * 1.4) * 22.0, ok.z + 240.0 + cos(a * 0.85) * 340.0),
		"look": Vector3(ok.x + 140.0 + sin(a + 0.55) * 180.0, 10.0, ok.z + 200.0 + cos((a + 0.55) * 0.85) * 210.0),
	}


func start_world_transition(mode: String, has_save: bool, save_data: Dictionary, ui_root: Control, left_scrim: TextureRect, panel_scrim: ColorRect) -> void:
	if launching:
		return
	launching = true
	MenuStyle.play_ui_sfx(self, "ui_click", -3.0)

	_launch_target_pos = DEFAULT_SPAWN_POS
	if mode == "continue" and has_save:
		GameManager.prepare_continue_game()
		var p_arr: Variant = save_data.get("player_pos", [])
		if p_arr is Array and (p_arr as Array).size() == 3:
			_launch_target_pos = Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		if is_instance_valid(_loading_sub_lbl): _loading_sub_lbl.text = "Перелёт к точке сохранения..."
	elif mode == "free_roam":
		GameManager.reset_new_game(true)
		if is_instance_valid(_loading_sub_lbl): _loading_sub_lbl.text = "Загрузка свободного Барнаула..."
	elif mode == "test_mode":
		GameManager.reset_new_game(true)
		var ddm := get_node_or_null("/root/DevDebugMenu")
		if ddm != null: ddm.set("open_on_world_start", true)
		if is_instance_valid(_loading_sub_lbl): _loading_sub_lbl.text = "Загрузка тест-режима (DevDebugMenu F9)..."
	else:
		GameManager.reset_new_game(false)
		if is_instance_valid(_loading_sub_lbl): _loading_sub_lbl.text = "Загрузка кампании (Глава 1)..."

	if DisplayServer.get_name() == "headless":
		GameManager.pending_entry_cam_data.clear()
		get_tree().change_scene_to_file(WORLD_SCENE_PATH)
		return

	var cur_pose := _compute_hover_pose(_hover_time)
	_launch_cam_from_pos = cam.global_position if is_instance_valid(cam) else (cur_pose["pos"] as Vector3)
	_launch_cam_from_look = cur_pose["look"] as Vector3
	_launch_cam_to_pos = _launch_target_pos + Vector3(0.0, 145.0, 62.0)
	_launch_cam_to_look = _launch_target_pos + Vector3(0.0, 1.4, 0.0)
	_launch_fly_t = 0.0
	_launch_promote_fly_world = is_instance_valid(fly_world) and is_instance_valid(fly_vp)
	_launch_fly_dur = 1.05 if _launch_promote_fly_world else 1.65
	_launch_progress = 1.0 if _launch_promote_fly_world else 0.0
	_launch_switched = false

	if is_instance_valid(ui_root):
		create_tween().tween_property(ui_root, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_CUBIC)
	if is_instance_valid(left_scrim):
		create_tween().tween_property(left_scrim, "modulate:a", 0.0, 0.40)
	if is_instance_valid(panel_scrim):
		panel_scrim.visible = false
	if is_instance_valid(_loading_overlay):
		_loading_overlay.visible = true
		create_tween().tween_property(_loading_overlay, "modulate:a", 1.0, 0.35)

	launch_started.emit()
	if _launch_promote_fly_world:
		_launch_load_requested = false
	else:
		_launch_load_requested = (ResourceLoader.load_threaded_request(WORLD_SCENE_PATH, "PackedScene") == OK)


func _process_launch_transition(delta: float, main_menu_node: Control) -> void:
	_launch_fly_t += delta
	var u := clampf(_launch_fly_t / maxf(_launch_fly_dur, 0.1), 0.0, 1.0)
	var ease_u := u * u * (3.0 - 2.0 * u)
	if is_instance_valid(cam):
		var pos := _launch_cam_from_pos.lerp(_launch_cam_to_pos, ease_u) + Vector3(0.0, sin(u * PI) * 28.0, 0.0)
		cam.look_at_from_position(pos, _launch_cam_from_look.lerp(_launch_cam_to_look, ease_u), Vector3.UP)

	var load_done := false
	var prog_arr: Array = []
	if _launch_load_requested:
		var st := ResourceLoader.load_threaded_get_status(WORLD_SCENE_PATH, prog_arr)
		if not prog_arr.is_empty(): _launch_progress = maxf(_launch_progress, float(prog_arr[0]))
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_launch_progress = 1.0
			load_done = true
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_launch_load_requested = false
			load_done = true
	else:
		load_done = true
		_launch_progress = 1.0

	if is_instance_valid(_loading_title_lbl):
		_loading_title_lbl.text = "ЗАГРУЗКА... %d%%" % int(roundf(clampf(minf(ease_u, _launch_progress) * 100.0, 5.0, 100.0)))
	if is_instance_valid(_loading_spinner):
		_loading_spinner.queue_redraw()

	if u >= 1.0 and load_done and not _launch_switched:
		_launch_switched = true
		GameManager.pending_entry_cam_data = {"active": true, "cam_pos": _launch_cam_to_pos, "look_pos": _launch_cam_to_look, "fov": 52.0}
		if _launch_promote_fly_world and is_instance_valid(fly_world) and is_instance_valid(fly_vp):
			var world := fly_world
			fly_world = null
			if is_instance_valid(cam):
				cam.current = false
				cam.queue_free()
				cam = null
			fly_vp.remove_child(world)
			var tree := get_tree()
			tree.root.add_child(world)
			tree.current_scene = world
			world.call("activate_from_menu_flyover")
			main_menu_node.queue_free()
			return
		if _launch_load_requested:
			var packed := ResourceLoader.load_threaded_get(WORLD_SCENE_PATH) as PackedScene
			if packed != null:
				get_tree().change_scene_to_packed(packed)
				return
		get_tree().change_scene_to_file(WORLD_SCENE_PATH)


class _LoadingRingSpinner extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.40
		draw_arc(c, r, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.16), 2.5, true)
		var ang := fmod(Time.get_ticks_msec() * 0.0055, TAU)
		draw_arc(c, r, ang, ang + PI * 0.78, 24, Color(0.95, 0.34, 0.50, 1.0), 3.0, true)
