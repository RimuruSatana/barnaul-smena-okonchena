extends Node
## Режиссура актёров кат-сцен: подход Олега, спавн NPC/пропсов, изоляция зоны, жесты и живой взгляд.

const CutsceneGestureModScript := preload("res://scripts/cutscene_gesture_modifier.gd")

var _cm: Node
var _cam_ctrl: Node
var _spawned_actors: Array[Node3D] = []
var _actor_map: Dictionary = {} # id -> Node3D
var _gesture_modifiers: Dictionary = {} # id -> CutsceneGestureModifier
var _active_gaze_targets: Dictionary = {} # actor_id -> String|Vector3


func setup(cm: Node, cam_ctrl: Node) -> void:
	_cm = cm
	_cam_ctrl = cam_ctrl


func get_actors() -> Array[Node3D]:
	return _spawned_actors


func get_actor(aid: String) -> Node3D:
	return _actor_map.get(aid, null) as Node3D


func set_actor(aid: String, node: Node3D) -> void:
	_actor_map[aid] = node


func get_modifiers_copy() -> Dictionary:
	return _gesture_modifiers.duplicate()


func run_player_approach(entry: Dictionary, token: int) -> void:
	var player := GameManager.player_node
	var total_dur: float = maxf(0.65, float(entry.get("duration", 1.25)))
	var stand_pos: Vector3 = entry.get("player_stand", Vector3.ZERO)
	var fallback_start: Vector3 = entry.get("player_start", stand_pos)
	var face_pos: Vector3 = entry.get("player_face", stand_pos + Vector3(0.0, 0.0, -2.0))

	var cam_from: Vector3 = entry.get("cam_from", stand_pos + Vector3(3.5, 2.4, 4.5))
	var cam_to: Vector3 = entry.get("cam_to", cam_from)
	var look_from: Vector3 = entry.get("look_from", stand_pos + Vector3(0.0, 1.45, 0.0))
	var look_to: Vector3 = entry.get("look_to", face_pos.lerp(stand_pos, 0.5) + Vector3(0.0, 1.45, 0.0))
	var fov_val: float = float(entry.get("fov", 50.0))

	var init_gestures: Dictionary = entry.get("actor_gestures", {})
	for aid_var in _actor_map.keys():
		var aid := str(aid_var)
		if aid == "player":
			continue
		var raw_mod: Variant = _gesture_modifiers.get(aid, null)
		if is_instance_valid(raw_mod):
			var mod := raw_mod as CutsceneGestureModScript
			var gmode := str(init_gestures.get(aid, "idle_alive"))
			mod.configure(gmode, false, stand_pos + Vector3(0.0, 1.56, 0.0), true)
			_active_gaze_targets[aid] = "player"

	var start_pos := snap_pos_to_ground(fallback_start)
	stand_pos = snap_pos_to_ground(stand_pos)

	if is_instance_valid(player):
		var cur_p := player.global_position
		var dist_to_stand := Vector2(cur_p.x - stand_pos.x, cur_p.z - stand_pos.z).length()
		if dist_to_stand <= 6.2 and dist_to_stand > 0.25 and _is_walk_path_clear(cur_p, stand_pos):
			start_pos = snap_pos_to_ground(cur_p)
		player.global_position = start_pos
		var vr := player.get_node_or_null("VisualRoot") as Node3D
		if is_instance_valid(vr):
			vr.position = Vector3.ZERO; vr.rotation.x = 0.0; vr.rotation.z = 0.0
		if start_pos.distance_squared_to(stand_pos) > 0.09 and player.has_method("cutscene_face_point"):
			player.call("cutscene_face_point", stand_pos, 1.0)
		elif player.has_method("cutscene_face_point"):
			player.call("cutscene_face_point", face_pos, 1.0)

		var raw_pmod: Variant = _gesture_modifiers.get("player", null)
		if is_instance_valid(raw_pmod):
			var pmod := raw_pmod as CutsceneGestureModScript
			pmod.configure("idle_alive", false, face_pos + Vector3(0.0, 1.56, 0.0), true, 0.55)
			_active_gaze_targets["player"] = face_pos + Vector3(0.0, 1.56, 0.0)

	_cam_ctrl.reset_last_cam_pos()
	var walk_dist := Vector2(start_pos.x - stand_pos.x, start_pos.z - stand_pos.z).length()
	var walk_frac := 0.78 if walk_dist > 0.45 else 0.35
	var walk_dur := total_dur * walk_frac
	var stopped_anim := false
	var step_sfx_timer := 0.22

	if is_instance_valid(player) and player.has_method("cutscene_play_anim"):
		player.call("cutscene_play_anim", "Walk" if walk_dist > 0.35 else "Idle", 0.16 if walk_dist > 0.35 else 0.18, 1.05 if walk_dist > 0.35 else 1.0)

	var elapsed := 0.0
	while elapsed < total_dur:
		if not bool(_cm._is_playing) or int(_cm._play_token) != token or bool(_cm._skip_requested):
			return
		var dt := _cm.get_process_delta_time() * maxf(0.1, float(_cm.debug_time_scale))
		var t_all := clampf(elapsed / total_dur, 0.0, 1.0)
		var st_cam := t_all * t_all * (3.0 - 2.0 * t_all)
		_cam_ctrl.apply_camera_pose(cam_from.lerp(cam_to, st_cam), look_from.lerp(look_to, st_cam), fov_val, 0.016, false, dt)

		if is_instance_valid(player):
			if elapsed < walk_dur and walk_dist > 0.35:
				var wt := clampf(elapsed / maxf(0.05, walk_dur), 0.0, 1.0)
				var ease_w := 1.0 - pow(1.0 - wt, 1.65)
				var next_p := start_pos.lerp(stand_pos, ease_w)
				next_p.y = lerpf(start_pos.y, stand_pos.y, ease_w)
				player.global_position = next_p
				player.call("cutscene_face_point", stand_pos if wt < 0.72 else face_pos, clampf(dt * (9.0 if wt < 0.72 else 8.5), 0.0, 1.0))
				step_sfx_timer -= dt
				if step_sfx_timer <= 0.0:
					step_sfx_timer = 0.45
					var vm := _cm.get_node_or_null("/root/VoiceManager")
					if vm != null and vm.has_method("play_sfx_3d"):
						vm.call("play_sfx_3d", "footstep_asphalt", next_p, -14.0, randf_range(0.94, 1.06))
			else:
				player.global_position = stand_pos
				if not stopped_anim:
					stopped_anim = true
					if walk_dist > 0.45 and player.has_method("cutscene_play_anim"):
						player.call("cutscene_play_anim", "Walk_Stop", 0.14, 1.0)
				elif elapsed > walk_dur + 0.24 and player.has_method("cutscene_play_anim"):
					player.call("cutscene_play_anim", "Idle", 0.20, 1.0)
				if player.has_method("cutscene_face_point"):
					player.call("cutscene_face_point", face_pos, clampf(dt * 11.0, 0.0, 1.0))

		await _cm.get_tree().process_frame
		elapsed += dt

	if is_instance_valid(player):
		player.global_position = stand_pos
		if player.has_method("cutscene_face_point"): player.call("cutscene_face_point", face_pos, 1.0)
		if player.has_method("cutscene_play_anim"): player.call("cutscene_play_anim", "Idle", 0.20, 1.0)


func resolve_safe_beat_anchor(requested_anchor: Vector3, player: Node3D) -> Vector3:
	if not is_instance_valid(player):
		return requested_anchor
	var p := player.global_position
	var flat_dist := Vector2(p.x - requested_anchor.x, p.z - requested_anchor.z).length()
	if flat_dist <= 28.0:
		return snap_pos_to_ground(p)
	return requested_anchor


func ground_and_reset_player(player: Node3D, target_pos: Vector3) -> void:
	var grounded := snap_pos_to_ground(target_pos)
	player.global_transform = Transform3D(Basis.IDENTITY, grounded)
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	var vr := player.get_node_or_null("VisualRoot") as Node3D
	if is_instance_valid(vr):
		vr.position = Vector3.ZERO; vr.rotation = Vector3.ZERO; vr.scale = Vector3.ONE


func snap_pos_to_ground(pos: Vector3) -> Vector3:
	if pos.y < -20.0:
		return pos
	var clean_pos := pos
	var world: Node3D = _cm._get_world()
	if is_instance_valid(world) and world.has_method("get_clear_surface_pos"):
		clean_pos = world.call("get_clear_surface_pos", pos, 1.4) as Vector3
	if world == null or not world.is_inside_tree():
		return Vector3(clean_pos.x, maxf(0.0, clean_pos.y) if clean_pos.y > 2.0 else 0.0, clean_pos.z)
	var w3d := world.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return Vector3(clean_pos.x, 0.0, clean_pos.z)
	var from_y := clampf(clean_pos.y + 6.0, 8.0, 45.0)
	var q := PhysicsRayQueryParameters3D.create(Vector3(clean_pos.x, from_y, clean_pos.z), Vector3(clean_pos.x, -12.0, clean_pos.z), 1)
	var hit := w3d.direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var hp: Vector3 = hit["position"]
		if absf(hp.y - clean_pos.y) <= 10.0:
			return Vector3(clean_pos.x, hp.y, clean_pos.z)
	return Vector3(clean_pos.x, 0.0 if absf(clean_pos.y) < 3.0 else clean_pos.y, clean_pos.z)


func _is_walk_path_clear(from_pos: Vector3, to_pos: Vector3) -> bool:
	var world: Node3D = _cm._get_world()
	if world == null or not world.is_inside_tree(): return false
	var w3d := world.get_world_3d()
	if w3d == null or w3d.direct_space_state == null: return false
	var q := PhysicsRayQueryParameters3D.create(from_pos + Vector3(0.0, 0.9, 0.0), to_pos + Vector3(0.0, 0.9, 0.0), 1)
	if is_instance_valid(GameManager.player_node) and GameManager.player_node is CollisionObject3D:
		q.exclude = [(GameManager.player_node as CollisionObject3D).get_rid()]
	return w3d.direct_space_state.intersect_ray(q).is_empty()


func attach_all_gesture_modifiers() -> void:
	cleanup_gesture_modifiers()
	if is_instance_valid(GameManager.player_node):
		attach_modifier_to_node("player", GameManager.player_node)
		_actor_map["player"] = GameManager.player_node
	for actor in _spawned_actors:
		if not is_instance_valid(actor):
			continue
		var aid := str(actor.get_meta("cs_actor_id", ""))
		if aid != "":
			attach_modifier_to_node(aid, actor)
			_actor_map[aid] = actor


func attach_modifier_to_node(actor_id: String, node: Node3D) -> CutsceneGestureModScript:
	var skel: Skeleton3D = null
	if node.has_method("get_cutscene_skeleton"):
		skel = node.call("get_cutscene_skeleton") as Skeleton3D
	if skel == null:
		skel = node.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return null
	var existing_raw: Variant = skel.get_node_or_null("CutsceneGestureMod")
	if is_instance_valid(existing_raw) and not (existing_raw as Node).is_queued_for_deletion():
		var existing := existing_raw as CutsceneGestureModScript
		_gesture_modifiers[actor_id] = existing
		return existing
	var mod := CutsceneGestureModScript.new() as CutsceneGestureModScript
	mod.name = "CutsceneGestureMod"
	skel.add_child(mod)
	_gesture_modifiers[actor_id] = mod
	return mod


func cleanup_gesture_modifiers() -> void:
	for k in _gesture_modifiers.keys():
		var raw: Variant = _gesture_modifiers[k]
		if is_instance_valid(raw):
			var mod := raw as CutsceneGestureModScript
			mod.disable_modifier()
			if mod.get_parent() != null:
				mod.get_parent().remove_child(mod)
			mod.queue_free()
	_gesture_modifiers.clear()
	_active_gaze_targets.clear()


func apply_step_choreography(step: Dictionary, step_dur: float) -> void:
	var anims: Dictionary = step.get("anims", {})
	var gestures: Dictionary = step.get("gestures", {})
	var gaze: Dictionary = step.get("gaze", {})
	var point_targets: Dictionary = step.get("point_targets", {})
	var speaker_name := str(step.get("speaker", "")).to_lower()

	var speaker_id := ""
	if "олег" in speaker_name:
		speaker_id = "player"
	else:
		for actor in _spawned_actors:
			if not is_instance_valid(actor): continue
			var aid := str(actor.get_meta("cs_actor_id", ""))
			var aname := str(actor.get("display_name")).to_lower() if actor.get("display_name") != null else ""
			if (aname != "" and aname in speaker_name) or (aid != "" and str(anims.get(aid, "")) == "Talk_Gesture"):
				speaker_id = aid
				break

	for actor in _spawned_actors:
		if not is_instance_valid(actor): continue
		var aid := str(actor.get_meta("cs_actor_id", ""))
		var anim_name := str(anims.get(aid, "Idle"))
		if actor.has_method("set_talking"): actor.call("set_talking", anim_name == "Talk_Gesture")
		if actor.has_method("set_hands_up"): actor.call("set_hands_up", anim_name == "Hands_Up")
		if actor.has_method("play_anim"): actor.call("play_anim", anim_name, 0.22, 1.0)

	if is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		var p_anim := str(anims.get("player", "Idle"))
		if p.has_method("cutscene_play_anim"): p.call("cutscene_play_anim", p_anim, 0.22, 1.0)
		elif p.has_method("play_action_anim"): p.call("play_action_anim", p_anim, step_dur)

	for aid_var in _gesture_modifiers.keys():
		var aid := str(aid_var)
		var raw_mod: Variant = _gesture_modifiers[aid]
		if not is_instance_valid(raw_mod): continue
		var mod := raw_mod as CutsceneGestureModScript
		var is_spk := (aid == speaker_id)
		var gmode := str(gestures.get(aid, "talk_explain" if is_spk else "listen_nod"))

		var gaze_spec: Variant = null
		if gaze.has(aid): gaze_spec = gaze[aid]
		elif is_spk: gaze_spec = _pick_default_listener(aid)
		elif speaker_id != "": gaze_spec = speaker_id

		var use_look := (gaze_spec != null)
		var look_w := _resolve_gaze_world_pos(gaze_spec) if use_look else Vector3.ZERO
		if use_look: _active_gaze_targets[aid] = gaze_spec
		else: _active_gaze_targets.erase(aid)

		mod.configure(gmode, is_spk, look_w, use_look, 1.0)
		if point_targets.has(aid) and point_targets[aid] is Vector3:
			mod.set_point_target(point_targets[aid] as Vector3, true)
		else:
			mod.set_point_target(Vector3.ZERO, false)

		if gaze_spec is String:
			var raw_actor: Variant = _actor_map.get(aid, null)
			var raw_target: Variant = _actor_map.get(str(gaze_spec), null)
			if is_instance_valid(raw_actor) and is_instance_valid(raw_target) and raw_actor != raw_target:
				var actor_node := raw_actor as Node3D
				if actor_node.has_method("cutscene_face_point"):
					actor_node.call("cutscene_face_point", (raw_target as Node3D).global_position, 0.55)


func _pick_default_listener(speaker_id: String) -> Variant:
	if speaker_id != "player" and _actor_map.has("player"):
		return "player"
	for k in _actor_map.keys():
		if str(k) != speaker_id:
			return str(k)
	return null


func _resolve_gaze_world_pos(spec: Variant) -> Vector3:
	if spec is Vector3:
		return spec as Vector3
	if spec is String:
		var raw_node: Variant = _actor_map.get(str(spec), null)
		if is_instance_valid(raw_node):
			return (raw_node as Node3D).global_position + Vector3(0.0, 1.56, 0.0)
	return Vector3.ZERO


func update_live_gaze_targets() -> void:
	for aid_var in _active_gaze_targets.keys():
		var aid := str(aid_var)
		var raw_mod: Variant = _gesture_modifiers.get(aid, null)
		if not is_instance_valid(raw_mod): continue
		var mod := raw_mod as CutsceneGestureModScript
		if not mod.look_target_enabled: continue
		mod.look_target_world = _resolve_gaze_world_pos(_active_gaze_targets[aid])


func spawn_cutscene_actors(actors: Array) -> void:
	cleanup_cutscene_actors()
	var world: Node3D = _cm._get_world()
	if world == null: return
	var quest_scene: PackedScene = load("res://scenes/entities/npc_quest.tscn") as PackedScene
	var enemy_scene: PackedScene = load("res://scenes/entities/npc_enemy.tscn") as PackedScene
	for a_var in actors:
		if typeof(a_var) != TYPE_DICTIONARY: continue
		var a: Dictionary = a_var
		var kind := str(a.get("kind", "quest"))
		var actor_node: Node3D = null
		if kind == "enemy" and enemy_scene != null:
			var en := enemy_scene.instantiate() as Node3D
			en.set("enemy_type", str(a.get("enemy_type", "bandit"))); en.set("boss_silikon", bool(a.get("boss", false)))
			actor_node = en
		elif quest_scene != null:
			var q := quest_scene.instantiate() as Node3D
			q.set("npc_id", str(a.get("npc_id", "kolya"))); q.set("display_name", str(a.get("name", "Собеседник")))
			actor_node = q
		if actor_node == null: continue
		var aid := str(a.get("id", str(_spawned_actors.size())))
		actor_node.name = "CSActor_" + aid
		actor_node.set_meta("cs_actor_id", aid)
		world.add_child(actor_node)
		actor_node.global_transform = Transform3D(Basis.IDENTITY, snap_pos_to_ground(a.get("pos", Vector3.ZERO) as Vector3))
		var avr := actor_node.get_node_or_null("VisualRoot") as Node3D
		if is_instance_valid(avr): avr.position = Vector3.ZERO; avr.rotation = Vector3.ZERO; avr.scale = Vector3.ONE
		if a.has("look_at") and actor_node.has_method("cutscene_face_point"): actor_node.call("cutscene_face_point", a["look_at"] as Vector3, 1.0)
		if a.has("init_anim"):
			var ia := str(a["init_anim"])
			if actor_node.has_method("set_hands_up"): actor_node.call("set_hands_up", ia == "Hands_Up")
			if actor_node.has_method("play_anim"): actor_node.call("play_anim", ia, 0.08, 1.0)
		actor_node.set_physics_process(false)
		_spawned_actors.append(actor_node)
		_actor_map[aid] = actor_node


func cleanup_cutscene_actors() -> void:
	for a in _spawned_actors:
		if is_instance_valid(a): a.queue_free()
	_spawned_actors.clear()
	_actor_map.clear()
