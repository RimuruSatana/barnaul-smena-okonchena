extends Node
## Виджет миникарты, полос HP/стамины/напарника и плашки района.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")
const MinimapCanvasScript := preload("res://scenes/ui/widgets/minimap_canvas.gd")

const MINIMAP_W := 204.0
const MINIMAP_H := 136.0

var bottom_left_box: VBoxContainer
var minimap_panel: PanelContainer
var minimap_tex: TextureRect
var minimap_overlay: Control
var partner_row: HBoxContainer

var _hp_trail_bar: ProgressBar
var _hp_bar: ProgressBar
var _hp_fill_style: StyleBoxFlat
var _hp_trail_tween: Tween = null
var _last_hp_value: float = 100.0
var _stamina_bar: ProgressBar
var _partner_lbl: Label
var _partner_hp_bar: ProgressBar
var _partner_fill_style: StyleBoxFlat

var _district_popup_panel: PanelContainer
var _district_popup_label: Label
var _district_popup_timer: float = 0.0
var _last_district_name: String = ""
var _refresh_accum: float = 0.085


func build(root: Control) -> void:
	bottom_left_box = VBoxContainer.new()
	bottom_left_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_left_box.offset_left = 24.0
	bottom_left_box.offset_top = -(MINIMAP_H + 14.0 + 24.0)
	bottom_left_box.offset_right = 24.0 + MINIMAP_W
	bottom_left_box.offset_bottom = -24.0
	bottom_left_box.add_theme_constant_override("separation", 5)
	root.add_child(bottom_left_box)

	minimap_panel = PanelContainer.new()
	minimap_panel.custom_minimum_size = Vector2(MINIMAP_W, MINIMAP_H)
	minimap_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var mm_sb := StyleBoxFlat.new()
	mm_sb.bg_color = Color(0.055, 0.062, 0.082, 0.90)
	mm_sb.set_border_width_all(1)
	mm_sb.border_color = Color(1.0, 1.0, 1.0, 0.22)
	mm_sb.set_corner_radius_all(4)
	minimap_panel.add_theme_stylebox_override("panel", mm_sb)
	bottom_left_box.add_child(minimap_panel)

	var map_holder := Control.new()
	map_holder.custom_minimum_size = Vector2(MINIMAP_W, MINIMAP_H)
	map_holder.clip_contents = true
	minimap_panel.add_child(map_holder)

	minimap_tex = TextureRect.new()
	minimap_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap_tex.visible = false
	map_holder.add_child(minimap_tex)

	minimap_overlay = MinimapCanvasScript.new()
	minimap_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_holder.add_child(minimap_overlay)

	_build_vitals_bars(bottom_left_box)
	_build_district_popup(root)


func _build_vitals_bars(parent_box: VBoxContainer) -> void:
	var bars_row := HBoxContainer.new()
	bars_row.custom_minimum_size = Vector2(MINIMAP_W, 5.0)
	bars_row.add_theme_constant_override("separation", 4)
	parent_box.add_child(bars_row)

	var hp_stack := Control.new()
	hp_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_stack.size_flags_stretch_ratio = 1.55
	hp_stack.custom_minimum_size = Vector2(0.0, 5.0)
	bars_row.add_child(hp_stack)

	var hp_bg := StyleBoxFlat.new()
	hp_bg.bg_color = Color(0.06, 0.068, 0.09, 0.86)
	hp_bg.set_corner_radius_all(2)

	var hp_trail_fill := StyleBoxFlat.new()
	hp_trail_fill.bg_color = Color(0.95, 0.34, 0.50, 0.85)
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
	st_bg.set_corner_radius_all(2)
	var st_fill := StyleBoxFlat.new()
	st_fill.bg_color = Color(0.36, 0.72, 0.98, 0.92)
	st_fill.set_corner_radius_all(2)
	_stamina_bar.add_theme_stylebox_override("background", st_bg)
	_stamina_bar.add_theme_stylebox_override("fill", st_fill)
	bars_row.add_child(_stamina_bar)

	partner_row = HBoxContainer.new()
	partner_row.custom_minimum_size = Vector2(MINIMAP_W, 13.0)
	partner_row.add_theme_constant_override("separation", 6)
	partner_row.visible = false
	parent_box.add_child(partner_row)

	_partner_lbl = Label.new()
	_partner_lbl.text = "АЛЯ"
	_partner_lbl.add_theme_font_size_override("font_size", 10)
	_partner_lbl.add_theme_color_override("font_color", Color(0.98, 0.42, 0.72, 0.95))
	partner_row.add_child(_partner_lbl)

	_partner_hp_bar = ProgressBar.new()
	_partner_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_partner_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_partner_hp_bar.custom_minimum_size = Vector2(0.0, 4.0)
	_partner_hp_bar.max_value = 120.0
	_partner_hp_bar.value = 120.0
	_partner_hp_bar.show_percentage = false
	_partner_fill_style = StyleBoxFlat.new()
	_partner_fill_style.bg_color = Color(0.98, 0.42, 0.72, 0.92)
	_partner_fill_style.set_corner_radius_all(2)
	_partner_hp_bar.add_theme_stylebox_override("background", st_bg)
	_partner_hp_bar.add_theme_stylebox_override("fill", _partner_fill_style)
	partner_row.add_child(_partner_hp_bar)


func _build_district_popup(root: Control) -> void:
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
	root.add_child(_district_popup_panel)

	_district_popup_label = Label.new()
	_district_popup_label.text = ""
	_district_popup_label.add_theme_font_override("font", UiGlass.get_mono_font())
	_district_popup_label.add_theme_font_size_override("font_size", 12)
	_district_popup_label.add_theme_color_override("font_color", HudStyle.COL_TEXT)
	_district_popup_panel.add_child(_district_popup_label)


func tick(delta: float, player_pos: Vector3, custom_wp: Dictionary) -> void:
	_refresh_accum += delta
	if _refresh_accum >= 0.085:
		_refresh_accum = 0.0
		update_minimap(player_pos, custom_wp)
	if _district_popup_timer > 0.0:
		_district_popup_timer -= delta
		if _district_popup_timer <= 0.0:
			HudStyle.fade_out_panel(self, _district_popup_panel)
	if GameManager.game_started and not GameManager.in_cutscene and is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_district_name"):
		var cur_d := str(GameManager.world_node.call("get_district_name", player_pos))
		if cur_d != "" and cur_d != _last_district_name:
			var had_prev := _last_district_name != ""
			_last_district_name = cur_d
			if had_prev:
				_show_district_popup(cur_d)


func _show_district_popup(district_name: String) -> void:
	if not is_instance_valid(_district_popup_panel) or not is_instance_valid(_district_popup_label):
		return
	var wm := get_node_or_null("/root/WeatherManager")
	var clock_str := str(wm.call("get_formatted_time")) if (wm != null and wm.has_method("get_formatted_time")) else "18:30"
	_district_popup_label.text = "%s  •  %s" % [district_name.to_upper(), clock_str]
	HudStyle.fade_in_panel(self, _district_popup_panel, 0.26)
	_district_popup_timer = 3.2


func refresh_partner_row() -> void:
	if not is_instance_valid(partner_row):
		return
	var prt := GameManager.partner_node as Node3D
	var show_prt := is_instance_valid(prt) and int(prt.get("mode")) in [0, 2, 3]
	partner_row.visible = show_prt and not GameManager.in_cutscene
	if not show_prt:
		return
	var phid := str(prt.get("hero_id"))
	var downed := bool(prt.get("is_downed"))
	_partner_hp_bar.max_value = maxf(1.0, float(prt.get("max_hp")))
	_partner_hp_bar.value = float(prt.get("hp"))
	_partner_lbl.text = ("%s !" % ("АЛЯ" if phid == "alya" else "ОЛЕГ")) if downed else ("АЛЯ" if phid == "alya" else "ОЛЕГ")
	if is_instance_valid(_partner_fill_style):
		if downed:
			_partner_fill_style.bg_color = Color(0.96, 0.24, 0.24, 0.95)
		elif phid == "alya":
			_partner_fill_style.bg_color = Color(0.98, 0.42, 0.72, 0.92)
		else:
			_partner_fill_style.bg_color = Color(0.32, 0.78, 0.98, 0.92)


func on_hp_changed(hp: float, max_hp: float) -> void:
	var prev_hp := _last_hp_value
	_last_hp_value = hp
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	if is_instance_valid(_hp_trail_bar):
		_hp_trail_bar.max_value = max_hp
		if is_instance_valid(_hp_trail_tween):
			_hp_trail_tween.kill()
		if hp < prev_hp:
			_hp_trail_tween = create_tween()
			_hp_trail_tween.tween_interval(0.18)
			_hp_trail_tween.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			_hp_trail_tween.tween_property(_hp_trail_bar, "value", hp, 0.55)
		else:
			_hp_trail_bar.value = hp
	var ratio := hp / maxf(1.0, max_hp)
	if _hp_fill_style != null:
		if ratio <= 0.30:
			_hp_fill_style.bg_color = HudStyle.COL_CRIMSON
		elif ratio <= 0.58:
			_hp_fill_style.bg_color = HudStyle.COL_AMBER
		else:
			_hp_fill_style.bg_color = HudStyle.COL_TEXT


func on_stamina_changed(stamina: float, max_stamina: float) -> void:
	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina


func on_cutscene_started() -> void:
	minimap_panel.visible = false
	bottom_left_box.visible = false
	if is_instance_valid(_district_popup_panel):
		_district_popup_panel.visible = false


func on_cutscene_ended() -> void:
	minimap_panel.visible = true
	bottom_left_box.visible = true


func update_minimap(player_pos: Vector3, custom_wp: Dictionary) -> void:
	if minimap_tex.texture == null and is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_minimap_texture"):
		minimap_tex.texture = GameManager.world_node.call("get_minimap_texture")

	var yaw := 0.0
	if is_instance_valid(GameManager.current_car):
		yaw = GameManager.current_car.rotation.y + PI
	elif is_instance_valid(GameManager.player_node):
		var vr := GameManager.player_node.get_node_or_null("VisualRoot") as Node3D
		if vr != null:
			yaw = vr.global_rotation.y

	refresh_partner_row()
	if not is_instance_valid(minimap_overlay) or not is_inside_tree():
		return

	var ov := minimap_overlay
	ov.set("player_pos", player_pos)
	ov.set("player_yaw", yaw)
	ov.set("has_mission_target", GameManager.has_mission_target)
	ov.set("mission_target_pos", GameManager.mission_objective_pos)
	ov.set("has_custom_waypoint", bool(custom_wp["active"]))
	ov.set("custom_waypoint_pos", custom_wp["pos"] as Vector3)
	ov.set("police_flash_phase", ((Time.get_ticks_msec() / 220) % 2) == 0)
	ov.set("enemy_positions", _collect_group_xz("enemies", "is_dead"))
	ov.set("police_positions", _collect_group_xz("police", "is_dead"))
	ov.set("police_car_positions", _collect_police_car_xz())
	ov.set("police_heli_positions", _collect_group_xz("police_helicopters", ""))

	var home_car := GameManager.player_home_car
	var show_home: bool = is_instance_valid(home_car) and home_car.get("is_destroyed") != true and home_car != GameManager.current_car
	ov.set("has_home_car", show_home)
	if show_home:
		ov.set("home_car_pos", Vector2(home_car.global_position.x, home_car.global_position.z))

	var mcar_info := _find_mission_car(home_car)
	ov.set("has_mission_car", bool(mcar_info["active"]))
	ov.set("mission_car_pos", mcar_info["pos"] as Vector2)

	var p2 := Vector2(player_pos.x, player_pos.z)
	ov.set("poi_markers", _collect_poi_markers(p2))
	_sync_wanted_zones(ov, p2)
	ov.queue_redraw()


func _collect_group_xz(group_name: String, dead_prop: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	for n in get_tree().get_nodes_in_group(group_name):
		if is_instance_valid(n) and n is Node3D and (dead_prop == "" or n.get(dead_prop) != true):
			var p := (n as Node3D).global_position
			out.append(Vector2(p.x, p.z))
	return out


func _collect_police_car_xz() -> PackedVector2Array:
	var out := PackedVector2Array()
	for n in get_tree().get_nodes_in_group("vehicles"):
		if is_instance_valid(n) and n is Node3D and n.get("has_siren") == true and n.get("is_destroyed") != true:
			var p := (n as Node3D).global_position
			out.append(Vector2(p.x, p.z))
	return out


func _find_mission_car(home_car: Node3D) -> Dictionary:
	var mm := get_node_or_null("/root/MissionManager")
	if mm != null:
		var mcar_var: Variant = mm.get("_mission_car")
		if mcar_var is Node3D and is_instance_valid(mcar_var):
			var mcar := mcar_var as Node3D
			if mcar.get("is_destroyed") != true and mcar != GameManager.current_car and mcar != home_car:
				return {"active": true, "pos": Vector2(mcar.global_position.x, mcar.global_position.z)}
	return {"active": false, "pos": Vector2.ZERO}


func _collect_poi_markers(p2: Vector2) -> Array:
	var pois: Array = []
	var max_poi_d2 := 145.0 * 145.0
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
	return pois


func _sync_wanted_zones(ov: Control, p2: Vector2) -> void:
	var sz_center: Variant = GameManager.get("search_zone_center")
	var sz_rad: Variant = GameManager.get("search_zone_radius")
	ov.set("search_zone_active", bool(GameManager.get("search_zone_active")))
	ov.set("search_zone_center", sz_center as Vector3 if sz_center is Vector3 else Vector3.ZERO)
	ov.set("search_zone_radius", float(sz_rad) if sz_rad != null else 120.0)

	var ld_center: Variant = GameManager.get("lockdown_zone_center")
	var ld_rad: Variant = GameManager.get("lockdown_zone_radius")
	ov.set("lockdown_zone_active", bool(GameManager.get("lockdown_zone_active")))
	ov.set("lockdown_zone_center", ld_center as Vector3 if ld_center is Vector3 else Vector3.ZERO)
	ov.set("lockdown_zone_radius", float(ld_rad) if ld_rad != null else 160.0)

	var rb_arr: Array[Dictionary] = []
	if GameManager.wanted_level > 0:
		var spawner := get_tree().get_first_node_in_group("police_spawner")
		if spawner != null and spawner.has_method("get_active_roadblocks"):
			for r_v in spawner.call("get_active_roadblocks"):
				if r_v is Dictionary:
					rb_arr.append(r_v as Dictionary)
	ov.set("police_roadblocks", rb_arr)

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
	ov.set("police_vision_cones", cones)
