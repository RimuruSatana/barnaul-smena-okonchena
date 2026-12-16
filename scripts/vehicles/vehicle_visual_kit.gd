extends RefCounted
## Единый набор визуальных хелперов для CarBase и TrafficCar (модели, колёса, покраска, тонировка, экипаж/водители).

const PATH_CAR_PAINT_SHADER := "res://assets/shaders/car_paint.gdshader"
const PATH_WHEEL_GLB := "res://assets/blender/veh_wheel.glb"
const PATH_HUMANOID_GLB := "res://assets/blender/humanoid_rig.glb"

static var _shared_paint_mats: Dictionary = {}


static func get_all_descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for c in node.get_children():
		result.append(c)
		result.append_array(get_all_descendants(c))
	return result


static func find_surface_index(mi: MeshInstance3D, keyword: String, fallback_idx: int) -> int:
	if mi == null or mi.mesh == null:
		return -1
	var surf_count := mi.mesh.get_surface_count()
	for i in surf_count:
		var mat := mi.mesh.surface_get_material(i)
		var mat_name := mat.resource_name.to_lower() if mat != null else ""
		var surf_name := str(mi.mesh.surface_get_name(i)).to_lower()
		if keyword in mat_name or keyword in surf_name:
			return i
	if fallback_idx >= 0 and fallback_idx < surf_count:
		return fallback_idx
	return -1


static func build_wheel_mesh_into(holder: Node3D, radius: float, flip_y_180: bool) -> void:
	if ResourceLoader.exists(PATH_WHEEL_GLB):
		var packed := load(PATH_WHEEL_GLB) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				if flip_y_180:
					inst.rotation_degrees.y = 180.0
				inst.scale = Vector3.ONE * clampf(radius / 0.35, 0.75, 1.55)
				holder.add_child(inst)
				return

	var tire := MeshInstance3D.new()
	tire.name = "Tire"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.22
	cyl.radial_segments = 16
	tire.mesh = cyl
	tire.rotation_degrees.z = 90.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11, 0.11, 0.12)
	mat.roughness = 0.85
	tire.material_override = mat
	holder.add_child(tire)

	var rim := MeshInstance3D.new()
	rim.name = "Rim"
	var rcyl := CylinderMesh.new()
	rcyl.top_radius = radius * 0.58
	rcyl.bottom_radius = radius * 0.58
	rcyl.height = 0.23
	rcyl.radial_segments = 12
	rim.mesh = rcyl
	rim.rotation_degrees.z = 90.0
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.7, 0.72, 0.75)
	rmat.metallic = 0.75
	rmat.roughness = 0.35
	rim.material_override = rmat
	holder.add_child(rim)


static func make_shared_paint_material(col: Color) -> Material:
	var ckey := col.to_html(false)
	if _shared_paint_mats.has(ckey):
		return _shared_paint_mats[ckey] as Material
	if ResourceLoader.exists(PATH_CAR_PAINT_SHADER):
		var sh := load(PATH_CAR_PAINT_SHADER) as Shader
		if sh != null:
			var smat := ShaderMaterial.new()
			smat.shader = sh
			var set_color := false
			for u in sh.get_shader_uniform_list():
				var uname: String = str(u.get("name", ""))
				if int(u.get("type", 0)) == TYPE_COLOR:
					var ul := uname.to_lower()
					if not set_color or "albedo" in ul or "paint" in ul or "base" in ul or "body" in ul:
						smat.set_shader_parameter(uname, col)
						set_color = true
			_shared_paint_mats[ckey] = smat
			return smat
	var std := StandardMaterial3D.new()
	std.albedo_color = col
	std.metallic = 0.45
	std.roughness = 0.24
	std.clearcoat_enabled = true
	std.clearcoat = 0.65
	std.clearcoat_roughness = 0.18
	_shared_paint_mats[ckey] = std
	return std


static func make_car_paint_material(col: Color, sample_target: MeshInstance3D = null) -> Material:
	if ResourceLoader.exists(PATH_CAR_PAINT_SHADER):
		var sh := load(PATH_CAR_PAINT_SHADER) as Shader
		if sh != null:
			var sh_mat := ShaderMaterial.new()
			sh_mat.shader = sh
			sh_mat.set_shader_parameter("paint_color", col)
			return sh_mat
	var base_mat: Material = sample_target.get_active_material(0) if is_instance_valid(sample_target) else null
	var sm: StandardMaterial3D = base_mat.duplicate() as StandardMaterial3D if base_mat is StandardMaterial3D else StandardMaterial3D.new()
	sm.albedo_color = col
	sm.clearcoat_enabled = true
	sm.roughness = 0.25
	sm.metallic = 0.4
	return sm


static func apply_paint_to_meshes(targets: Array[MeshInstance3D], spoiler_node: Node3D, col: Color, has_damage: bool) -> void:
	if targets.is_empty():
		return
	var paint_mat := make_car_paint_material(col, targets[0])
	for mi in targets:
		var idx := find_surface_index(mi, "paint", -1 if has_damage else 0)
		if idx >= 0:
			mi.set_surface_override_material(idx, paint_mat)
	if is_instance_valid(spoiler_node) and spoiler_node is MeshInstance3D:
		var smi := spoiler_node as MeshInstance3D
		var sidx := find_surface_index(smi, "paint", -1)
		if sidx >= 0:
			smi.set_surface_override_material(sidx, paint_mat)


static func apply_glass_alpha(targets: Array[MeshInstance3D], albedo: Color, roughness: float, metallic: float = 0.0) -> void:
	if targets.is_empty():
		return
	var sm: StandardMaterial3D = null
	for mi in targets:
		var idx := find_surface_index(mi, "glass", -1)
		if idx < 0:
			continue
		if sm == null:
			var mat := mi.get_active_material(idx)
			sm = mat.duplicate() as StandardMaterial3D if mat is StandardMaterial3D else StandardMaterial3D.new()
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.albedo_color = albedo
			sm.roughness = roughness
			if metallic > 0.0:
				sm.metallic = metallic
		mi.set_surface_override_material(idx, sm)


static func apply_alloys_to_wheels(wheel_nodes: Array[Node3D], alloys: bool, mat_cache: Dictionary) -> void:
	if not mat_cache.has("alloy_rim"):
		var ar := StandardMaterial3D.new()
		ar.albedo_color = Color(0.88, 0.90, 0.94); ar.metallic = 0.96; ar.roughness = 0.14
		var sr := StandardMaterial3D.new()
		sr.albedo_color = Color(0.28, 0.29, 0.31); sr.metallic = 0.55; sr.roughness = 0.52
		var ah := StandardMaterial3D.new()
		ah.albedo_color = Color(0.72, 0.74, 0.78); ah.metallic = 0.90; ah.roughness = 0.20
		var sh := StandardMaterial3D.new()
		sh.albedo_color = Color(0.16, 0.16, 0.18); sh.metallic = 0.45; sh.roughness = 0.55
		mat_cache["alloy_rim"] = ar
		mat_cache["steel_rim"] = sr
		mat_cache["alloy_hub"] = ah
		mat_cache["steel_hub"] = sh

	var rim_mat: Material = mat_cache["alloy_rim"] if alloys else mat_cache["steel_rim"]
	var hub_mat: Material = mat_cache["alloy_hub"] if alloys else mat_cache["steel_hub"]
	for wnode in wheel_nodes:
		if not is_instance_valid(wnode):
			continue
		var candidates: Array[Node] = [wnode]
		candidates.append_array(get_all_descendants(wnode))
		for n in candidates:
			if not (n is MeshInstance3D):
				continue
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var surf_cnt := mi.mesh.get_surface_count()
			if surf_cnt >= 2:
				mi.set_surface_override_material(1, rim_mat)
				if surf_cnt >= 3:
					mi.set_surface_override_material(2, hub_mat)
			elif "rim" in mi.name.to_lower():
				mi.set_surface_override_material(0, rim_mat)


static func tint_humanoid_uniform(node: Node, jacket_col: Color, pants_col: Color, shirt_col: Color, vis_end: float = -1.0) -> void:
	var jacket_mat := StandardMaterial3D.new()
	jacket_mat.albedo_color = jacket_col; jacket_mat.roughness = 0.78
	var pants_mat := StandardMaterial3D.new()
	pants_mat.albedo_color = pants_col; pants_mat.roughness = 0.84
	var shirt_mat := StandardMaterial3D.new()
	shirt_mat.albedo_color = shirt_col; shirt_mat.roughness = 0.75
	for mi_v in node.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_v as MeshInstance3D
		if mi == null:
			continue
		if vis_end > 0.0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = vis_end
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var sname: String = (mi.mesh as ArrayMesh).surface_get_name(s).to_lower() if mi.mesh is ArrayMesh else ""
			if s == 1 or "jacket" in sname:
				mi.set_surface_override_material(s, jacket_mat)
			elif s == 2 or "pants" in sname:
				mi.set_surface_override_material(s, pants_mat)
			elif s == 4 or "shirt" in sname:
				mi.set_surface_override_material(s, shirt_mat)


static func find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := find_animation_player(c)
		if found != null:
			return found
	return null


static func play_seated_anim(hum: Node, candidates: Array[String], disable_process: bool = false) -> AnimationPlayer:
	var ap := find_animation_player(hum)
	if ap == null:
		return null
	var anim_list := ap.get_animation_list()
	if not anim_list.is_empty():
		var played := false
		for cand in candidates:
			if ap.has_animation(cand):
				ap.play(cand)
				played = true
				break
			var cl := cand.to_lower()
			for aname in anim_list:
				if cl in String(aname).to_lower():
					ap.play(aname)
					played = true
					break
			if played:
				break
		if not played:
			ap.play(anim_list[0])
		ap.advance(0.08)
	ap.active = false
	if disable_process:
		ap.process_mode = Node.PROCESS_MODE_DISABLED
	return ap


static func build_car_particles(col: Color, amount: int, lifetime: float, radius: float, emissive: bool = false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0, 1, 0)
	proc.spread = 32.0
	proc.initial_velocity_min = 1.4
	proc.initial_velocity_max = 3.2
	proc.gravity = Vector3(0, 2.2, 0)
	p.process_material = proc
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emissive:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.6
	mesh.material = mat
	p.draw_pass_1 = mesh
	return p


static func setup_car_base_visual(car: VehicleBody3D, damage_script: GDScript) -> Dictionary:
	var vis := car.get_node_or_null("VisualRoot") as Node3D
	if vis == null:
		vis = Node3D.new(); vis.name = "VisualRoot"; car.add_child(vis)
	var out := {"visual_root": vis, "model_root": null, "body_mesh": null, "door_fl": null, "spoiler": null, "steering_wheel": null, "lightbar": null, "red_lamp": null, "blue_lamp": null, "damage": null}
	var mpath := str(car.veh_model_path)
	if ResourceLoader.exists(mpath):
		var packed := load(mpath) as PackedScene
		if packed != null:
			var mroot := packed.instantiate() as Node3D
			if mroot != null:
				mroot.rotation_degrees.y = float(car.model_yaw_offset_deg)
				vis.add_child(mroot)
				out["model_root"] = mroot
				for node in get_all_descendants(mroot):
					if node is MeshInstance3D:
						var m := node as MeshInstance3D; var ln := m.name.to_lower()
						if ln == "body" or (out["body_mesh"] == null and "body" in ln): out["body_mesh"] = m
						elif "redlamp" in ln: out["red_lamp"] = m
						elif "bluelamp" in ln: out["blue_lamp"] = m
					if node is Node3D:
						var n3 := node as Node3D; var ln := n3.name.to_lower()
						if ln == "door_fl" or "door_fl" in ln: out["door_fl"] = n3; n3.rotation = Vector3.ZERO
						elif ln == "spoiler" or "spoiler" in ln: out["spoiler"] = n3; n3.visible = false
						elif ln == "steeringwheel" or "steeringwheel" in ln: out["steering_wheel"] = n3
						elif ln == "lightbar" or "lightbar" in ln: out["lightbar"] = n3
				out["damage"] = damage_script.new(mroot)
				return out

	var cid := str(car.car_id)
	var dims := Vector3(2.25, 1.65, 5.6) if cid == "omon" else (Vector3(2.05, 1.35, 5.1) if cid == "gazelle" else (Vector3(1.92, 0.92, 4.4) if cid == "suv" else Vector3(1.75, 0.72, 4.1)))
	var body := MeshInstance3D.new(); body.name = "Body"
	var box := BoxMesh.new(); box.size = dims; body.mesh = box
	body.position = Vector3(0.0, 0.65 + dims.y * 0.35, 0.0)
	var pm := StandardMaterial3D.new(); pm.albedo_color = car.default_paint_color; pm.roughness = 0.32; pm.metallic = 0.25
	body.set_surface_override_material(0, pm); vis.add_child(body); out["body_mesh"] = body
	var cab := MeshInstance3D.new(); cab.name = "Cabin"
	var cbox := BoxMesh.new(); cbox.size = Vector3(dims.x * 0.86, 0.56, dims.z * 0.52); cab.mesh = cbox
	cab.position = Vector3(0.0, body.position.y + dims.y * 0.5 + 0.24, -0.15)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.15, 0.22, 0.28, 0.72); gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cab.material_override = gm; vis.add_child(cab)
	var sp := MeshInstance3D.new(); sp.name = "Spoiler"
	var sbox := BoxMesh.new(); sbox.size = Vector3(dims.x * 0.82, 0.08, 0.26); sp.mesh = sbox
	sp.position = Vector3(0.0, body.position.y + dims.y * 0.5 + 0.14, -dims.z * 0.44); sp.visible = false
	vis.add_child(sp); out["spoiler"] = sp
	return out
