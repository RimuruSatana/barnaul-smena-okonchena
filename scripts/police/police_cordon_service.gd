extends Node
## Сервис полицейских кордонов/блокпостов на выездах из зоны оцепления и проверок проходимости.

const CAR_DPS_SCENE := preload("res://scenes/entities/car_dps.tscn")
const CAR_OMON_SCENE := preload("res://scenes/entities/car_omon.tscn")

var _sp: Node3D
var _route: Node
var _dispatch: Node


func setup(spawner: Node3D, route: Node, dispatch: Node) -> void:
	_sp = spawner
	_route = route
	_dispatch = dispatch


func get_active_roadblocks() -> Array[Dictionary]:
	var data: Array[Dictionary] = _sp._roadblock_data
	return data.duplicate(true)


func deploy_perimeter_cordons(cordon_count: int) -> void:
	var player: Node3D = _sp.get_player_target()
	var ppos := player.global_position if player != null else Vector3.ZERO
	var rg: RoadGraph = _route.get_road_graph()
	if rg == null:
		spawn_roadblock()
		return
	var center: Vector3 = GameManager.lockdown_zone_center if GameManager.lockdown_zone_active else _sp.get_search_center()
	var radius: float = GameManager.lockdown_zone_radius if GameManager.lockdown_zone_active else 170.0
	var exits := rg.get_perimeter_exit_roads(center, radius, cordon_count, ppos, 58.0)
	if exits.is_empty():
		spawn_roadblock()
		return

	var placed_any := 0
	var rb_data: Array[Dictionary] = _sp._roadblock_data
	for ex in exits:
		var ep: Vector3 = ex["pos"]
		var edir: Vector3 = ex["dir"]
		var dup := false
		for existing in rb_data:
			if (existing["pos"] as Vector3).distance_squared_to(ep) < 60.0 * 60.0:
				dup = true
				break
		if dup:
			continue
		if build_single_cordon(ep, edir):
			placed_any += 1

	sync_blocked_zones_to_road_graph()
	if placed_any > 0:
		GameManager.notify("Полиция перекрыла %d выезд(а) из района оцепления!" % rb_data.size())


func build_single_cordon(anchor_pos: Vector3, road_dir: Vector3) -> bool:
	var rb_pos := raycast_ground(anchor_pos)
	if rb_pos == Vector3.ZERO:
		rb_pos = anchor_pos
	var fwd := Vector3(road_dir.x, 0.0, road_dir.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	var right := Vector3(-fwd.z, 0.0, fwd.x)

	var rbs: Array[Node3D] = _sp._roadblocks
	var rb_cars: Array[CarBase] = _sp._roadblock_cars
	var rb_data: Array[Dictionary] = _sp._roadblock_data
	var officers: Array[NpcPolice] = _sp._active_officers

	var rb := Node3D.new()
	rb.name = "PoliceCordon_%d" % rbs.size()
	var parent_node := _sp.get_parent() if _sp.get_parent() != null else _sp.get_tree().current_scene
	if parent_node == null:
		return false
	parent_node.add_child(rb)
	rb.global_position = rb_pos
	rb.look_at(rb_pos + fwd, Vector3.UP)

	# 1. Дорожные барьеры (оставляем узкий проезд на правой полосе для проверки / рискованного прорыва)
	for offset_x: float in [-3.4, -0.7, 3.8]:
		var block := StaticBody3D.new()
		block.collision_layer = 1
		block.collision_mask = 15
		block.position = Vector3(offset_x, 0.55, 0.0)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.4, 1.0, 0.7)
		col.shape = box
		block.add_child(col)

		var barrier_path := "res://assets/blender/prop_barrier.glb"
		var placed_glb := false
		if ResourceLoader.exists(barrier_path):
			var packed := load(barrier_path) as PackedScene
			if packed != null:
				var barrier := packed.instantiate() as Node3D
				if barrier != null:
					barrier.name = "BarrierModel"
					barrier.position = Vector3(0.0, -0.55, 0.0)
					block.add_child(barrier)
					placed_glb = true
		if not placed_glb:
			var mesh := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = box.size
			mesh.mesh = bm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.88, 0.36, 0.10)
			mesh.material_override = mat
			block.add_child(mesh)
		rb.add_child(block)

	# 2. Реальная патрульная машина ДПС/ОМОН под углом 28° с включёнными мигалками
	var use_omon := GameManager.wanted_level >= 4
	var car_scene := CAR_OMON_SCENE if use_omon else CAR_DPS_SCENE
	var cruiser := car_scene.instantiate() as CarBase
	if cruiser != null:
		parent_node.add_child(cruiser)
		var car_pos := rb_pos - right * 2.2 - fwd * 2.6 + Vector3(0.0, 0.55, 0.0)
		var base_yaw := atan2(fwd.x, fwd.z) + deg_to_rad(28.0)
		cruiser.global_position = car_pos
		cruiser.rotation = Vector3(0.0, base_yaw, 0.0)
		cruiser.ai_controlled = true
		cruiser.ai_mode = "ROADBLOCK"
		cruiser.set_ai_crew_deployed(true)
		cruiser.set_siren(true)
		rb_cars.append(cruiser)

	# 3. Два постовых офицера на кордоне
	var officer_cap := 14 if GameManager.wanted_level >= 4 else 10
	var unit_t := "omon" if use_omon else "dps"
	for side_sgn: float in [-1.0, 1.0]:
		if officers.size() >= officer_cap:
			break
		var post_raw := rb_pos + right * (3.6 * side_sgn) - fwd * 1.4
		var g := raycast_ground(post_raw)
		var post_pos := (g + Vector3(0.0, 0.08, 0.0)) if g != Vector3.ZERO else (post_raw + Vector3(0.0, 0.08, 0.0))
		var cop := _dispatch.spawn_officer(unit_t, post_pos) as NpcPolice
		if cop != null:
			cop.cordon_post_active = true
			cop.cordon_post_pos = post_pos
			cop.cordon_look_dir = -fwd

	rbs.append(rb)
	rb_data.append({
		"pos": rb_pos,
		"dir": fwd,
		"yaw": atan2(fwd.x, fwd.z),
		"radius": 14.0,
	})
	return true


func sync_blocked_zones_to_road_graph() -> void:
	var rg: RoadGraph = _route.get_road_graph()
	if rg != null:
		rg.set_blocked_zones(_sp._roadblock_data)


func spawn_roadblock() -> void:
	var player: Node3D = _sp.get_player_target()
	if player == null:
		return
	var fwd := -player.global_transform.basis.z
	if player is CarBase:
		fwd = player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var rb_anchor := player.global_position + fwd * 85.0
	var rg: RoadGraph = _route.get_road_graph()
	if rg != null:
		rb_anchor = rg.get_nearest_road_point(rb_anchor)
	if rb_anchor.distance_to(player.global_position) < 42.0:
		return
	build_single_cordon(rb_anchor, fwd)
	sync_blocked_zones_to_road_graph()


func clear_roadblocks() -> void:
	var rbs: Array[Node3D] = _sp._roadblocks
	for rb in rbs:
		if is_instance_valid(rb):
			rb.queue_free()
	rbs.clear()
	var rb_cars: Array[CarBase] = _sp._roadblock_cars
	for rc in rb_cars:
		if is_instance_valid(rc) and not rc.player_driving:
			rc.queue_free()
	rb_cars.clear()
	(_sp._roadblock_data as Array[Dictionary]).clear()
	sync_blocked_zones_to_road_graph()


func has_spawn_clearance(pos: Vector3) -> bool:
	var dps: Array[CarBase] = _sp._active_dps_cars
	var omon: Array[CarBase] = _sp._active_omon_cars
	for car in dps + omon:
		if is_instance_valid(car) and car.global_position.distance_to(pos) < 6.5:
			return false
	if not _sp.is_inside_tree() or _sp.get_world_3d() == null:
		return true
	var space := _sp.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = 1.6
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = sphere
	sq.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 2.2, 0.0))
	sq.collision_mask = 1
	return space.intersect_shape(sq, 1).is_empty()


func raycast_ground(pos: Vector3) -> Vector3:
	if not _sp.is_inside_tree() or _sp.get_world_3d() == null:
		return Vector3.ZERO
	var space := _sp.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 35.0, 0.0), pos + Vector3(0.0, -15.0, 0.0), 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.ZERO
	var hit_pos: Vector3 = hit["position"]
	var hit_nrm: Vector3 = hit.get("normal", Vector3.UP)
	if hit_pos.y < -0.2 or hit_pos.y > 24.0 or hit_nrm.y < 0.7:
		return Vector3.ZERO
	var on_bridge := absf(hit_pos.x - 320.0) <= 10.0 and hit_pos.z >= 520.0 and hit_pos.z <= 965.0
	var on_far_shore := hit_pos.z >= 914.0
	var on_nagorny := hit_pos.x >= 440.0 and hit_pos.z >= 490.0
	if not on_bridge and not on_far_shore and not on_nagorny and hit_pos.y > 1.2:
		return Vector3.ZERO
	return hit_pos
