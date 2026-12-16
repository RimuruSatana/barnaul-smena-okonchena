extends Control
## Канвас миникарты: дороги, река, парки, здания, зоны поиска/оцепления, патрули и GPS-маршруты.

const HudStyle := preload("res://scenes/ui/widgets/hud_style_helper.gd")
const MINIMAP_WORLD_SPAN := 255.0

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
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0F1113"), true)
	var view_half_x := (size.x * 0.5) / px_per_m + 45.0
	var view_half_z := (size.y * 0.5) / px_per_m + 45.0
	var view_world := Rect2(player_pos.x - view_half_x, player_pos.z - view_half_z, view_half_x * 2.0, view_half_z * 2.0)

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

	for rb in _roundabouts:
		var c: Vector2 = rb["center"]
		var rad: float = float(rb["radius"])
		var rw: float = float(rb["width"])
		if view_world.intersects(Rect2(c - Vector2(rad + rw, rad + rw), Vector2((rad + rw) * 2.0, (rad + rw) * 2.0))):
			var rb_center := _world_xz_to_minimap(center, px_per_m, c)
			draw_arc(rb_center, rad * px_per_m, 0.0, TAU, 32, major_col, maxf(3.0, rw * px_per_m), true)
			draw_circle(rb_center, float(rb["island_r"]) * px_per_m, Color(0.11, 0.15, 0.12, 1.0))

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
	_draw_zones_and_cones(center, px_per_m)
	_draw_markers_and_units(center, px_per_m, clip_rect, dark_outline)
	_draw_player_and_clock(center, dark_outline)


func _draw_zones_and_cones(center: Vector2, px_per_m: float) -> void:
	if lockdown_zone_active and lockdown_zone_radius > 1.0:
		var ld_pt := _world_xz_to_minimap(center, px_per_m, Vector2(lockdown_zone_center.x, lockdown_zone_center.z))
		var ld_r := lockdown_zone_radius * px_per_m
		var p_ld := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0028)
		draw_circle(ld_pt, ld_r, Color(0.86, 0.14, 0.14, 0.18 + 0.08 * p_ld))
		draw_arc(ld_pt, ld_r, 0.0, TAU, 56, Color(0.96, 0.22, 0.20, 0.82), 2.0, true)
	elif search_zone_active and search_zone_radius > 1.0:
		var sz_pt := _world_xz_to_minimap(center, px_per_m, Vector2(search_zone_center.x, search_zone_center.z))
		var sz_r := search_zone_radius * px_per_m
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0045)
		var sz_col := HudStyle.COL_CRIMSON.lerp(HudStyle.COL_POLICE_BLUE, pulse)
		draw_circle(sz_pt, sz_r, Color(sz_col.r, sz_col.g, sz_col.b, 0.16 + 0.08 * pulse))
		draw_arc(sz_pt, sz_r, 0.0, TAU, 48, Color(sz_col.r, sz_col.g, sz_col.b, 0.78), 1.8, true)

	for rb in police_roadblocks:
		var rp: Vector3 = rb.get("pos", Vector3.ZERO)
		var rpt := _world_xz_to_minimap(center, px_per_m, Vector2(rp.x, rp.z))
		if rpt.x >= -10.0 and rpt.x <= size.x + 10.0 and rpt.y >= -10.0 and rpt.y <= size.y + 10.0:
			draw_rect(Rect2(rpt - Vector2(6, 3.5), Vector2(12, 7)), Color(0.10, 0.05, 0.05, 0.92), true)
			draw_rect(Rect2(rpt - Vector2(6, 3.5), Vector2(12, 7)), Color(1.0, 0.36, 0.18, 0.95), false, 1.5)
			draw_line(rpt - Vector2(4, 2), rpt + Vector2(4, 2), Color(1.0, 0.72, 0.24, 1.0), 1.5, true)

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


func _draw_markers_and_units(center: Vector2, px_per_m: float, clip_rect: Rect2, dark_outline: Color) -> void:
	for entry in poi_markers:
		var pt := _world_xz_to_minimap(center, px_per_m, entry["pos"] as Vector2)
		if clip_rect.has_point(pt):
			draw_circle(pt, 3.2, dark_outline)
			draw_circle(pt, 2.2, entry["col"] as Color)

	if has_mission_target:
		_draw_gps_route(center, px_per_m, mission_target_pos, HudStyle.COL_AMBER, true)
	if has_custom_waypoint:
		_draw_gps_route(center, px_per_m, custom_waypoint_pos, HudStyle.COL_CYAN, false)

	if has_home_car:
		var hpt := _world_xz_to_minimap(center, px_per_m, home_car_pos)
		if clip_rect.has_point(hpt):
			draw_rect(Rect2(hpt - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), dark_outline, true)
			draw_rect(Rect2(hpt - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), HudStyle.COL_MINT, true)
	if has_mission_car:
		var mpt := _world_xz_to_minimap(center, px_per_m, mission_car_pos)
		if clip_rect.has_point(mpt):
			draw_rect(Rect2(mpt - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), dark_outline, true)
			draw_rect(Rect2(mpt - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), HudStyle.COL_GOLD, true)

	for ep in enemy_positions:
		var pt := _world_xz_to_minimap(center, px_per_m, ep)
		if clip_rect.has_point(pt):
			draw_circle(pt, 4.3, dark_outline)
			draw_circle(pt, 3.1, HudStyle.COL_CRIMSON)

	var pol_col := HudStyle.COL_POLICE_BLUE if police_flash_phase else HudStyle.COL_CRIMSON
	var pol_alt := HudStyle.COL_CRIMSON if police_flash_phase else HudStyle.COL_POLICE_BLUE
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


func _draw_player_and_clock(center: Vector2, dark_outline: Color) -> void:
	var fwd := Vector2(-sin(player_yaw), -cos(player_yaw)).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var tri := PackedVector2Array([
		center + fwd * 8.5,
		center - fwd * 5.5 + right * 6.0,
		center - fwd * 3.0,
		center - fwd * 5.5 - right * 6.0,
	])
	draw_colored_polygon(tri, Color(0.96, 0.97, 0.99, 1.0))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[3], tri[0]]), dark_outline, 1.8, true)

	var wm := get_node_or_null("/root/WeatherManager")
	var clock_str := str(wm.call("get_formatted_time")) if (wm != null and wm.has_method("get_formatted_time")) else "18:30"
	var pill_w := 44.0
	var pill_h := 17.0
	var pill_r := Rect2(size.x - pill_w - 6.0, size.y - pill_h - 5.0, pill_w, pill_h)
	draw_rect(pill_r, Color(0.055, 0.062, 0.082, 0.84), true)
	draw_rect(pill_r, Color(1.0, 1.0, 1.0, 0.16), false, 1.0)
	draw_string(ThemeDB.fallback_font, Vector2(pill_r.position.x, pill_r.position.y + 12.5), clock_str, HORIZONTAL_ALIGNMENT_CENTER, pill_w, 11, Color(0.95, 0.96, 0.99, 0.96))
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
		draw_polyline(route_2d, Color(col.r, col.g, col.b, 0.30), 6.0, true)
		draw_polyline(route_2d, Color(col.r, col.g, col.b, 0.94), 2.4, true)

	if is_mission:
		draw_circle(target_pt, 7.0, Color(col.r, col.g, col.b, 0.32))
		draw_circle(target_pt, 4.5, col)
		draw_arc(target_pt, 4.5, 0.0, TAU, 16, Color(0.04, 0.05, 0.08, 0.95), 1.4, true)
	else:
		var d_pts := PackedVector2Array([
			target_pt + Vector2(0.0, -6.0), target_pt + Vector2(5.5, 0.0),
			target_pt + Vector2(0.0, 6.0), target_pt + Vector2(-5.5, 0.0),
		])
		draw_colored_polygon(d_pts, col)
		draw_polyline(PackedVector2Array([d_pts[0], d_pts[1], d_pts[2], d_pts[3], d_pts[0]]), Color(0.04, 0.05, 0.08, 0.95), 1.3, true)

	var badge_y := size.y - 8.0 if is_mission else size.y - 21.0
	draw_string(ThemeDB.fallback_font, Vector2(size.x - 56.0, badge_y), "%d м" % int(roundf(dist_m)), HORIZONTAL_ALIGNMENT_RIGHT, 48.0, 10, col)
