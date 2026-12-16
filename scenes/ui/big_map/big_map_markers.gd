extends Node
## Маркеры POI, тултипы, 3D-визуалы зоны оцепления/GPS-маршрута и оверлей 3D-карты.

const BigMapStyle := preload("res://scenes/ui/big_map/big_map_style.gd")

const FILTERS := [
	{"id": "all", "icon": "◈", "label": "Все"},
	{"id": "mission", "icon": "★", "label": "Сюжет"},
	{"id": "police", "icon": "⛨", "label": "Полиция"},
	{"id": "robbery", "icon": "₽", "label": "Налёты"},
	{"id": "sto", "icon": "⚙", "label": "СТО"},
	{"id": "weapon", "icon": "⌖", "label": "Оружие"},
	{"id": "food", "icon": "☕", "label": "Еда"},
	{"id": "landmark", "icon": "▲", "label": "Места"},
]

var active_filter: String = "all"
var map_overlay: _Map3DOverlay
var tooltip_panel: PanelContainer
var _tooltip_title: Label
var _tooltip_sub: Label

var map_3d_root: Node3D = null
var _lockdown_ring_mesh: MeshInstance3D = null
var _lockdown_fill_mesh: MeshInstance3D = null
var _gps_3d_line: MeshInstance3D = null
var _gps_3d_im: ImmediateMesh = null


func _exit_tree() -> void:
	if is_instance_valid(map_3d_root):
		map_3d_root.queue_free()


func build_overlay_and_tooltip(root: Control, owner_menu: Node, gui_input_cb: Callable) -> void:
	map_overlay = _Map3DOverlay.new()
	map_overlay.owner_menu = owner_menu
	map_overlay.markers_mod = self
	map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	map_overlay.gui_input.connect(gui_input_cb)
	root.add_child(map_overlay)

	tooltip_panel = PanelContainer.new()
	tooltip_panel.visible = false
	tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.06, 0.065, 0.08, 0.92)
	tsb.border_width_left = 3
	tsb.border_color = BigMapStyle.COL_TEXT
	tsb.content_margin_left = 12
	tsb.content_margin_right = 12
	tsb.content_margin_top = 7
	tsb.content_margin_bottom = 7
	tooltip_panel.add_theme_stylebox_override("panel", tsb)
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 2)
	tooltip_panel.add_child(tvb)
	_tooltip_title = Label.new()
	_tooltip_title.add_theme_font_size_override("font_size", 14)
	_tooltip_title.add_theme_color_override("font_color", BigMapStyle.COL_TEXT)
	tvb.add_child(_tooltip_title)
	_tooltip_sub = Label.new()
	_tooltip_sub.add_theme_font_size_override("font_size", 12)
	_tooltip_sub.add_theme_color_override("font_color", BigMapStyle.COL_MUTED)
	tvb.add_child(_tooltip_sub)
	root.add_child(tooltip_panel)


func ensure_3d_visuals(owner_node: Node, player_pos: Vector3) -> void:
	if is_instance_valid(map_3d_root):
		map_3d_root.visible = true
		rebuild_3d_map_visuals(player_pos)
		return
	var parent_3d: Node = GameManager.world_node if is_instance_valid(GameManager.world_node) else owner_node.get_tree().current_scene
	if parent_3d == null:
		return

	map_3d_root = Node3D.new()
	map_3d_root.name = "Gta6Map3DVisuals"
	parent_3d.add_child(map_3d_root)

	_lockdown_fill_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.6
	cyl.radial_segments = 48
	_lockdown_fill_mesh.mesh = cyl
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.albedo_color = Color(0.92, 0.14, 0.14, 0.22)
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lockdown_fill_mesh.material_override = fmat
	_lockdown_fill_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lockdown_fill_mesh.visible = false
	map_3d_root.add_child(_lockdown_fill_mesh)

	_lockdown_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.975
	torus.outer_radius = 1.015
	torus.rings = 48
	torus.ring_segments = 8
	_lockdown_ring_mesh.mesh = torus
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.22, 0.22, 0.85)
	_lockdown_ring_mesh.material_override = rmat
	_lockdown_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lockdown_ring_mesh.visible = false
	map_3d_root.add_child(_lockdown_ring_mesh)

	_gps_3d_im = ImmediateMesh.new()
	_gps_3d_line = MeshInstance3D.new()
	_gps_3d_line.mesh = _gps_3d_im
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.vertex_color_use_as_albedo = true
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_gps_3d_line.material_override = gmat
	_gps_3d_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map_3d_root.add_child(_gps_3d_line)

	rebuild_3d_map_visuals(player_pos)


func hide_3d_visuals() -> void:
	if is_instance_valid(map_3d_root):
		map_3d_root.visible = false


func rebuild_3d_map_visuals(player_pos: Vector3) -> void:
	if not is_instance_valid(map_3d_root):
		return
	var zone_on := GameManager.lockdown_zone_active or (GameManager.search_zone_active and GameManager.wanted_level > 0)
	var z_ctr := GameManager.lockdown_zone_center if GameManager.lockdown_zone_active else GameManager.search_zone_center
	var z_rad := GameManager.lockdown_zone_radius if GameManager.lockdown_zone_active else GameManager.search_zone_radius

	if is_instance_valid(_lockdown_fill_mesh) and is_instance_valid(_lockdown_ring_mesh):
		_lockdown_fill_mesh.visible = zone_on
		_lockdown_ring_mesh.visible = zone_on
		if zone_on:
			_lockdown_fill_mesh.global_position = Vector3(z_ctr.x, 3.2, z_ctr.z)
			_lockdown_fill_mesh.scale = Vector3(z_rad, 1.0, z_rad)
			_lockdown_ring_mesh.global_position = Vector3(z_ctr.x, 4.5, z_ctr.z)
			_lockdown_ring_mesh.scale = Vector3(z_rad, 3.0, z_rad)

	if _gps_3d_im == null:
		return
	_gps_3d_im.clear_surfaces()
	var target_pos := Vector3.ZERO
	var line_col := Color(0.95, 0.34, 0.50, 0.92)
	if GameManager.has_custom_waypoint:
		target_pos = GameManager.custom_waypoint_pos
		line_col = Color(0.95, 0.34, 0.50, 0.95)
	elif GameManager.has_mission_target:
		target_pos = GameManager.current_target_pos
		line_col = Color(0.96, 0.78, 0.24, 0.95)
	if target_pos == Vector3.ZERO:
		return

	var pts := PackedVector3Array()
	if is_instance_valid(GameManager.world_node):
		var rg: Variant = GameManager.world_node.get("road_graph")
		if rg != null and rg.has_method("find_path"):
			pts = rg.call("find_path", player_pos, target_pos)
	if pts.size() < 2:
		pts = PackedVector3Array([player_pos, target_pos])

	_gps_3d_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var half_w := 3.2
	for i in range(pts.size()):
		var cur := Vector3(pts[i].x, 5.2, pts[i].z)
		var dir := Vector3.FORWARD
		if i < pts.size() - 1:
			dir = Vector3(pts[i + 1].x - cur.x, 0.0, pts[i + 1].z - cur.z)
		elif i > 0:
			dir = Vector3(cur.x - pts[i - 1].x, 0.0, cur.z - pts[i - 1].z)
		dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3.FORWARD
		var right := Vector3(-dir.z, 0.0, dir.x) * half_w
		_gps_3d_im.surface_set_color(line_col)
		_gps_3d_im.surface_add_vertex(cur - right)
		_gps_3d_im.surface_set_color(line_col)
		_gps_3d_im.surface_add_vertex(cur + right)
	_gps_3d_im.surface_end()


func update_3d_zone_pulse(pulse_t: float) -> void:
	if is_instance_valid(_lockdown_fill_mesh) and _lockdown_fill_mesh.visible:
		var mat := _lockdown_fill_mesh.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = Color(0.92, 0.14, 0.14, 0.18 + 0.10 * sin(pulse_t * 3.0))


func get_all_markers() -> Array:
	var out: Array = []
	for m in BarnaulMapLayout.get_map_markers():
		out.append(m)
	if is_instance_valid(GameManager.world_node):
		var sts: Variant = GameManager.world_node.get("POLICE_STATIONS")
		if sts is Array:
			for st in sts:
				var p3: Vector3 = st.get("pos", Vector3.ZERO)
				out.append({"name": str(st.get("name", "Отдел полиции")), "pos": Vector2(p3.x, p3.z), "type": "police"})
	if GameManager.has_mission_target:
		var tp := GameManager.current_target_pos
		out.append({"name": GameManager.current_objective_title if GameManager.current_objective_title != "" else "Цель задания", "pos": Vector2(tp.x, tp.z), "type": "mission"})
	if is_instance_valid(GameManager.player_home_car):
		var cp := GameManager.player_home_car.global_position
		out.append({"name": "Личный ВАЗ-2109", "pos": Vector2(cp.x, cp.z), "type": "sto"})
	return out


func find_hovered_marker(cam: Camera3D, screen_pos: Vector2, radius_px: float = 24.0) -> Dictionary:
	if not is_instance_valid(cam) or not cam.is_inside_tree():
		return {}
	var best: Dictionary = {}
	var best_d := radius_px
	for m in get_all_markers():
		var mtype := str(m["type"])
		if active_filter != "all" and mtype != active_filter:
			continue
		var mp: Vector2 = m["pos"]
		var w3 := Vector3(mp.x, 4.0, mp.y)
		if cam.is_position_behind(w3):
			continue
		var sp := cam.unproject_position(w3)
		var d := sp.distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = m
	return best


func update_hover_tooltip(cam: Camera3D, mouse_pos: Vector2, player_pos: Vector3) -> void:
	var m := find_hovered_marker(cam, mouse_pos, 26.0)
	if m.is_empty():
		tooltip_panel.visible = false
		return
	var mp: Vector2 = m["pos"]
	var dist := int(round(player_pos.distance_to(Vector3(mp.x, 0.0, mp.y))))
	_tooltip_title.text = str(m["name"])
	_tooltip_sub.text = "%d м  •  ЛКМ — проложить GPS" % dist
	tooltip_panel.position = mouse_pos + Vector2(18, -12)
	tooltip_panel.visible = true


func place_gps_at_screen_pos(cam_mod: Node, screen_pos: Vector2, player_pos: Vector3) -> void:
	var cam := cam_mod.get("map_cam") as Camera3D
	var hit_m := find_hovered_marker(cam, screen_pos, 26.0)
	if not hit_m.is_empty():
		var mp: Vector2 = hit_m["pos"]
		GameManager.set_custom_waypoint(Vector3(mp.x, 0.2, mp.y))
		VoiceManager.play_ui_sfx("ui_waypoint", -2.5)
		GameManager.notify("GPS-маршрут: %s" % str(hit_m["name"]))
		rebuild_3d_map_visuals(player_pos)
		return

	var res: Dictionary = cam_mod.call("raycast_ground_at_screen", screen_pos)
	if not bool(res.get("ok", false)):
		return
	var world_pt := res["pos"] as Vector3
	if GameManager.has_custom_waypoint and Vector2(world_pt.x - GameManager.custom_waypoint_pos.x, world_pt.z - GameManager.custom_waypoint_pos.z).length() < 22.0:
		GameManager.clear_custom_waypoint()
		VoiceManager.play_ui_sfx("ui_close", -4.0)
		GameManager.notify("GPS-метка снята")
	else:
		GameManager.set_custom_waypoint(world_pt)
		VoiceManager.play_ui_sfx("ui_waypoint", -2.5)
		GameManager.notify("GPS-маршрут установлен (%s)" % BarnaulMapLayout.get_district_name(world_pt))
	rebuild_3d_map_visuals(player_pos)


class _Map3DOverlay extends Control:
	var owner_menu: Node = null
	var markers_mod: Node = null

	func _draw() -> void:
		if owner_menu == null or markers_mod == null:
			return
		var cam: Camera3D = owner_menu.call("_get_map_cam") as Camera3D
		if not is_instance_valid(cam) or not cam.is_inside_tree():
			return
		var vp := size
		var flt := str(markers_mod.get("active_filter"))

		var markers: Array = markers_mod.call("get_all_markers")
		for m in markers:
			var mtype := str(m["type"])
			if flt != "all" and mtype != flt:
				continue
			var mp: Vector2 = m["pos"]
			var w3 := Vector3(mp.x, 5.0, mp.y)
			if cam.is_position_behind(w3):
				continue
			var sp := cam.unproject_position(w3)
			if sp.x < 135.0 or sp.x > vp.x - 24.0 or sp.y < 64.0 or sp.y > vp.y - 48.0:
				continue
			var col := _color_for_type(mtype)
			var r := 9.5 if mtype == "mission" else 7.5
			draw_circle(sp, r + 2.0, Color(0.04, 0.045, 0.06, 0.88))
			draw_circle(sp, r, col)
			draw_arc(sp, r + 2.0, 0.0, TAU, 20, Color(1.0, 1.0, 1.0, 0.65), 1.3, true)

		if GameManager.has_custom_waypoint:
			var gp := GameManager.custom_waypoint_pos + Vector3(0.0, 6.0, 0.0)
			if not cam.is_position_behind(gp):
				var sp := cam.unproject_position(gp)
				draw_circle(sp, 11.0, Color(0.05, 0.05, 0.07, 0.9))
				draw_circle(sp, 8.0, Color(0.95, 0.34, 0.50, 1.0))
				draw_arc(sp, 13.5, 0.0, TAU, 24, Color(0.95, 0.34, 0.50, 0.85), 2.0, true)

		if GameManager.wanted_level > 0:
			var spawner := get_tree().get_first_node_in_group("police_spawner")
			if spawner != null and spawner.has_method("get_nearby_police_positions"):
				var cops: Array = spawner.call("get_nearby_police_positions", 900.0)
				var flash_red := fmod(Time.get_ticks_msec() * 0.008, 1.0) < 0.5
				var pcol := Color(0.95, 0.2, 0.2, 1.0) if flash_red else Color(0.22, 0.55, 1.0, 1.0)
				for c in cops:
					var cpos: Vector3 = c["pos"] + Vector3(0.0, 4.0, 0.0)
					if cam.is_position_behind(cpos):
						continue
					var sp := cam.unproject_position(cpos)
					draw_circle(sp, 6.0, Color(0.04, 0.04, 0.06, 0.9))
					draw_circle(sp, 4.2, pcol)
			if spawner != null and spawner.has_method("get_active_roadblocks"):
				for rb in spawner.call("get_active_roadblocks"):
					var rpos: Vector3 = (rb["pos"] as Vector3) + Vector3(0.0, 4.5, 0.0)
					if cam.is_position_behind(rpos):
						continue
					var sp := cam.unproject_position(rpos)
					draw_rect(Rect2(sp - Vector2(10, 6), Vector2(20, 12)), Color(0.08, 0.05, 0.05, 0.92), true)
					draw_rect(Rect2(sp - Vector2(10, 6), Vector2(20, 12)), Color(1.0, 0.34, 0.20, 0.95), false, 1.8)
					draw_line(sp - Vector2(6, 3), sp + Vector2(6, 3), Color(1.0, 0.68, 0.22, 1.0), 2.0, true)
					draw_line(sp + Vector2(-6, 3), sp + Vector2(6, -3), Color(1.0, 0.68, 0.22, 1.0), 2.0, true)

		var ppos: Vector3 = owner_menu.call("_get_player_pos") + Vector3(0.0, 4.0, 0.0)
		if not cam.is_position_behind(ppos):
			var sp := cam.unproject_position(ppos)
			draw_circle(sp, 10.5, Color(0.04, 0.045, 0.06, 0.92))
			draw_circle(sp, 7.5, Color(0.96, 0.97, 0.99, 1.0))
			draw_arc(sp, 14.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.6), 1.6, true)

	func _color_for_type(t: String) -> Color:
		match t:
			"mission": return Color(0.96, 0.78, 0.24, 1.0)
			"police": return Color(0.26, 0.58, 0.96, 1.0)
			"robbery": return Color(0.90, 0.24, 0.24, 1.0)
			"sto": return Color(0.96, 0.62, 0.22, 1.0)
			"weapon": return Color(0.94, 0.94, 0.96, 1.0)
			"food": return Color(0.32, 0.82, 0.58, 1.0)
			_: return Color(0.76, 0.80, 0.86, 0.92)
