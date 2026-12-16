extends Node
## Изоляция зоны кат-сцены (маркеры, трафик, NPC) и спавн/удаление реквизита.

const CharacterAssetLoaderScript := preload("res://scripts/character_asset_loader.gd")

var _cm: Node
var _director: Node
var _spawned_props: Array[Node3D] = []
var _isolated_records: Array[Dictionary] = []


func setup(cm: Node, director: Node) -> void:
	_cm = cm
	_director = director


func isolate_cutscene_zone(center: Vector3, radius: float, hide_all_vehicles: bool, finale_entities: Array[Node], spawned_actors: Array[Node3D]) -> void:
	restore_isolated_nodes()
	var world: Node3D = _cm._get_world()
	if world != null:
		var beacon := world.get_node_or_null("MissionGPSBeacon") as Node3D
		if is_instance_valid(beacon):
			_record_and_hide(beacon, false)

	for grp in ["sto_garages", "weapon_shops", "robbery_zones", "food_kiosks"]:
		for shop in _cm.get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(shop): continue
			for child in _find_marker_descendants(shop):
				_record_and_hide(child, false)

	for qnpc in _cm.get_tree().get_nodes_in_group("quest_npcs"):
		if not is_instance_valid(qnpc) or not (qnpc is Node3D): continue
		if qnpc in spawned_actors or qnpc in finale_entities: continue
		var n3 := qnpc as Node3D
		if n3.global_position.distance_to(center) <= maxf(28.0, radius * 0.85):
			_record_and_hide(n3, true)

	for grp in ["traffic", "pedestrians", "police", "enemies", "police_helicopters", "partner_hero"]:
		var r_eff := maxf(radius, 95.0) if grp == "police_helicopters" else radius
		for node in _cm.get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(node) or not (node is Node3D): continue
			if node in spawned_actors or node in finale_entities: continue
			var n3 := node as Node3D
			if n3.global_position.distance_to(center) <= r_eff:
				if n3.has_method("set_siren"): n3.call("set_siren", false)
				_record_and_hide(n3, true)

	for v in _cm.get_tree().get_nodes_in_group("vehicles"):
		if not is_instance_valid(v) or not (v is Node3D): continue
		if v in finale_entities: continue
		var v3 := v as Node3D
		var d := v3.global_position.distance_to(center)
		if d > radius: continue
		if v3 is RigidBody3D:
			var rb := v3 as RigidBody3D
			rb.linear_velocity = Vector3.ZERO; rb.angular_velocity = Vector3.ZERO
		if v3 is VehicleBody3D:
			(v3 as VehicleBody3D).engine_force = 0.0; (v3 as VehicleBody3D).brake = 80.0; (v3 as VehicleBody3D).steering = 0.0
		if v3.has_method("set_siren"): v3.call("set_siren", false)
		if hide_all_vehicles or d < 4.5: _record_and_hide(v3, true)


func _record_and_hide(node: Node3D, disable_collision: bool) -> void:
	for rec in _isolated_records:
		if rec.get("node") == node: return
	var entry := {"node": node, "visible": node.visible, "had_col": false, "col_layer": 0, "col_mask": 0, "was_frozen": false, "is_rb": false}
	node.visible = false
	if disable_collision and node is CollisionObject3D:
		var co := node as CollisionObject3D
		entry["had_col"] = true; entry["col_layer"] = co.collision_layer; entry["col_mask"] = co.collision_mask
		co.collision_layer = 0; co.collision_mask = 0
	if disable_collision and node is RigidBody3D:
		var rb := node as RigidBody3D
		entry["is_rb"] = true; entry["was_frozen"] = rb.freeze
		rb.freeze = true; rb.linear_velocity = Vector3.ZERO; rb.angular_velocity = Vector3.ZERO
	_isolated_records.append(entry)


func restore_isolated_nodes() -> void:
	for rec in _isolated_records:
		var raw_node: Variant = rec.get("node")
		if not is_instance_valid(raw_node): continue
		var node := raw_node as Node3D
		if node.name == "MissionGPSBeacon": continue
		node.visible = bool(rec.get("visible", true))
		if bool(rec.get("had_col", false)) and node is CollisionObject3D:
			var co := node as CollisionObject3D
			co.collision_layer = int(rec.get("col_layer", 0)); co.collision_mask = int(rec.get("col_mask", 0))
		if bool(rec.get("is_rb", false)) and node is RigidBody3D:
			var rb := node as RigidBody3D
			rb.freeze = bool(rec.get("was_frozen", false))
			rb.linear_velocity = Vector3.ZERO; rb.angular_velocity = Vector3.ZERO
			if not rb.freeze and rb.has_method("reset_suspension_and_wake"):
				rb.call("reset_suspension_and_wake")
	_isolated_records.clear()


func _find_marker_descendants(root_node: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in root_node.get_children():
		if c is Node3D:
			var nlow := c.name.to_lower()
			if nlow == "baymarker" or nlow == "zonering" or "marker" in nlow or "ring" in nlow:
				out.append(c as Node3D)
		out.append_array(_find_marker_descendants(c))
	return out


func attach_player_prop(player: Node3D, prop_kind: String) -> void:
	if prop_kind != "" and is_instance_valid(player) and player.has_method("get_cutscene_skeleton"):
		var pskel := player.call("get_cutscene_skeleton") as Skeleton3D
		if pskel != null:
			var pnode := CharacterAssetLoaderScript.attach_prop_to_bone(pskel, "Hand_R", prop_kind)
			if pnode != null: _spawned_props.append(pnode)


func spawn_cutscene_props(props: Array) -> void:
	cleanup_cutscene_props()
	if props.is_empty(): return
	var world: Node3D = _cm._get_world()
	if world == null: return
	for p_var in props:
		if typeof(p_var) != TYPE_DICTIONARY: continue
		var p: Dictionary = p_var
		var kind := str(p.get("kind", "folder_docs"))
		var attach_actor := str(p.get("attach_actor", ""))
		if attach_actor != "":
			var actor_n: Node3D = _director.get_actor(attach_actor)
			if is_instance_valid(actor_n):
				var skel: Skeleton3D = actor_n.call("get_cutscene_skeleton") as Skeleton3D if actor_n.has_method("get_cutscene_skeleton") else (actor_n.find_child("Skeleton3D", true, false) as Skeleton3D)
				if skel != null:
					var attached := CharacterAssetLoaderScript.attach_prop_to_bone(skel, str(p.get("bone", "Hand_R")), kind)
					if attached != null: _spawned_props.append(attached); continue
		var prop_node := _build_story_prop_node(kind)
		if prop_node == null: continue
		prop_node.name = "CSProp_" + kind + "_" + str(_spawned_props.size())
		world.add_child(prop_node)
		prop_node.global_position = p.get("pos", Vector3.ZERO)
		prop_node.rotation_degrees = p.get("rot", Vector3.ZERO)
		_spawned_props.append(prop_node)


func _build_story_prop_node(kind: String) -> Node3D:
	var prop_aliases := {"coffee_mug": "coffee_cup", "paper_act": "folder_docs", "invoice": "folder_docs", "plan_sheet": "folder_docs", "usb": "usb_drive", "crowbar": "crowbar_small", "cap_kolya": "hat_cap_kolya"}
	var mapped_kind: String = prop_aliases.get(kind, kind)
	if CharacterAssetLoaderScript.has_prop(mapped_kind):
		var glb_prop := CharacterAssetLoaderScript.instantiate_prop(mapped_kind)
		if glb_prop != null: return glb_prop
	if kind == "cash_bundle" and ResourceLoader.exists("res://assets/blender/prop_cash_bundle.glb"):
		var pk := load("res://assets/blender/prop_cash_bundle.glb") as PackedScene
		if pk != null: return pk.instantiate() as Node3D
	if kind == "briefcase" and ResourceLoader.exists("res://assets/blender/prop_briefcase.glb"):
		var pk := load("res://assets/blender/prop_briefcase.glb") as PackedScene
		if pk != null: return pk.instantiate() as Node3D

	var root := Node3D.new(); var mi := MeshInstance3D.new(); var mat := StandardMaterial3D.new()
	var box := BoxMesh.new(); box.size = Vector3(0.24, 0.14, 0.16); mat.albedo_color = Color(0.65, 0.65, 0.65)
	if kind == "crate_table": box.size = Vector3(0.68, 0.70, 0.56); mi.position = Vector3(0.0, 0.35, 0.0); mat.albedo_color = Color(0.42, 0.31, 0.21)
	elif kind in ["paper_act", "invoice", "plan_sheet"]: box.size = Vector3(0.32, 0.008, 0.42); mat.albedo_color = Color(0.94, 0.91, 0.82)
	elif kind == "cash_bill": box.size = Vector3(0.16, 0.006, 0.075); mat.albedo_color = Color(0.42, 0.24, 0.48)
	mi.mesh = box; mi.material_override = mat; root.add_child(mi)
	return root


func cleanup_cutscene_props() -> void:
	for p in _spawned_props:
		if is_instance_valid(p): p.queue_free()
	_spawned_props.clear()
