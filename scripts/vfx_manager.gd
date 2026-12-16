class_name VfxManager
extends Node3D
## Менеджер визуальных эффектов (калиберные вспышки, дымок, трассеры, попадания со звуком,
## пул 3D-гильз с физикой отскока, падающие пустые магазины, взрывы).

const SHELL_POOL_SIZE: int = 36
const MAG_POOL_SIZE: int = 12
const SKIDMARK_POOL_SIZE: int = 260

var _shared_spark_mat: StandardMaterial3D
var _shared_blood_mat: StandardMaterial3D
var _shared_dust_mat: StandardMaterial3D
var _shared_smoke_mat: StandardMaterial3D
var _shared_brass_mat: StandardMaterial3D
var _shared_rifle_brass_mat: StandardMaterial3D
var _shared_shell_red_mat: StandardMaterial3D
var _shared_bakelite_mat: StandardMaterial3D
var _shared_gunmetal_mat: StandardMaterial3D
var _shared_brass_mesh: CylinderMesh
var _shared_pm_shell_mesh: CylinderMesh
var _shared_ak_shell_mesh: CylinderMesh
var _shared_shotgun_shell_mesh: CylinderMesh
var _shared_shotgun_rim_mesh: CylinderMesh

var _shell_pool: Array[_ShellCasing] = []
var _shell_pool_cursor: int = 0
var _shell_spawned_count: int = 0
var _mag_pool: Array[_DroppedMag] = []
var _mag_pool_cursor: int = 0
var _skid_mm_inst: MultiMeshInstance3D = null
var _skid_mm: MultiMesh = null
var _skid_cursor: int = 0
var _skid_emitted_count: int = 0
var _last_impact_sfx_ms: int = -1000


func _ready() -> void:
	if not is_in_group("vfx_manager"):
		add_to_group("vfx_manager")
	_init_shared_resources()
	_init_object_pools()


func get_shell_pool_stats() -> Dictionary:
	var active_cnt := 0
	for c in _shell_pool:
		if is_instance_valid(c) and c.active:
			active_cnt += 1
	return {
		"pool_size": _shell_pool.size(),
		"active_shells": active_cnt,
		"total_spawned": _shell_spawned_count,
	}


static func get_or_create(tree: SceneTree) -> VfxManager:
	if tree == null:
		return null
	var existing := tree.get_first_node_in_group("vfx_manager") as VfxManager
	if is_instance_valid(existing):
		return existing
	var mgr := VfxManager.new()
	mgr.name = "VfxManager"
	var target_parent: Node = tree.current_scene if tree.current_scene != null else tree.root
	target_parent.add_child(mgr)
	return mgr


func _init_shared_resources() -> void:
	_shared_spark_mat = StandardMaterial3D.new()
	_shared_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_spark_mat.albedo_color = Color(1.0, 0.72, 0.22, 1.0)
	_shared_spark_mat.emission_enabled = true
	_shared_spark_mat.emission = Color(1.0, 0.55, 0.12)
	_shared_spark_mat.emission_energy_multiplier = 3.5

	_shared_blood_mat = StandardMaterial3D.new()
	_shared_blood_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_blood_mat.albedo_color = Color(0.68, 0.04, 0.04, 0.95)
	_shared_blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_shared_dust_mat = StandardMaterial3D.new()
	_shared_dust_mat.albedo_color = Color(0.66, 0.63, 0.58, 0.72)
	_shared_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shared_dust_mat.roughness = 1.0

	_shared_smoke_mat = StandardMaterial3D.new()
	_shared_smoke_mat.albedo_color = Color(0.18, 0.18, 0.18, 0.85)
	_shared_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shared_smoke_mat.roughness = 1.0

	_shared_brass_mat = StandardMaterial3D.new()
	_shared_brass_mat.albedo_color = Color(0.90, 0.72, 0.25)
	_shared_brass_mat.metallic = 0.90
	_shared_brass_mat.roughness = 0.24

	_shared_rifle_brass_mat = StandardMaterial3D.new()
	_shared_rifle_brass_mat.albedo_color = Color(0.68, 0.58, 0.28)
	_shared_rifle_brass_mat.metallic = 0.85
	_shared_rifle_brass_mat.roughness = 0.30

	_shared_shell_red_mat = StandardMaterial3D.new()
	_shared_shell_red_mat.albedo_color = Color(0.78, 0.11, 0.09)
	_shared_shell_red_mat.roughness = 0.45

	_shared_bakelite_mat = StandardMaterial3D.new()
	_shared_bakelite_mat.albedo_color = Color(0.46, 0.19, 0.11)
	_shared_bakelite_mat.roughness = 0.52

	_shared_gunmetal_mat = StandardMaterial3D.new()
	_shared_gunmetal_mat.albedo_color = Color(0.16, 0.17, 0.19)
	_shared_gunmetal_mat.metallic = 0.75
	_shared_gunmetal_mat.roughness = 0.38

	_shared_brass_mesh = CylinderMesh.new()
	_shared_brass_mesh.top_radius = 0.006
	_shared_brass_mesh.bottom_radius = 0.006
	_shared_brass_mesh.height = 0.024
	_shared_brass_mesh.radial_segments = 6

	_shared_pm_shell_mesh = CylinderMesh.new()
	_shared_pm_shell_mesh.top_radius = 0.0055
	_shared_pm_shell_mesh.bottom_radius = 0.0055
	_shared_pm_shell_mesh.height = 0.022
	_shared_pm_shell_mesh.radial_segments = 6

	_shared_ak_shell_mesh = CylinderMesh.new()
	_shared_ak_shell_mesh.top_radius = 0.0044
	_shared_ak_shell_mesh.bottom_radius = 0.0056
	_shared_ak_shell_mesh.height = 0.040
	_shared_ak_shell_mesh.radial_segments = 6

	_shared_shotgun_shell_mesh = CylinderMesh.new()
	_shared_shotgun_shell_mesh.top_radius = 0.0105
	_shared_shotgun_shell_mesh.bottom_radius = 0.0105
	_shared_shotgun_shell_mesh.height = 0.054
	_shared_shotgun_shell_mesh.radial_segments = 8

	_shared_shotgun_rim_mesh = CylinderMesh.new()
	_shared_shotgun_rim_mesh.top_radius = 0.0115
	_shared_shotgun_rim_mesh.bottom_radius = 0.0115
	_shared_shotgun_rim_mesh.height = 0.014
	_shared_shotgun_rim_mesh.radial_segments = 8


func _init_object_pools() -> void:
	for i in range(SHELL_POOL_SIZE):
		var c := _ShellCasing.new()
		c.name = "PooledShell_%d" % i
		c.mesh = _shared_brass_mesh
		c.material_override = _shared_brass_mat
		var rim := MeshInstance3D.new()
		rim.name = "BrassRim"
		rim.mesh = _shared_shotgun_rim_mesh
		rim.material_override = _shared_brass_mat
		rim.position = Vector3(0.0, -0.021, 0.0)
		rim.visible = false
		c.add_child(rim)
		c.rim_node = rim
		c.visible = false
		c.set_process(false)
		add_child(c)
		_shell_pool.append(c)

	for i in range(MAG_POOL_SIZE):
		var m := _DroppedMag.new()
		m.name = "PooledMag_%d" % i
		m.visible = false
		m.set_process(false)
		add_child(m)
		_mag_pool.append(m)

	_init_skidmark_pool()


func _init_skidmark_pool() -> void:
	_skid_mm = MultiMesh.new()
	_skid_mm.transform_format = MultiMesh.TRANSFORM_3D
	_skid_mm.use_colors = true
	_skid_mm.instance_count = SKIDMARK_POOL_SIZE

	var quad := PlaneMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_skid_mm.mesh = quad

	var hidden_xf := Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -500.0, 0.0))
	for i in range(SKIDMARK_POOL_SIZE):
		_skid_mm.set_instance_transform(i, hidden_xf)
		_skid_mm.set_instance_color(i, Color(0.05, 0.05, 0.05, 0.0))

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.94
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_skid_mm_inst = MultiMeshInstance3D.new()
	_skid_mm_inst.name = "SkidmarkMultiMesh"
	_skid_mm_inst.multimesh = _skid_mm
	_skid_mm_inst.material_override = mat
	_skid_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skid_mm_inst.extra_cull_margin = 2000.0
	add_child(_skid_mm_inst)


func emit_skidmark(from_pos: Vector3, to_pos: Vector3, surface_normal: Vector3 = Vector3.UP, width: float = 0.24, intensity: float = 0.65, is_dirt: bool = false) -> void:
	if _skid_mm == null:
		return
	var seg := to_pos - from_pos
	var seg_len := seg.length()
	if seg_len < 0.08 or seg_len > 4.5:
		return
	var n := surface_normal.normalized() if surface_normal.length_squared() > 0.01 else Vector3.UP
	var fwd := (seg - n * seg.dot(n))
	if fwd.length_squared() < 0.0001:
		return
	fwd = fwd.normalized()
	var right := n.cross(fwd).normalized()
	fwd = right.cross(n).normalized()

	var center := (from_pos + to_pos) * 0.5 + n * 0.026
	var basis := Basis(right * width, n, fwd * (seg_len + 0.04))
	var idx := _skid_cursor % SKIDMARK_POOL_SIZE
	_skid_cursor += 1
	_skid_emitted_count += 1
	_skid_mm.set_instance_transform(idx, Transform3D(basis, center))
	var alpha := clampf(intensity, 0.12, 0.84)
	var col := Color(0.24, 0.17, 0.11, alpha * 0.85) if is_dirt else Color(0.05, 0.05, 0.06, alpha)
	_skid_mm.set_instance_color(idx, col)


func get_skidmark_stats() -> Dictionary:
	return {
		"pool_size": SKIDMARK_POOL_SIZE,
		"total_emitted": _skid_emitted_count,
	}


func spawn_muzzle_flash(pos: Vector3, dir: Vector3, weapon_id: String = "aksu") -> void:
	var root_fx := Node3D.new()
	add_child(root_fx)
	root_fx.global_position = pos

	var forward := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var up_ref := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	root_fx.look_at(pos + forward, up_ref)

	var scale_mult := 1.0
	var ray_len := 0.28
	var energy := 5.5
	var dur := 0.055
	match weapon_id:
		"pm":
			scale_mult = 0.68
			ray_len = 0.19
			energy = 4.2
			dur = 0.048
		"shotgun":
			scale_mult = 1.65
			ray_len = 0.44
			energy = 7.8
			dur = 0.075
		_:
			scale_mult = 1.08
			ray_len = 0.32
			energy = 6.0
			dur = 0.055

	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.90, 0.48, 0.96)
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.72, 0.18)
	flash_mat.emission_energy_multiplier = 5.0

	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.075 * scale_mult
	sphere.height = 0.15 * scale_mult
	sphere.radial_segments = 8
	sphere.rings = 4
	core.mesh = sphere
	core.material_override = flash_mat
	core.scale = Vector3(1.0, 1.0, 2.2)
	core.position = Vector3(0.0, 0.0, -0.06 * scale_mult)
	root_fx.add_child(core)

	var star_a := MeshInstance3D.new()
	var box_a := BoxMesh.new()
	box_a.size = Vector3(ray_len, 0.036 * scale_mult, 0.036 * scale_mult)
	star_a.mesh = box_a
	star_a.material_override = flash_mat
	star_a.rotation.z = randf_range(0.0, PI)
	root_fx.add_child(star_a)

	var star_b := MeshInstance3D.new()
	star_b.mesh = box_a
	star_b.material_override = flash_mat
	star_b.rotation.z = star_a.rotation.z + PI * 0.5
	root_fx.add_child(star_b)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.34)
	light.light_energy = energy
	light.omni_range = 6.0 * scale_mult
	light.shadow_enabled = false
	root_fx.add_child(light)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(root_fx, "scale", Vector3.ONE * 1.42, dur)
	tw.tween_property(light, "light_energy", 0.0, dur)
	tw.tween_property(flash_mat, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(root_fx.queue_free)


func spawn_muzzle_smoke(pos: Vector3, dir: Vector3, weapon_id: String = "aksu") -> void:
	## Лёгкий пороховой дымок из ствола сразу после выстрела
	var puff := MeshInstance3D.new()
	var sm_mesh := SphereMesh.new()
	var base_r := 0.085 if weapon_id == "shotgun" else (0.048 if weapon_id == "aksu" else 0.036)
	sm_mesh.radius = base_r
	sm_mesh.height = base_r * 2.0
	sm_mesh.radial_segments = 7
	sm_mesh.rings = 4
	puff.mesh = sm_mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.76, 0.74, 0.34 if weapon_id == "shotgun" else 0.24)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	puff.material_override = mat

	add_child(puff)
	var fwd := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	puff.global_position = pos + fwd * 0.08
	var end_pos := puff.global_position + fwd * (0.48 if weapon_id == "shotgun" else 0.26) + Vector3(randf_range(-0.08, 0.08), 0.34, randf_range(-0.08, 0.08))
	var dur := 0.42 if weapon_id == "shotgun" else 0.28

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "global_position", end_pos, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(puff, "scale", Vector3.ONE * (3.2 if weapon_id == "shotgun" else 2.4), dur)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(puff.queue_free)


func spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var delta_vec := to_pos - from_pos
	var dist := delta_vec.length()
	if dist < 0.08:
		return

	var tracer := MeshInstance3D.new()
	var beam := BoxMesh.new()
	beam.size = Vector3(0.022, 0.022, dist)
	tracer.mesh = beam

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.9, 0.55, 0.92)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.3)
	mat.emission_energy_multiplier = 3.2
	tracer.material_override = mat

	add_child(tracer)
	tracer.global_position = from_pos + delta_vec * 0.5
	var dir := delta_vec / dist
	var up_ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	tracer.look_at(to_pos, up_ref)

	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.08)
	tw.tween_callback(tracer.queue_free)


func spawn_impact(pos: Vector3, normal: Vector3, surface_type: String = "concrete") -> void:
	var particles := GPUParticles3D.new()
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0, 1, 0)
	proc.spread = 52.0
	proc.gravity = Vector3(0, -14.0, 0)

	var draw_mesh := BoxMesh.new()
	particles.one_shot = true
	particles.explosiveness = 0.92

	match surface_type:
		"metal":
			particles.amount = 18
			particles.lifetime = 0.28
			proc.initial_velocity_min = 4.5
			proc.initial_velocity_max = 9.5
			proc.scale_min = 0.6
			proc.scale_max = 1.2
			draw_mesh.size = Vector3(0.03, 0.03, 0.09)
			draw_mesh.material = _shared_spark_mat
		"blood":
			particles.amount = 14
			particles.lifetime = 0.36
			proc.initial_velocity_min = 2.0
			proc.initial_velocity_max = 5.0
			proc.scale_min = 0.7
			proc.scale_max = 1.4
			draw_mesh.size = Vector3(0.045, 0.045, 0.045)
			draw_mesh.material = _shared_blood_mat
		_:
			particles.amount = 12
			particles.lifetime = 0.45
			proc.gravity = Vector3(0, -2.5, 0)
			proc.initial_velocity_min = 1.5
			proc.initial_velocity_max = 3.8
			proc.scale_min = 0.9
			proc.scale_max = 1.8
			draw_mesh.size = Vector3(0.09, 0.09, 0.09)
			draw_mesh.material = _shared_dust_mat

	particles.process_material = proc
	particles.draw_pass_1 = draw_mesh
	_spawn_oriented_particles(particles, pos, normal, 0.03)

	# Подключаем существующие звуки попадания пули (с rate-limit, чтобы дробь не клиппировала)
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_impact_sfx_ms >= 55:
		_last_impact_sfx_ms = now_ms
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_sfx_3d"):
			var sfx_id := "bullet_impact_metal" if surface_type == "metal" else ("bullet_impact_flesh" if surface_type == "blood" else "bullet_impact_concrete")
			vm.call("play_sfx_3d", sfx_id, pos, -6.5, 1.0)


func spawn_collision_sparks(pos: Vector3, normal: Vector3) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = 16
	particles.lifetime = 0.28
	particles.one_shot = true
	particles.explosiveness = 0.96

	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0, 1, 0)
	proc.spread = 65.0
	proc.gravity = Vector3(0, -15.0, 0)
	proc.initial_velocity_min = 5.0
	proc.initial_velocity_max = 11.5
	proc.scale_min = 0.7
	proc.scale_max = 1.4

	var draw_mesh := BoxMesh.new()
	draw_mesh.size = Vector3(0.035, 0.035, 0.12)
	draw_mesh.material = _shared_spark_mat

	particles.process_material = proc
	particles.draw_pass_1 = draw_mesh
	_spawn_oriented_particles(particles, pos, normal, 0.04)


func spawn_dust_puff(pos: Vector3, color: Color = Color(0.55, 0.48, 0.36, 0.55), scale_val: float = 1.0) -> void:
	var s := maxf(0.1, scale_val)
	var particles := GPUParticles3D.new()
	particles.amount = 8
	particles.lifetime = 0.55
	particles.one_shot = true
	particles.explosiveness = 0.88

	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0, 1, 0)
	proc.spread = 75.0
	proc.gravity = Vector3(0, 0.6, 0)
	proc.initial_velocity_min = 0.8 * s
	proc.initial_velocity_max = 2.2 * s

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.55))
	scale_curve.add_point(Vector2(1.0, 1.85))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve
	proc.scale_curve = scale_tex

	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	proc.color_ramp = grad_tex

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	mat.vertex_color_use_as_albedo = true

	var draw_mesh := SphereMesh.new()
	draw_mesh.radius = 0.22 * s
	draw_mesh.height = 0.44 * s
	draw_mesh.radial_segments = 8
	draw_mesh.rings = 4
	draw_mesh.material = mat

	particles.process_material = proc
	particles.draw_pass_1 = draw_mesh
	add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	_schedule_particle_cleanup(particles)


func _spawn_oriented_particles(particles: GPUParticles3D, pos: Vector3, normal: Vector3, offset: float) -> void:
	var nrm := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	add_child(particles)
	particles.global_position = pos + nrm * offset
	var up_ref := Vector3.FORWARD if absf(nrm.dot(Vector3.UP)) > 0.96 else Vector3.UP
	particles.look_at(pos + nrm * 2.0, up_ref)
	# Look_at aligns -Z; rotate X -90 deg so local +Y aligns along normal
	particles.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
	particles.emitting = true
	_schedule_particle_cleanup(particles)


func _schedule_particle_cleanup(particles: GPUParticles3D) -> void:
	var wait_time := particles.lifetime + 0.25
	get_tree().create_timer(wait_time).timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free()
	)


func spawn_shell_casing(
	pos: Vector3,
	right_dir: Vector3,
	weapon_id: String = "aksu",
	up_dir: Vector3 = Vector3.UP,
	back_dir: Vector3 = Vector3.ZERO
) -> void:
	if _shell_pool.is_empty():
		_init_object_pools()
	var casing := _shell_pool[_shell_pool_cursor]
	_shell_pool_cursor = (_shell_pool_cursor + 1) % _shell_pool.size()
	_shell_spawned_count += 1

	var eject_r := right_dir.normalized() if right_dir.length_squared() > 0.001 else Vector3.RIGHT
	var eject_u := up_dir.normalized() if up_dir.length_squared() > 0.001 else Vector3.UP
	var eject_b := back_dir.normalized() if back_dir.length_squared() > 0.001 else Vector3.ZERO

	var vel := Vector3.ZERO
	var pitch := 1.0
	match weapon_id:
		"pm":
			casing.mesh = _shared_pm_shell_mesh
			casing.material_override = _shared_brass_mat
			if is_instance_valid(casing.rim_node):
				casing.rim_node.visible = false
			vel = eject_r * randf_range(1.9, 2.9) + eject_u * randf_range(1.6, 2.3) + eject_b * randf_range(0.3, 0.8)
			pitch = randf_range(1.16, 1.32)
		"shotgun":
			casing.mesh = _shared_shotgun_shell_mesh
			casing.material_override = _shared_shell_red_mat
			if is_instance_valid(casing.rim_node):
				casing.rim_node.visible = true
			vel = eject_r * randf_range(0.9, 1.5) + eject_u * randf_range(1.7, 2.4) + eject_b * randf_range(1.3, 2.0)
			pitch = randf_range(0.72, 0.84)
		_:
			casing.mesh = _shared_ak_shell_mesh
			casing.material_override = _shared_rifle_brass_mat
			if is_instance_valid(casing.rim_node):
				casing.rim_node.visible = false
			vel = eject_r * randf_range(2.6, 3.9) + eject_u * randf_range(1.8, 2.6) + eject_b * randf_range(0.2, 0.7)
			pitch = randf_range(0.94, 1.08)

	vel += Vector3(randf_range(-0.35, 0.35), randf_range(-0.15, 0.25), randf_range(-0.35, 0.35))

	var floor_y := pos.y - 1.20
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 0.25, 0.0), pos + Vector3(0.0, -8.0, 0.0), 1)
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			floor_y = (hit["position"] as Vector3).y + (0.012 if weapon_id == "shotgun" else 0.008)

	var spin := Vector3(randf_range(-24.0, 24.0), randf_range(-22.0, 22.0), randf_range(-24.0, 24.0))
	casing.activate(pos, vel, spin, floor_y, pitch, self)


func spawn_dropped_magazine(mag_world_xf: Transform3D, eject_vel: Vector3, weapon_id: String = "aksu") -> void:
	## Физически падающий на асфальт пустой магазин при быстрой CoD-перезарядке!
	if _mag_pool.is_empty():
		_init_object_pools()
	var mag := _mag_pool[_mag_pool_cursor]
	_mag_pool_cursor = (_mag_pool_cursor + 1) % _mag_pool.size()

	var box := BoxMesh.new()
	if weapon_id == "pm":
		box.size = Vector3(0.020, 0.095, 0.032)
		mag.material_override = _shared_gunmetal_mat
	else:
		box.size = Vector3(0.026, 0.190, 0.056)
		mag.material_override = _shared_bakelite_mat
	mag.mesh = box

	var pos := mag_world_xf.origin
	var floor_y := pos.y - 1.15
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 0.25, 0.0), pos + Vector3(0.0, -8.0, 0.0), 1)
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			floor_y = (hit["position"] as Vector3).y + 0.020

	var spin := Vector3(randf_range(-9.0, 9.0), randf_range(-7.0, 7.0), randf_range(-10.0, 10.0))
	mag.activate(mag_world_xf, eject_vel, spin, floor_y, 0.62 if weapon_id == "aksu" else 0.78)


class _ShellCasing extends MeshInstance3D:
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var floor_y := 0.0
	var elapsed := 0.0
	var bounces := 0
	var active := false
	var sfx_pitch := 1.0
	var rim_node: MeshInstance3D = null
	var _owner_vfx: Node = null

	func activate(pos: Vector3, v: Vector3, sp: Vector3, fy: float, pitch: float, owner_vfx: Node) -> void:
		global_position = pos
		rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		vel = v
		spin = sp
		floor_y = fy
		elapsed = 0.0
		bounces = 0
		sfx_pitch = pitch
		_owner_vfx = owner_vfx
		active = true
		visible = true
		set_process(true)

	func deactivate() -> void:
		active = false
		visible = false
		set_process(false)

	func _process(delta: float) -> void:
		if not active:
			return
		elapsed += delta
		if elapsed >= 4.2:
			deactivate()
			return
		if bounces < 3:
			vel.y -= 14.5 * delta
			global_position += vel * delta
			rotation += spin * delta
			if global_position.y <= floor_y:
				global_position.y = floor_y
				bounces += 1
				if bounces == 1 and is_instance_valid(_owner_vfx):
					var vm := _owner_vfx.get_node_or_null("/root/VoiceManager")
					if vm != null and vm.has_method("play_sfx_3d"):
						vm.call("play_sfx_3d", "shell_casing", global_position, -10.5, sfx_pitch)
				if bounces < 3 and absf(vel.y) > 0.35:
					vel.y = absf(vel.y) * 0.40
					vel.x *= 0.52
					vel.z *= 0.52
					spin *= 0.42
				else:
					vel = Vector3.ZERO
					spin = Vector3.ZERO
					rotation.x = PI * 0.5


class _DroppedMag extends MeshInstance3D:
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var floor_y := 0.0
	var elapsed := 0.0
	var bounces := 0
	var active := false
	var sfx_pitch := 0.72

	func activate(xf: Transform3D, v: Vector3, sp: Vector3, fy: float, pitch: float) -> void:
		global_transform = xf
		vel = v
		spin = sp
		floor_y = fy
		elapsed = 0.0
		bounces = 0
		sfx_pitch = pitch
		active = true
		visible = true
		set_process(true)

	func deactivate() -> void:
		active = false
		visible = false
		set_process(false)

	func _process(delta: float) -> void:
		if not active:
			return
		elapsed += delta
		if elapsed >= 5.5:
			deactivate()
			return
		if bounces < 2:
			vel.y -= 14.5 * delta
			global_position += vel * delta
			rotation += spin * delta
			if global_position.y <= floor_y:
				global_position.y = floor_y
				bounces += 1
				if bounces == 1:
					var vm := get_node_or_null("/root/VoiceManager")
					if vm != null and vm.has_method("play_sfx_3d"):
						vm.call("play_sfx_3d", "shell_casing", global_position, -7.0, sfx_pitch)
				if bounces < 2:
					vel.y = absf(vel.y) * 0.28
					vel.x *= 0.45
					vel.z *= 0.45
					spin *= 0.35
				else:
					vel = Vector3.ZERO
					spin = Vector3.ZERO
					rotation.x = PI * 0.5


func spawn_explosion(pos: Vector3, ignore_nodes: Array = []) -> void:
	var coord := TacticalAICoordinator.get_or_create(get_tree())
	if coord != null and coord.has_method("report_explosion"):
		coord.call("report_explosion", pos, 18.0)
	var fx_root := Node3D.new()
	add_child(fx_root)
	fx_root.global_position = pos

	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(1.0, 0.62, 0.14, 0.96)
	fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.42, 0.08)
	fire_mat.emission_energy_multiplier = 5.0

	var fireball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.65
	sphere.height = 1.3
	fireball.mesh = sphere
	fireball.material_override = fire_mat
	fx_root.add_child(fireball)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2)
	light.light_energy = 12.0
	light.omni_range = 18.0
	fx_root.add_child(light)

	var smoke := GPUParticles3D.new()
	smoke.amount = 36
	smoke.lifetime = 1.6
	smoke.one_shot = true
	smoke.explosiveness = 0.85
	var sproc := ParticleProcessMaterial.new()
	sproc.direction = Vector3(0, 1, 0)
	sproc.spread = 70.0
	sproc.initial_velocity_min = 3.5
	sproc.initial_velocity_max = 9.0
	sproc.gravity = Vector3(0, 1.8, 0)
	sproc.scale_min = 1.4
	sproc.scale_max = 3.2
	smoke.process_material = sproc
	var smesh := SphereMesh.new()
	smesh.radius = 0.45
	smesh.height = 0.9
	smesh.radial_segments = 8
	smesh.rings = 4
	smesh.material = _shared_smoke_mat
	smoke.draw_pass_1 = smesh
	fx_root.add_child(smoke)
	smoke.emitting = true

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(fireball, "scale", Vector3.ONE * 7.5, 0.42).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(fire_mat, "albedo_color:a", 0.0, 0.45)
	tw.tween_property(light, "light_energy", 0.0, 0.55)
	tw.chain().tween_interval(1.4)
	tw.chain().tween_callback(fx_root.queue_free)

	_apply_explosion_impulse(pos, 9.5, 115.0, ignore_nodes)
	_play_voice_sfx("explosion", pos)


func _apply_explosion_impulse(pos: Vector3, radius: float, max_damage: float, ignore_nodes: Array = []) -> void:
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("npc"):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		if node in ignore_nodes:
			continue
		var n3d := node as Node3D
		var dist := n3d.global_position.distance_to(pos)
		if dist <= radius:
			var falloff := 1.0 - (dist / radius)
			var push_dir := (n3d.global_position - pos + Vector3.UP * 0.8).normalized()
			if n3d.has_method("take_damage"):
				n3d.call("take_damage", max_damage * falloff, pos, push_dir)
			if n3d is CharacterBody3D:
				(n3d as CharacterBody3D).velocity += push_dir * (14.0 * falloff)

	for car in tree.get_nodes_in_group("vehicles"):
		if not is_instance_valid(car) or not (car is Node3D):
			continue
		if car in ignore_nodes:
			continue
		var c3d := car as Node3D
		var dist := c3d.global_position.distance_to(pos)
		if dist <= radius and dist > 0.25:
			var falloff := 1.0 - (dist / radius)
			var push_dir := (c3d.global_position - pos + Vector3.UP * 0.4).normalized()
			if c3d is RigidBody3D:
				(c3d as RigidBody3D).apply_central_impulse(push_dir * (c3d as RigidBody3D).mass * 9.0 * falloff)
			var dmg_target := _resolve_damage_target(c3d)
			if dmg_target != null and not (dmg_target in ignore_nodes):
				dmg_target.call("take_damage", max_damage * 0.85 * falloff, pos, push_dir)

	var player := tree.get_first_node_in_group("player") as Node3D
	if is_instance_valid(player) and not (player in ignore_nodes):
		var dist := player.global_position.distance_to(pos)
		if dist <= radius:
			var falloff := 1.0 - (dist / radius)
			if player.has_method("take_damage"):
				player.call("take_damage", max_damage * 0.65 * falloff, pos, (player.global_position - pos).normalized())


func _resolve_damage_target(node: Node) -> Node:
	var curr := node
	while curr != null:
		if curr.has_method("take_damage"):
			return curr
		curr = curr.get_parent()
	return null


func _play_voice_sfx(sfx_name: String, pos: Vector3) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	if pos != Vector3.ZERO and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", sfx_name, pos)
	elif vm.has_method("play_sfx"):
		vm.call("play_sfx", sfx_name)
