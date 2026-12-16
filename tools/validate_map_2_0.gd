extends SceneTree
## Автоматический headless-валидатор карты 2.0 и всех 10 глав сюжета «Барнаул: Смена окончена».
## Запуск:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/validate_map_2_0.gd

var _critical_errors: Array[String] = []
var _warnings: Array[String] = []


func _init() -> void:
	call_deferred("_run_validation")


func _add_error(msg: String) -> void:
	_critical_errors.append(msg)
	printerr("[CRITICAL] " + msg)


func _add_warning(msg: String) -> void:
	_warnings.append(msg)
	print("[WARN] " + msg)


func _run_validation() -> void:
	print("=== BARNAUL MAP 2.0 VALIDATOR START ===")

	# 1. Проверка загрузки всех ключевых сцен и скриптов проекта (отсутствие битых res://)
	_validate_all_scenes_load()

	# 2. Проверка карты barnaul_world.tscn (инстанцируем внутри SceneTree с автозагрузками)
	var world_pk := load("res://scenes/world/barnaul_world.tscn") as PackedScene
	if world_pk == null:
		_add_error("Не удалось загрузить res://scenes/world/barnaul_world.tscn")
		_finish()
		return

	# В --script режиме автозагрузки не монтируются автоматически, поэтому проверим их наличие и при необходимости смонтируем
	_ensure_autoloads()

	var world := world_pk.instantiate() as Node3D
	if world == null:
		_add_error("Не удалось инстанцировать barnaul_world.tscn")
		_finish()
		return

	root.add_child(world)
	# Дадим физике и deferred-вызовам 4 кадра
	for _i in range(4):
		await process_frame

	_validate_road_overlaps()
	_validate_parks_vs_roads()
	_validate_buildings_and_collisions(world)
	_validate_props_grounding(world)
	_validate_buildings_vs_roads_and_rails(world)
	_validate_mission_points_and_nav(world)
	_validate_courtyard_driveways(world)
	_validate_road_graph_connectivity(world)
	_validate_performance_and_physics(world)
	_audit_zero_void_and_districts(world)

	world.queue_free()
	await process_frame
	_finish()


func _ensure_autoloads() -> void:
	var autoload_defs := [
		["GameManager", "res://autoload/GameManager.gd"],
		["VoiceManager", "res://autoload/VoiceManager.gd"],
		["MusicManager", "res://autoload/MusicManager.gd"],
		["RadioManager", "res://autoload/RadioManager.gd"],
		["WeatherManager", "res://autoload/WeatherManager.gd"],
		["CutsceneManager", "res://autoload/CutsceneManager.gd"],
		["MissionManager", "res://autoload/MissionManager.gd"],
	]
	for ad in autoload_defs:
		var aname: String = ad[0]
		var apath: String = ad[1]
		if root.get_node_or_null(aname) == null:
			var sc := load(apath) as GDScript
			if sc == null:
				_add_error("Не удалось загрузить autoload скрипт: " + apath)
				continue
			var inst: Node = sc.new()
			inst.name = aname
			root.add_child(inst)


func _validate_all_scenes_load() -> void:
	var scenes_to_check: Array[String] = [
		"res://scenes/menu/main_menu.tscn",
		"res://scenes/world/barnaul_world.tscn",
		"res://scenes/ui/hud.tscn",
		"res://scenes/ui/big_map.tscn",
		"res://scenes/entities/player.tscn",
		"res://scenes/entities/car_2109.tscn",
		"res://scenes/entities/car_sedan.tscn",
		"res://scenes/entities/car_suv.tscn",
		"res://scenes/entities/car_gazelle.tscn",
		"res://scenes/entities/car_dps.tscn",
		"res://scenes/entities/car_omon.tscn",
		"res://scenes/entities/traffic_car.tscn",
		"res://scenes/entities/npc_pedestrian.tscn",
		"res://scenes/entities/npc_enemy.tscn",
		"res://scenes/entities/npc_police.tscn",
		"res://scenes/entities/npc_quest.tscn",
		"res://scenes/shops/robbery_zone.tscn",
		"res://scenes/shops/sto_garage.tscn",
		"res://scenes/shops/weapon_shop.tscn",
		"res://scenes/shops/food_kiosk.tscn",
	]
	var loaded_cnt := 0
	for sp in scenes_to_check:
		if not ResourceLoader.exists(sp):
			_add_error("Сцена не найдена: " + sp)
			continue
		var res := load(sp)
		if res == null:
			_add_error("Ошибка загрузки сцены: " + sp)
		else:
			loaded_cnt += 1
	print("[CHECK] Scenes loaded cleanly: %d / %d" % [loaded_cnt, scenes_to_check.size()])


func _count_collision_shapes(node: Node) -> int:
	var cnt := 0
	if node is CollisionShape3D:
		var cs := node as CollisionShape3D
		if cs.shape != null and not cs.disabled:
			cnt += 1
	for ch in node.get_children():
		cnt += _count_collision_shapes(ch)
	return cnt


func _validate_buildings_and_collisions(world: Node3D) -> void:
	var b_root := world.get_node_or_null("Buildings") as Node3D
	if b_root == null:
		_add_error("Не найден контейнер Buildings в barnaul_world")
		return
	var ind_total := 0
	var no_col := 0
	var bad_y := 0
	var chunk_col_shapes := 0
	for ch in b_root.get_children():
		if ch is MultiMeshInstance3D:
			continue
		if ch is StaticBody3D:
			if str(ch.name).begins_with("ChunkCol_"):
				chunk_col_shapes += _count_collision_shapes(ch)
				continue
		if not (ch is Node3D):
			continue
		ind_total += 1
		var b := ch as Node3D
		var y := b.global_position.y
		var is_nagorny := "Nagorny" in b.name
		if not is_nagorny and absf(y) > 0.25:
			bad_y += 1
			_add_error("Здание '%s' не на земле (y=%.2f) в %s" % [b.name, y, str(b.global_position)])
		var ccnt := _count_collision_shapes(b)
		if ccnt == 0 and not is_nagorny and not ("Helipad" in b.name):
			no_col += 1
			_add_error("Здание '%s' не имеет CollisionShape3D!" % b.name)

	var batcher: BarnaulChunkBatcher = world.call("get_chunk_batcher") as BarnaulChunkBatcher
	var chunked_cnt := batcher.total_chunked_buildings if batcher != null else 0
	if batcher != null:
		for rec in batcher.chunked_building_records:
			var ry: float = (rec["pos"] as Vector3).y
			if absf(ry) > 0.25:
				bad_y += 1
				_add_error("Чанковое здание %s не на земле (y=%.2f)" % [str(rec["path"]), ry])
	if chunked_cnt > 0 and chunk_col_shapes < chunked_cnt:
		_add_error("Чанковых коллайдеров (%d) меньше чанковых зданий (%d)!" % [chunk_col_shapes, chunked_cnt])
	var total_all := ind_total + chunked_cnt
	if total_all < 800:
		_add_error("Слишком мало зданий на карте 3.6x3.2 км: %d (ожидается >= 800)" % total_all)
	print("[CHECK] Buildings: %d total (%d individual + %d chunked, %d chunk colliders) | %d without col | %d floating/sunk" % [
		total_all, ind_total, chunked_cnt, chunk_col_shapes, no_col, bad_y
	])


func _validate_road_overlaps() -> void:
	var segs: Array[Dictionary] = []
	for r in BarnaulMapLayout.get_all_roads():
		if bool(r.get("bridge", false)):
			continue
		var rname := str(r.get("name", ""))
		var w := float(r["width"])
		var pts: Array = r["points"]
		for i in range(pts.size() - 1):
			segs.append({"name": rname, "w": w, "a": pts[i] as Vector2, "b": pts[i + 1] as Vector2})
	var overlaps := 0
	for i in range(segs.size()):
		for j in range(i + 1, segs.size()):
			var s1: Dictionary = segs[i]
			var s2: Dictionary = segs[j]
			if str(s1["name"]) == str(s2["name"]):
				continue
			var a1: Vector2 = s1["a"]
			var b1: Vector2 = s1["b"]
			var a2: Vector2 = s2["a"]
			var b2: Vector2 = s2["b"]
			var v1 := b1 - a1
			var v2 := b2 - a2
			if v1.length_squared() < 1.0 or v2.length_squared() < 1.0:
				continue
			var cos_a := absf(v1.normalized().dot(v2.normalized()))
			if cos_a > 0.80:
				var thresh := (float(s1["w"]) + float(s2["w"])) * 0.5 + 6.0
				var close_cnt := 0
				for t: float in [0.15, 0.35, 0.5, 0.65, 0.85]:
					var p := a1.lerp(b1, t)
					if BarnaulMapLayout.dist_point_to_segment_2d(p, a2, b2) < thresh:
						close_cnt += 1
				if close_cnt >= 2:
					overlaps += 1
					_add_error("Наложение дорог: %s и %s" % [str(s1["name"]), str(s2["name"])])
	print("[CHECK] Road overlaps checked: %d segments | overlaps=%d" % [segs.size(), overlaps])


func _validate_parks_vs_roads() -> void:
	var park_hits := 0
	for pk in BarnaulMapLayout.PARKS:
		var pname := str(pk["name"])
		var c: Vector2 = pk["center"]
		var hs: Vector2 = (pk["size"] as Vector2) * 0.5
		if BarnaulMapLayout.is_rect_overlapping_any_road(c, hs, -0.5):
			park_hits += 1
			_add_error("Парк '%s' пересекается с дорогой!" % pname)
	print("[CHECK] Parks vs Roads checked: %d | hits=%d" % [BarnaulMapLayout.PARKS.size(), park_hits])


func _validate_props_grounding(world: Node3D) -> void:
	var p_root := world.get_node_or_null("Props") as Node3D
	if p_root == null:
		return
	var checked := 0
	var bad_y := 0
	var prop_on_road := 0

	var batcher: BarnaulChunkBatcher = world.call("get_chunk_batcher") as BarnaulChunkBatcher
	if batcher != null and not batcher.chunked_prop_records.is_empty():
		for rec in batcher.chunked_prop_records:
			var pname := str(rec["path"]).get_file().get_basename()
			var pos: Vector3 = rec["pos"]
			var py := pos.y
			var px := pos.x
			var pz := pos.z
			checked += 1
			var is_road_prop_ok := ("traffic_light" in pname) or ("crosswalk" in pname)
			var on_bridge := BarnaulMapLayout.is_on_new_bridge(pos) or BarnaulMapLayout.is_on_right_bank(Vector2(px, pz))
			var in_nagorny := Vector2(px, pz).distance_to(Vector2(1065.0, 855.0)) < 85.0
			if not on_bridge and not in_nagorny and (py < -0.25 or py > 0.65):
				bad_y += 1
				if bad_y <= 10:
					_add_error("Чанковый проп '%s' висит/провален: pos=(%.1f, %.2f, %.1f)" % [pname, px, py, pz])
			if not on_bridge and not is_road_prop_ok:
				var p2 := Vector2(px, pz)
				if BarnaulMapLayout.distance_to_nearest_road(p2) < -0.15:
					var on_safe_island := false
					if ("birch" in pname) or ("pine" in pname) or ("bush" in pname) or ("streetlight" in pname) or ("fountain" in pname):
						for rb in BarnaulMapLayout.ROUNDABOUTS:
							if p2.distance_to(rb["center"] as Vector2) <= float(rb["island_r"]) - 0.5:
								on_safe_island = true
								break
						if not on_safe_island and absf(py - 0.12) < 0.03:
							# Разрешено только на центральном бульварном газоне (внутри <= 2.4м от оси бульвара и вне перекрёстков)
							var in_boulevard_median := false
							var hit_other_road := false
							for r in BarnaulMapLayout.get_all_roads():
								var pts: Array = r["points"]
								var rhw := float(r["width"]) * 0.5
								var min_rd := INF
								for si in range(pts.size() - 1):
									min_rd = minf(min_rd, BarnaulMapLayout.dist_point_to_segment_2d(p2, pts[si] as Vector2, pts[si + 1] as Vector2))
								if bool(r.get("boulevard", false)) and min_rd <= 2.3:
									in_boulevard_median = true
								elif min_rd < rhw + 2.0:
									hit_other_road = true
							on_safe_island = in_boulevard_median and not hit_other_road
					if not on_safe_island:
						prop_on_road += 1
						if prop_on_road <= 10:
							_add_error("Проп '%s' стоит на дороге: pos=(%.1f, %.2f, %.1f)" % [pname, px, py, pz])

	for ch in p_root.get_children():
		if ch is StaticBody3D or ch is MultiMeshInstance3D:
			continue
		if not (ch is Node3D):
			continue
		var n := ch as Node3D
		checked += 1
		var y := n.global_position.y
		var on_bridge_n := BarnaulMapLayout.is_on_new_bridge(n.global_position) or BarnaulMapLayout.is_on_right_bank(Vector2(n.global_position.x, n.global_position.z))
		if not on_bridge_n and (y < -0.25 or y > 0.65):
			bad_y += 1
			if bad_y <= 10:
				_add_error("Проп '%s' висит/провален: pos=%s" % [n.name, str(n.global_position)])
	print("[CHECK] Props grounded: %d checked | %d floating/sunk | %d on road" % [checked, bad_y, prop_on_road])


func _validate_buildings_vs_roads_and_rails(world: Node3D) -> void:
	var data: Dictionary = world.call("get_minimap_world_data")
	var bld_rects: Array = data.get("buildings", [])

	var road_hits := 0
	for br_var in bld_rects:
		var br: Rect2 = br_var
		var ctr := br.get_center()
		if BarnaulMapLayout.is_rect_overlapping_any_road(ctr, br.size * 0.48, -0.35):
			road_hits += 1
			if road_hits <= 12:
				_add_error("Здание %s перекрывает дорогу/тротуар" % str(br))

	print("[CHECK] Building vs Roads: %d hits (total tracked footprints: %d)" % [
		road_hits, bld_rects.size()
	])


func _validate_mission_points_and_nav(world: Node3D) -> void:
	var data: Dictionary = world.call("get_minimap_world_data")
	var bld_rects: Array = data.get("buildings", [])

	var blocked_pts := 0
	var check_pts := {
		"oleg_spawn": BarnaulMapLayout.POIS["oleg_spawn"],
		"home_car_spawn": BarnaulMapLayout.POIS["home_car_spawn"],
		"oktyabrya": BarnaulMapLayout.POIS["oktyabrya"],
		"trakt_start": BarnaulMapLayout.POIS["trakt_start"],
		"old_town_client": BarnaulMapLayout.POIS["old_town_client"],
		"lenta_back_exit": BarnaulMapLayout.POIS["lenta_back_exit"],
		"new_bridge_ramp": BarnaulMapLayout.POIS["new_bridge_ramp"],
		"new_bridge": BarnaulMapLayout.POIS["new_bridge"],
		"right_bank": BarnaulMapLayout.POIS["right_bank"],
	}
	for pname in check_pts.keys():
		var p3: Vector3 = check_pts[pname]
		var p2 := Vector2(p3.x, p3.z)
		for br_var in bld_rects:
			var br: Rect2 = br_var
			if br.has_point(p2):
				blocked_pts += 1
				_add_error("Ключевая точка %s %s попала внутрь здания %s!" % [pname, str(p3), str(br)])

	for st in BarnaulMapLayout.POLICE_STATIONS:
		var sp: Vector3 = st["spawn_pos"]
		for br_var in bld_rects:
			var br: Rect2 = br_var
			if br.has_point(Vector2(sp.x, sp.z)):
				blocked_pts += 1
				_add_error("Спавн ОВД %s попал внутрь здания %s!" % [str(st["name"]), str(br)])

	var nav_root := world.get_node_or_null("CityNavigation")
	var nav_polys := 0
	if nav_root != null:
		for ch in nav_root.get_children():
			if ch is NavigationRegion3D:
				var nr := ch as NavigationRegion3D
				if nr.navigation_mesh != null:
					nav_polys += nr.navigation_mesh.get_polygon_count()
	if nav_polys <= 0:
		_add_error("CityNavigation отсутствует или не содержит полигонов!")

	print("[CHECK] Key POIs & Police spawns checked: %d | blocked: %d | nav_polys: %d" % [
		check_pts.size() + BarnaulMapLayout.POLICE_STATIONS.size(), blocked_pts, nav_polys
	])


func _validate_courtyard_driveways(world: Node3D) -> void:
	var cys: Array = world.call("get_courtyard_records")
	var data: Dictionary = world.call("get_minimap_world_data")
	var bld_rects: Array = data.get("buildings", [])
	var blocked_drives := 0
	var fence_blocked := 0

	# Собираем центр/размер всех RoadFenceCol_* боксов для проверки свободности заездов
	var wg := world.get_node_or_null("WorldGeometry")
	var fence_segs: Array[Dictionary] = []
	if wg != null:
		for ch in wg.get_children():
			if ch is StaticBody3D and str(ch.name).begins_with("RoadFenceCol_"):
				for cs_v in ch.get_children():
					if cs_v is CollisionShape3D:
						var cs := cs_v as CollisionShape3D
						if cs.shape is BoxShape3D:
							var bx := cs.shape as BoxShape3D
							var dir_x := cs.transform.basis.x
							var dir2 := Vector2(dir_x.x, dir_x.z).normalized()
							var ctr2 := Vector2(cs.transform.origin.x, cs.transform.origin.z)
							fence_segs.append({"a": ctr2 - dir2 * (bx.size.x * 0.5), "b": ctr2 + dir2 * (bx.size.x * 0.5)})

	for cy in cys:
		var cname: String = str(cy["name"])
		var d_start: Vector2 = cy.get("drive_start", cy["arch_pos"])
		var d_end: Vector2 = cy.get("drive_end", cy["arch_pos"])
		for step_k in [0.15, 0.35, 0.55, 0.75, 0.92]:
			var pt := d_start.lerp(d_end, step_k)
			var probe := Rect2(pt.x - 1.8, pt.y - 1.8, 3.6, 3.6)
			var hit_b := false
			for br_var in bld_rects:
				if probe.intersects(br_var as Rect2):
					hit_b = true
					break
			if hit_b:
				blocked_drives += 1
				if blocked_drives <= 8:
					_add_error("Въезд во двор '%s' перекрыт зданием в %s!" % [cname, str(pt)])
				break
			for fs in fence_segs:
				if BarnaulMapLayout.dist_point_to_segment_2d(pt, fs["a"] as Vector2, fs["b"] as Vector2) < 1.8:
					fence_blocked += 1
					if fence_blocked <= 8:
						_add_error("Заезд во двор '%s' перекрыт придорожным забором в %s!" % [cname, str(pt)])
					break

	if cys.size() < 55:
		_add_error("Недостаточно полноценных дворов: %d (ожидается >= 55)" % cys.size())
	print("[CHECK] Courtyards checked: %d | blocked driveways: %d | fence-blocked drives: %d" % [cys.size(), blocked_drives, fence_blocked])


func _validate_performance_and_physics(world: Node3D) -> void:
	var b_root := world.get_node_or_null("Buildings")
	var lod1_cnt := 0
	var shadow_cnt := 0
	if b_root != null:
		for ch in b_root.get_children():
			if str(ch.name).begins_with("ChunkLod1_"):
				lod1_cnt += 1
			elif str(ch.name).begins_with("ChunkShadow_"):
				shadow_cnt += 1
	var occ_root := world.get_node_or_null("BuildingOccluders")
	var occ_cnt := occ_root.get_child_count() if occ_root != null else 0
	var wg := world.get_node_or_null("WorldGeometry")
	var fence_col_shapes := 0
	if wg != null:
		for ch in wg.get_children():
			if ch is StaticBody3D and str(ch.name).begins_with("RoadFenceCol_"):
				fence_col_shapes += _count_collision_shapes(ch)

	if lod1_cnt < 50 or shadow_cnt < 50:
		_add_error("LOD/ShadowProxy батчер не сформировал чанки (lod1=%d, shadow=%d)" % [lod1_cnt, shadow_cnt])
	if occ_cnt > 12:
		_add_error("Слишком много OccluderInstance3D (%d > 12, должен быть единый ArrayOccluder3D)" % occ_cnt)
	if fence_col_shapes < 100:
		_add_error("Недостаточно придорожных коллайдеров заборов (%d < 100)" % fence_col_shapes)

	var tc_pk := load("res://scenes/entities/traffic_car.tscn") as PackedScene
	var tc_ok := false
	if tc_pk != null:
		var tc := tc_pk.instantiate()
		tc_ok = (tc is RigidBody3D) and float(tc.get("mass")) >= 1000.0
		tc.free()
	if not tc_ok:
		_add_error("TrafficCar должен быть полноценным RigidBody3D с массой >= 1000 кг")

	# Проверка полного отсутствия Ж/Д переездов, рельсов, трамваев и остановок (Директива GTA 6)
	var p_root := world.get_node_or_null("Props")
	var banned_transit_nodes := 0
	if p_root != null:
		for ch in p_root.get_children():
			var nm := str(ch.name)
			if "RailCrossing" in nm or "TramStop" in nm or "BusStop" in nm:
				banned_transit_nodes += 1
				_add_error("Обнаружен запрещённый объект Ж/Д или остановки: '%s'" % nm)
	var tram_cnt := get_nodes_in_group("tram").size()
	if tram_cnt > 0:
		_add_error("Обнаружен общественный транспорт в группе 'tram': %d" % tram_cnt)

	# Проверка стартовых интервалов трафика и пешеходов (отсутствие свалок и спавна вплотную к игроку)
	var oleg_p: Vector3 = BarnaulMapLayout.POIS["oleg_spawn"]
	var t_root := world.get_node_or_null("Traffic")
	var t_positions: Array[Vector3] = []
	if t_root != null:
		for ch in t_root.get_children():
			if ch is Node3D and ch.is_in_group("traffic"):
				var tp := (ch as Node3D).global_position
				if tp.distance_to(oleg_p) < 35.0:
					_add_error("Трафик '%s' заспавнился слишком близко к игроку (%.1fм)" % [ch.name, tp.distance_to(oleg_p)])
				for prev_tp in t_positions:
					if prev_tp.distance_to(tp) < 10.0:
						_add_error("Трафик '%s' перекрывает другую машину на старте (%.1fм)" % [ch.name, prev_tp.distance_to(tp)])
						break
				t_positions.append(tp)

	var ped_root := world.get_node_or_null("Pedestrians")
	var p_positions: Array[Vector3] = []
	if ped_root != null:
		for ch in ped_root.get_children():
			if ch is Node3D and ch.is_in_group("pedestrians") and str(ch.name).begins_with("Pedestrian_"):
				var pp := (ch as Node3D).global_position
				if pp.distance_to(oleg_p) < 35.0:
					_add_error("Пешеход '%s' заспавнился слишком близко к игроку (%.1fм)" % [ch.name, pp.distance_to(oleg_p)])
				for prev_pp in p_positions:
					if prev_pp.distance_to(pp) < 10.0:
						_add_error("Пешеход '%s' в куче с другим NPC (%.1fм)" % [ch.name, prev_pp.distance_to(pp)])
						break
				p_positions.append(pp)

	print("[CHECK] Perf & Physics: LOD1=%d | ShadowProxy=%d | Occluders=%d | RoadFenceCols=%d | TrafficRigidBody=%s | BannedTransit=%d | Cars=%d Peds=%d" % [
		lod1_cnt, shadow_cnt, occ_cnt, fence_col_shapes, str(tc_ok), banned_transit_nodes + tram_cnt, t_positions.size(), p_positions.size()
	])


func _validate_road_graph_connectivity(world: Node3D) -> void:
	var rg: RoadGraph = world.call("get_road_graph") as RoadGraph
	if rg == null or rg.get_node_count() < 20:
		_add_error("RoadGraph не построен или слишком мал")
		return
	var all_ids := rg.get_all_node_ids()
	var visited: Dictionary = {}
	var q: Array[int] = [int(all_ids[0])]
	visited[int(all_ids[0])] = true
	var head := 0
	while head < q.size():
		var cur := q[head]
		head += 1
		for nb in rg.get_neighbors(cur):
			var nbi := int(nb)
			if not visited.has(nbi):
				visited[nbi] = true
				q.append(nbi)
	if visited.size() != all_ids.size():
		_add_error("RoadGraph не связен: достижимо %d из %d узлов!" % [visited.size(), all_ids.size()])

	var p_air := rg.find_path(BarnaulMapLayout.POIS["airport"], BarnaulMapLayout.POIS["right_bank"])
	var p_villa := rg.find_path(BarnaulMapLayout.POIS["factory"], BarnaulMapLayout.POIS["villa"])
	if p_air.size() < 5 or p_villa.size() < 5:
		_add_error("Маршруты RoadGraph не строятся: airport->right_bank=%d, factory->villa=%d" % [p_air.size(), p_villa.size()])
	print("[CHECK] RoadGraph nodes: %d | reachable: %d | Airport->RightBank pts: %d | Factory->Villa pts: %d" % [
		all_ids.size(), visited.size(), p_air.size(), p_villa.size()
	])


func _audit_zero_void_and_districts(world: Node3D) -> void:
	var data: Dictionary = world.call("get_minimap_world_data")
	var bld_rects: Array = data.get("buildings", [])
	var counts := {
		"Ленинский": 0,
		"Октябрьский": 0,
		"Железнодорожный": 0,
		"Индустриальный": 0,
		"Центральный": 0,
	}
	for br_var in bld_rects:
		var c2 := (br_var as Rect2).get_center()
		var dname := BarnaulMapLayout.get_district_name(Vector3(c2.x, 0.0, c2.y))
		if "Ленинский" in dname:
			counts["Ленинский"] += 1
		elif "Октябрьский" in dname:
			counts["Октябрьский"] += 1
		elif "Индустриальный" in dname:
			counts["Индустриальный"] += 1
		elif "Центральный" in dname:
			counts["Центральный"] += 1
		else:
			counts["Железнодорожный"] += 1

	# Zero-Void Audit: проверяем каждую ячейку 120x120 м внутри городского полигона
	var urban_cells := 0
	var filled_cells := 0
	var gx := -1760.0
	while gx <= 1260.0:
		var gz := -1380.0
		while gz <= 1400.0:
			var ctr := Vector2(gx + 60.0, gz + 60.0)
			if BarnaulMapLayout.is_inside_city_poly(ctr) and not BarnaulMapLayout.is_in_ob_river(ctr):
				urban_cells += 1
				var cell_rect := Rect2(gx, gz, 120.0, 120.0)
				var has_content := BarnaulMapLayout.distance_to_nearest_road(ctr) <= 56.0
				if not has_content:
					for pk in BarnaulMapLayout.PARKS:
						var pc: Vector2 = pk["center"]
						var psz: Vector2 = pk["size"]
						if cell_rect.intersects(Rect2(pc - psz * 0.5, psz)):
							has_content = true
							break
				if not has_content:
					for br_var in bld_rects:
						if cell_rect.intersects(br_var as Rect2):
							has_content = true
							break
				if has_content:
					filled_cells += 1
			gz += 120.0
		gx += 120.0

	var fill_pct := (float(filled_cells) / maxf(1.0, float(urban_cells))) * 100.0
	if fill_pct < 96.0:
		_add_error("Обнаружены пустые зоны в городе: заполнено %.1f%% (%d / %d ячеек 120x120м)" % [fill_pct, filled_cells, urban_cells])

	print("[AUDIT] Zero-Void coverage: %.1f%% (%d / %d urban cells)" % [fill_pct, filled_cells, urban_cells])
	print("[AUDIT] Buildings across 5 official districts:")
	for k in counts.keys():
		print("   - %s: %d buildings" % [k, counts[k]])
		if int(counts[k]) < 40:
			_add_warning("Мало зданий в районе %s (%d)" % [k, counts[k]])


func _finish() -> void:
	print("=== VALIDATION SUMMARY: %d CRITICAL ERRORS, %d WARNINGS ===" % [_critical_errors.size(), _warnings.size()])
	quit(1 if _critical_errors.size() > 0 else 0)
