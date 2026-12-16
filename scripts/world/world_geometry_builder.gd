extends Node
## Батчинг геометрии мира, установка GLB-зданий и автоколлизии.

var _w: Node3D
var _glb_aabb_cache: Dictionary = {}


func setup(world: Node3D) -> void:
	_w = world


func collect_meshes_with_xforms(node: Node, parent_xf: Transform3D, out: Array[Dictionary]) -> void:
	var cur_xf := parent_xf
	if node is Node3D and node.get_parent() != null:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append({"mi": node as MeshInstance3D, "xf": cur_xf})
	for c in node.get_children():
		collect_meshes_with_xforms(c, cur_xf, out)


func batch_world_geometry_boxes() -> void:
	var world_geom: Node3D = _w._world_geom
	var native_engine: RefCounted = _w._native_engine
	var groups: Dictionary = {}
	var to_remove: Array[Node] = []

	for child in world_geom.get_children():
		if not (child is MeshInstance3D):
			continue
		var mi := child as MeshInstance3D
		if mi.get_child_count() > 0 or not (mi.mesh is BoxMesh):
			continue
		var mat: Material = mi.material_override
		if mat == null:
			continue
		var bm := mi.mesh as BoxMesh
		var key := str(mat.get_instance_id()) + ("_S" if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "_N")
		var g: _BoxBatchData = groups.get(key) as _BoxBatchData
		if g == null:
			g = _BoxBatchData.new(); g.mat = mat; g.shadow = mi.cast_shadow; groups[key] = g
		g.origins.append(mi.transform.origin); g.sizes.append(bm.size)
		g.rx.append(mi.transform.basis.x); g.ry.append(mi.transform.basis.y); g.rz.append(mi.transform.basis.z)
		to_remove.append(mi)

	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var batch_idx := 0
	var use_native_buf := (native_engine != null and DisplayServer.get_name() != "headless")
	for k in groups.keys():
		var g := groups[k] as _BoxBatchData
		var count := g.origins.size()
		if count == 0:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = unit_box; mm.instance_count = count
		if use_native_buf:
			var buf := native_engine.call("pack_box_batch_buffer", g.origins, g.sizes, g.rx, g.ry, g.rz) as PackedFloat32Array
			if buf.size() == count * 12:
				mm.set_buffer(buf)
			else:
				for i in range(count):
					mm.set_instance_transform(i, Transform3D(Basis(g.rx[i], g.ry[i], g.rz[i]) * Basis.from_scale(g.sizes[i]), g.origins[i]))
		else:
			for i in range(count):
				mm.set_instance_transform(i, Transform3D(Basis(g.rx[i], g.ry[i], g.rz[i]) * Basis.from_scale(g.sizes[i]), g.origins[i]))

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "WorldGeomBatch_%d" % batch_idx; batch_idx += 1
		mmi.multimesh = mm; mmi.material_override = g.mat; mmi.cast_shadow = g.shadow as GeometryInstance3D.ShadowCastingSetting
		world_geom.add_child(mmi)

	for n in to_remove:
		world_geom.remove_child(n); n.free()


func place_glb_building(nname: String, path: String, pos: Vector3, yaw_deg: float) -> void:
	var buildings_root: Node3D = _w._buildings_root
	place_glb_static(nname, path, pos, yaw_deg, buildings_root)
	var placed := buildings_root.get_node_or_null(nname) as Node3D
	if placed != null:
		var cached_info: Dictionary = _glb_aabb_cache.get(path, {})
		var world_min_x := INF; var world_max_x := -INF; var world_min_z := INF; var world_max_z := -INF
		if bool(cached_info.get("has_aabb", false)):
			var full_w_aabb := placed.transform * (cached_info["aabb"] as AABB)
			world_min_x = full_w_aabb.position.x; world_max_x = full_w_aabb.end.x
			world_min_z = full_w_aabb.position.z; world_max_z = full_w_aabb.end.z
			(_w._building_world_bounds as Dictionary)[placed.get_instance_id()] = full_w_aabb
		else:
			var fp := BarnaulWorldConstants.get_building_footprint(path, yaw_deg)
			world_min_x = pos.x - fp.x * 0.5; world_max_x = pos.x + fp.x * 0.5
			world_min_z = pos.z - fp.y * 0.5; world_max_z = pos.z + fp.y * 0.5
		if world_min_x < world_max_x and world_min_z < world_max_z:
			_w._register_building_rect((world_min_x + world_max_x) * 0.5, (world_min_z + world_max_z) * 0.5, world_max_x - world_min_x, world_max_z - world_min_z)


func place_glb_static(nname: String, path: String, pos: Vector3, yaw_deg: float, parent: Node) -> void:
	var packed: PackedScene = _w._load_cached_scene(path)
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return
	inst.name = nname; inst.position = pos; inst.rotation_degrees.y = yaw_deg
	parent.add_child(inst)
	ensure_building_collision(inst, path)


func ensure_building_collision(root_node: Node3D, cache_key: String = "") -> void:
	var nl := root_node.name.to_lower()
	var needs_trimesh := ("shop" in nl or "maria" in nl or "seven" in nl or "lenta" in nl or "sto" in nl or "garage" in nl or "yarche" in nl or "grilnitsa" in nl or "newbridgespan" in nl or "arch" in nl or "silikonbase" in nl)
	if not needs_trimesh and cache_key != "" and _glb_aabb_cache.has(cache_key):
		var cached: Dictionary = _glb_aabb_cache[cache_key]
		if bool(cached.get("has_col", false)): return
		var ca: AABB = cached.get("aabb", AABB())
		if bool(cached.get("has_aabb", false)) and ca.size.x > 0.05 and ca.size.y > 0.05 and ca.size.z > 0.05:
			_attach_box_collider(root_node, ca)
		return

	var meshes: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root_node]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is CollisionShape3D:
			if cache_key != "" and not needs_trimesh:
				_glb_aabb_cache[cache_key] = {"has_col": true, "has_aabb": false, "aabb": AABB()}
			return
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			meshes.append(n as MeshInstance3D)
		for c in n.get_children():
			stack.append(c)
	if meshes.is_empty(): return

	if needs_trimesh:
		for mi in meshes:
			mi.create_trimesh_collision()
			for c in mi.get_children():
				if c is StaticBody3D:
					(c as StaticBody3D).collision_layer = 1; (c as StaticBody3D).collision_mask = 0
		return

	var combined_aabb := AABB(); var has_aabb := false
	for mi in meshes:
		var local_aabb := mi.mesh.get_aabb()
		if local_aabb.size.length_squared() <= 0.0001: continue
		var rel_xf := Transform3D.IDENTITY; var cur: Node = mi
		while cur != null and cur != root_node:
			if cur is Node3D: rel_xf = (cur as Node3D).transform * rel_xf
			cur = cur.get_parent()
		var xformed := rel_xf * local_aabb
		if not has_aabb: combined_aabb = xformed; has_aabb = true
		else: combined_aabb = combined_aabb.merge(xformed)
	if cache_key != "":
		_glb_aabb_cache[cache_key] = {"has_col": false, "has_aabb": has_aabb, "aabb": combined_aabb}
	if has_aabb and combined_aabb.size.x > 0.05 and combined_aabb.size.y > 0.05 and combined_aabb.size.z > 0.05:
		_attach_box_collider(root_node, combined_aabb)


func _attach_box_collider(root_node: Node3D, aabb: AABB) -> void:
	var sb := StaticBody3D.new(); sb.name = "FastBoxCollider"; sb.collision_layer = 1; sb.collision_mask = 0
	var col := CollisionShape3D.new(); var bs := BoxShape3D.new()
	bs.size = aabb.size; col.shape = bs; col.position = aabb.get_center()
	sb.add_child(col); root_node.add_child(sb)


func create_static_box(nname: String, pos: Vector3, size: Vector3, mat: Material, parent: Node, add_visual: bool = true) -> StaticBody3D:
	var sb := StaticBody3D.new(); sb.name = nname; sb.collision_layer = 1; sb.collision_mask = 0; sb.position = pos
	var col := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = size; col.shape = bs; sb.add_child(col)
	if add_visual:
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size; mi.mesh = bm
		if mat != null: mi.material_override = mat
		if size.y <= 0.35: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sb.add_child(mi)
	parent.add_child(sb)
	return sb


func create_static_cylinder(nname: String, pos: Vector3, radius: float, height: float, mat: Material, parent: Node) -> StaticBody3D:
	var sb := StaticBody3D.new(); sb.name = nname; sb.collision_layer = 1; sb.collision_mask = 0; sb.position = pos
	var col := CollisionShape3D.new(); var cs := CylinderShape3D.new(); cs.radius = radius; cs.height = height; col.shape = cs; sb.add_child(col)
	var mi := MeshInstance3D.new(); var cm := CylinderMesh.new()
	cm.top_radius = radius; cm.bottom_radius = radius; cm.height = height; cm.radial_segments = 32; mi.mesh = cm
	if mat != null: mi.material_override = mat
	sb.add_child(mi); parent.add_child(sb)
	return sb


func create_box_mesh(nname: String, pos: Vector3, size: Vector3, mat: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = nname; mi.position = pos
	var bm := BoxMesh.new(); bm.size = size; mi.mesh = bm
	if mat != null: mi.material_override = mat
	if size.y <= 0.35: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


class _BoxBatchData extends RefCounted:
	var mat: Material = null
	var shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var origins: PackedVector3Array = PackedVector3Array()
	var sizes: PackedVector3Array = PackedVector3Array()
	var rx: PackedVector3Array = PackedVector3Array()
	var ry: PackedVector3Array = PackedVector3Array()
	var rz: PackedVector3Array = PackedVector3Array()
