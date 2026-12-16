class_name BarnaulRoadBuilder
extends RefCounted
## Строитель ландшафта, реки Обь, Нового моста, диагональной дорожной сети
## и кольцевых развязок Барнаула 3.0.

var _world: Node3D
var _world_geom: Node3D
var _props_root: Node3D
var _traffic_root: Node3D
var _peds_root: Node3D
var _mats: Dictionary
var _rect_grid: RefCounted
var _fence_grid: RefCounted
var _intersection_pts: Array[Vector2] = []


func setup(world: Node3D, world_geom: Node3D, props_root: Node3D, traffic_root: Node3D, peds_root: Node3D, mats: Dictionary, rect_grid: RefCounted, fence_grid: RefCounted) -> void:
	_world = world
	_world_geom = world_geom
	_props_root = props_root
	_traffic_root = traffic_root
	_peds_root = peds_root
	_mats = mats
	_rect_grid = rect_grid
	_fence_grid = fence_grid


func build_ground_and_river(water_rescue_cb: Callable) -> void:
	# 1. Левый (городской) берег Барнаула: 9 полигональных полос от X=-1950 до дуги Оби (Y=0.0)
	var ground_body := StaticBody3D.new()
	ground_body.name = "CityGround"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	ground_body.add_to_group("nav_source")
	_world_geom.add_child(ground_body)

	var st_ground := SurfaceTool.new()
	st_ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bank := SurfaceTool.new()
	st_bank.begin(Mesh.PRIMITIVE_TRIANGLES)

	var west_bank := BarnaulMapLayout.OB_WEST_BANK
	for i in range(west_bank.size() - 1):
		var a := west_bank[i]
		var b := west_bank[i + 1]
		var p0 := Vector3(-1950.0, 0.0, a.y)
		var p1 := Vector3(a.x, 0.0, a.y)
		var p2 := Vector3(b.x, 0.0, b.y)
		var p3 := Vector3(-1950.0, 0.0, b.y)
		_add_quad(st_ground, p0, p1, p2, p3, Vector3.UP)

		var col := CollisionShape3D.new()
		var conv := ConvexPolygonShape3D.new()
		conv.points = PackedVector3Array([
			p0, p1, p2, p3,
			p0 + Vector3(0.0, -2.5, 0.0), p1 + Vector3(0.0, -2.5, 0.0),
			p2 + Vector3(0.0, -2.5, 0.0), p3 + Vector3(0.0, -2.5, 0.0),
		])
		col.shape = conv
		ground_body.add_child(col)

		# Береговой склон вниз к дну Оби
		var sb0 := Vector3(a.x, 0.0, a.y)
		var sb1 := Vector3(a.x + 24.0, BarnaulMapLayout.OB_BED_Y, a.y)
		var sb2 := Vector3(b.x + 24.0, BarnaulMapLayout.OB_BED_Y, b.y)
		var sb3 := Vector3(b.x, 0.0, b.y)
		var slope_n := (sb1 - sb0).cross(sb3 - sb0).normalized()
		if slope_n.y < 0.0:
			slope_n = -slope_n
		_add_quad(st_bank, sb0, sb1, sb2, sb3, slope_n)

	var ground_mi := MeshInstance3D.new()
	ground_mi.name = "CityGroundMesh"
	ground_mi.mesh = st_ground.commit()
	ground_mi.material_override = _mats["grass"]
	ground_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground_body.add_child(ground_mi)

	# 2. Правый берег Оби (за Новым мостом на востоке, Y=8.0)
	var far_body := StaticBody3D.new()
	far_body.name = "FarShoreGround"
	far_body.collision_layer = 1
	far_body.collision_mask = 0
	far_body.add_to_group("nav_source")
	_world_geom.add_child(far_body)

	var st_far := SurfaceTool.new()
	st_far.begin(Mesh.PRIMITIVE_TRIANGLES)
	var east_bank := BarnaulMapLayout.OB_EAST_BANK
	var ry := BarnaulMapLayout.RIGHT_BANK_Y
	for i in range(east_bank.size() - 1):
		var a := east_bank[i]
		var b := east_bank[i + 1]
		var p0 := Vector3(a.x, ry, a.y)
		var p1 := Vector3(1950.0, ry, a.y)
		var p2 := Vector3(1950.0, ry, b.y)
		var p3 := Vector3(b.x, ry, b.y)
		_add_quad(st_far, p0, p1, p2, p3, Vector3.UP)

		var col := CollisionShape3D.new()
		var conv := ConvexPolygonShape3D.new()
		conv.points = PackedVector3Array([
			p0, p1, p2, p3,
			p0 + Vector3(0.0, -15.0, 0.0), p1 + Vector3(0.0, -15.0, 0.0),
			p2 + Vector3(0.0, -15.0, 0.0), p3 + Vector3(0.0, -15.0, 0.0),
		])
		col.shape = conv
		far_body.add_child(col)

		var sb0 := Vector3(a.x - 28.0, BarnaulMapLayout.OB_BED_Y, a.y)
		var sb1 := Vector3(a.x, ry, a.y)
		var sb2 := Vector3(b.x, ry, b.y)
		var sb3 := Vector3(b.x - 28.0, BarnaulMapLayout.OB_BED_Y, b.y)
		var slope_n := (sb1 - sb0).cross(sb3 - sb0).normalized()
		if slope_n.y < 0.0:
			slope_n = -slope_n
		_add_quad(st_bank, sb0, sb1, sb2, sb3, slope_n)

	var far_mi := MeshInstance3D.new()
	far_mi.name = "FarShoreMesh"
	far_mi.mesh = st_far.commit()
	far_mi.material_override = _mats["grass"]
	far_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_body.add_child(far_mi)

	var bank_mi := MeshInstance3D.new()
	bank_mi.name = "ObRiverBanksMesh"
	bank_mi.mesh = st_bank.commit()
	bank_mi.material_override = _mats["gravel"]
	bank_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_geom.add_child(bank_mi)

	# 3. Дно и водная гладь реки Обь (дуга СВ -> В -> ЮВ)
	var bed_mat := StandardMaterial3D.new()
	bed_mat.albedo_color = Color(0.10, 0.12, 0.13)
	_world.call("_create_static_box", "ObRiverBed", Vector3(1150.0, BarnaulMapLayout.OB_BED_Y - 1.0, 0.0), Vector3(1200.0, 2.0, 3400.0), bed_mat, _world_geom)

	var st_water := SurfaceTool.new()
	st_water.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(west_bank.size() - 1):
		var wa := west_bank[i]
		var wb := west_bank[i + 1]
		var ea := east_bank[i]
		var eb := east_bank[i + 1]
		_add_quad(
			st_water,
			Vector3(wa.x - 32.0, BarnaulMapLayout.OB_WATER_Y, wa.y),
			Vector3(ea.x + 32.0, BarnaulMapLayout.OB_WATER_Y, ea.y),
			Vector3(eb.x + 32.0, BarnaulMapLayout.OB_WATER_Y, eb.y),
			Vector3(wb.x - 32.0, BarnaulMapLayout.OB_WATER_Y, wb.y),
			Vector3.UP
		)
	var water := MeshInstance3D.new()
	water.name = "ObWater"
	water.mesh = st_water.commit()
	water.material_override = _mats["water"]
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_geom.add_child(water)

	# 4. Бетонный береговой парапет в центре (вдоль Речного вокзала и Нагорного парка с проёмом под Новый мост)
	for i in range(west_bank.size() - 1):
		var a := west_bank[i]
		var b := west_bank[i + 1]
		if b.y < 150.0 or a.y > 1050.0:
			continue
		var mid := (a + b) * 0.5
		if absf(mid.y - BarnaulMapLayout.NEW_BRIDGE_Z) < 40.0:
			continue
		var seg_vec := b - a
		var seg_len := seg_vec.length()
		var yaw := atan2(seg_vec.x, seg_vec.y)
		var para := _world.call("_create_static_box", "RiverParapet_%d" % i, Vector3(mid.x, -0.5, mid.y), Vector3(3.2, 4.2, seg_len), _mats["concrete"], _world_geom) as StaticBody3D
		para.rotation.y = yaw

	# 5. Правый берег: разворотная асфальтовая площадка за Новым мостом
	_world.call("_create_box_mesh", "FarShoreAsphalt", Vector3(1630.0, ry + 0.02, BarnaulMapLayout.NEW_BRIDGE_Z), Vector3(280.0, 0.03, 18.0), _mats["asphalt"], _world_geom)

	# 6. Граничные невидимые стены мира (3.7 x 3.2 км)
	_world.call("_create_static_box", "WallWest", Vector3(BarnaulMapLayout.WORLD_MIN_X - 15.0, 12.0, 0.0), Vector3(14.0, 30.0, 3300.0), null, _world_geom, false)
	_world.call("_create_static_box", "WallEast", Vector3(BarnaulMapLayout.WORLD_MAX_X + 15.0, 12.0, 0.0), Vector3(14.0, 30.0, 3300.0), null, _world_geom, false)
	_world.call("_create_static_box", "WallNorth", Vector3(0.0, 12.0, BarnaulMapLayout.WORLD_MIN_Z - 15.0), Vector3(3800.0, 30.0, 14.0), null, _world_geom, false)
	_world.call("_create_static_box", "WallSouth", Vector3(0.0, 12.0, BarnaulMapLayout.WORLD_MAX_Z + 15.0), Vector3(3800.0, 30.0, 14.0), null, _world_geom, false)

	# 7. Зоны спасения из Оби вдоль всей дуги реки
	for i in range(west_bank.size() - 1):
		var wa := west_bank[i]
		var wb := west_bank[i + 1]
		var ea := east_bank[i]
		var eb := east_bank[i + 1]
		var ctr := (wa + wb + ea + eb) * 0.25
		var span_z := absf(wb.y - wa.y) + 20.0
		var span_x := maxf(ea.x - wa.x, eb.x - wb.x) + 20.0
		var rescue := Area3D.new()
		rescue.name = "ObWaterRescue_%d" % i
		rescue.collision_layer = 0
		rescue.collision_mask = 2 | 4
		rescue.monitoring = true
		rescue.monitorable = false
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(span_x, 5.0, span_z)
		col.shape = box
		rescue.add_child(col)
		rescue.position = Vector3(ctr.x, BarnaulMapLayout.OB_WATER_Y + 0.8, ctr.y)
		rescue.body_entered.connect(water_rescue_cb)
		_world.add_child(rescue)


func build_new_bridge(queue_prop_cb: Callable, place_glb_static_cb: Callable) -> void:
	# Новый мост через Обь: эстакада от X=1040 (Y=0.04) до X=1180 (Y=8.0) на восток вдоль Z=480,
	# затем 10 пролётов bld_new_bridge_span.glb через Обь (X=1196..1484 -> край 1500) на Правый берег!
	var bz := BarnaulMapLayout.NEW_BRIDGE_Z
	var x_start := BarnaulMapLayout.NEW_BRIDGE_RAMP_X0
	var x_end := BarnaulMapLayout.NEW_BRIDGE_RAMP_X1
	var horiz_len := x_end - x_start
	var rise := BarnaulMapLayout.RIGHT_BANK_Y - 0.04
	var ramp_len := sqrt(horiz_len * horiz_len + rise * rise)
	var pitch_z := atan2(rise, horiz_len)
	var top_mid := Vector3((x_start + x_end) * 0.5, (0.04 + BarnaulMapLayout.RIGHT_BANK_Y) * 0.5, bz)

	var ramp := _world.call("_create_static_box", "NewBridgeRamp", top_mid + Vector3(0.6 * sin(pitch_z), -0.6 * cos(pitch_z), 0.0), Vector3(ramp_len, 1.2, 12.4), _mats["asphalt"], _world_geom) as StaticBody3D
	ramp.rotation.z = pitch_z

	_world.call("_create_static_box", "BridgeAbutmentWest", Vector3(x_end - 4.0, 3.6, bz), Vector3(10.0, 7.6, 13.8), _mats["concrete"], _world_geom)
	_world.call("_create_static_box", "BridgeAbutmentEast", Vector3(1504.0, 3.6, bz), Vector3(12.0, 7.6, 13.8), _mats["concrete"], _world_geom)

	for side_sgn: float in [-1.0, 1.0]:
		var side_z := bz + side_sgn * 6.55
		var barrier := _world.call("_create_static_box", "RampJerseyBarrier_%d" % int(side_sgn), Vector3(top_mid.x - 0.45 * sin(pitch_z), top_mid.y + 0.45 * cos(pitch_z), side_z), Vector3(ramp_len, 0.95, 0.65), _mats["concrete"], _world_geom) as StaticBody3D
		barrier.rotation.z = pitch_z

	for step_i in range(6):
		var t := (float(step_i) + 0.5) / 6.0
		var px := lerpf(x_start + 8.0, x_end - 6.0, t)
		var py := lerpf(0.04, BarnaulMapLayout.RIGHT_BANK_Y, (px - x_start) / horiz_len)
		var dash := _world.call("_create_box_mesh", "RampDash_%d" % step_i, Vector3(px, py + 0.03, bz), Vector3(5.2, 0.015, 0.24), _mats["lane"], _world_geom) as MeshInstance3D
		dash.rotation.z = pitch_z
		if step_i % 2 == 0:
			for s_sgn: float in [-1.0, 1.0]:
				var lz := bz + s_sgn * 7.60
				_world.call("_create_box_mesh", "RampLampBracket_%d_%d" % [step_i, int(s_sgn)], Vector3(px, py - 0.25, bz + s_sgn * 7.15), Vector3(0.7, 0.5, 1.15), _mats["concrete"], _world_geom)
				queue_prop_cb.call(BarnaulWorldConstants.PATH_LAMP, Vector3(px, py, lz), 180.0 if s_sgn < 0.0 else 0.0, 1.0)

	for i in range(BarnaulMapLayout.NEW_BRIDGE_SPAN_COUNT + 1):
		var span_x := 1196.0 + float(i) * 32.0
		place_glb_static_cb.call("NewBridgeSpan_%d" % i, "res://assets/blender/bld_new_bridge_span.glb", Vector3(span_x, BarnaulMapLayout.RIGHT_BANK_Y, bz), 90.0, _world_geom)

	if _rect_grid != null:
		_rect_grid.call("reserve_box", x_start - 10.0, bz - 16.0, 1515.0, bz + 16.0, 2.0)
	if _fence_grid != null:
		_fence_grid.call("reserve_box", x_start - 14.0, bz - 20.0, 1515.0, bz + 20.0, 0.0)


func build_road_network(queue_prop_cb: Callable, ped_spawn_points: Array[Vector3]) -> void:
	var st_major := SurfaceTool.new()
	st_major.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sec := SurfaceTool.new()
	st_sec.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sw := SurfaceTool.new()
	st_sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_median := SurfaceTool.new()
	st_median.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_lane := SurfaceTool.new()
	st_lane.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_gravel := SurfaceTool.new()
	st_gravel.begin(Mesh.PRIMITIVE_TRIANGLES)

	var all_roads := BarnaulMapLayout.get_all_roads()
	_intersection_pts.clear()

	# Резервируем все дороги в BarnaulRectGridNative и собираем перекрёстки
	var flat_segs: Array[Dictionary] = []
	for r in all_roads:
		var pts: Array = r["points"]
		var w := float(r["width"])
		var is_major := bool(r.get("major", false))
		var is_bridge := bool(r.get("bridge", false))
		var is_gravel := bool(r.get("gravel", false))
		var rname := str(r.get("name", ""))
		var reserve_pad := 5.2 if bool(r.get("sidewalks", false)) else 2.8
		for i in range(pts.size() - 1):
			var a := pts[i] as Vector2
			var b := pts[i + 1] as Vector2
			if _rect_grid != null:
				_rect_grid.call("reserve_segment", a.x, a.y, b.x, b.y, w * 0.5, reserve_pad)
			if not is_bridge:
				flat_segs.append({"name": rname, "a": a, "b": b, "w": w, "major": is_major, "gravel": is_gravel})

	# Вычисляем реальные перекрёстки между отрезками
	for i in range(flat_segs.size()):
		for j in range(i + 1, flat_segs.size()):
			var sa: Dictionary = flat_segs[i]
			var sb: Dictionary = flat_segs[j]
			if str(sa["name"]) == str(sb["name"]):
				continue
			var hit: Variant = Geometry2D.segment_intersects_segment(sa["a"] as Vector2, sa["b"] as Vector2, sb["a"] as Vector2, sb["b"] as Vector2)
			if hit is Vector2:
				var hp := hit as Vector2
				var dup := false
				for ep in _intersection_pts:
					if ep.distance_squared_to(hp) < 36.0:
						dup = true
						break
				if not dup:
					_intersection_pts.append(hp)
					if _fence_grid != null:
						_fence_grid.call("reserve_rect", hp.x, hp.y, 32.0, 32.0, 0.0)
					if bool(sa["major"]) and bool(sb["major"]):
						_place_intersection_lights(hp, maxf(float(sa["w"]), float(sb["w"])) * 0.5 + 3.0, queue_prop_cb)

	# Строим полотна, бульварные аллеи, разметку и тротуары для каждой дороги
	for r_idx in range(all_roads.size()):
		var r: Dictionary = all_roads[r_idx]
		var rname := str(r.get("name", ""))
		var pts: Array = r["points"]
		var w := float(r["width"])
		var is_major := bool(r.get("major", false))
		var is_boulevard := bool(r.get("boulevard", false))
		var has_sw := bool(r.get("sidewalks", false))
		var is_gravel := bool(r.get("gravel", false))
		var is_bridge := bool(r.get("bridge", false))
		if is_bridge:
			continue
		var target_st := st_gravel if is_gravel else (st_major if is_major else st_sec)
		var road_y := (0.018 if is_gravel else (0.028 if is_major else 0.022)) + float(r_idx % 8) * 0.0004

		for i in range(pts.size() - 1):
			var a := pts[i] as Vector2
			var b := pts[i + 1] as Vector2
			var seg_v := b - a
			var seg_len := seg_v.length()
			if seg_len < 0.5:
				continue
			var fwd := seg_v / seg_len
			var right := Vector2(-fwd.y, fwd.x)
			var hw := w * 0.5

			# Полотно + торцевые круговые заглушки (убирает зазоры на изломах, но не на кольцах)
			_add_ribbon_quad(target_st, a, b, right, hw, road_y)
			if not _near_any_roundabout(a, 5.0):
				_add_disc(target_st, a, hw, road_y, 10)
			if not _near_any_roundabout(b, 5.0):
				_add_disc(target_st, b, hw, road_y, 10)

			# Пунктирная разметка по оси (обрезаем на перекрёстках и кольцах)
			if not is_gravel:
				var dash_y := road_y + 0.008
				if is_boulevard:
					for lane_s: float in [-1.0, 1.0]:
						var loff := right * (lane_s * (hw * 0.5 + 1.8))
						_add_dashed_line_clean(st_lane, a + loff, b + loff, fwd, right, 0.22, dash_y, 4.0, 10.0, hw + 5.5, flat_segs, rname)
				else:
					_add_dashed_line_clean(st_lane, a, b, fwd, right, 0.22, dash_y, 3.6, 9.5, hw + 5.5, flat_segs, rname)

			# Тротуары (с жёсткой проверкой на чужое полотно и кольца), фонари и точки спавна пешеходов
			if has_sw:
				var sw_w := 3.0
				var sw_off := hw + sw_w * 0.5
				var step_m := 6.0
				var steps := maxi(1, int(ceil(seg_len / step_m)))
				for si in range(steps):
					var t0 := float(si) / float(steps)
					var t1 := float(si + 1) / float(steps)
					var sa_p := a.lerp(b, t0)
					var sb_p := a.lerp(b, t1)
					var smid := (sa_p + sb_p) * 0.5
					if _near_any_point(smid, _intersection_pts, hw + 6.5) or _near_any_roundabout(smid, 8.0):
						continue
					for sgn: float in [-1.0, 1.0]:
						var s_off := right * (sgn * sw_off)
						var p_a := sa_p + s_off
						var p_b := sb_p + s_off
						var p_mid := smid + s_off
						if _near_any_point(p_mid, _intersection_pts, hw + 4.0) or _near_any_roundabout(p_mid, 5.0):
							continue
						if BarnaulMapLayout.distance_to_nearest_road(p_mid) < 0.35 or BarnaulMapLayout.distance_to_nearest_road(p_a) < 0.20 or BarnaulMapLayout.distance_to_nearest_road(p_b) < 0.20:
							continue
						_add_ribbon_box(st_sw, p_a, p_b, right, sw_w * 0.5, 0.0, 0.11)
						if si % 7 == 0 and is_major:
							var lamp_p := p_mid + right * (sgn * 1.15)
							if BarnaulMapLayout.distance_to_nearest_road(lamp_p) >= 0.8:
								var yaw := rad_to_deg(atan2(-right.x * sgn, -right.y * sgn))
								queue_prop_cb.call(BarnaulWorldConstants.PATH_LAMP, Vector3(lamp_p.x, 0.11, lamp_p.y), yaw, 1.0)
						if si % 4 == 0:
							ped_spawn_points.append(Vector3(p_mid.x, 0.25, p_mid.y))

			# Бульварный газон по центру (пр. Ленина, Павловский тракт) — без попадания на перекрёстки!
			if is_boulevard:
				var med_hw := 2.4
				var steps_m := maxi(1, int(ceil(seg_len / 8.0)))
				for mi in range(steps_m):
					var t0 := float(mi) / float(steps_m)
					var t1 := float(mi + 1) / float(steps_m)
					var ma := a.lerp(b, t0)
					var mb := a.lerp(b, t1)
					var mmid := (ma + mb) * 0.5
					if _near_any_point(mmid, _intersection_pts, hw + 9.0) or _near_any_roundabout(mmid, 14.0):
						continue
					if _is_near_other_road(mmid, rname, flat_segs, 9.0):
						continue
					_add_ribbon_box(st_median, ma, mb, right, med_hw, 0.02, 0.12)
					if mi % 3 == 0:
						queue_prop_cb.call(BarnaulWorldConstants.PATH_BIRCH, Vector3(mmid.x, 0.12, mmid.y), float(mi * 73 % 360), 0.92)
					if mi % 5 == 0:
						queue_prop_cb.call(BarnaulWorldConstants.PATH_LAMP, Vector3(mmid.x, 0.12, mmid.y), rad_to_deg(atan2(right.x, right.y)), 1.0)

	# Строим 3 кольцевые развязки
	for rb in BarnaulMapLayout.ROUNDABOUTS:
		var c: Vector2 = rb["center"]
		var rad: float = float(rb["radius"])
		var rw: float = float(rb["width"])
		var isl_r: float = float(rb["island_r"])
		if _rect_grid != null:
			_rect_grid.call("reserve_rect", c.x, c.y, (rad + rw) * 2.0 + 16.0, (rad + rw) * 2.0 + 16.0, 2.0)
		if _fence_grid != null:
			_fence_grid.call("reserve_rect", c.x, c.y, (rad + rw) * 2.0 + 24.0, (rad + rw) * 2.0 + 24.0, 0.0)
		_add_ring(st_major, c, maxf(isl_r, rad - rw * 0.5), rad + rw * 0.5, 0.032, 32)
		_add_disc(st_median, c, isl_r, 0.16, 28)
		_world.call("_create_static_cylinder", str(rb["name"]) + "_IslandCol", Vector3(c.x, 0.08, c.y), isl_r, 0.16, _mats["park_grass"], _world_geom)
		if str(rb["name"]) == "OktyabryaSquare":
			_world.call("_place_glb_static", "OktyabryaFountain", "res://assets/blender/prop_fountain.glb", Vector3(c.x, 0.16, c.y), 0.0, _props_root)
		for k in range(6):
			var ang := float(k) * (TAU / 6.0)
			var tp := c + Vector2(cos(ang), sin(ang)) * (isl_r * 0.68)
			queue_prop_cb.call(BarnaulWorldConstants.PATH_BIRCH, Vector3(tp.x, 0.16, tp.y), float(k * 60), 0.90)

	_commit_mesh("RoadsMajorMesh", st_major, _mats["asphalt"])
	_commit_mesh("RoadsSecondaryMesh", st_sec, _mats["asphalt"])
	_commit_mesh("RoadsGravelMesh", st_gravel, _mats["gravel"])
	_commit_mesh("SidewalksMesh", st_sw, _mats["sidewalk"], true)
	_commit_mesh("BoulevardMediansMesh", st_median, _mats["park_grass"])
	_commit_mesh("RoadMarkingsMesh", st_lane, _mats["lane"])


func build_roadside_fences(queue_prop_cb: Callable) -> int:
	## Строит сплошные непроезжаемые заборы вдоль всех дорог (вне моста, перекрёстков,
	## колец, ж/д переездов и всех въездов во дворы/POI, зарегистрированных в _fence_grid).
	var all_roads := BarnaulMapLayout.get_all_roads()
	var chunk_bodies: Dictionary = {}
	var run_count := 0
	var step_len := 3.0

	for r in all_roads:
		if bool(r.get("bridge", false)):
			continue
		var pts: Array = r["points"]
		var hw := float(r["width"]) * 0.5
		var has_sw := bool(r.get("sidewalks", false))
		var fence_off := hw + (3.25 if has_sw else 1.1)

		for i in range(pts.size() - 1):
			var a := pts[i] as Vector2
			var b := pts[i + 1] as Vector2
			var seg_v := b - a
			var seg_len := seg_v.length()
			if seg_len < 6.0:
				continue
			var fwd := seg_v / seg_len
			var right := Vector2(-fwd.y, fwd.x)
			var fence_yaw_rad := atan2(-fwd.y, fwd.x)
			var fence_yaw_deg := rad_to_deg(fence_yaw_rad)
			var steps := maxi(1, int(floor(seg_len / step_len)))

			for sgn: float in [-1.0, 1.0]:
				var line_a := a + right * (sgn * fence_off)
				var run_start_idx := -1
				for si in range(steps + 1):
					var is_solid := false
					if si < steps:
						var mid_d := (float(si) + 0.5) * step_len
						var mid := line_a + fwd * mid_d
						var blocked := (
							_near_any_point(mid, _intersection_pts, hw + 7.5)
							or _near_any_roundabout(mid, 8.5)
							or BarnaulMapLayout.distance_to_nearest_road(mid) < 0.40
							or BarnaulMapLayout.is_in_ob_river(mid)
							or bool(_world.call("_is_point_in_any_building", mid, 0.8))
						)
						if not blocked and _fence_grid != null:
							if not bool(_fence_grid.call("is_free_rect", mid.x, mid.y, 1.8, 1.8, 0.0)):
								blocked = true
						if not blocked:
							is_solid = true
							var py := 0.11 if has_sw else 0.02
							queue_prop_cb.call(BarnaulWorldConstants.PATH_ROAD_FENCE, Vector3(mid.x, py, mid.y), fence_yaw_deg, 1.0)

					if is_solid:
						if run_start_idx < 0:
							run_start_idx = si
					elif run_start_idx >= 0:
						var d0 := float(run_start_idx) * step_len
						var d1 := float(si) * step_len
						_add_merged_fence_collider(line_a + fwd * ((d0 + d1) * 0.5), d1 - d0, fence_yaw_rad, chunk_bodies)
						run_count += 1
						run_start_idx = -1
	return run_count


func _add_merged_fence_collider(center_xz: Vector2, run_len: float, yaw_rad: float, chunk_bodies: Dictionary) -> void:
	if run_len < 1.2:
		return
	var cx := int(floor(center_xz.x / 200.0))
	var cz := int(floor(center_xz.y / 200.0))
	var cid := "%d_%d" % [cx, cz]
	var sb: StaticBody3D
	if chunk_bodies.has(cid):
		sb = chunk_bodies[cid] as StaticBody3D
	else:
		sb = StaticBody3D.new()
		sb.name = "RoadFenceCol_%s" % cid
		sb.collision_layer = 1
		sb.collision_mask = 0
		_world_geom.add_child(sb)
		chunk_bodies[cid] = sb

	var col := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(run_len, 1.40, 0.45)
	col.shape = bx
	col.transform = Transform3D(Basis(Vector3.UP, yaw_rad), Vector3(center_xz.x, 0.70, center_xz.y))
	sb.add_child(col)


func _place_intersection_lights(pt: Vector2, off: float, queue_prop_cb: Callable) -> void:
	for sx: float in [-1.0, 1.0]:
		var sz := -sx
		var pos2 := Vector2(pt.x + sx * off, pt.y + sz * off)
		if BarnaulMapLayout.distance_to_nearest_road(pos2) < 0.5:
			pos2 += Vector2(sx, sz).normalized() * 2.5
		if BarnaulMapLayout.distance_to_nearest_road(pos2) >= 0.4:
			queue_prop_cb.call(BarnaulWorldConstants.PATH_TRAFFIC_LIGHT, Vector3(pos2.x, 0.11, pos2.y), 45.0 if sx > 0.0 else -135.0, 1.0)


func _is_near_other_road(pt: Vector2, self_name: String, flat_segs: Array[Dictionary], margin: float) -> bool:
	for seg in flat_segs:
		if str(seg["name"]) == self_name:
			continue
		var d := BarnaulMapLayout.dist_point_to_segment_2d(pt, seg["a"] as Vector2, seg["b"] as Vector2)
		if d <= float(seg["w"]) * 0.5 + margin:
			return true
	return false


func _add_dashed_line_clean(st: SurfaceTool, a: Vector2, b: Vector2, fwd: Vector2, right: Vector2, width: float, y: float, dash_len: float, step_len: float, inter_pad: float, flat_segs: Array[Dictionary], self_name: String) -> void:
	var total := a.distance_to(b)
	var d := 4.0
	var hw := width * 0.5
	while d + dash_len <= total - 4.0:
		var p0 := a + fwd * d
		var p1 := p0 + fwd * dash_len
		var mid := (p0 + p1) * 0.5
		if not _near_any_point(mid, _intersection_pts, inter_pad) and not _near_any_roundabout(mid, 5.0) and not _is_near_other_road(mid, self_name, flat_segs, 1.5):
			_add_ribbon_quad(st, p0, p1, right, hw, y)
		d += step_len


func _near_any_point(pt: Vector2, list: Array[Vector2], radius: float) -> bool:
	var r_sq := radius * radius
	for p in list:
		if pt.distance_squared_to(p) <= r_sq:
			return true
	return false


func _near_any_roundabout(pt: Vector2, pad: float) -> bool:
	for rb in BarnaulMapLayout.ROUNDABOUTS:
		var c: Vector2 = rb["center"]
		var r := float(rb["radius"]) + float(rb["width"]) * 0.5 + pad
		if pt.distance_squared_to(c) <= r * r:
			return true
	return false


func _commit_mesh(mname: String, st: SurfaceTool, mat: Material, is_sidewalk: bool = false) -> void:
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = mname
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_sidewalk:
		mi.add_to_group("sidewalk")
	_world_geom.add_child(mi)


func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3) -> void:
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(p1)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p2)

	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p2)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(p3)


func _add_ribbon_quad(st: SurfaceTool, a: Vector2, b: Vector2, right: Vector2, hw: float, y: float) -> void:
	var a0 := a - right * hw
	var a1 := a + right * hw
	var b1 := b + right * hw
	var b0 := b - right * hw
	_add_quad(st, Vector3(a0.x, y, a0.y), Vector3(b0.x, y, b0.y), Vector3(b1.x, y, b1.y), Vector3(a1.x, y, a1.y), Vector3.UP)


func _add_ribbon_box(st: SurfaceTool, a: Vector2, b: Vector2, right: Vector2, hw: float, y_bot: float, y_top: float) -> void:
	var a0 := a - right * hw
	var a1 := a + right * hw
	var b1 := b + right * hw
	var b0 := b - right * hw
	_add_quad(st, Vector3(a0.x, y_top, a0.y), Vector3(b0.x, y_top, b0.y), Vector3(b1.x, y_top, b1.y), Vector3(a1.x, y_top, a1.y), Vector3.UP)
	var n_l := Vector3(-right.x, 0.0, -right.y)
	var n_r := Vector3(right.x, 0.0, right.y)
	_add_quad(st, Vector3(a0.x, y_bot, a0.y), Vector3(b0.x, y_bot, b0.y), Vector3(b0.x, y_top, b0.y), Vector3(a0.x, y_top, a0.y), n_l)
	_add_quad(st, Vector3(b1.x, y_bot, b1.y), Vector3(a1.x, y_bot, a1.y), Vector3(a1.x, y_top, a1.y), Vector3(b1.x, y_top, b1.y), n_r)


func _add_disc(st: SurfaceTool, center: Vector2, radius: float, y: float, segs: int = 12) -> void:
	var vc := Vector3(center.x, y, center.y)
	for i in range(segs):
		var a0 := float(i) * (TAU / float(segs))
		var a1 := float(i + 1) * (TAU / float(segs))
		var p0 := Vector3(center.x + cos(a0) * radius, y, center.y + sin(a0) * radius)
		var p1 := Vector3(center.x + cos(a1) * radius, y, center.y + sin(a1) * radius)
		st.set_normal(Vector3.UP)
		st.add_vertex(vc)
		st.set_normal(Vector3.UP)
		st.add_vertex(p0)
		st.set_normal(Vector3.UP)
		st.add_vertex(p1)


func _add_ring(st: SurfaceTool, center: Vector2, r_in: float, r_out: float, y: float, segs: int = 28) -> void:
	for i in range(segs):
		var a0 := float(i) * (TAU / float(segs))
		var a1 := float(i + 1) * (TAU / float(segs))
		var i0 := Vector3(center.x + cos(a0) * r_in, y, center.y + sin(a0) * r_in)
		var o0 := Vector3(center.x + cos(a0) * r_out, y, center.y + sin(a0) * r_out)
		var o1 := Vector3(center.x + cos(a1) * r_out, y, center.y + sin(a1) * r_out)
		var i1 := Vector3(center.x + cos(a1) * r_in, y, center.y + sin(a1) * r_in)
		_add_quad(st, i0, o0, o1, i1, Vector3.UP)


func _add_dashed_line(st: SurfaceTool, a: Vector2, b: Vector2, fwd: Vector2, right: Vector2, width: float, y: float, dash_len: float, step_len: float) -> void:
	var total := a.distance_to(b)
	var d := 4.0
	var hw := width * 0.5
	while d + dash_len <= total - 4.0:
		var p0 := a + fwd * d
		var p1 := p0 + fwd * dash_len
		_add_ribbon_quad(st, p0, p1, right, hw, y)
		d += step_len
