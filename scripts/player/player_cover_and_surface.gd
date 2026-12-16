extends RefCounted
## Укрытия на [C] (поиск стены, скольжение, выглядывание) и определение поверхности для звуков шагов.


static func toggle_cover(p: CharacterBody3D, yaw: float, action_anim_timer: float, in_cover: bool) -> Dictionary:
	if in_cover:
		return {"changed": true, "in_cover": false, "cover_normal": Vector3.FORWARD}
	if not p.is_on_floor() or action_anim_timer > 0.0:
		return {"changed": false}
	var space := p.get_world_3d().direct_space_state
	if space == null:
		return {"changed": false}
	var origin := p.global_position + Vector3(0.0, 0.9, 0.0)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
	var dirs: Array[Vector3] = [fwd]
	for k in range(8):
		var a := float(k) * (TAU / 8.0)
		dirs.append(Vector3(cos(a), 0.0, sin(a)))
	var best_hit: Dictionary = {}
	var best_dist := 3.6
	for d in dirs:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + d * 3.5, 1 | 4)
		q.exclude = [p.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		n.y = 0.0
		if n.length_squared() < 0.05:
			continue
		var dist_h := origin.distance_to(hit["position"] as Vector3)
		if dist_h < best_dist:
			best_dist = dist_h
			best_hit = hit
			if d == fwd and dist_h <= 2.6:
				break
	if best_hit.is_empty():
		GameManager.notify("Подойдите ближе к стене или машине и нажмите [C]")
		return {"changed": false}
	var n_best: Vector3 = best_hit["normal"]
	n_best.y = 0.0
	var cover_n := n_best.normalized()
	var hit_pt: Vector3 = best_hit["position"]
	var snap_pos := Vector3(hit_pt.x + cover_n.x * 0.56, p.global_position.y, hit_pt.z + cover_n.z * 0.56)
	p.global_position = p.global_position.lerp(snap_pos, 0.85)
	p.call("_play_sfx", "footstep_asphalt", p.global_position, -8.0, 0.9)
	return {"changed": true, "in_cover": true, "cover_normal": cover_n}


static func process_cover_step(p: CharacterBody3D, visual_root: Node3D, delta: float, yaw: float, input_vec: Vector2, aiming: bool, on_floor_before: bool, shoot_timer: float, cover_normal: Vector3, cover_peek_blend: float, cover_peek_side: float) -> Dictionary:
	if not on_floor_before or Input.is_action_just_pressed("jump") or input_vec.y > 0.72:
		return {"exit_cover": true, "moving": false, "peek_blend": 0.0, "peek_side": cover_peek_side}
	GameManager.set_interaction_prompt("cover_hint", "[C] Выйти из укрытия  |  [A/D] Вдоль  |  [ПКМ] Выглянуть", true, 3)
	var wall_tangent := Vector3(-cover_normal.z, 0.0, cover_normal.x).normalized()
	var cam_right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var slide_sign := 1.0 if wall_tangent.dot(cam_right) >= 0.0 else -1.0
	var slide_input := input_vec.x * slide_sign
	var cover_vel := Vector3.ZERO
	var next_side := cover_peek_side
	if absf(slide_input) > 0.1 and not aiming:
		var space := p.get_world_3d().direct_space_state
		var probe_origin := p.global_position + Vector3(0.0, 0.9, 0.0) + wall_tangent * (signf(slide_input) * 0.55)
		var wall_q := PhysicsRayQueryParameters3D.create(probe_origin, probe_origin - cover_normal * 1.6, 1 | 4)
		wall_q.exclude = [p.get_rid()]
		if space == null or not space.intersect_ray(wall_q).is_empty():
			cover_vel = wall_tangent * (slide_input * 2.6)
			next_side = signf(slide_input)
	var next_peek := lerpf(cover_peek_blend, 1.0 if aiming else 0.0, minf(1.0, 12.0 * delta))
	p.velocity.x = lerpf(p.velocity.x, cover_vel.x, minf(1.0, 14.0 * delta))
	p.velocity.z = lerpf(p.velocity.z, cover_vel.z, minf(1.0, 14.0 * delta))
	p.move_and_slide()
	var face_yaw := yaw if (aiming or shoot_timer > 0.0) else atan2(-cover_normal.x, -cover_normal.z)
	visual_root.rotation.y = lerp_angle(visual_root.rotation.y, face_yaw, minf(1.0, 14.0 * delta))
	visual_root.position.y = lerpf(visual_root.position.y, 0.0, minf(1.0, 14.0 * delta))
	visual_root.rotation.x = lerpf(visual_root.rotation.x, 0.0, minf(1.0, 12.0 * delta))
	visual_root.rotation.z = lerpf(visual_root.rotation.z, 0.0, minf(1.0, 12.0 * delta))
	return {"exit_cover": false, "moving": cover_vel.length() > 0.3, "peek_blend": next_peek, "peek_side": next_side}


static func get_footstep_sfx(p: CharacterBody3D) -> String:
	var pos := p.global_position
	var space := p.get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 0.35, 0.0), pos + Vector3(0.0, -1.2, 0.0), 1)
		q.exclude = [p.get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.get("collider") is Node:
			var cname := ((hit["collider"] as Node).name).to_lower()
			if "grass" in cname or "park" in cname or "mud" in cname or "hill" in cname or "nagorny" in cname:
				return "footstep_grass"
			if "bridge" in cname or "road" in cname or "asphalt" in cname or "sidewalk" in cname:
				return "footstep_asphalt"
	if BarnaulMapLayout.is_on_new_bridge(pos) or BarnaulMapLayout.is_on_roadway(Vector2(pos.x, pos.z), 3.6):
		return "footstep_asphalt"
	for rb in BarnaulMapLayout.ROUNDABOUTS:
		if Vector2(pos.x, pos.z).distance_to(rb["center"] as Vector2) <= float(rb["radius"]) + 12.0:
			return "footstep_asphalt"
	var dist_name := BarnaulMapLayout.get_district_name(pos)
	if "Нагорный" in dist_name or "Змеиногорский" in dist_name or "Правый" in dist_name or pos.y > 0.35:
		return "footstep_grass"
	for pk in BarnaulMapLayout.PARKS:
		var c: Vector2 = pk["center"]
		var sz: Vector2 = pk["size"]
		if Rect2(c - sz * 0.5, sz).has_point(Vector2(pos.x, pos.z)):
			return "footstep_grass"
	return "footstep_asphalt"
