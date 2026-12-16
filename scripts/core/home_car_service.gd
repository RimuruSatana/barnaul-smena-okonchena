class_name HomeCarService
extends RefCounted
## Доставка и эвакуация личной ВАЗ-2109 игрока (Дядя Коля).

const PlayerStatsService := preload("res://scripts/core/player_stats_service.gd")


static func deliver_home_car_nearby(gm: Node, stats: PlayerStatsService) -> bool:
	var pnode := gm.get("player_node") as Node3D
	if not is_instance_valid(pnode):
		return false
	var cur_car := gm.get("current_car") as Node3D
	var home_car := gm.get("player_home_car") as Node3D
	if is_instance_valid(cur_car) and cur_car == home_car:
		EventBus.game_notification.emit("Вы уже за рулём своей ВАЗ-2109!")
		return false

	var mm := gm.get_node_or_null("/root/MissionManager")
	var is_m1_active := mm != null and bool(mm.get("mission_active")) and int(mm.get("current_mission_id")) == 1
	var car_missing_or_far := (
		not is_instance_valid(home_car)
		or home_car.is_queued_for_deletion()
		or bool(home_car.get("is_destroyed"))
		or home_car.global_position.distance_to(pnode.global_position) > 120.0
	)
	var is_free := is_m1_active or (stats.money < 200 and car_missing_or_far)
	var charged := 0
	if not is_free:
		if not stats.spend_money(200):
			EventBus.game_notification.emit("Недостаточно средств (нужно 200 ₽)")
			return false
		charged = 200

	var facing_yaw_var: Variant = pnode.get("_yaw")
	var facing_yaw: float = float(facing_yaw_var) if (typeof(facing_yaw_var) == TYPE_FLOAT or typeof(facing_yaw_var) == TYPE_INT) else pnode.rotation.y
	var forward := Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))
	forward = Vector3.FORWARD if forward.length_squared() < 0.001 else forward.normalized()

	var placement := _find_delivery_spot(gm, pnode, forward)
	var target_xz: Vector3 = placement["pos"]
	var ground_y: float = placement["y"]

	var need_spawn := not is_instance_valid(home_car) or home_car.is_queued_for_deletion()
	if not need_spawn and bool(home_car.get("is_destroyed")):
		home_car.queue_free()
		need_spawn = true

	if need_spawn:
		home_car = _spawn_home_car(gm, stats, charged)
		if home_car == null:
			return false

	var spawn_pos := Vector3(target_xz.x, ground_y, target_xz.z)
	var yaw_deg := rad_to_deg(facing_yaw) + 90.0
	if home_car.has_method("teleport_to"):
		home_car.call("teleport_to", spawn_pos, yaw_deg)
	else:
		if home_car is RigidBody3D:
			var rb := home_car as RigidBody3D
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
		home_car.global_position = spawn_pos
		home_car.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	EventBus.game_notification.emit("Дядя Коля бесплатно доставил вашу ВАЗ-2109!" if is_free else "Дядя Коля доставил вашу ВАЗ-2109!")
	return true


static func recover_home_car_uncle_kolya(gm: Node, stats: PlayerStatsService, cost: int = 300) -> bool:
	var pnode := gm.get("player_node") as Node3D
	if not is_instance_valid(pnode):
		return false
	var cur_car := gm.get("current_car") as Node3D
	var home_car := gm.get("player_home_car") as Node3D
	if is_instance_valid(cur_car) and cur_car == home_car and not bool(home_car.get("is_destroyed")):
		EventBus.game_notification.emit("Вы уже за рулём целой ВАЗ-2109!")
		return false
	var actual_cost := cost if stats.money >= cost else 0
	if actual_cost > 0:
		stats.spend_money(actual_cost)

	var spawn_pos := pnode.global_position + Vector3(4.5, 0.65, 0.0)
	var wnode := gm.get("world_node") as Node3D
	if is_instance_valid(wnode) and wnode.has_method("get_road_graph"):
		var rg: Variant = wnode.call("get_road_graph")
		if rg is RoadGraph:
			var road_pt: Vector3 = (rg as RoadGraph).get_nearest_road_point(pnode.global_position)
			if road_pt.distance_to(pnode.global_position) <= 65.0:
				spawn_pos = road_pt + Vector3(0.0, 0.65, 0.0)

	if is_instance_valid(home_car) and not home_car.is_queued_for_deletion():
		if bool(home_car.get("is_destroyed")):
			home_car.queue_free()
			home_car = null
			gm.set("player_home_car", null)

	if not is_instance_valid(home_car):
		home_car = _spawn_home_car(gm, stats, actual_cost)
		if home_car == null:
			return false

	if home_car.has_method("apply_tuning"):
		home_car.call("apply_tuning", stats.car_tuning)
	if home_car.has_method("repair_and_restore"):
		home_car.call("repair_and_restore")
	if home_car.has_method("teleport_to"):
		home_car.call("teleport_to", spawn_pos, 0.0)
	else:
		home_car.global_position = spawn_pos

	EventBus.game_notification.emit("Дядя Коля восстановил и пригнал вашу ВАЗ-2109 (%s)!" % (("-%d ₽" % actual_cost) if actual_cost > 0 else "в долг по-соседски"))
	return true


static func _spawn_home_car(gm: Node, stats: PlayerStatsService, refund_amount: int) -> Node3D:
	var packed := load("res://scenes/entities/car_2109.tscn") as PackedScene
	if packed == null:
		if refund_amount > 0:
			stats.add_money(refund_amount)
		return null
	var spawned := packed.instantiate() as Node3D
	spawned.name = "OlegVaz2109"
	spawned.set("is_player_home_car", true)
	var wnode := gm.get("world_node") as Node3D
	var parent_node: Node = wnode if is_instance_valid(wnode) else gm.get_tree().current_scene
	if parent_node == null:
		if refund_amount > 0:
			stats.add_money(refund_amount)
		spawned.queue_free()
		return null
	parent_node.add_child(spawned)
	gm.set("player_home_car", spawned)
	if spawned.has_method("apply_tuning"):
		spawned.call("apply_tuning", stats.car_tuning)
	return spawned


static func _find_delivery_spot(gm: Node, pnode: Node3D, forward: Vector3) -> Dictionary:
	var target_xz := pnode.global_position + forward * 6.0
	var ground_y := pnode.global_position.y + 0.65
	var used_road := false
	var wnode := gm.get("world_node") as Node3D
	if is_instance_valid(wnode) and wnode.has_method("get_road_graph"):
		var rg: Variant = wnode.call("get_road_graph")
		if rg is RoadGraph:
			var road_pt: Vector3 = (rg as RoadGraph).get_nearest_road_point(pnode.global_position)
			var road_dist := Vector2(road_pt.x - pnode.global_position.x, road_pt.z - pnode.global_position.z).length()
			if road_dist >= 5.0 and road_dist <= 45.0:
				target_xz = road_pt
				ground_y = road_pt.y + 0.65
				used_road = true
			elif road_dist < 5.0:
				var shifted_pt: Vector3 = (rg as RoadGraph).get_nearest_road_point(pnode.global_position + forward * 7.5)
				if Vector2(shifted_pt.x - pnode.global_position.x, shifted_pt.z - pnode.global_position.z).length() >= 4.5:
					target_xz = shifted_pt
					ground_y = shifted_pt.y + 0.65
					used_road = true
	var w3d := pnode.get_world_3d()
	if not used_road and w3d != null and w3d.direct_space_state != null:
		var space := w3d.direct_space_state
		var right := Vector3(-forward.z, 0.0, forward.x)
		var offsets: Array[Vector3] = [forward * 6.0, forward * 8.5, right * 6.0, -right * 6.0, -forward * 6.5]
		var sphere := SphereShape3D.new()
		sphere.radius = 1.55
		for off in offsets:
			var cand := pnode.global_position + off
			var ray := PhysicsRayQueryParameters3D.create(
				Vector3(cand.x, pnode.global_position.y + 10.0, cand.z),
				Vector3(cand.x, pnode.global_position.y - 25.0, cand.z),
				1
			)
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				continue
			var hy := (hit["position"] as Vector3).y
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = sphere
			sq.transform = Transform3D(Basis.IDENTITY, Vector3(cand.x, hy + 1.85, cand.z))
			sq.collision_mask = 1
			if space.intersect_shape(sq, 1).is_empty():
				target_xz = cand
				ground_y = hy + 0.65
				break
	return {"pos": target_xz, "y": ground_y}
