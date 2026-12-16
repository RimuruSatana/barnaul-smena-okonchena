class_name BarnaulChunkBatcher
extends RefCounted
## Пространственный чанк-батчер 400x400 м для Барнаула 3.0.
## Объединяет массовые здания и пропсы в MultiMeshInstance3D по чанкам,
## создаёт лёгкие StaticBody3D-коллизии и BoxOccluder3D для стабильных 60+ FPS.

const CHUNK_SIZE := 120.0
const PROP_CHUNK_SIZE := 240.0

var _world: Node3D
var _buildings_root: Node3D
var _props_root: Node3D
var _native_engine: RefCounted
var _load_scene_cb: Callable
var _collect_meshes_cb: Callable

class _ChunkBucket extends RefCounted:
	var cx: int
	var cz: int
	var path: String
	var pos := PackedVector3Array()
	var yaw := PackedFloat32Array()
	var scale := PackedFloat32Array()

	func _init(p_cx: int, p_cz: int, p_path: String) -> void:
		cx = p_cx
		cz = p_cz
		path = p_path


var _template_cache: Dictionary = {} # glb_path -> {"meshes": Array[Dictionary], "aabb": AABB, "has_aabb": bool}
var _building_chunks: Dictionary = {} # "cx_cz|path" -> _ChunkBucket
var _prop_chunks: Dictionary = {} # "cx_cz|path" -> _ChunkBucket

var total_chunked_buildings: int = 0
var total_chunked_props: int = 0
var chunked_building_records: Array[Dictionary] = [] # [{"pos": Vector3, "yaw": float, "path": String, "has_col": bool}]
var chunked_prop_records: Array[Dictionary] = [] # [{"pos": Vector3, "yaw": float, "path": String}]
var opt_building_entries: Array[Dictionary] = []
var opt_prop_meshes: Array[GeometryInstance3D] = []
var _occ_vertices := PackedVector3Array()
var _occ_indices := PackedInt32Array()
var _lod1_shared_box := BoxMesh.new()
var _shadow_shared_box := BoxMesh.new()


func setup(world: Node3D, buildings_root: Node3D, props_root: Node3D, native_engine: RefCounted, load_scene_cb: Callable, collect_meshes_cb: Callable) -> void:
	_world = world
	_buildings_root = buildings_root
	_props_root = props_root
	_native_engine = native_engine
	_load_scene_cb = load_scene_cb
	_collect_meshes_cb = collect_meshes_cb
	_occ_vertices.clear()
	_occ_indices.clear()
	_lod1_shared_box.size = Vector3.ONE
	_shadow_shared_box.size = Vector3.ONE


func _chunk_coords(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / CHUNK_SIZE)), int(floor(pos.z / CHUNK_SIZE)))


func _chunk_origin(cx: int, cz: int) -> Vector3:
	return Vector3((float(cx) + 0.5) * CHUNK_SIZE, 0.0, (float(cz) + 0.5) * CHUNK_SIZE)


func _prop_chunk_coords(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / PROP_CHUNK_SIZE)), int(floor(pos.z / PROP_CHUNK_SIZE)))


func _prop_chunk_origin(cx: int, cz: int) -> Vector3:
	return Vector3((float(cx) + 0.5) * PROP_CHUNK_SIZE, 0.0, (float(cz) + 0.5) * PROP_CHUNK_SIZE)


func add_occluder_box(world_aabb: AABB) -> void:
	var sz := world_aabb.size
	if sz.y < 9.0 or sz.x < 7.5 or sz.z < 7.5:
		return
	var shrink := Vector3(maxf(sz.x - 1.6, 2.0), maxf(sz.y - 1.4, 4.0), maxf(sz.z - 1.6, 2.0))
	var c := world_aabb.get_center()
	_append_occluder_xform(Transform3D(Basis.IDENTITY, c), shrink)


func _append_occluder_xform(xf: Transform3D, half_double_size: Vector3) -> void:
	var hx := half_double_size.x * 0.5
	var hy := half_double_size.y * 0.5
	var hz := half_double_size.z * 0.5
	var base := _occ_vertices.size()
	var corners: Array[Vector3] = [
		Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz),
		Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz),
	]
	for p in corners:
		_occ_vertices.append(xf * p)
	# 12 triangles (36 indices) forming closed box
	var idx_tpl: Array[int] = [
		0, 2, 1, 0, 3, 2,
		4, 5, 6, 4, 6, 7,
		0, 1, 5, 0, 5, 4,
		1, 2, 6, 1, 6, 5,
		2, 3, 7, 2, 7, 6,
		3, 0, 4, 3, 4, 7,
	]
	for k in idx_tpl:
		_occ_indices.append(base + k)


func flush_occluders(occluders_root: Node3D) -> void:
	if not is_instance_valid(occluders_root) or _occ_vertices.is_empty():
		return
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(_occ_vertices, _occ_indices)
	var inst := OccluderInstance3D.new()
	inst.name = "AllBuildingsOccluder"
	inst.occluder = occ
	occluders_root.add_child(inst)


func is_trimesh_only_building(glb_path: String) -> bool:
	return (
		"stalinka_arch" in glb_path
		or "bld_sto" in glb_path
		or "shop_" in glb_path
		or "cheese_college" in glb_path
		or "barnaulmash" in glb_path
		or "villa_silicon" in glb_path
		or "police_station" in glb_path
		or "hospital" in glb_path
		or "tsum" in glb_path
		or "dom_shpil" in glb_path
		or "rechnoy" in glb_path
		or "mall_galaxy" in glb_path
		or "airport_terminal" in glb_path
		or "nagorny_" in glb_path
	)


func queue_building(glb_path: String, pos: Vector3, yaw_deg: float, scale_factor: float = 1.0) -> void:
	var cc := _chunk_coords(pos)
	var key := "%d_%d|%s" % [cc.x, cc.y, glb_path]
	var bucket: _ChunkBucket
	if _building_chunks.has(key):
		bucket = _building_chunks[key] as _ChunkBucket
	else:
		bucket = _ChunkBucket.new(cc.x, cc.y, glb_path)
		_building_chunks[key] = bucket
	bucket.pos.append(pos)
	bucket.yaw.append(deg_to_rad(yaw_deg))
	bucket.scale.append(scale_factor)
	total_chunked_buildings += 1
	chunked_building_records.append({"pos": pos, "yaw": yaw_deg, "path": glb_path, "has_col": true})


func queue_prop(glb_path: String, pos: Vector3, yaw_deg: float, scale_factor: float = 1.0) -> void:
	var cc := _prop_chunk_coords(pos)
	var key := "%d_%d|%s" % [cc.x, cc.y, glb_path]
	var bucket: _ChunkBucket
	if _prop_chunks.has(key):
		bucket = _prop_chunks[key] as _ChunkBucket
	else:
		bucket = _ChunkBucket.new(cc.x, cc.y, glb_path)
		_prop_chunks[key] = bucket
	bucket.pos.append(pos)
	bucket.yaw.append(deg_to_rad(yaw_deg))
	bucket.scale.append(scale_factor)
	total_chunked_props += 1
	chunked_prop_records.append({"pos": pos, "yaw": yaw_deg, "path": glb_path})


func flush_all(_occluders_root: Node3D) -> void:
	_flush_buildings()
	_flush_props()


func _get_template(glb_path: String) -> Dictionary:
	if _template_cache.has(glb_path):
		return _template_cache[glb_path] as Dictionary
	var packed := _load_scene_cb.call(glb_path) as PackedScene if _load_scene_cb.is_valid() else (load(glb_path) as PackedScene)
	if packed == null:
		_template_cache[glb_path] = {}
		return {}
	var temp := packed.instantiate() as Node3D
	if temp == null:
		_template_cache[glb_path] = {}
		return {}

	var raw_entries: Array[Dictionary] = []
	_collect_meshes_direct(temp, Transform3D.IDENTITY, raw_entries)

	var prepared: Array[Dictionary] = []
	var combined_aabb := AABB()
	var has_aabb := false
	var wall_col := Color(0.72, 0.70, 0.66)
	var roof_col := Color(0.24, 0.25, 0.28)
	var got_col := false
	var got_roof := false

	var merge_surfaces := raw_entries.size() > 1 and ("veh_" in glb_path or "prop_" in glb_path)
	var merged_buckets: Dictionary = {} # mat_key -> {"mat": Material, "st": SurfaceTool}

	for entry in raw_entries:
		var src_mi: MeshInstance3D = entry["mi"]
		var rel_xf: Transform3D = entry["xf"]
		var src_mesh: Mesh = src_mi.mesh
		if src_mesh == null:
			continue
		var local_aabb := src_mesh.get_aabb()
		if local_aabb.size.length_squared() > 0.01:
			var xformed := rel_xf * local_aabb
			if not has_aabb:
				combined_aabb = xformed
				has_aabb = true
			else:
				combined_aabb = combined_aabb.merge(xformed)

		if merge_surfaces:
			for s in range(src_mesh.get_surface_count()):
				if src_mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
					continue
				var mat: Material = src_mi.get_surface_override_material(s)
				if mat == null and src_mi.material_override != null:
					mat = src_mi.material_override
				if mat == null:
					mat = src_mesh.surface_get_material(s)
				var mkey := "none"
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					mkey = "%s_%.2f_%.2f_%d" % [bm.albedo_color.to_html(true), bm.roughness, bm.metallic, 1 if bm.emission_enabled else 0]
				elif mat != null:
					mkey = str(mat.get_instance_id())
				if not merged_buckets.has(mkey):
					var st_m := SurfaceTool.new()
					st_m.begin(Mesh.PRIMITIVE_TRIANGLES)
					merged_buckets[mkey] = {"mat": mat, "st": st_m}
				(merged_buckets[mkey]["st"] as SurfaceTool).append_from(src_mesh, s, rel_xf)
			continue

		var mesh_copy := src_mesh.duplicate() as Mesh
		for s in range(mesh_copy.get_surface_count()):
			var mat: Material = src_mi.get_surface_override_material(s)
			if mat == null and src_mi.material_override != null:
				mat = src_mi.material_override
			if mat != null:
				mesh_copy.surface_set_material(s, mat)
			var active_m: Material = mat if mat != null else mesh_copy.surface_get_material(s)
			if active_m is BaseMaterial3D:
				var mname := active_m.resource_name.to_lower()
				var col_m := (active_m as BaseMaterial3D).albedo_color
				if not got_col and ("wall" in mname or s == 0):
					wall_col = col_m
					got_col = true
				elif not got_roof and ("roof" in mname or s == 1):
					roof_col = col_m
					got_roof = true
		prepared.append({
			"mesh": mesh_copy,
			"xf": rel_xf,
			"small": local_aabb.size.length() < 4.5,
		})

	if merge_surfaces and not merged_buckets.is_empty():
		var combined_mesh := ArrayMesh.new()
		for mkey in merged_buckets.keys():
			var bk: Dictionary = merged_buckets[mkey]
			var st_m: SurfaceTool = bk["st"]
			st_m.commit(combined_mesh)
			if bk["mat"] != null and combined_mesh.get_surface_count() > 0:
				combined_mesh.surface_set_material(combined_mesh.get_surface_count() - 1, bk["mat"] as Material)
		if combined_mesh.get_surface_count() > 0:
			prepared.append({"mesh": combined_mesh, "xf": Transform3D.IDENTITY, "small": false})

	temp.free()

	var lod1_mesh: Mesh = null
	var lod1_mat: Material = null
	if has_aabb and combined_aabb.size.x > 0.2 and combined_aabb.size.y > 0.2 and combined_aabb.size.z > 0.2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var bm_wall := BoxMesh.new()
		bm_wall.size = combined_aabb.size
		st.append_from(bm_wall, 0, Transform3D(Basis.IDENTITY, combined_aabb.get_center()))
		lod1_mesh = st.commit()
		var lod1_sh := load("res://assets/shaders/building_lod1.gdshader") as Shader if ResourceLoader.exists("res://assets/shaders/building_lod1.gdshader") else null
		if lod1_sh != null:
			var sm_lod := ShaderMaterial.new()
			sm_lod.shader = lod1_sh
			sm_lod.set_shader_parameter("wall_color", wall_col)
			sm_lod.set_shader_parameter("roof_color", roof_col)
			lod1_mat = sm_lod
		else:
			var std_lod := StandardMaterial3D.new()
			std_lod.albedo_color = wall_col
			std_lod.roughness = 0.88
			lod1_mat = std_lod

	var res := {
		"meshes": prepared,
		"aabb": combined_aabb,
		"has_aabb": has_aabb,
		"lod1_mesh": lod1_mesh,
		"lod1_mat": lod1_mat,
	}
	_template_cache[glb_path] = res
	return res


func _collect_meshes_direct(node: Node, parent_xf: Transform3D, out: Array[Dictionary]) -> void:
	var cur_xf := parent_xf
	if node is Node3D and node.get_parent() != null:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append({"mi": node as MeshInstance3D, "xf": cur_xf})
	for c in node.get_children():
		_collect_meshes_direct(c, cur_xf, out)


func _build_multimesh_local(pos_arr: PackedVector3Array, yaw_arr: PackedFloat32Array, scale_arr: PackedFloat32Array, rel_xf: Transform3D, mesh_copy: Mesh, origin: Vector3) -> MultiMesh:
	var count := pos_arr.size()
	var local_pos := PackedVector3Array()
	local_pos.resize(count)
	for i in range(count):
		local_pos[i] = pos_arr[i] - origin
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = count
	mm.mesh = mesh_copy
	var use_native := (_native_engine != null and DisplayServer.get_name() != "headless")
	if use_native:
		var buf := _native_engine.call("pack_prop_multimesh_buffer", local_pos, yaw_arr, scale_arr, rel_xf) as PackedFloat32Array
		if buf.size() == count * 12:
			mm.set_buffer(buf)
			return mm
	for i in range(count):
		var xf := Transform3D(Basis(Vector3.UP, yaw_arr[i]).scaled(Vector3.ONE * scale_arr[i]), local_pos[i])
		mm.set_instance_transform(i, xf * rel_xf)
	return mm


func _flush_buildings() -> void:
	var chunk_bodies: Dictionary = {} # "cx_cz" -> StaticBody3D

	for key_v in _building_chunks.keys():
		var bucket := _building_chunks[key_v] as _ChunkBucket
		var cx: int = bucket.cx
		var cz: int = bucket.cz
		var path: String = bucket.path
		var pos_arr := bucket.pos
		var yaw_arr := bucket.yaw
		var scale_arr := bucket.scale
		var count := pos_arr.size()
		if count == 0:
			continue

		var tpl := _get_template(path)
		if tpl.is_empty():
			continue
		var meshes: Array = tpl["meshes"]
		var bname := path.get_file().get_basename()
		var c_origin := _prop_chunk_origin(cx, cz)

		# LOD0: Детальный меш (тени рисует лёгкий 12-три ShadowProxy ниже!)
		for mi_idx in range(meshes.size()):
			var entry: Dictionary = meshes[mi_idx]
			var mm := _build_multimesh_local(pos_arr, yaw_arr, scale_arr, entry["xf"] as Transform3D, entry["mesh"] as Mesh, c_origin)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "ChunkBld_%d_%d_%s_%d" % [cx, cz, bname, mi_idx]
			mmi.position = c_origin
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var is_small := bool(entry.get("small", false))
			_buildings_root.add_child(mmi)
			opt_building_entries.append({
				"mesh": mmi,
				"landmark": false,
				"small": is_small,
				"lod": 0,
			})

		var has_aabb := bool(tpl.get("has_aabb", false))
		var aabb: AABB = tpl.get("aabb", AABB())
		if has_aabb and aabb.size.x > 0.2 and aabb.size.y > 0.2 and aabb.size.z > 0.2:
			var center_off := aabb.get_center()

			# LOD1: Ультралёгкий силуэт здания (12 треугольников)
			var lod1_mesh := tpl.get("lod1_mesh") as Mesh
			if lod1_mesh != null:
				var mm_lod1 := _build_multimesh_local(pos_arr, yaw_arr, scale_arr, Transform3D.IDENTITY, lod1_mesh, c_origin)
				var mmi_lod1 := MultiMeshInstance3D.new()
				mmi_lod1.name = "ChunkLod1_%d_%d_%s" % [cx, cz, bname]
				mmi_lod1.position = c_origin
				mmi_lod1.multimesh = mm_lod1
				mmi_lod1.material_override = tpl.get("lod1_mat") as Material
				mmi_lod1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_buildings_root.add_child(mmi_lod1)
				opt_building_entries.append({
					"mesh": mmi_lod1,
					"landmark": false,
					"small": false,
					"lod": 1,
				})

			# ShadowProxy: 12-три BoxMesh только для каскада теней солнца
			var mm_sh := MultiMesh.new()
			mm_sh.transform_format = MultiMesh.TRANSFORM_3D
			mm_sh.instance_count = count
			mm_sh.mesh = _shadow_shared_box
			var sh_origins := PackedVector3Array()
			var sh_sizes := PackedVector3Array()
			sh_origins.resize(count)
			sh_sizes.resize(count)
			for i in range(count):
				var b_rot := Basis(Vector3.UP, yaw_arr[i])
				sh_origins[i] = (pos_arr[i] - c_origin) + b_rot * (center_off * scale_arr[i])
				sh_sizes[i] = aabb.size * scale_arr[i]
			var used_native_sh := false
			if _native_engine != null and DisplayServer.get_name() != "headless":
				var sh_buf := _native_engine.call("pack_lod_box_buffer", sh_origins, sh_sizes, yaw_arr) as PackedFloat32Array
				if sh_buf.size() == count * 12:
					mm_sh.set_buffer(sh_buf)
					used_native_sh = true
			if not used_native_sh:
				for i in range(count):
					var xfs := Transform3D(Basis(Vector3.UP, yaw_arr[i]) * Basis.from_scale(sh_sizes[i]), sh_origins[i])
					mm_sh.set_instance_transform(i, xfs)
			var mmi_sh := MultiMeshInstance3D.new()
			mmi_sh.name = "ChunkShadow_%d_%d_%s" % [cx, cz, bname]
			mmi_sh.position = c_origin
			mmi_sh.multimesh = mm_sh
			mmi_sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			_buildings_root.add_child(mmi_sh)
			opt_building_entries.append({
				"mesh": mmi_sh,
				"landmark": false,
				"small": false,
				"lod": 2,
			})

			# Единый StaticBody3D коллизий на чанк + добавление боксов в общий ArrayOccluder3D
			var chunk_id := "%d_%d" % [cx, cz]
			var sb: StaticBody3D
			if chunk_bodies.has(chunk_id):
				sb = chunk_bodies[chunk_id] as StaticBody3D
			else:
				sb = StaticBody3D.new()
				sb.name = "ChunkCol_%s" % chunk_id
				sb.collision_layer = 1
				sb.collision_mask = 0
				_buildings_root.add_child(sb)
				chunk_bodies[chunk_id] = sb

			var shapes_by_scale: Dictionary = {}
			var can_occ := aabb.size.y >= 9.0 and aabb.size.x >= 7.5 and aabb.size.z >= 7.5
			var occ_shrink := Vector3(maxf(aabb.size.x - 1.6, 2.0), maxf(aabb.size.y - 1.4, 4.0), maxf(aabb.size.z - 1.6, 2.0))

			for i in range(count):
				var s_val := scale_arr[i]
				var s_key := int(round(s_val * 100.0))
				var box_shape: BoxShape3D
				if shapes_by_scale.has(s_key):
					box_shape = shapes_by_scale[s_key] as BoxShape3D
				else:
					box_shape = BoxShape3D.new()
					box_shape.size = aabb.size * (float(s_key) / 100.0)
					shapes_by_scale[s_key] = box_shape
				var b_rot := Basis(Vector3.UP, yaw_arr[i])
				var xf := Transform3D(b_rot, pos_arr[i] + b_rot * (center_off * s_val))
				var col := CollisionShape3D.new()
				col.shape = box_shape
				col.transform = xf
				sb.add_child(col)

				if can_occ:
					_append_occluder_xform(xf, occ_shrink * s_val)


func _flush_props() -> void:
	var collider_specs := {
		BarnaulWorldConstants.PATH_BIRCH:            {"type": "cyl", "r": 0.25, "h": 4.0},
		BarnaulWorldConstants.PATH_PINE:             {"type": "cyl", "r": 0.30, "h": 4.5},
		BarnaulWorldConstants.PATH_LAMP:             {"type": "cyl", "r": 0.16, "h": 4.8},
		BarnaulWorldConstants.PATH_POWER_POLE:       {"type": "cyl", "r": 0.22, "h": 6.0},
		BarnaulWorldConstants.PATH_TRAFFIC_LIGHT:    {"type": "cyl", "r": 0.16, "h": 4.5},
		BarnaulWorldConstants.PATH_BENCH:            {"type": "box", "sz": Vector3(1.76, 0.85, 0.55)},
		BarnaulWorldConstants.PATH_DUMPSTER:         {"type": "box", "sz": Vector3(1.32, 1.25, 1.14)},
		BarnaulWorldConstants.PATH_FENCE_PO2:        {"type": "box", "sz": Vector3(4.0, 2.6, 0.28)},
		BarnaulWorldConstants.PATH_YARD_FENCE:       {"type": "box", "sz": Vector3(3.0, 0.85, 0.16)},
		BarnaulWorldConstants.PATH_PLAYGROUND:       {"type": "box", "sz": Vector3(5.0, 2.4, 3.6)},
		BarnaulWorldConstants.PATH_COURTYARD_SPORTS: {"type": "box", "sz": Vector3(16.0, 2.8, 10.2)},
	}

	var chunk_bodies: Dictionary = {}
	for key_v in _prop_chunks.keys():
		var bucket := _prop_chunks[key_v] as _ChunkBucket
		var cx: int = bucket.cx
		var cz: int = bucket.cz
		var path: String = bucket.path
		var pos_arr := bucket.pos
		var yaw_arr := bucket.yaw
		var scale_arr := bucket.scale
		var count := pos_arr.size()
		if count == 0:
			continue

		var tpl := _get_template(path)
		if tpl.is_empty():
			continue
		var meshes: Array = tpl["meshes"]
		var bname := path.get_file().get_basename()
		var c_origin := _prop_chunk_origin(cx, cz)

		for mi_idx in range(meshes.size()):
			var entry: Dictionary = meshes[mi_idx]
			var mm := _build_multimesh_local(pos_arr, yaw_arr, scale_arr, entry["xf"] as Transform3D, entry["mesh"] as Mesh, c_origin)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "ChunkProp_%d_%d_%s_%d" % [cx, cz, bname, mi_idx]
			mmi.position = c_origin
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_props_root.add_child(mmi)
			opt_prop_meshes.append(mmi)

		# Коллизии пропсов (PATH_ROAD_FENCE не дублируем — для заборов уже есть объединённые RoadFenceCol_*)
		if path == BarnaulWorldConstants.PATH_YARD_ARCH:
			var sb := _get_or_create_prop_body(cx, cz, chunk_bodies)
			var pillar_shape := BoxShape3D.new()
			pillar_shape.size = Vector3(0.75, 5.6, 1.0)
			for i in range(count):
				var b_rot := Basis(Vector3.UP, yaw_arr[i])
				for sx: float in [-3.45, 3.45]:
					var col := CollisionShape3D.new()
					col.shape = pillar_shape
					col.transform = Transform3D(b_rot, pos_arr[i] + b_rot * Vector3(sx, 2.8, 0.0))
					sb.add_child(col)
			continue

		var col_spec: Dictionary = collider_specs.get(path, {})
		if col_spec.is_empty() and "veh_" in path:
			col_spec = {"type": "box", "sz": Vector3(1.85, 1.40, 4.2)}
		if not col_spec.is_empty():
			var sb := _get_or_create_prop_body(cx, cz, chunk_bodies)
			var shape: Shape3D
			var y_center := 0.0
			if str(col_spec.get("type", "")) == "cyl":
				var cs := CylinderShape3D.new()
				cs.radius = float(col_spec["r"])
				cs.height = float(col_spec["h"])
				shape = cs
				y_center = cs.height * 0.5
			else:
				var bs := BoxShape3D.new()
				bs.size = col_spec["sz"]
				shape = bs
				y_center = bs.size.y * 0.5

			var always_collide := ("veh_" in path) or (path == BarnaulWorldConstants.PATH_PLAYGROUND) or (path == BarnaulWorldConstants.PATH_COURTYARD_SPORTS) or (path == BarnaulWorldConstants.PATH_FENCE_PO2) or (path == BarnaulWorldConstants.PATH_YARD_FENCE)
			for i in range(count):
				var p3 := pos_arr[i]
				if not always_collide and BarnaulMapLayout.distance_to_nearest_road(Vector2(p3.x, p3.z)) > 28.0:
					continue
				var col := CollisionShape3D.new()
				col.shape = shape
				var basis_only := Basis(Vector3.UP, yaw_arr[i])
				col.transform = Transform3D(basis_only, p3 + basis_only * Vector3(0.0, y_center, 0.0))
				sb.add_child(col)


func _get_or_create_prop_body(cx: int, cz: int, chunk_bodies: Dictionary) -> StaticBody3D:
	var chunk_id := "%d_%d" % [cx, cz]
	if chunk_bodies.has(chunk_id):
		return chunk_bodies[chunk_id] as StaticBody3D
	var sb := StaticBody3D.new()
	sb.name = "PropCol_%s" % chunk_id
	sb.collision_layer = 1
	sb.collision_mask = 0
	_props_root.add_child(sb)
	chunk_bodies[chunk_id] = sb
	return sb
