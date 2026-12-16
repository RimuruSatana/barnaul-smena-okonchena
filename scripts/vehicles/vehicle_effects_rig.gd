extends Node
## Свет, мигалка ДПС, частицы дыма/огня/дрифта/пыли, экипаж полиции 3D и обработка столкновений CarBase.

const VehicleVisualKit := preload("res://scripts/vehicles/vehicle_visual_kit.gd")

var headlight_l: SpotLight3D = null
var headlight_r: SpotLight3D = null
var taillight_mat: StandardMaterial3D = null
var red_lamp_mat: StandardMaterial3D = null
var blue_lamp_mat: StandardMaterial3D = null
var red_siren_light: OmniLight3D = null
var blue_siren_light: OmniLight3D = null
var smoke_fx: GPUParticles3D = null
var fire_fx: GPUParticles3D = null
var fire_light: OmniLight3D = null
var drift_fx_l: GPUParticles3D = null
var drift_fx_r: GPUParticles3D = null
var dust_fx_l: GPUParticles3D = null
var dust_fx_r: GPUParticles3D = null

var ai_crew_root: Node3D = null
var ai_crew_deployed: bool = false
var _siren_timer: float = 0.0
var _megaphone_timer: float = 4.5

var _car: VehicleBody3D = null
var _audio: Node = null
var _phys: Node = null


func setup(car: VehicleBody3D, audio_rig: Node) -> void:
	_car = car
	_audio = audio_rig
	_setup_lights_and_fx()


func set_physics(phys_ctrl: Node) -> void:
	_phys = phys_ctrl


func _setup_lights_and_fx() -> void:
	var hl_z: float = 2.6 if str(_car.car_id) in ["gazelle", "omon"] else 2.05
	if _car._damage != null:
		hl_z = -_car._damage.shell.get_aabb().position.z + .025

	headlight_l = _make_spot(Vector3(-0.62, 0.68, hl_z))
	headlight_r = _make_spot(Vector3(0.62, 0.68, hl_z))
	if taillight_mat == null:
		_bind_glb_taillight_material()

	if _car.has_siren:
		red_siren_light = _make_siren_omni(Vector3(-0.38, 1.92, 0.15), _car._red_lamp, Color(1.0, 0.08, 0.08))
		blue_siren_light = _make_siren_omni(Vector3(0.38, 1.92, 0.15), _car._blue_lamp, Color(0.08, 0.38, 1.0))

	smoke_fx = VehicleVisualKit.build_car_particles(Color(0.26, 0.26, 0.26, 0.65), 16, 1.1, 0.25)
	smoke_fx.position = Vector3(0.0, 1.0, 1.55); _car.add_child(smoke_fx)

	fire_fx = VehicleVisualKit.build_car_particles(Color(1.0, 0.42, 0.08, 0.9), 22, 0.55, 0.22, true)
	fire_fx.position = Vector3(0.0, 1.0, 1.55); _car.add_child(fire_fx)

	fire_light = OmniLight3D.new()
	fire_light.position = Vector3(0.0, 1.25, 1.6); fire_light.light_color = Color(1.0, 0.45, 0.1)
	fire_light.light_energy = 0.0; fire_light.omni_range = 6.0; _car.add_child(fire_light)

	var rear_l_pos := Vector3(-0.78, 0.2, -1.35)
	var rear_r_pos := Vector3(0.78, 0.2, -1.35)
	for w in _car._rear_wheels:
		var cy := maxf(0.08, w.position.y - w.wheel_radius * 0.72)
		if w.position.x < 0.0: rear_l_pos = Vector3(w.position.x, cy, w.position.z)
		else: rear_r_pos = Vector3(w.position.x, cy, w.position.z)

	drift_fx_l = VehicleVisualKit.build_car_particles(Color(0.82, 0.82, 0.82, 0.45), 14, 0.7, 0.18)
	drift_fx_l.position = rear_l_pos; _car.add_child(drift_fx_l)
	drift_fx_r = VehicleVisualKit.build_car_particles(Color(0.82, 0.82, 0.82, 0.45), 14, 0.7, 0.18)
	drift_fx_r.position = rear_r_pos; _car.add_child(drift_fx_r)

	dust_fx_l = VehicleVisualKit.build_car_particles(Color(0.48, 0.39, 0.27, 0.55), 16, 0.85, 0.22)
	dust_fx_l.position = rear_l_pos + Vector3(0.0, 0.04, -0.14); _car.add_child(dust_fx_l)
	dust_fx_r = VehicleVisualKit.build_car_particles(Color(0.48, 0.39, 0.27, 0.55), 16, 0.85, 0.22)
	dust_fx_r.position = rear_r_pos + Vector3(0.0, 0.04, -0.14); _car.add_child(dust_fx_r)


func _make_spot(pos: Vector3) -> SpotLight3D:
	var sp := SpotLight3D.new()
	sp.position = pos; sp.rotation_degrees.y = 180.0; sp.spot_range = 32.0; sp.spot_angle = 36.0
	sp.light_energy = 3.2; sp.light_color = Color(1.0, 0.96, 0.84)
	sp.distance_fade_enabled = true; sp.distance_fade_begin = 65.0; sp.distance_fade_length = 25.0
	sp.visible = false; _car.add_child(sp)
	return sp


func _make_siren_omni(fallback_pos: Vector3, lamp: MeshInstance3D, col: Color) -> OmniLight3D:
	var omni := OmniLight3D.new()
	omni.position = (_car.to_local(lamp.global_position) + Vector3.UP * .07) if is_instance_valid(lamp) else fallback_pos
	omni.light_color = col; omni.light_energy = 0.0; omni.omni_range = 24.0; omni.omni_attenuation = 1.4
	omni.distance_fade_enabled = true; omni.distance_fade_begin = 95.0; omni.distance_fade_length = 30.0
	_car.add_child(omni)
	return omni


func create_default_taillight_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.03, 0.03); mat.emission_enabled = true
	mat.emission = Color(1.0, 0.08, 0.04); mat.emission_energy_multiplier = 0.4
	return mat


func _bind_glb_taillight_material() -> void:
	var bm: MeshInstance3D = _car._body_mesh
	if not is_instance_valid(bm) or bm.mesh == null:
		return
	for i in bm.mesh.get_surface_count():
		var mat := bm.get_active_material(i)
		var surf_name: String = str(bm.mesh.surface_get_name(i)).to_lower()
		var mat_name: String = mat.resource_name.to_lower() if mat != null else ""
		if "taillight" in mat_name or "taillight" in surf_name:
			var sm: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D if mat is StandardMaterial3D else create_default_taillight_mat()
			sm.emission_enabled = true
			if sm.emission.r < 0.2: sm.emission = Color(1.0, 0.08, 0.04)
			sm.emission_energy_multiplier = 0.4
			bm.set_surface_override_material(i, sm)
			taillight_mat = sm
			return


func set_headlights(on: bool) -> void:
	if is_instance_valid(headlight_l): headlight_l.visible = on
	if is_instance_valid(headlight_r): headlight_r.visible = on


func set_taillights(energy: float) -> void:
	if is_instance_valid(taillight_mat):
		taillight_mat.emission_energy_multiplier = energy


func set_wheel_fx(drift_emitting: bool, dust_emitting: bool, brake_lit: bool) -> void:
	if is_instance_valid(drift_fx_l): drift_fx_l.emitting = drift_emitting
	if is_instance_valid(drift_fx_r): drift_fx_r.emitting = drift_emitting
	if is_instance_valid(dust_fx_l): dust_fx_l.emitting = dust_emitting
	if is_instance_valid(dust_fx_r): dust_fx_r.emitting = dust_emitting
	set_taillights(3.2 if brake_lit else 0.4)


func clear_all_fx(smoke_on: bool = false) -> void:
	set_wheel_fx(false, false, false)
	if is_instance_valid(smoke_fx): smoke_fx.emitting = smoke_on
	if is_instance_valid(fire_fx): fire_fx.emitting = false
	if is_instance_valid(fire_light): fire_light.light_energy = 0.0
	if smoke_on: set_headlights(false)


func set_siren_visuals_off() -> void:
	if is_instance_valid(red_siren_light): red_siren_light.light_energy = 0.0
	if is_instance_valid(blue_siren_light): blue_siren_light.light_energy = 0.0
	set_lamp_emission(_car._red_lamp, Color(1.0, 0.06, 0.06), 0.2)
	set_lamp_emission(_car._blue_lamp, Color(0.08, 0.38, 1.0), 0.2)


func update_siren(delta: float, siren_active: bool) -> void:
	if not _car.has_siren:
		return
	if _car.ai_controlled and _car.ai_mode == "PURSUIT" and not _car.is_destroyed and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		_megaphone_timer -= delta
		if _megaphone_timer <= 0.0:
			_megaphone_timer = randf_range(26.0, 42.0)
			if GameManager.wanted_phase == GameManager.WantedPhase.ACTIVE_PURSUIT and GameManager.police_seeing_player:
				var p_ref: Node3D = GameManager.current_car if is_instance_valid(GameManager.current_car) else GameManager.player_node
				if is_instance_valid(p_ref) and _car.global_position.distance_to(p_ref.global_position) <= 45.0:
					var vm := _car.get_node_or_null("/root/VoiceManager")
					if vm != null and vm.has_method("play_bark"):
						vm.call("play_bark", "police_megaphone" if is_instance_valid(GameManager.current_car) else "police_shout", _car.global_position, 24.0)

	if not siren_active:
		return
	if is_instance_valid(_audio.siren_audio) and _audio.siren_audio.stream != null and not _audio.siren_audio.playing:
		_audio.siren_audio.play()

	_siren_timer += delta * 5.5
	var phase := fmod(_siren_timer, 2.0)
	var red_on := phase < 1.0 and fmod(phase, 0.5) < 0.28
	var blue_on := phase >= 1.0 and fmod(phase - 1.0, 0.5) < 0.28
	if is_instance_valid(red_siren_light): red_siren_light.light_energy = 7.5 if red_on else 0.0
	if is_instance_valid(blue_siren_light): blue_siren_light.light_energy = 7.5 if blue_on else 0.0
	set_lamp_emission(_car._red_lamp, Color(1.0, 0.06, 0.06), 9.0 if red_on else 0.2)
	set_lamp_emission(_car._blue_lamp, Color(0.08, 0.38, 1.0), 9.0 if blue_on else 0.2)


func set_lamp_emission(lamp: MeshInstance3D, col: Color, energy: float) -> void:
	if not is_instance_valid(lamp):
		return
	var is_red: bool = (lamp == _car._red_lamp)
	var sm: StandardMaterial3D = red_lamp_mat if is_red else (blue_lamp_mat if lamp == _car._blue_lamp else null)
	if sm == null:
		var mat := lamp.get_active_material(0)
		sm = mat.duplicate() as StandardMaterial3D if mat is StandardMaterial3D else StandardMaterial3D.new()
		lamp.set_surface_override_material(0, sm)
		if is_red: red_lamp_mat = sm
		elif lamp == _car._blue_lamp: blue_lamp_mat = sm
	sm.emission_enabled = true; sm.emission = col; sm.emission_energy_multiplier = energy


func update_damage_fx(delta: float) -> void:
	if _car.is_destroyed:
		return
	var ratio: float = float(_car.hp) / maxf(1.0, float(_car.max_hp))
	if is_instance_valid(smoke_fx): smoke_fx.emitting = ratio < 0.36
	var on_fire := ratio < 0.10
	if is_instance_valid(fire_fx): fire_fx.emitting = on_fire
	if is_instance_valid(fire_light): fire_light.light_energy = randf_range(2.2, 4.2) if on_fire else 0.0
	if on_fire:
		_car.take_damage(5.0 * delta, Vector3.ZERO, Vector3.ZERO, true)


func refresh_ai_crew_visuals() -> void:
	var should_show: bool = bool(_car.has_siren) and bool(_car.ai_controlled) and (not bool(_car.player_driving)) and (not ai_crew_deployed) and (not bool(_car.is_destroyed))
	if not should_show:
		if is_instance_valid(ai_crew_root):
			ai_crew_root.visible = false
		return
	if not is_instance_valid(ai_crew_root):
		_build_ai_police_crew()
	if is_instance_valid(ai_crew_root):
		ai_crew_root.visible = true


func _build_ai_police_crew() -> void:
	if is_instance_valid(ai_crew_root) or not is_instance_valid(_car._visual_root):
		return
	if not ResourceLoader.exists(VehicleVisualKit.PATH_HUMANOID_GLB):
		return
	var packed_crew := ResourceLoader.load(VehicleVisualKit.PATH_HUMANOID_GLB) as PackedScene
	if packed_crew == null:
		return
	ai_crew_root = Node3D.new(); ai_crew_root.name = "PoliceCrew3D"; _car.add_child(ai_crew_root)
	var cid: String = str(_car.car_id).to_lower()
	var is_omon: bool = ("omon" in cid) or ("uaz" in cid) or ("gazelle" in cid)
	var jcol := Color(0.11, 0.12, 0.15) if is_omon else Color(0.11, 0.17, 0.34)
	var pcol := Color(0.08, 0.09, 0.11) if is_omon else Color(0.08, 0.12, 0.24)
	var scol := Color(0.16, 0.18, 0.22) if is_omon else Color(0.72, 0.84, 0.24)
	var sx := 0.48 if is_omon else 0.38; var sy := 0.22 if is_omon else -0.16; var sz := 0.13 if is_omon else -0.14
	for side_sign: float in [1.0, -1.0]:
		var hum := packed_crew.instantiate() as Node3D
		if hum == null: continue
		hum.name = "OfficerDriver" if side_sign > 0.0 else "OfficerPassenger"
		hum.position = Vector3(sx * side_sign, sy, sz); hum.rotation.y = PI; hum.scale = Vector3.ONE * 0.88
		ai_crew_root.add_child(hum)
		VehicleVisualKit.tint_humanoid_uniform(hum, jcol, pcol, scol, 90.0)
		VehicleVisualKit.play_seated_anim(hum, ["Drive_Idle", "Sit_Idle"], false)


func handle_body_entered(body: Node, prev_vel: Vector3) -> Dictionary:
	var result := {"impact_cd": false, "dmg_cd": false}
	if body is StaticBody3D or body is VehicleBody3D or body is AnimatableBody3D:
		var other_vel := Vector3.ZERO
		var traffic: TrafficCar = null
		var other_car: CarBase = null
		var is_veh := false
		if body is CarBase:
			other_car = body as CarBase; other_vel = other_car._prev_linear_vel; is_veh = true
		elif body is TrafficCar:
			traffic = body as TrafficCar; other_vel = traffic.linear_velocity; is_veh = true
		elif body is RigidBody3D:
			other_vel = (body as RigidBody3D).linear_velocity; is_veh = body is VehicleBody3D
		elif body is AnimatableBody3D and body.get_parent() is TrafficCar:
			traffic = body.get_parent() as TrafficCar; other_vel = -traffic.global_transform.basis.z * traffic.current_speed; is_veh = true

		var rel_vel := prev_vel - other_vel
		var rel_spd := rel_vel.length()
		var speed_drop := (prev_vel - _car.linear_velocity).length()
		var intensity := speed_drop
		if is_veh and body is Node3D:
			var to_o := (body as Node3D).global_position - _car.global_position
			to_o.y = 0.0
			if to_o.length_squared() > 0.001:
				intensity = maxf(speed_drop, rel_vel.dot(to_o.normalized()))

		if intensity > 4.5:
			if _car.player_driving and _phys != null:
				_phys.cam_impact_shake = maxf(float(_phys.cam_impact_shake), clampf((intensity - 4.0) * 0.024, 0.06, 0.38))
			if float(_car._impact_sfx_cooldown) <= 0.0:
				result["impact_cd"] = true
				_audio.play_sfx("car_impact_heavy" if intensity > 13.0 else "car_impact_light", _car.global_position)
				if intensity > 21.0: _audio.play_sfx("glass_break", _car.global_position)

		if float(_car._collision_damage_cooldown) <= 0.0:
			var sparked := false
			if intensity > 10.0:
				var vfx := VfxManager.get_or_create(_car.get_tree())
				if vfx != null:
					vfx.spawn_collision_sparks(_car.global_position + Vector3(0.0, 0.65, 0.0), -prev_vel.normalized() if prev_vel.length_squared() > 0.1 else Vector3.UP)
					sparked = true
			var pt := _impact_point(body, rel_vel)
			var inward := -rel_vel.normalized()
			var dealt := false
			if other_car != null and intensity > 13.5 and rel_spd > 13.5:
				var mr: float = clampf(float(_car.mass) / maxf(500.0, other_car.mass), 0.65, 1.75)
				other_car.take_damage(minf(50.0, (intensity - 13.5) * 1.45 * mr), pt, (other_car.global_position - _car.global_position).normalized(), false)
				_car.take_damage(minf(38.0, (intensity - 13.5) * (0.95 if _car.player_driving else 1.15)), pt, inward, false)
				dealt = true
			elif traffic != null and intensity > 13.5 and rel_spd > 13.5:
				traffic.take_damage(minf(55.0, (intensity - 13.5) * 1.65), pt, (traffic.global_position - _car.global_position).normalized(), false)
				_car.take_damage(minf(32.0, (intensity - 13.5) * (0.85 if _car.player_driving else 1.10)), pt, inward, false)
				dealt = true
			elif other_car == null and traffic == null and intensity > 14.0:
				_car.take_damage(minf(42.0, (intensity - 14.0) * 1.25), pt, inward, false)
				dealt = true
			if dealt or sparked: result["dmg_cd"] = true
	elif float(_car._last_speed_mps) > 5.0 and body.is_in_group("npc") and body.has_method("take_damage") and body is Node3D:
		var n3 := body as Node3D
		n3.call("take_damage", float(_car._last_speed_mps) * 7.5, _car.global_position, (n3.global_position - _car.global_position + Vector3.UP * 0.4).normalized())
		if _car.player_driving and (n3.is_in_group("pedestrians") or n3.is_in_group("police")):
			GameManager.add_wanted_heat(34.0 if n3.is_in_group("pedestrians") else 62.0, 2 if n3.is_in_group("pedestrians") else 4, _car.global_position, "ДТП с наездом")
	return result


func _impact_point(body: Node, relative_velocity: Vector3) -> Vector3:
	var state := PhysicsServer3D.body_get_direct_state(_car.get_rid())
	var point := Vector3.ZERO
	var count := 0
	if state != null:
		for i in state.get_contact_count():
			if state.get_contact_collider_object(i) == body:
				point += state.get_contact_local_position(i); count += 1
	return (point / count) if count > 0 else (_car.global_position + Vector3.UP * .72 + relative_velocity.normalized() * 4.0)
