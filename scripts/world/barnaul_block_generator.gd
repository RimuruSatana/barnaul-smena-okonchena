class_name BarnaulBlockGenerator
extends RefCounted
## Генератор плотной застройки Барнаула 3.0 без пустот:
## 1. Знаковые ориентиры, магазины, СТО, ОВД, ЖД-вокзал, ТРЦ, Аэропорт, Нагорный парк, Колледж сыроделия.
## 2. Парки, Мизюлинская роща и сосновый Ленточный бор (строго вне дорог и Ж/Д).
## 3. Дворы с автоматическим разворотом открытой стороны к ближайшей дороге и асфальтовым заездом 6.8м
##    (и вырезом в придорожном заборе) для каждого двора и каждого POI.
## 4. Плотная безопасная зелень (аллеи вдоль дорог за заборами, парки, дворы, лесополосы) и Zero-Void 54x54м.

var _world: Node3D
var _world_geom: Node3D
var _buildings_root: Node3D
var _props_root: Node3D
var _mats: Dictionary
var _batcher: BarnaulChunkBatcher
var _rect_grid: RefCounted
var _fence_grid: RefCounted

var courtyard_records: Array[Dictionary] = []
var driveway_segments: Array[Dictionary] = []
var prop_records_for_audit: Array[Vector3] = []
var parked_car_count: int = 0

var _st_driveways: SurfaceTool


func setup(
	world: Node3D,
	world_geom: Node3D,
	buildings_root: Node3D,
	props_root: Node3D,
	mats: Dictionary,
	batcher: BarnaulChunkBatcher,
	rect_grid: RefCounted,
	fence_grid: RefCounted
) -> void:
	_world = world
	_world_geom = world_geom
	_buildings_root = buildings_root
	_props_root = props_root
	_mats = mats
	_batcher = batcher
	_rect_grid = rect_grid
	_fence_grid = fence_grid
	courtyard_records.clear()
	driveway_segments.clear()
	prop_records_for_audit.clear()
	parked_car_count = 0


func generate_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260304

	_st_driveways = SurfaceTool.new()
	_st_driveways.begin(Mesh.PRIMITIVE_TRIANGLES)

	_place_landmarks_and_shops()
	_place_cheese_college_easter_egg()
	_build_parks_and_forests(rng)
	_build_district_blocks_and_courtyards(rng)
	_zero_void_infill_pass(rng)
	_populate_street_and_block_greenery(rng)
	_populate_outskirts_greenery(rng)

	var drv_mesh := _st_driveways.commit()
	if drv_mesh != null and drv_mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "DrivewaysMesh"
		mi.mesh = drv_mesh
		mi.material_override = _mats["asphalt"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world_geom.add_child(mi)


func _is_free_rect(cx: float, cz: float, sx: float, sz: float, pad: float = 1.5) -> bool:
	return bool(_world.call("_is_free_rect", cx, cz, sx, sz, pad))


func _reserve_rect(cx: float, cz: float, sx: float, sz: float, pad: float = 0.0) -> void:
	_world.call("_reserve_rect", cx, cz, sx, sz, pad)


func _reserve_box(x0: float, z0: float, x1: float, z1: float, pad: float = 0.0) -> void:
	_world.call("_reserve_box", x0, z0, x1, z1, pad)


func _reserve_fence_excl_box(x0: float, z0: float, x1: float, z1: float, pad: float = 0.0) -> void:
	_world.call("_reserve_fence_excl_box", x0, z0, x1, z1, pad)


func _reserve_fence_excl_segment(a: Vector2, b: Vector2, half_w: float, pad: float = 0.0) -> void:
	if _fence_grid != null:
		_fence_grid.call("reserve_segment", a.x, a.y, b.x, b.y, half_w, pad)


func _is_point_on_driveway(pt: Vector2, margin: float = 1.2) -> bool:
	for ds in driveway_segments:
		var d := BarnaulMapLayout.dist_point_to_segment_2d(pt, ds["a"] as Vector2, ds["b"] as Vector2)
		if d <= float(ds["hw"]) + margin:
			return true
	return false


func _queue_prop(path: String, pos: Vector3, yaw_deg: float, scale_factor: float = 1.0, allow_sidewalk: bool = false) -> void:
	var p2 := Vector2(pos.x, pos.z)
	if BarnaulMapLayout.is_in_ob_river(p2):
		return
	var on_bridge := BarnaulMapLayout.is_on_new_bridge(pos)
	if not on_bridge:
		var road_clear := 0.55 if allow_sidewalk else 3.35
		if BarnaulMapLayout.distance_to_nearest_road(p2) < road_clear:
			return
		for rb in BarnaulMapLayout.ROUNDABOUTS:
			var c: Vector2 = rb["center"]
			var rad: float = float(rb["radius"])
			var rw: float = float(rb["width"])
			if absf(p2.distance_to(c) - rad) <= rw * 0.5 + 1.2:
				return
		if path != BarnaulWorldConstants.PATH_YARD_ARCH and _is_point_on_driveway(p2, 1.4):
			return
		if bool(_world.call("_is_point_in_any_building", p2, 0.9)):
			return
	_batcher.queue_prop(path, pos, yaw_deg, scale_factor)
	prop_records_for_audit.append(pos)


func _place_building(nname: String, path: String, pos: Vector3, yaw_deg: float, pad: float = 1.5, force_individual: bool = false) -> bool:
	var fp := BarnaulWorldConstants.get_building_footprint(path, yaw_deg)
	var p2 := Vector2(pos.x, pos.z)
	if not force_individual and BarnaulMapLayout.is_rect_overlapping_any_road(p2, fp * 0.5, 0.8):
		return false
	if force_individual or _batcher.is_trimesh_only_building(path):
		_world.call("_place_glb_building", nname, path, pos, yaw_deg)
	else:
		_batcher.queue_building(path, pos, yaw_deg, 1.0)
		_world.call("_register_building_rect", pos.x, pos.z, fp.x, fp.y)
	_reserve_rect(pos.x, pos.z, fp.x, fp.y, pad)
	return true


func _try_place_building(nname: String, path: String, pos: Vector3, yaw_deg: float, pad: float = 1.8) -> bool:
	var fp := BarnaulWorldConstants.get_building_footprint(path, yaw_deg)
	var p2 := Vector2(pos.x, pos.z)
	if BarnaulMapLayout.is_rect_overlapping_any_road(p2, fp * 0.5, 1.0):
		return false
	if _is_point_on_driveway(p2, maxf(fp.x, fp.y) * 0.5 + 1.2):
		return false
	if not _is_free_rect(pos.x, pos.z, fp.x, fp.y, pad):
		return false
	return _place_building(nname, path, pos, yaw_deg, pad, false)


func _build_asphalt_lot(nname: String, center_xz: Vector2, size_xz: Vector2, with_sidewalk: bool = false, mat_override: Material = null) -> void:
	var mat: Material = mat_override if mat_override != null else _mats["asphalt"]
	_world.call("_create_box_mesh", nname, Vector3(center_xz.x, 0.015, center_xz.y), Vector3(size_xz.x, 0.030, size_xz.y), mat, _world_geom)
	if with_sidewalk:
		_world.call("_create_box_mesh", nname + "_SW", Vector3(center_xz.x, 0.009, center_xz.y), Vector3(size_xz.x + 3.2, 0.018, size_xz.y + 3.2), _mats["sidewalk"], _world_geom)


func _add_driveway_quad(a: Vector2, b: Vector2, half_w: float, y: float = 0.019) -> void:
	var seg_v := b - a
	if seg_v.length_squared() < 0.25:
		return
	var fwd := seg_v.normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var p0 := Vector3(a.x - right.x * half_w, y, a.y - right.y * half_w)
	var p1 := Vector3(b.x - right.x * half_w, y, b.y - right.y * half_w)
	var p2 := Vector3(b.x + right.x * half_w, y, b.y + right.y * half_w)
	var p3 := Vector3(a.x + right.x * half_w, y, a.y + right.y * half_w)
	for v: Vector3 in [p0, p1, p2, p0, p2, p3]:
		_st_driveways.set_normal(Vector3.UP)
		_st_driveways.add_vertex(v)


func _is_driveway_path_clear(d_start: Vector2, d_end: Vector2, margin: float = 2.4) -> bool:
	for step_k: float in [0.08, 0.20, 0.32, 0.44, 0.56, 0.68, 0.80, 0.92]:
		var pt := d_start.lerp(d_end, step_k)
		if bool(_world.call("_is_point_in_any_building", pt, margin)):
			return false
	return true


func _pick_clear_open_side(center: Vector2, pad_half: Vector2) -> Dictionary:
	var candidates: Array[Dictionary] = [
		{"side": "S", "dir": Vector2(0.0, 1.0), "arch_yaw": 0.0},
		{"side": "N", "dir": Vector2(0.0, -1.0), "arch_yaw": 180.0},
		{"side": "E", "dir": Vector2(1.0, 0.0), "arch_yaw": 90.0},
		{"side": "W", "dir": Vector2(-1.0, 0.0), "arch_yaw": -90.0},
	]
	var best := {}
	var best_len := INF
	for c in candidates:
		var odir: Vector2 = c["dir"]
		var exit_2d := center + Vector2(odir.x * pad_half.x, odir.y * pad_half.y)
		var info := BarnaulMapLayout.get_nearest_road_edge_point(exit_2d)
		var road_pt: Vector2 = info["road_pt"]
		var road_hw := float(info["road_width"]) * 0.5
		var to_r := road_pt - exit_2d
		var dist := to_r.length()
		var d_dir := to_r / dist if dist > 0.01 else odir
		var d_end := road_pt - d_dir * maxf(0.0, road_hw - 2.0)
		var drv_len := exit_2d.distance_to(d_end)
		if drv_len > 140.0 or d_dir.dot(odir) < 0.25:
			continue
		if not _is_driveway_path_clear(exit_2d, d_end, 2.4):
			continue
		if drv_len < best_len:
			best_len = drv_len
			best = {"found": true, "side": c["side"], "dir": odir, "arch_yaw": c["arch_yaw"]}
	if best.is_empty():
		return {"found": false}
	return best


func _connect_driveway_to_nearest_road(lot_center: Vector2, lot_half: Vector2, exit_override: Vector2 = Vector2.INF) -> Dictionary:
	var query_pt := exit_override if exit_override != Vector2.INF else lot_center
	var info := BarnaulMapLayout.get_nearest_road_edge_point(query_pt)
	var road_pt: Vector2 = info["road_pt"]
	var nrm: Vector2 = info["normal"]
	var road_hw := float(info["road_width"]) * 0.5
	var edge_pt: Vector2 = info["edge_pt"]

	var d_start := exit_override
	if d_start == Vector2.INF:
		var support := absf(nrm.x) * lot_half.x + absf(nrm.y) * lot_half.y
		d_start = lot_center + nrm * maxf(0.0, support - 2.0)

	var dir_to_road := (road_pt - d_start)
	var dist := dir_to_road.length()
	var d_dir := dir_to_road / dist if dist > 0.01 else nrm
	var d_end := road_pt - d_dir * maxf(0.0, road_hw - 2.0)

	if d_start.distance_to(d_end) <= 145.0 and d_start.distance_to(d_end) >= 1.5:
		_add_driveway_quad(d_start, d_end, 3.4, 0.019)
		if _rect_grid != null:
			_rect_grid.call("reserve_segment", d_start.x, d_start.y, d_end.x, d_end.y, 4.4, 0.8)
		_reserve_fence_excl_segment(d_start, road_pt + d_dir * 3.0, 7.0, 0.0)
		_reserve_fence_excl_box(edge_pt.x - 7.5, edge_pt.y - 7.5, edge_pt.x + 7.5, edge_pt.y + 7.5, 0.0)
		driveway_segments.append({"a": d_start, "b": d_end, "hw": 3.5})

	return {
		"start": d_start,
		"end": d_end,
		"road_pt": road_pt,
		"edge_pt": edge_pt,
		"dir": d_dir,
	}


func _place_landmarks_and_shops() -> void:
	# 1. Завод «Барнаулмаш» (Ленинский, пр. Космонавтов) + стартовый двор Олега и ВАЗ-2109
	var p_fac: Vector3 = BarnaulMapLayout.POIS["factory"]
	_build_asphalt_lot("BarnaulmashYard", Vector2(p_fac.x, p_fac.z + 22.0), Vector2(96.0, 56.0), false)
	_reserve_box(p_fac.x - 52.0, p_fac.z - 22.0, p_fac.x + 56.0, p_fac.z + 52.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_fac.x, p_fac.z + 22.0), Vector2(48.0, 28.0))
	_place_building("Barnaulmash", BarnaulWorldConstants.BLD_BARNAULMASH, p_fac, 180.0, 2.0, true)
	_place_building("BarnaulmashWarehouse", BarnaulWorldConstants.BLD_WAREHOUSE, p_fac + Vector3(52.0, 0.0, 0.0), 180.0, 2.0, true)

	# 2. Аэропорт Барнаул (западный хвост Павловского тракта)
	var p_air: Vector3 = BarnaulMapLayout.POIS["airport"]
	_build_asphalt_lot("AirportApron", Vector2(p_air.x, p_air.z + 24.0), Vector2(80.0, 44.0), true)
	_reserve_box(p_air.x - 42.0, p_air.z - 22.0, p_air.x + 42.0, p_air.z + 48.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_air.x, p_air.z + 24.0), Vector2(40.0, 22.0))
	_place_building("AirportTerminal", BarnaulWorldConstants.BLD_AIRPORT, p_air, 180.0, 2.0, true)

	# 3. Грузовой автотерминал Барнаула (без рельсов и Ж/Д инфраструктуры)
	var p_ct: Vector3 = BarnaulMapLayout.POIS["cargo_terminal"]
	_build_asphalt_lot("CargoTerminalYard", Vector2(p_ct.x, p_ct.z + 20.0), Vector2(78.0, 46.0), true)
	_reserve_box(p_ct.x - 42.0, p_ct.z - 26.0, p_ct.x + 42.0, p_ct.z + 46.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_ct.x, p_ct.z + 20.0), Vector2(39.0, 23.0))
	_place_building("CargoTerminalMain", BarnaulWorldConstants.BLD_CARGO_TERMINAL, p_ct + Vector3(-12.0, 0.0, -6.0), 180.0, 2.0, true)
	_place_building("CargoTerminalWing", BarnaulWorldConstants.BLD_WAREHOUSE, p_ct + Vector3(18.0, 0.0, -6.0), 180.0, 2.0, true)
	_queue_prop(BarnaulWorldConstants.PATH_DUMPSTER, p_ct + Vector3(-28.0, 0.03, 14.0), 90.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, p_ct + Vector3(0.0, 0.03, 22.0), 180.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_FENCE_PO2, p_ct + Vector3(-22.0, 0.03, -22.0), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_FENCE_PO2, p_ct + Vector3(22.0, 0.03, -22.0), 0.0, 1.0)

	# 4. ТРЦ «Галактика» (Индустриальный / Павловский тракт)
	var p_mall: Vector3 = BarnaulMapLayout.POIS["mall_galaxy"]
	_build_asphalt_lot("MallGalaxyParking", Vector2(p_mall.x, p_mall.z + 32.0), Vector2(88.0, 44.0), true)
	_reserve_box(p_mall.x - 46.0, p_mall.z - 26.0, p_mall.x + 46.0, p_mall.z + 56.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_mall.x, p_mall.z + 32.0), Vector2(44.0, 22.0))
	_place_building("MallGalaxy", BarnaulWorldConstants.BLD_MALL_GALAXY, p_mall, 180.0, 2.0, true)

	# 5. Городская больница №1
	var p_hosp: Vector3 = BarnaulMapLayout.POIS["hospital"]
	_build_asphalt_lot("HospitalYard", Vector2(p_hosp.x, p_hosp.z + 18.0), Vector2(44.0, 30.0), true)
	_reserve_box(p_hosp.x - 24.0, p_hosp.z - 16.0, p_hosp.x + 24.0, p_hosp.z + 36.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_hosp.x, p_hosp.z + 18.0), Vector2(22.0, 15.0))
	_place_building("CityHospital", BarnaulWorldConstants.BLD_HOSPITAL, p_hosp, 180.0, 2.0, true)

	# 6. Дом Олега на Потоке + двор
	var p_oleg: Vector3 = BarnaulMapLayout.POIS["oleg_yard"]
	_build_asphalt_lot("OlegHomeYard", Vector2(p_oleg.x, p_oleg.z + 16.0), Vector2(46.0, 38.0), false)
	_reserve_box(p_oleg.x - 26.0, p_oleg.z - 24.0, p_oleg.x + 26.0, p_oleg.z + 38.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_oleg.x, p_oleg.z + 16.0), Vector2(23.0, 19.0))
	_place_building("OlegHome", BarnaulWorldConstants.BLD_KHRUSH, p_oleg + Vector3(0.0, 0.0, -14.0), 180.0, 2.0, true)
	_queue_prop(BarnaulWorldConstants.PATH_BENCH, p_oleg + Vector3(-6.0, 0.03, 6.0), 90.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, p_oleg + Vector3(12.0, 0.03, 8.0), -90.0, 0.95)
	_queue_prop(BarnaulWorldConstants.PATH_BIRCH, p_oleg + Vector3(-14.0, 0.03, 12.0), 25.0, 0.95)

	# 7. «Мария-Два» №1 (Поток) и №2 (Ленинский)
	var p_m1: Vector3 = BarnaulMapLayout.POIS["maria_1"]
	_reserve_box(p_m1.x - 18.0, p_m1.z - 16.0, p_m1.x + 18.0, p_m1.z + 16.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_m1.x, p_m1.z), Vector2(14.0, 12.0))
	_place_building("Maria1Bld", BarnaulWorldConstants.BLD_SHOP_MARIA, p_m1 + Vector3(0.0, 0.0, 8.0), 0.0, 1.5, true)
	_world.call("_spawn_robbery", "Robbery_Maria1", p_m1 + Vector3(0.0, 0.0, 9.2), 180.0, "Мария-Два (Поток)", 2500, 2, 6.0)

	var p_m2: Vector3 = BarnaulMapLayout.POIS["maria_2"]
	_reserve_box(p_m2.x - 18.0, p_m2.z - 16.0, p_m2.x + 18.0, p_m2.z + 16.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_m2.x, p_m2.z), Vector2(14.0, 12.0))
	_place_building("Maria2Bld", BarnaulWorldConstants.BLD_SHOP_MARIA, p_m2 + Vector3(6.0, 0.0, 0.0), 90.0, 1.5, true)
	_world.call("_spawn_robbery", "Robbery_Maria2", p_m2 + Vector3(7.2, 0.0, 0.0), -90.0, "Мария-Два (Ленинский)", 2000, 1, 5.0)

	# 8. СТО №1 и Лавка Валерчика (Поток)
	var p_sto1: Vector3 = BarnaulMapLayout.POIS["sto_1"]
	var p_val: Vector3 = BarnaulMapLayout.POIS["valerchik"]
	var sto1_ctr := Vector2((p_sto1.x + p_val.x) * 0.5, p_sto1.z + 14.0)
	_build_asphalt_lot("Sto1Lot", sto1_ctr, Vector2(68.0, 38.0), false)
	_reserve_box(p_sto1.x - 18.0, p_sto1.z - 22.0, p_val.x + 20.0, p_sto1.z + 32.0, 1.0)
	_connect_driveway_to_nearest_road(sto1_ctr, Vector2(34.0, 19.0))
	_place_building("Sto1Bld", BarnaulWorldConstants.BLD_STO, p_sto1 + Vector3(0.0, 0.0, -8.0), 180.0, 1.5, true)
	_world.call("_spawn_sto", "StoGarage1", p_sto1 + Vector3(0.0, 0.0, -5.0), 180.0, "СТО «На Коленке» №1 (Поток)")
	_place_building("ValerchikGarage", BarnaulWorldConstants.BLD_GARAGE, p_val + Vector3(4.0, 0.0, -6.0), 180.0, 1.5, true)
	_world.call("_spawn_weapon_shop", "WeaponShop1", p_val + Vector3(-1.9, 0.0, -5.6), 0.0, "Лавка Валерчика (Гараж №14)")

	# 9. Площадь Октября: Дом под шпилем и 3 парадные сталинки строго вне проезжей части
	var p_shpil: Vector3 = BarnaulMapLayout.POIS["dom_shpil"]
	var p_okt: Vector3 = BarnaulMapLayout.POIS["oktyabrya"]
	_reserve_box(p_okt.x - 95.0, p_okt.z - 95.0, p_okt.x + 95.0, p_okt.z + 95.0, 1.0)
	_place_building("DomPodShpilem", BarnaulWorldConstants.BLD_DOM_SHPIL, p_shpil, 135.0, 2.0, true)
	for st_spec in [
		{"n": "OktyabryaStalinkaSE", "path": BarnaulWorldConstants.BLD_STALINKA, "pos": p_okt + Vector3(86.0, 0.0, 72.0), "yaw": 45.0},
		{"n": "OktyabryaStalinkaW", "path": BarnaulWorldConstants.BLD_STALINKA_ARCH, "pos": Vector3(472.0, 0.0, -372.0), "yaw": -90.0},
		{"n": "OktyabryaStalinkaN", "path": BarnaulWorldConstants.BLD_STALINKA, "pos": Vector3(535.0, 0.0, -525.0), "yaw": 180.0},
	]:
		var spos: Vector3 = st_spec["pos"]
		var spath: String = str(st_spec["path"])
		var syaw: float = float(st_spec["yaw"])
		var sfp := BarnaulWorldConstants.get_building_footprint(spath, syaw)
		if not BarnaulMapLayout.is_rect_overlapping_any_road(Vector2(spos.x, spos.z), sfp * 0.5, 1.5):
			_place_building(str(st_spec["n"]), spath, spos, syaw, 2.0, true)

	# 10. ЦУМ и Семёрочка (Центр / пр. Ленина)
	var p_tsum: Vector3 = BarnaulMapLayout.POIS["tsum"]
	_build_asphalt_lot("TsumPlaza", Vector2(p_tsum.x + 8.0, p_tsum.z), Vector2(46.0, 44.0), true)
	_reserve_box(p_tsum.x - 24.0, p_tsum.z - 24.0, p_tsum.x + 28.0, p_tsum.z + 24.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_tsum.x + 8.0, p_tsum.z), Vector2(23.0, 22.0))
	_place_building("TSUM", BarnaulWorldConstants.BLD_TSUM, p_tsum, -70.0, 1.5, true)

	var p_seven: Vector3 = BarnaulMapLayout.POIS["seven"]
	_build_asphalt_lot("SevenLot", Vector2(p_seven.x, p_seven.z), Vector2(42.0, 34.0), false)
	_reserve_box(p_seven.x - 18.0, p_seven.z - 18.0, p_seven.x + 30.0, p_seven.z + 18.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_seven.x, p_seven.z), Vector2(21.0, 17.0))
	_place_building("SevenBld", BarnaulWorldConstants.BLD_SHOP_SEVEN, p_seven + Vector3(12.0, 0.0, 0.0), 90.0, 1.5, true)
	_world.call("_spawn_robbery", "Robbery_Seven", p_seven + Vector3(14.5, 0.0, 0.0), -90.0, "Семёрочка (Центр)", 5000, 2, 12.0)

	# 11. «Ярче-Темнее» №1 и №2
	var p_y1: Vector3 = BarnaulMapLayout.POIS["yarche_mal"]
	_reserve_box(p_y1.x - 16.0, p_y1.z - 14.0, p_y1.x + 22.0, p_y1.z + 14.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_y1.x, p_y1.z), Vector2(14.0, 12.0))
	_place_building("Yarche1Bld", BarnaulWorldConstants.BLD_SHOP_YARCHE, p_y1 + Vector3(8.0, 0.0, 0.0), 90.0, 1.5, true)
	_world.call("_spawn_food_kiosk", "Food_Yarche1", p_y1 + Vector3(8.5, 0.0, 0.0), -90.0, "coffee", "Ярче-Темнее (Индустриальный)", 120, 35.0, 45.0)

	var p_y2: Vector3 = BarnaulMapLayout.POIS["yarche_center"]
	_reserve_box(p_y2.x - 20.0, p_y2.z - 14.0, p_y2.x + 16.0, p_y2.z + 14.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_y2.x, p_y2.z), Vector2(14.0, 12.0))
	_place_building("Yarche2Bld", BarnaulWorldConstants.BLD_SHOP_YARCHE, p_y2 + Vector3(-8.0, 0.0, 0.0), -90.0, 1.5, true)
	_world.call("_spawn_food_kiosk", "Food_Yarche2", p_y2 + Vector3(-8.5, 0.0, 0.0), 90.0, "coffee", "Ярче-Темнее (Центр)", 120, 35.0, 45.0)

	# 12. Промбаза Силикона (Октябрьский восток)
	var p_sb: Vector3 = BarnaulMapLayout.POIS["silikon_base"]
	_build_asphalt_lot("SilikonBaseYard", Vector2(p_sb.x, p_sb.z), Vector2(58.0, 44.0), false)
	_reserve_box(p_sb.x - 30.0, p_sb.z - 24.0, p_sb.x + 32.0, p_sb.z + 24.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_sb.x, p_sb.z), Vector2(29.0, 22.0))
	_place_building("SilikonBase1", BarnaulWorldConstants.BLD_GARAGE, p_sb + Vector3(0.0, 0.0, -8.0), 180.0, 1.5, true)
	_place_building("SilikonBase2", BarnaulWorldConstants.BLD_STO, p_sb + Vector3(20.0, 0.0, 0.0), 90.0, 1.5, true)

	# 13. Грильница №0 (Арбат), Лента-Верёвка (вне пр. Ленина!), Речной вокзал (вне дороги!)
	var p_gril: Vector3 = BarnaulMapLayout.POIS["grilnitsa"]
	_reserve_box(p_gril.x - 16.0, p_gril.z - 16.0, p_gril.x + 16.0, p_gril.z + 20.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_gril.x, p_gril.z), Vector2(14.0, 14.0))
	_place_building("GrilnitsaBld", BarnaulWorldConstants.BLD_SHOP_GRILNITSA, p_gril + Vector3(0.0, 0.0, 10.0), 0.0, 1.5, true)
	_world.call("_spawn_food_kiosk", "Food_Grilnitsa", p_gril + Vector3(0.8, 0.0, 10.3), 180.0, "shawarma", "Грильница №0", 200, 100.0, 0.0)

	var p_lenta: Vector3 = BarnaulMapLayout.POIS["lenta"]
	_build_asphalt_lot("LentaParking", Vector2(p_lenta.x + 14.0, p_lenta.z), Vector2(54.0, 44.0), false)
	_reserve_box(p_lenta.x - 36.0, p_lenta.z - 22.0, p_lenta.x + 44.0, p_lenta.z + 28.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_lenta.x + 14.0, p_lenta.z), Vector2(27.0, 22.0))
	_place_building("LentaBld", BarnaulWorldConstants.BLD_SHOP_LENTA, p_lenta + Vector3(-12.0, 0.0, 6.0), 0.0, 1.5, true)
	_world.call("_spawn_robbery", "Robbery_Lenta", p_lenta + Vector3(-14.0, 0.0, -1.5), 180.0, "Лента-Верёвка", 18000, 4, 20.0)

	var p_rech: Vector3 = BarnaulMapLayout.POIS["riverfront"]
	_build_asphalt_lot("RechnoyPlaza", Vector2(p_rech.x, p_rech.z + 16.0), Vector2(42.0, 34.0), true)
	_reserve_box(p_rech.x - 24.0, p_rech.z - 16.0, p_rech.x + 24.0, p_rech.z + 34.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_rech.x, p_rech.z + 16.0), Vector2(21.0, 17.0))
	_place_building("RechnoyVokzal", BarnaulWorldConstants.BLD_RECHNOY, p_rech + Vector3(0.0, 0.0, 8.0), 0.0, 1.5, true)

	# 14. СТО №2 (Тракт) и Вилла Силикона (в сосновом бору)
	var p_sto2: Vector3 = BarnaulMapLayout.POIS["sto_2"]
	_build_asphalt_lot("Sto2Lot", Vector2(p_sto2.x, p_sto2.z), Vector2(44.0, 36.0), false)
	_reserve_box(p_sto2.x - 24.0, p_sto2.z - 20.0, p_sto2.x + 24.0, p_sto2.z + 24.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_sto2.x, p_sto2.z), Vector2(22.0, 18.0))
	_place_building("Sto2Bld", BarnaulWorldConstants.BLD_STO, p_sto2 + Vector3(0.0, 0.0, 10.0), 0.0, 1.5, true)
	_world.call("_spawn_sto", "StoGarage2", p_sto2 + Vector3(0.0, 0.0, 7.0), 0.0, "СТО «На Коленке» №2 (Тракт)")

	var p_villa: Vector3 = BarnaulMapLayout.POIS["villa"]
	_build_asphalt_lot("VillaCourt", Vector2(p_villa.x - 8.0, p_villa.z + 8.0), Vector2(42.0, 38.0), false, _mats["stone_pave"])
	_reserve_box(p_villa.x - 38.0, p_villa.z - 28.0, p_villa.x + 28.0, p_villa.z + 38.0, 1.0)
	_connect_driveway_to_nearest_road(Vector2(p_villa.x - 8.0, p_villa.z + 8.0), Vector2(21.0, 19.0))
	_place_building("SilikonVilla", BarnaulWorldConstants.BLD_VILLA, p_villa + Vector3(-14.0, 0.0, 14.0), -45.0, 2.0, true)
	for fi in range(-4, 5):
		_queue_prop(BarnaulWorldConstants.PATH_VILLA_FENCE, Vector3(p_villa.x - 14.0 + float(fi) * 4.0, 0.0, p_villa.z + 32.0), 0.0, 1.0)
		_queue_prop(BarnaulWorldConstants.PATH_VILLA_FENCE, Vector3(p_villa.x - 32.0, 0.0, p_villa.z + 14.0 + float(fi) * 4.0), 90.0, 1.0)
		if fi != 0 and fi != 1:
			_queue_prop(BarnaulWorldConstants.PATH_VILLA_FENCE, Vector3(p_villa.x + 6.0, 0.0, p_villa.z + 14.0 + float(fi) * 4.0), 90.0, 1.0)

	# 15. 6 районных отделов полиции (с вертолётными площадками и подъездами)
	for st_idx in range(BarnaulMapLayout.POLICE_STATIONS.size()):
		var st: Dictionary = BarnaulMapLayout.POLICE_STATIONS[st_idx]
		var spos: Vector3 = st["pos"]
		_build_asphalt_lot("PoliceYard_%d" % (st_idx + 1), Vector2(spos.x, spos.z), Vector2(36.0, 36.0), false)
		_reserve_rect(spos.x, spos.z, 38.0, 42.0, 1.0)
		_connect_driveway_to_nearest_road(Vector2(spos.x, spos.z), Vector2(18.0, 18.0))
		_place_building("PoliceStation_%d" % (st_idx + 1), BarnaulWorldConstants.BLD_POLICE, spos, float(st["yaw"]), 1.5, true)
		_world.call("_build_police_helipad", spos, float(st["yaw"]), st_idx + 1)


func _place_cheese_college_easter_egg() -> void:
	var pos: Vector3 = BarnaulMapLayout.POIS["cheese_college"]
	_reserve_box(pos.x - 22.0, pos.z - 14.0, pos.x + 22.0, pos.z + 32.0, 1.0)
	_world.call("_register_building_rect", pos.x, pos.z, 32.0, 22.0)
	_build_asphalt_lot("CheeseCollegeForecourt", Vector2(pos.x, pos.z + 19.0), Vector2(30.0, 24.0), true)
	_connect_driveway_to_nearest_road(Vector2(pos.x, pos.z + 19.0), Vector2(15.0, 12.0))
	_world.call("_spawn_cheese_college_node", pos)


func _build_parks_and_forests(rng: RandomNumberGenerator) -> void:
	for pk in BarnaulMapLayout.PARKS:
		var pname: String = str(pk["name"])
		var ctr: Vector2 = pk["center"]
		var sz: Vector2 = pk["size"]
		var kind: String = str(pk["kind"])
		_reserve_rect(ctr.x, ctr.y, sz.x, sz.y, 1.0)
		_reserve_fence_excl_box(ctr.x - sz.x * 0.5, ctr.y - sz.y * 0.5, ctr.x + sz.x * 0.5, ctr.y + sz.y * 0.5, 2.0)

		if kind == "nagorny":
			_world.call("_create_static_box", "NagornyHillBase", Vector3(ctr.x, 3.0, ctr.y), Vector3(sz.x * 0.85, 6.0, sz.y * 0.85), _mats["park_grass"], _world_geom)
			_world.call("_place_glb_static", "NagornyTerrace", BarnaulWorldConstants.BLD_NAGORNY_TERRACE, Vector3(ctr.x, 6.0, ctr.y), -65.0, _buildings_root)
			_world.call("_place_glb_static", "NagornyLetters", BarnaulWorldConstants.BLD_NAGORNY_LETTERS, Vector3(ctr.x + 14.0, 6.0, ctr.y - 10.0), -65.0, _buildings_root)
			for i in range(30):
				var px := ctr.x + rng.randf_range(-sz.x * 0.42, sz.x * 0.42)
				var pz := ctr.y + rng.randf_range(-sz.y * 0.42, sz.y * 0.42)
				_queue_prop(BarnaulWorldConstants.PATH_PINE, Vector3(px, 6.0 if absf(px - ctr.x) < sz.x * 0.4 else 0.0, pz), rng.randf_range(0.0, 360.0), rng.randf_range(0.9, 1.3))
			continue

		_world.call("_create_box_mesh", pname + "_Lawn", Vector3(ctr.x, 0.012, ctr.y), Vector3(sz.x, 0.024, sz.y), _mats["park_grass"], _world_geom)
		_world.call("_create_box_mesh", pname + "_PathNS", Vector3(ctr.x, 0.018, ctr.y), Vector3(6.0, 0.036, sz.y), _mats["stone_pave"], _world_geom)
		_world.call("_create_box_mesh", pname + "_PathEW", Vector3(ctr.x, 0.018, ctr.y), Vector3(sz.x, 0.036, 6.0), _mats["stone_pave"], _world_geom)
		_world.call("_create_static_cylinder", pname + "_Plaza", Vector3(ctr.x, 0.020, ctr.y), 11.5, 0.04, _mats["stone_pave"], _world_geom)
		_queue_prop(BarnaulWorldConstants.PATH_FOUNTAIN, Vector3(ctr.x, 0.04, ctr.y), 0.0, 1.0)

		for off: Vector2 in [Vector2(-10.0, -5.0), Vector2(10.0, -5.0), Vector2(-10.0, 5.0), Vector2(10.0, 5.0)]:
			_queue_prop(BarnaulWorldConstants.PATH_BENCH, Vector3(ctr.x + off.x, 0.04, ctr.y + off.y), 90.0 if off.x < 0.0 else -90.0, 1.0)
			_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(ctr.x + off.x * 1.4, 0.04, ctr.y + off.y * 1.4), 0.0, 1.0)

		if kind != "square":
			_queue_prop(BarnaulWorldConstants.PATH_GAZEBO, Vector3(ctr.x + sz.x * 0.25, 0.04, ctr.y - sz.y * 0.25), 45.0, 1.0)

		var tree_count := 44 if kind == "grove" else (30 if kind == "park" else 14)
		for ti in range(tree_count):
			var tx := ctr.x + rng.randf_range(-sz.x * 0.45, sz.x * 0.45)
			var tz := ctr.y + rng.randf_range(-sz.y * 0.45, sz.y * 0.45)
			if absf(tx - ctr.x) < 13.0 or absf(tz - ctr.y) < 5.5:
				continue
			var tree_p := BarnaulWorldConstants.PATH_PINE if (kind == "grove" and ti % 2 == 0) else BarnaulWorldConstants.PATH_BIRCH
			_queue_prop(tree_p, Vector3(tx, 0.024, tz), rng.randf_range(0.0, 360.0), rng.randf_range(0.88, 1.25))
			if ti % 3 == 0:
				_queue_prop(BarnaulWorldConstants.PATH_BUSH, Vector3(tx + 1.8, 0.024, tz + 1.4), rng.randf_range(0.0, 360.0), 1.0)

	# Ленточный бор (густой сосновый лес вдоль юго-западной границы города и Змеиногорского тракта)
	var bor_x := -1050.0
	while bor_x <= 820.0:
		var bor_z := 610.0
		while bor_z <= 1480.0:
			var px := bor_x + rng.randf_range(-10.0, 10.0)
			var pz := bor_z + rng.randf_range(-10.0, 10.0)
			var p2 := Vector2(px, pz)
			if not BarnaulMapLayout.is_in_ob_river(p2) and BarnaulMapLayout.distance_to_nearest_road(p2) > 8.0:
				if _is_free_rect(px, pz, 4.0, 4.0, 0.5):
					var is_urban := BarnaulMapLayout.is_inside_city_poly(p2)
					if not is_urban or pz > 820.0:
						_queue_prop(BarnaulWorldConstants.PATH_PINE, Vector3(px, 0.0, pz), rng.randf_range(0.0, 360.0), rng.randf_range(0.95, 1.38))
						if rng.randf() < 0.40:
							_queue_prop(BarnaulWorldConstants.PATH_BUSH, Vector3(px + 2.2, 0.0, pz + 1.6), rng.randf_range(0.0, 360.0), 1.05)
			bor_z += 22.0
		bor_x += 22.0


func _build_district_blocks_and_courtyards(rng: RandomNumberGenerator) -> void:
	## Основная плотная квартальная застройка внутри силуэта Барнаула (шаг 92x86 м)
	var block_idx := 0
	var cx := -1680.0
	while cx <= 1220.0:
		var cz := -1340.0
		while cz <= 1340.0:
			var jx := cx + rng.randf_range(-4.0, 4.0)
			var jz := cz + rng.randf_range(-4.0, 4.0)
			var p2 := Vector2(jx, jz)
			var ztype := BarnaulMapLayout.get_zone_type(p2)
			if ztype != "OUTSIDE" and BarnaulMapLayout.distance_to_nearest_road(p2) > 14.0:
				block_idx += 1
				match ztype:
					"RESIDENTIAL_PANEL":
						if block_idx % 7 == 0 and _is_free_rect(jx, jz, 62.0, 54.0, 1.5):
							_build_school_block("School_%d" % block_idx, p2, rng)
						else:
							_build_courtyard_block("Yard_%d" % block_idx, p2, 41.0, 36.0, _pick_residential_pool(p2), rng)
					"CENTER_STALINKA":
						_build_stalinka_courtyard("CenterYard_%d" % block_idx, p2, rng)
					"OLD_TOWN":
						_build_old_town_block("OldTown_%d" % block_idx, p2, rng)
					"INDUSTRIAL":
						_build_industrial_compound("Prom_%d" % block_idx, p2, rng)
					"PRIVATE_SECTOR":
						_build_private_sector_cluster("Priv_%d" % block_idx, p2, rng)
			cz += 86.0
		cx += 92.0


func _pick_residential_pool(pt: Vector2) -> Array:
	if pt.x < -220.0:
		return [BarnaulWorldConstants.BLD_PANEL12, BarnaulWorldConstants.BLD_PANEL9, BarnaulWorldConstants.BLD_KHRUSH, BarnaulWorldConstants.BLD_PANEL5_BRICK]
	return [BarnaulWorldConstants.BLD_KHRUSH, BarnaulWorldConstants.BLD_PANEL5_BRICK, BarnaulWorldConstants.BLD_PANEL9]


func _build_school_block(prefix: String, center: Vector2, rng: RandomNumberGenerator) -> void:
	if BarnaulMapLayout.is_rect_overlapping_any_road(center, Vector2(31.0, 27.0), 1.5):
		return
	if not _is_free_rect(center.x, center.y, 62.0, 54.0, 1.5):
		return
	_build_asphalt_lot(prefix + "_Yard", center, Vector2(56.0, 48.0), false, _mats["park_grass"])
	_build_asphalt_lot(prefix + "_Forecourt", center + Vector2(0.0, 18.0), Vector2(28.0, 14.0), false)
	_reserve_rect(center.x, center.y, 62.0, 54.0, 1.5)
	_connect_driveway_to_nearest_road(center, Vector2(28.0, 24.0))
	_place_building(prefix + "_School", BarnaulWorldConstants.BLD_SCHOOL, Vector3(center.x, 0.0, center.y - 8.0), 180.0, 1.0, false)
	_queue_prop(BarnaulWorldConstants.PATH_COURTYARD_SPORTS, Vector3(center.x - 14.0, 0.03, center.y + 16.0), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(center.x + 14.0, 0.03, center.y + 16.0), 180.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_BIRCH, Vector3(center.x + 22.0, 0.03, center.y + 10.0), rng.randf_range(0.0, 360.0), 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_BIRCH, Vector3(center.x - 24.0, 0.03, center.y + 8.0), rng.randf_range(0.0, 360.0), 1.0)


func _cardinal_open_side(center: Vector2) -> Dictionary:
	var info := BarnaulMapLayout.get_nearest_road_edge_point(center)
	var to_road: Vector2 = info["normal"]
	if absf(to_road.y) >= absf(to_road.x):
		if to_road.y >= 0.0:
			return {"side": "S", "dir": Vector2(0.0, 1.0), "arch_yaw": 0.0}
		return {"side": "N", "dir": Vector2(0.0, -1.0), "arch_yaw": 180.0}
	if to_road.x >= 0.0:
		return {"side": "E", "dir": Vector2(1.0, 0.0), "arch_yaw": 90.0}
	return {"side": "W", "dir": Vector2(-1.0, 0.0), "arch_yaw": -90.0}


func _build_courtyard_block(prefix: String, center: Vector2, half_w: float, half_d: float, bld_paths: Array, rng: RandomNumberGenerator) -> void:
	if BarnaulMapLayout.is_rect_overlapping_any_road(center, Vector2(half_w, half_d), 1.5):
		return
	if not _is_free_rect(center.x, center.y, half_w * 2.0, half_d * 2.0, 1.5):
		return

	var pad_w := maxf(28.0, (half_w - 17.0) * 2.0)
	var pad_d := maxf(26.0, (half_d - 16.0) * 2.0)
	var open := _pick_clear_open_side(center, Vector2(pad_w * 0.5, pad_d * 0.5))
	if not bool(open.get("found", false)):
		return
	_build_asphalt_lot("%s_Yard" % prefix, center, Vector2(pad_w, pad_d), false)
	_reserve_rect(center.x, center.y, half_w * 2.0, half_d * 2.0, 1.2)

	var open_side := str(open["side"])
	var open_dir: Vector2 = open["dir"]
	var arch_yaw := float(open["arch_yaw"])

	var side_specs := {
		"N": [Vector3(center.x, 0.0, center.y - half_d + 10.0), 180.0],
		"S": [Vector3(center.x, 0.0, center.y + half_d - 10.0), 0.0],
		"W": [Vector3(center.x - half_w + 10.0, 0.0, center.y), -90.0],
		"E": [Vector3(center.x + half_w - 10.0, 0.0, center.y), 90.0],
	}
	var b_idx := 0
	for sk in ["N", "S", "W", "E"]:
		if sk == open_side:
			continue
		var p_info: Array = side_specs[sk]
		var bp: String = bld_paths[(b_idx + rng.randi()) % bld_paths.size()]
		var bpos: Vector3 = p_info[0]
		var byaw: float = float(p_info[1])
		_place_building("%s_Bld_%d" % [prefix, b_idx], bp, bpos, byaw, 1.0, false)
		b_idx += 1

	var arch_2d := center + Vector2(open_dir.x * (pad_w * 0.5), open_dir.y * (pad_d * 0.5))
	var drv := _connect_driveway_to_nearest_road(center, Vector2(pad_w * 0.5, pad_d * 0.5), arch_2d)

	_queue_prop(BarnaulWorldConstants.PATH_YARD_ARCH, Vector3(arch_2d.x, 0.036, arch_2d.y), arch_yaw, 1.0)
	var play_glb := BarnaulWorldConstants.PATH_COURTYARD_SPORTS if (rng.randi() % 3 == 0) else BarnaulWorldConstants.PATH_PLAYGROUND
	_queue_prop(play_glb, Vector3(center.x, 0.036, center.y), float(rng.randi_range(0, 3) * 90), 1.0)

	_queue_prop(BarnaulWorldConstants.PATH_BENCH, Vector3(center.x - 9.0, 0.036, center.y - 3.5), 90.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_BENCH, Vector3(center.x + 9.0, 0.036, center.y + 3.5), -90.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_TRASHBIN, Vector3(center.x - 9.0, 0.036, center.y - 5.2), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_DUMPSTER, Vector3(center.x + pad_w * 0.5 - 3.2, 0.036, center.y - pad_d * 0.5 + 3.2), 45.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(center.x - pad_w * 0.5 + 3.2, 0.036, center.y - pad_d * 0.5 + 3.2), 45.0, 0.92)
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(center.x + pad_w * 0.5 - 3.2, 0.036, center.y + pad_d * 0.5 - 3.2), -135.0, 0.92)

	# Дворовый парковочный карман (в стороне от въездного проезда)
	var park_x := center.x - pad_w * 0.5 + 3.6
	if open_side == "W":
		park_x = center.x + pad_w * 0.5 - 3.6
	for pi in range(3):
		var pz := center.y - 4.5 + float(pi) * 3.2
		_world.call("_create_box_mesh", "%s_ParkLine_%d" % [prefix, pi], Vector3(park_x, 0.038, pz), Vector3(4.6, 0.004, 0.16), _mats["lane"], _world_geom)
	if rng.randf() < 0.72 and parked_car_count < 110:
		_spawn_parked_car_visual(Vector3(park_x, 0.04, center.y - 2.8), 90.0 if rng.randi() % 2 == 0 else -90.0, rng)

	for t_off: Vector2 in [Vector2(-11.0, 7.0), Vector2(11.0, -7.0), Vector2(-11.0, -8.0), Vector2(11.0, 7.0)]:
		var tx: float = center.x + t_off.x
		var tz: float = center.y + t_off.y
		_queue_prop(BarnaulWorldConstants.PATH_BIRCH, Vector3(tx, 0.036, tz), rng.randf_range(0.0, 360.0), rng.randf_range(0.85, 1.12))
		_queue_prop(BarnaulWorldConstants.PATH_BUSH, Vector3(tx + 2.0, 0.036, tz), 0.0, 0.95)

	courtyard_records.append({
		"name": prefix,
		"center": center,
		"arch_pos": arch_2d,
		"drive_start": drv["start"],
		"drive_end": drv["end"],
		"open_dir": open_dir,
	})


func _build_stalinka_courtyard(prefix: String, center: Vector2, rng: RandomNumberGenerator) -> void:
	if BarnaulMapLayout.is_rect_overlapping_any_road(center, Vector2(39.0, 35.0), 1.5):
		return
	if not _is_free_rect(center.x, center.y, 78.0, 70.0, 1.5):
		return
	var open := _pick_clear_open_side(center, Vector2(23.0, 19.0))
	if not bool(open.get("found", false)):
		return
	_build_asphalt_lot(prefix + "_Yard", center, Vector2(46.0, 38.0), false)
	_reserve_rect(center.x, center.y, 78.0, 70.0, 1.2)
	var open_side := str(open["side"])
	var open_dir: Vector2 = open["dir"]
	var arch_yaw := float(open["arch_yaw"])

	var stal_specs := {
		"N": [Vector3(center.x, 0.0, center.y - 24.0), 180.0, BarnaulWorldConstants.BLD_PANEL5_BRICK],
		"S": [Vector3(center.x, 0.0, center.y + 24.0), 0.0, BarnaulWorldConstants.BLD_PANEL5_BRICK],
		"W": [Vector3(center.x - 24.0, 0.0, center.y), -90.0, BarnaulWorldConstants.BLD_STALINKA],
		"E": [Vector3(center.x + 24.0, 0.0, center.y), 90.0, BarnaulWorldConstants.BLD_STALINKA],
	}
	var bi := 0
	for sk in ["N", "S", "W", "E"]:
		if sk == open_side:
			continue
		var sp: Array = stal_specs[sk]
		_place_building("%s_Stal_%d" % [prefix, bi], str(sp[2]), sp[0] as Vector3, float(sp[1]), 1.0, false)
		bi += 1

	var arch_2d := center + Vector2(open_dir.x * 23.0, open_dir.y * 19.0)
	var drv := _connect_driveway_to_nearest_road(center, Vector2(23.0, 19.0), arch_2d)

	_queue_prop(BarnaulWorldConstants.PATH_YARD_ARCH, Vector3(arch_2d.x, 0.036, arch_2d.y), arch_yaw, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_PLAYGROUND, Vector3(center.x, 0.036, center.y), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_BENCH, Vector3(center.x - 8.0, 0.036, center.y), 90.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_BENCH, Vector3(center.x + 8.0, 0.036, center.y), -90.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(center.x - 14.0, 0.036, center.y - 12.0), 45.0, 0.95)
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(center.x + 14.0, 0.036, center.y + 12.0), -135.0, 0.95)
	_queue_prop(BarnaulWorldConstants.PATH_DUMPSTER, Vector3(center.x + 16.0, 0.036, center.y - 14.0), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_BIRCH, Vector3(center.x - 12.0, 0.036, center.y + 10.0), rng.randf_range(0.0, 360.0), 0.95)
	_queue_prop(BarnaulWorldConstants.PATH_BIRCH, Vector3(center.x + 12.0, 0.036, center.y - 8.0), rng.randf_range(0.0, 360.0), 0.95)
	courtyard_records.append({
		"name": prefix,
		"center": center,
		"arch_pos": arch_2d,
		"drive_start": drv["start"],
		"drive_end": drv["end"],
		"open_dir": open_dir,
	})


func _build_old_town_block(prefix: String, center: Vector2, rng: RandomNumberGenerator) -> void:
	if BarnaulMapLayout.is_rect_overlapping_any_road(center, Vector2(35.0, 32.0), 1.5):
		return
	if not _is_free_rect(center.x, center.y, 70.0, 64.0, 1.5):
		return
	var open := _pick_clear_open_side(center, Vector2(18.0, 16.0))
	if not bool(open.get("found", false)):
		return
	_build_asphalt_lot(prefix + "_Yard", center, Vector2(36.0, 32.0), false, _mats["stone_pave"])
	_reserve_rect(center.x, center.y, 70.0, 64.0, 1.2)
	var open_side := str(open["side"])
	var open_dir: Vector2 = open["dir"]
	var old_specs := {
		"N": [Vector3(center.x, 0.0, center.y - 22.0), 180.0],
		"S": [Vector3(center.x, 0.0, center.y + 22.0), 0.0],
		"W": [Vector3(center.x - 22.0, 0.0, center.y), -90.0],
		"E": [Vector3(center.x + 22.0, 0.0, center.y), 90.0],
	}
	var bi := 0
	for sk in ["N", "S", "W", "E"]:
		if sk == open_side:
			continue
		var bp := BarnaulWorldConstants.BLD_OLD_BRICK if rng.randi() % 3 != 0 else BarnaulWorldConstants.BLD_HOUSE_WOOD
		var sp: Array = old_specs[sk]
		_place_building("%s_B%d" % [prefix, bi], bp, sp[0] as Vector3, float(sp[1]), 1.0, false)
		bi += 1
	var exit_2d := center + Vector2(open_dir.x * 18.0, open_dir.y * 16.0)
	var drv := _connect_driveway_to_nearest_road(center, Vector2(18.0, 16.0), exit_2d)
	_queue_prop(BarnaulWorldConstants.PATH_BENCH, Vector3(center.x - 5.0, 0.03, center.y), 90.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(center.x + 6.0, 0.03, center.y - 6.0), -45.0, 0.95)
	_queue_prop(BarnaulWorldConstants.PATH_BIRCH, Vector3(center.x - 8.0, 0.03, center.y + 8.0), rng.randf_range(0.0, 360.0), 0.92)
	_queue_prop(BarnaulWorldConstants.PATH_BUSH, Vector3(center.x + 8.0, 0.03, center.y + 8.0), 0.0, 1.0)
	courtyard_records.append({
		"name": prefix,
		"center": center,
		"arch_pos": exit_2d,
		"drive_start": drv["start"],
		"drive_end": drv["end"],
		"open_dir": open_dir,
	})


func _build_industrial_compound(prefix: String, center: Vector2, rng: RandomNumberGenerator) -> void:
	if BarnaulMapLayout.is_rect_overlapping_any_road(center, Vector2(44.0, 37.0), 1.5):
		return
	if not _is_free_rect(center.x, center.y, 88.0, 74.0, 1.5):
		return
	_build_asphalt_lot(prefix + "_Pad", center, Vector2(82.0, 68.0), false)
	_reserve_rect(center.x, center.y, 88.0, 74.0, 1.2)
	_connect_driveway_to_nearest_road(center, Vector2(41.0, 34.0))
	var main_bld := BarnaulWorldConstants.BLD_CHIMNEY_PLANT if (rng.randi() % 4 == 0) else BarnaulWorldConstants.BLD_WAREHOUSE
	_place_building(prefix + "_Main", main_bld, Vector3(center.x - 16.0, 0.0, center.y - 12.0), 180.0, 1.0, false)
	_place_building(prefix + "_Side", BarnaulWorldConstants.BLD_WAREHOUSE, Vector3(center.x + 22.0, 0.0, center.y + 12.0), 90.0, 1.0, false)
	_queue_prop(BarnaulWorldConstants.PATH_FENCE_PO2, Vector3(center.x - 18.0, 0.03, center.y + 32.0), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_FENCE_PO2, Vector3(center.x + 18.0, 0.03, center.y + 32.0), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_POWER_POLE, Vector3(center.x + 34.0, 0.03, center.y - 26.0), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_DUMPSTER, Vector3(center.x - 32.0, 0.03, center.y + 20.0), 90.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(center.x, 0.03, center.y + 24.0), 180.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_BIRCH, Vector3(center.x - 34.0, 0.03, center.y - 26.0), 20.0, 0.95)


func _build_private_sector_cluster(prefix: String, center: Vector2, rng: RandomNumberGenerator) -> void:
	if BarnaulMapLayout.is_rect_overlapping_any_road(center, Vector2(36.0, 32.0), 1.5):
		return
	if not _is_free_rect(center.x, center.y, 72.0, 64.0, 1.5):
		return
	_build_asphalt_lot(prefix + "_Lane", center, Vector2(68.0, 8.0), false, _mats["gravel"])
	_reserve_rect(center.x, center.y, 72.0, 64.0, 1.2)
	_connect_driveway_to_nearest_road(center, Vector2(34.0, 4.0))
	var offsets := [
		[Vector3(-22.0, 0.0, -18.0), 180.0],
		[Vector3(0.0, 0.0, -18.0), 180.0],
		[Vector3(22.0, 0.0, -18.0), 180.0],
		[Vector3(-22.0, 0.0, 18.0), 0.0],
		[Vector3(0.0, 0.0, 18.0), 0.0],
		[Vector3(22.0, 0.0, 18.0), 0.0],
	]
	for i in range(offsets.size()):
		var h_off: Array = offsets[i]
		var hp := Vector3(center.x, 0.0, center.y) + (h_off[0] as Vector3)
		var bpath := BarnaulWorldConstants.BLD_COTTAGE if (rng.randi() % 3 == 0) else BarnaulWorldConstants.BLD_HOUSE_WOOD
		_place_building("%s_H_%d" % [prefix, i], bpath, hp, float(h_off[1]), 0.8, false)
		_queue_prop(BarnaulWorldConstants.PATH_PINE if i % 2 == 0 else BarnaulWorldConstants.PATH_BIRCH, hp + Vector3(8.5, 0.0, 6.0 if i < 3 else -6.0), rng.randf_range(0.0, 360.0), 0.92)
		_queue_prop(BarnaulWorldConstants.PATH_BUSH, hp + Vector3(-8.0, 0.0, 5.5 if i < 3 else -5.5), 0.0, 1.0)


func _build_pocket_courtyard(prefix: String, center: Vector2, size_xz: Vector2, with_garage: bool, rng: RandomNumberGenerator) -> void:
	if BarnaulMapLayout.is_rect_overlapping_any_road(center, size_xz * 0.5, 1.2):
		return
	if not _is_free_rect(center.x, center.y, size_xz.x, size_xz.y, 1.2):
		return
	_build_asphalt_lot("%s_Lot" % prefix, center, size_xz, false)
	_reserve_rect(center.x, center.y, size_xz.x, size_xz.y, 0.8)
	_reserve_fence_excl_box(center.x - size_xz.x * 0.5, center.y - size_xz.y * 0.5, center.x + size_xz.x * 0.5, center.y + size_xz.y * 0.5, 1.0)
	_connect_driveway_to_nearest_road(center, size_xz * 0.5)

	var hw := size_xz.x * 0.5
	var hd := size_xz.y * 0.5
	_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(center.x - hw + 2.5, 0.036, center.y - hd + 2.5), 45.0, 0.90)
	_queue_prop(BarnaulWorldConstants.PATH_BENCH, Vector3(center.x - hw * 0.35, 0.036, center.y), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_BENCH, Vector3(center.x + hw * 0.35, 0.036, center.y), 180.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_TRASHBIN, Vector3(center.x - hw * 0.35 + 1.8, 0.036, center.y), 0.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_DUMPSTER, Vector3(center.x + hw - 2.6, 0.036, center.y - hd + 2.6), 90.0, 1.0)
	_queue_prop(BarnaulWorldConstants.PATH_BIRCH, Vector3(center.x - hw + 2.8, 0.036, center.y + hd - 2.8), rng.randf_range(0.0, 360.0), 0.94)
	_queue_prop(BarnaulWorldConstants.PATH_BUSH, Vector3(center.x + hw - 2.8, 0.036, center.y + hd - 2.8), rng.randf_range(0.0, 360.0), 1.0)
	if with_garage:
		_place_building("%s_Garage" % prefix, BarnaulWorldConstants.BLD_GARAGE, Vector3(center.x, 0.0, center.y - hd + 5.2), 180.0, 0.8, false)


func _zero_void_infill_pass(rng: RandomNumberGenerator) -> void:
	## Проход доуплотнения 54x54м: гарантирует отсутствие пустых пятен внутри городского силуэта!
	var infill_idx := 0
	var gx := -1730.0
	while gx <= 1260.0:
		var gz := -1360.0
		while gz <= 1400.0:
			var p2 := Vector2(gx, gz)
			var ztype := BarnaulMapLayout.get_zone_type(p2)
			if ztype != "OUTSIDE" and BarnaulMapLayout.distance_to_nearest_road_with_sidewalk(p2) > 9.0:
				infill_idx += 1
				var yaw := BarnaulMapLayout.get_nearest_road_direction(p2)
				if _is_free_rect(gx, gz, 46.0, 40.0, 1.2) and not BarnaulMapLayout.is_rect_overlapping_any_road(p2, Vector2(23.0, 20.0), 1.2):
					if ztype == "RESIDENTIAL_PANEL" or ztype == "CENTER_STALINKA":
						_build_pocket_courtyard("Pocket_%d" % infill_idx, p2, Vector2(36.0, 26.0), true, rng)
					elif ztype == "INDUSTRIAL":
						_try_place_building("InfillProm_%d" % infill_idx, BarnaulWorldConstants.BLD_WAREHOUSE, Vector3(gx, 0.0, gz), yaw, 1.2)
					elif ztype == "OLD_TOWN":
						_try_place_building("InfillOld_%d" % infill_idx, BarnaulWorldConstants.BLD_OLD_BRICK, Vector3(gx, 0.0, gz), yaw, 1.2)
					else:
						_try_place_building("InfillPriv_%d" % infill_idx, BarnaulWorldConstants.BLD_HOUSE_WOOD, Vector3(gx, 0.0, gz), yaw, 1.0)
				elif _is_free_rect(gx, gz, 31.0, 19.0, 1.0):
					var path := BarnaulWorldConstants.BLD_KHRUSH
					if ztype == "INDUSTRIAL":
						path = BarnaulWorldConstants.BLD_GARAGE
					elif ztype == "PRIVATE_SECTOR":
						path = BarnaulWorldConstants.BLD_HOUSE_WOOD
					elif ztype == "OLD_TOWN":
						path = BarnaulWorldConstants.BLD_OLD_BRICK
					elif ztype == "CENTER_STALINKA":
						path = BarnaulWorldConstants.BLD_PANEL5_BRICK
					_try_place_building("InfillBld_%d" % infill_idx, path, Vector3(gx, 0.0, gz), yaw, 1.0)
				elif _is_free_rect(gx, gz, 18.0, 18.0, 0.8) and not BarnaulMapLayout.is_rect_overlapping_any_road(p2, Vector2(9.0, 9.0), 1.0):
					_build_asphalt_lot("MiniSq_%d" % infill_idx, p2, Vector2(14.0, 14.0), false, _mats["stone_pave"])
					_reserve_rect(gx, gz, 16.0, 16.0, 0.5)
					_queue_prop(BarnaulWorldConstants.PATH_LAMP, Vector3(gx, 0.03, gz), 0.0, 0.9)
					_queue_prop(BarnaulWorldConstants.PATH_BENCH, Vector3(gx - 3.5, 0.03, gz), 90.0, 1.0)
					_queue_prop(BarnaulWorldConstants.PATH_BIRCH, Vector3(gx + 4.5, 0.03, gz + 4.0), rng.randf_range(0.0, 360.0), 0.92)
					_queue_prop(BarnaulWorldConstants.PATH_BUSH, Vector3(gx - 4.5, 0.03, gz - 4.0), 0.0, 1.0)
			gz += 54.0
		gx += 54.0


func _populate_street_and_block_greenery(rng: RandomNumberGenerator) -> void:
	## 1. Аллеи деревьев и кустов вдоль всех улиц строго за забором/тротуаром (вне въездов и зданий)
	for r in BarnaulMapLayout.get_all_roads():
		if bool(r.get("bridge", false)):
			continue
		var pts: Array = r["points"]
		var hw := float(r["width"]) * 0.5
		var has_sw := bool(r.get("sidewalks", false))
		var tree_off := hw + (6.2 if has_sw else 3.8)
		var step_m := 20.0 if bool(r.get("major", false)) else 26.0

		for i in range(pts.size() - 1):
			var a := pts[i] as Vector2
			var b := pts[i + 1] as Vector2
			var seg_v := b - a
			var seg_len := seg_v.length()
			if seg_len < 16.0:
				continue
			var fwd := seg_v / seg_len
			var right := Vector2(-fwd.y, fwd.x)
			var steps := int(floor(seg_len / step_m))
			for si in range(1, steps):
				var base_p := a + fwd * (float(si) * step_m + rng.randf_range(-2.0, 2.0))
				for sgn: float in [-1.0, 1.0]:
					var tp2 := base_p + right * (sgn * tree_off)
					var tpath := BarnaulWorldConstants.PATH_PINE if (tp2.y > 680.0 or tp2.x < -1260.0 or si % 4 == 0) else BarnaulWorldConstants.PATH_BIRCH
					_queue_prop(tpath, Vector3(tp2.x, 0.0, tp2.y), rng.randf_range(0.0, 360.0), rng.randf_range(0.88, 1.24))
					if si % 2 == 0:
						var bp2 := tp2 + fwd * 3.0
						_queue_prop(BarnaulWorldConstants.PATH_BUSH, Vector3(bp2.x, 0.0, bp2.y), rng.randf_range(0.0, 360.0), rng.randf_range(0.85, 1.15))

	## 2. Внутригородское озеленение свободных газонов между домами и проездами (шаг 28м)
	var gx := -1720.0
	while gx <= 1240.0:
		var gz := -1360.0
		while gz <= 1380.0:
			var px := gx + rng.randf_range(-6.0, 6.0)
			var pz := gz + rng.randf_range(-6.0, 6.0)
			var p2 := Vector2(px, pz)
			if BarnaulMapLayout.is_inside_city_poly(p2) and not BarnaulMapLayout.is_in_ob_river(p2):
				var tpath := BarnaulWorldConstants.PATH_PINE if (pz > 620.0 or rng.randf() < 0.30) else BarnaulWorldConstants.PATH_BIRCH
				_queue_prop(tpath, Vector3(px, 0.0, pz), rng.randf_range(0.0, 360.0), rng.randf_range(0.85, 1.25))
				if rng.randf() < 0.45:
					_queue_prop(BarnaulWorldConstants.PATH_BUSH, Vector3(px + 2.4, 0.0, pz + 1.8), rng.randf_range(0.0, 360.0), 1.0)
			gz += 28.0
		gx += 28.0


func _populate_outskirts_greenery(rng: RandomNumberGenerator) -> void:
	## Пригородные лесополосы на севере, северо-западе и на Правом берегу Оби
	var gx := -1800.0
	while gx <= 1800.0:
		var gz := -1520.0
		while gz <= 1520.0:
			var px := gx + rng.randf_range(-14.0, 14.0)
			var pz := gz + rng.randf_range(-14.0, 14.0)
			var p2 := Vector2(px, pz)
			if not BarnaulMapLayout.is_inside_city_poly(p2) and not BarnaulMapLayout.is_in_ob_river(p2) and BarnaulMapLayout.distance_to_nearest_road(p2) > 9.0:
				var y := BarnaulMapLayout.RIGHT_BANK_Y if BarnaulMapLayout.is_on_right_bank(p2) else 0.0
				var tpath := BarnaulWorldConstants.PATH_PINE if rng.randf() < 0.6 else BarnaulWorldConstants.PATH_BIRCH
				_queue_prop(tpath, Vector3(px, y, pz), rng.randf_range(0.0, 360.0), rng.randf_range(0.9, 1.35))
			gz += 46.0
		gx += 46.0


func _spawn_parked_car_visual(pos: Vector3, yaw_deg: float, rng: RandomNumberGenerator) -> void:
	var models := ["res://assets/blender/veh_2109.glb", "res://assets/blender/veh_sedan.glb", "res://assets/blender/veh_suv.glb"]
	var mpath: String = models[rng.randi() % models.size()]
	_queue_prop(mpath, pos, yaw_deg, 1.0, false)
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	for woff: Vector3 in [
		Vector3(-0.78, 0.34, 1.25), Vector3(0.78, 0.34, 1.25),
		Vector3(-0.78, 0.34, -1.25), Vector3(0.78, 0.34, -1.25),
	]:
		var wyaw := yaw_deg + (180.0 if woff.x > 0.0 else 0.0)
		_batcher.queue_prop("res://assets/blender/veh_wheel.glb", pos + b * woff, wyaw, 0.96)
	parked_car_count += 1
