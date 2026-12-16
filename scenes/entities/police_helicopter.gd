class_name PoliceHelicopter
extends CharacterBody3D
## Полицейский вертолёт МВД/ДПС (Ми-2 / Ка-226 стиль 2006 года):
## взлетает с вертолётной площадки ближайшего ОВД на 3–4 звёздах,
## кружит над погоней, подсвечивает игрока прожектором с объёмным лучом и мешает скрыться.

enum HeliState { TAKEOFF, PURSUIT, SEARCH, RTB }

const HELI_AUDIO_PATH := "res://assets/audio/sfx/helicopter_loop.ogg"
const CRUISE_ALTITUDE := 30.0
const MAX_SPEED := 26.0
const ORBIT_RADIUS := 28.0
const SPOTLIGHT_RANGE := 95.0

var state: int = HeliState.TAKEOFF
var home_helipad_pos: Vector3 = Vector3.ZERO
var hp: float = 520.0
var max_hp: float = 520.0
var is_retreating_damaged: bool = false

var _rotor_rpm: float = 0.0
var _takeoff_timer: float = 0.0
var _orbit_angle: float = 0.0
var _search_sweep_t: float = 0.0
var _strobe_t: float = 0.0
var _spotted_player: bool = false
var _spotlight_aim_pos: Vector3 = Vector3.ZERO
var _last_known_target: Vector3 = Vector3.ZERO

var _body_root: Node3D
var _main_rotor_pivot: Node3D
var _rotor_blur_disc: MeshInstance3D
var _tail_rotor_pivot: Node3D
var _searchlight_pivot: Node3D
var _spot_light: SpotLight3D
var _beam_cone: MeshInstance3D
var _ground_spot: MeshInstance3D
var _police_strobe_l: MeshInstance3D
var _police_strobe_r: MeshInstance3D
var _smoke_fx: GPUParticles3D
var _rotor_audio: AudioStreamPlayer3D


func _ready() -> void:
	if not is_in_group("police_helicopters"):
		add_to_group("police_helicopters")
	collision_layer = 4
	collision_mask = 0
	_build_collision()
	_build_helicopter_mesh()
	_setup_audio()
	_orbit_angle = randf() * TAU
	_spotlight_aim_pos = global_position + Vector3(0.0, -20.0, -10.0)


func _build_collision() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.2, 6.2)
	col.shape = box
	col.position = Vector3(0.0, 1.3, 0.0)
	add_child(col)


func _make_mat(col: Color, rough: float = 0.45, metal: float = 0.25, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_helicopter_mesh() -> void:
	_body_root = Node3D.new()
	_body_root.name = "VisualRoot"
	add_child(_body_root)

	var mat_white := _make_mat(Color(0.88, 0.90, 0.92), 0.34, 0.22)
	var mat_blue := _make_mat(Color(0.10, 0.22, 0.44), 0.36, 0.28)
	var mat_red := _make_mat(Color(0.76, 0.14, 0.12), 0.38, 0.15)
	var mat_dark := _make_mat(Color(0.12, 0.13, 0.15), 0.62, 0.45)
	var mat_metal := _make_mat(Color(0.32, 0.35, 0.38), 0.42, 0.65)
	var mat_glass := _make_mat(Color(0.08, 0.14, 0.20), 0.08, 0.35)
	var mat_yellow := _make_mat(Color(0.92, 0.78, 0.12), 0.45, 0.10)

	# --- 1. Фюзеляж (нос направлен в -Z) ---
	# Верхняя белая кабина
	_add_box(_body_root, Vector3(1.88, 1.05, 4.10), Vector3(0.0, 1.48, -0.15), mat_white)
	# Нижняя синяя милицейская юбка (МВД / ДПС)
	_add_box(_body_root, Vector3(1.92, 0.56, 4.20), Vector3(0.0, 0.78, -0.18), mat_blue)
	# Тонкая боковая полоса МВД
	_add_box(_body_root, Vector3(1.96, 0.11, 3.85), Vector3(0.0, 1.08, -0.10), mat_red)
	# Носовой обтекатель (ступенчатый плавный срез)
	_add_box(_body_root, Vector3(1.66, 0.82, 1.15), Vector3(0.0, 0.96, -2.65), mat_blue)
	_add_box(_body_root, Vector3(1.48, 0.54, 0.85), Vector3(0.0, 0.86, -3.35), mat_blue, Vector3(14.0, 0.0, 0.0))
	# Панорамное лобовое остекление кабины пилотов
	_add_box(_body_root, Vector3(1.62, 0.76, 1.12), Vector3(0.0, 1.54, -2.50), mat_glass, Vector3(-26.0, 0.0, 0.0))
	# Боковые окна кабины и десантного отсека
	_add_box(_body_root, Vector3(1.94, 0.54, 1.10), Vector3(0.0, 1.56, -1.25), mat_glass)
	_add_box(_body_root, Vector3(1.94, 0.50, 1.55), Vector3(0.0, 1.56, 0.55), mat_glass)

	# Верхний кожух редуктора и два газотурбинных двигателя (Ми-2 стиль)
	_add_box(_body_root, Vector3(1.18, 0.52, 2.55), Vector3(0.0, 2.22, -0.05), mat_white)
	_add_cyl(_body_root, 0.20, 0.22, 1.35, Vector3(-0.34, 2.26, -0.95), mat_dark, Vector3(90.0, 0.0, 0.0))
	_add_cyl(_body_root, 0.20, 0.22, 1.35, Vector3(0.34, 2.26, -0.95), mat_dark, Vector3(90.0, 0.0, 0.0))
	# Выхлопные сопла
	_add_cyl(_body_root, 0.14, 0.16, 0.48, Vector3(-0.42, 2.24, 1.25), mat_metal, Vector3(90.0, 18.0, 0.0))
	_add_cyl(_body_root, 0.14, 0.16, 0.48, Vector3(0.42, 2.24, 1.25), mat_metal, Vector3(90.0, -18.0, 0.0))

	# --- 2. Хвостовая балка и оперение ---
	_add_cyl(_body_root, 0.22, 0.48, 5.20, Vector3(0.0, 1.66, 4.35), mat_white, Vector3(90.0, 0.0, 0.0), 10)
	_add_box(_body_root, Vector3(0.46, 0.14, 4.60), Vector3(0.0, 1.48, 4.20), mat_blue)
	# Горизонтальный стабилизатор
	_add_box(_body_root, Vector3(2.35, 0.10, 0.56), Vector3(0.0, 1.66, 5.65), mat_blue)
	# Вертикальный киль
	_add_box(_body_root, Vector3(0.16, 1.65, 0.85), Vector3(0.0, 2.22, 6.75), mat_blue, Vector3(-16.0, 0.0, 0.0))
	_add_box(_body_root, Vector3(0.18, 0.40, 0.72), Vector3(0.0, 2.55, 6.82), mat_white, Vector3(-16.0, 0.0, 0.0))

	# --- 3. Полозковые шасси (лыжи) ---
	for sx in [-1.05, 1.05]:
		_add_cyl(_body_root, 0.06, 0.06, 4.10, Vector3(sx, 0.10, -0.35), mat_metal, Vector3(90.0, 0.0, 0.0), 8)
		_add_cyl(_body_root, 0.055, 0.055, 0.55, Vector3(sx, 0.22, -2.55), mat_metal, Vector3(58.0, 0.0, 0.0), 8)
		_add_cyl(_body_root, 0.045, 0.045, 0.78, Vector3(sx * 0.82, 0.42, -1.35), mat_metal, Vector3(0.0, 0.0, -24.0 * signf(sx)), 8)
		_add_cyl(_body_root, 0.045, 0.045, 0.78, Vector3(sx * 0.82, 0.42, 0.75), mat_metal, Vector3(0.0, 0.0, -24.0 * signf(sx)), 8)

	# --- 4. Главный несущий винт (4 лопасти + диск размытия) ---
	_add_cyl(_body_root, 0.13, 0.18, 0.62, Vector3(0.0, 2.68, -0.15), mat_metal, Vector3.ZERO, 10)
	_main_rotor_pivot = Node3D.new()
	_main_rotor_pivot.name = "MainRotorPivot"
	_main_rotor_pivot.position = Vector3(0.0, 2.98, -0.15)
	_body_root.add_child(_main_rotor_pivot)

	_add_cyl(_main_rotor_pivot, 0.28, 0.30, 0.18, Vector3.ZERO, mat_dark, Vector3.ZERO, 10)
	for i in range(4):
		var blade_holder := Node3D.new()
		blade_holder.rotation_degrees.y = float(i) * 90.0
		_main_rotor_pivot.add_child(blade_holder)
		_add_box(blade_holder, Vector3(0.22, 0.035, 4.95), Vector3(0.0, 0.0, 2.60), mat_dark)
		_add_box(blade_holder, Vector3(0.225, 0.038, 0.42), Vector3(0.0, 0.0, 4.92), mat_yellow)

	# Полупрозрачный диск вращения лопастей (проявляется на полных оборотах)
	var disc_mat := StandardMaterial3D.new()
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc_mat.albedo_color = Color(0.14, 0.16, 0.18, 0.0)
	_rotor_blur_disc = _add_cyl(_main_rotor_pivot, 5.15, 5.15, 0.02, Vector3(0.0, -0.02, 0.0), disc_mat, Vector3.ZERO, 24)

	# --- 5. Рулевой хвостовой винт ---
	_tail_rotor_pivot = Node3D.new()
	_tail_rotor_pivot.name = "TailRotorPivot"
	_tail_rotor_pivot.position = Vector3(0.24, 2.48, 6.85)
	_body_root.add_child(_tail_rotor_pivot)
	_add_cyl(_tail_rotor_pivot, 0.11, 0.11, 0.16, Vector3.ZERO, mat_dark, Vector3(0.0, 0.0, 90.0), 8)
	_add_box(_tail_rotor_pivot, Vector3(0.03, 1.55, 0.13), Vector3(0.04, 0.0, 0.0), mat_dark)
	_add_box(_tail_rotor_pivot, Vector3(0.03, 0.13, 1.55), Vector3(0.04, 0.0, 0.0), mat_dark)

	# --- 6. Полицейские маячки и навигационные огни ---
	var red_emit := _make_mat(Color(1.0, 0.15, 0.12), 0.2, 0.0, Color(1.0, 0.12, 0.10), 4.5)
	var blue_emit := _make_mat(Color(0.15, 0.45, 1.0), 0.2, 0.0, Color(0.12, 0.42, 1.0), 4.5)
	var green_emit := _make_mat(Color(0.15, 0.95, 0.35), 0.2, 0.0, Color(0.15, 0.95, 0.35), 3.2)
	_police_strobe_l = _add_box(_body_root, Vector3(0.22, 0.14, 0.22), Vector3(-0.42, 0.44, -1.65), red_emit)
	_police_strobe_r = _add_box(_body_root, Vector3(0.22, 0.14, 0.22), Vector3(0.42, 0.44, -1.65), blue_emit)
	_add_box(_body_root, Vector3(0.14, 0.12, 0.14), Vector3(-1.18, 1.66, 5.65), red_emit)
	_add_box(_body_root, Vector3(0.14, 0.12, 0.14), Vector3(1.18, 1.66, 5.65), green_emit)

	# --- 7. Поисковый прожектор под носом (SpotLight3D + видимый объёмный конус луча) ---
	_searchlight_pivot = Node3D.new()
	_searchlight_pivot.name = "SearchlightPivot"
	_searchlight_pivot.position = Vector3(0.0, 0.46, -2.85)
	_body_root.add_child(_searchlight_pivot)

	var lamp_emit := _make_mat(Color(1.0, 0.98, 0.90), 0.1, 0.0, Color(1.0, 0.97, 0.88), 6.0)
	_add_cyl(_searchlight_pivot, 0.18, 0.22, 0.34, Vector3(0.0, 0.0, -0.08), mat_dark, Vector3(90.0, 0.0, 0.0), 10)
	_add_cyl(_searchlight_pivot, 0.16, 0.16, 0.06, Vector3(0.0, 0.0, -0.25), lamp_emit, Vector3(90.0, 0.0, 0.0), 10)

	_spot_light = SpotLight3D.new()
	_spot_light.name = "HeliSpotLight"
	_spot_light.light_color = Color(0.95, 0.97, 1.0)
	_spot_light.light_energy = 16.0
	_spot_light.spot_range = SPOTLIGHT_RANGE
	_spot_light.spot_angle = 20.0
	_spot_light.spot_attenuation = 0.65
	_spot_light.shadow_enabled = false
	_spot_light.position = Vector3(0.0, 0.0, -0.30)
	_searchlight_pivot.add_child(_spot_light)

	# Объёмный конус прожектора (единичная длина 1.0 вдоль -Z, масштабируется до земли/цели)
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.22
	cone_mesh.bottom_radius = 0.19
	cone_mesh.height = 1.0
	cone_mesh.radial_segments = 16
	cone_mesh.cap_top = false
	cone_mesh.cap_bottom = false
	var cone_mat := StandardMaterial3D.new()
	cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cone_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cone_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	cone_mat.albedo_color = Color(0.86, 0.92, 1.0, 0.13)

	_beam_cone = MeshInstance3D.new()
	_beam_cone.name = "SearchlightCone"
	# Создаём перевёрнутый усечённый конус: узкий у носа (z=0), широкий у земли (z=-1)
	var beam_cyl := CylinderMesh.new()
	beam_cyl.top_radius = 0.20
	beam_cyl.bottom_radius = 7.2
	beam_cyl.height = 1.0
	beam_cyl.radial_segments = 16
	beam_cyl.cap_top = false
	beam_cyl.cap_bottom = false
	_beam_cone.mesh = beam_cyl
	_beam_cone.material_override = cone_mat
	_beam_cone.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_beam_cone.position = Vector3(0.0, 0.0, -0.5)
	_beam_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_searchlight_pivot.add_child(_beam_cone)

	# Световое пятно на земле (в мировых координатах через top_level)
	_ground_spot = MeshInstance3D.new()
	_ground_spot.name = "GroundSpot"
	var spot_cyl := CylinderMesh.new()
	spot_cyl.top_radius = 6.2
	spot_cyl.bottom_radius = 6.2
	spot_cyl.height = 0.06
	spot_cyl.radial_segments = 20
	_ground_spot.mesh = spot_cyl
	var gspot_mat := StandardMaterial3D.new()
	gspot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gspot_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gspot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gspot_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	gspot_mat.albedo_color = Color(0.90, 0.95, 1.0, 0.22)
	_ground_spot.material_override = gspot_mat
	_ground_spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_spot.top_level = true
	_ground_spot.visible = false
	add_child(_ground_spot)

	# Дым при сильном повреждении
	_smoke_fx = GPUParticles3D.new()
	_smoke_fx.name = "DamageSmoke"
	_smoke_fx.position = Vector3(0.0, 2.2, 1.3)
	_smoke_fx.emitting = false
	_smoke_fx.amount = 24
	_smoke_fx.lifetime = 1.6
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 0.4, 1.0)
	pm.spread = 22.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 6.0
	pm.gravity = Vector3(0.0, 1.8, 0.0)
	pm.color = Color(0.16, 0.16, 0.18, 0.72)
	_smoke_fx.process_material = pm
	var sm_mesh := SphereMesh.new()
	sm_mesh.radius = 0.55
	sm_mesh.height = 1.1
	_smoke_fx.draw_pass_1 = sm_mesh
	_body_root.add_child(_smoke_fx)


func _setup_audio() -> void:
	_rotor_audio = AudioStreamPlayer3D.new()
	_rotor_audio.name = "RotorAudio"
	_rotor_audio.bus = "SFX"
	_rotor_audio.unit_size = 24.0
	_rotor_audio.max_distance = 260.0
	_rotor_audio.volume_db = -6.0
	_rotor_audio.pitch_scale = 0.58
	add_child(_rotor_audio)
	if ResourceLoader.exists(HELI_AUDIO_PATH):
		var st := load(HELI_AUDIO_PATH)
		if st is AudioStreamOggVorbis:
			var ogg := (st as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
			ogg.loop = true
			_rotor_audio.stream = ogg
			_rotor_audio.play()
		elif st is AudioStream:
			_rotor_audio.stream = st as AudioStream
			_rotor_audio.play()


func command_rtb() -> void:
	if state != HeliState.RTB:
		state = HeliState.RTB


func take_damage(amount: float, _from_pos: Vector3 = Vector3.ZERO, _hit_dir: Vector3 = Vector3.ZERO) -> bool:
	if is_retreating_damaged:
		return false
	hp -= amount
	if hp < max_hp * 0.45 and is_instance_valid(_smoke_fx):
		_smoke_fx.emitting = true
	if hp <= 0.0:
		is_retreating_damaged = true
		state = HeliState.RTB
		if is_instance_valid(_smoke_fx):
			_smoke_fx.emitting = true
		GameManager.notify("Полицейский вертолёт подбит и уходит на базу!")
		GameManager.add_wanted_heat(65.0, 4, global_position, "Обстрел полицейского вертолёта")
		return true
	return false


func has_line_of_sight_to_player() -> bool:
	if state == HeliState.TAKEOFF or state == HeliState.RTB or is_retreating_damaged:
		return false
	return _spotted_player


func _get_player_target() -> Node3D:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node
	return get_tree().get_first_node_in_group("player") as Node3D


func _physics_process(delta: float) -> void:
	if GameManager.in_cutscene or GameManager.ui_modal_open:
		return

	# Вращение лопастей и звук двигателя
	var target_rpm := 1.0 if state != HeliState.TAKEOFF else clampf(_takeoff_timer / 1.4, 0.25, 1.0)
	_rotor_rpm = lerpf(_rotor_rpm, target_rpm, clampf(delta * 2.2, 0.0, 1.0))
	if is_instance_valid(_main_rotor_pivot):
		_main_rotor_pivot.rotation.y += (18.5 * _rotor_rpm) * delta
	if is_instance_valid(_tail_rotor_pivot):
		_tail_rotor_pivot.rotation.x += (28.0 * _rotor_rpm) * delta
	if is_instance_valid(_rotor_blur_disc) and _rotor_blur_disc.material_override is StandardMaterial3D:
		var dm := _rotor_blur_disc.material_override as StandardMaterial3D
		dm.albedo_color.a = clampf((_rotor_rpm - 0.55) * 0.72, 0.0, 0.34)
	if is_instance_valid(_rotor_audio):
		var spd_norm := clampf(velocity.length() / MAX_SPEED, 0.0, 1.0)
		_rotor_audio.pitch_scale = lerpf(0.58, 1.06, _rotor_rpm * 0.85 + spd_norm * 0.15)
		_rotor_audio.volume_db = lerpf(-16.0, -3.5, _rotor_rpm)

	# Мигание полицейских маячков
	_strobe_t += delta * 9.5
	var st_phase := sin(_strobe_t) >= 0.0
	if is_instance_valid(_police_strobe_l):
		_police_strobe_l.visible = st_phase
	if is_instance_valid(_police_strobe_r):
		_police_strobe_r.visible = not st_phase

	var target := _get_player_target()
	var desired_vel := Vector3.ZERO

	match state:
		HeliState.TAKEOFF:
			_takeoff_timer += delta
			if _takeoff_timer > 1.25:
				var climb_target_y := maxf(home_helipad_pos.y + 22.0, CRUISE_ALTITUDE)
				desired_vel = Vector3(0.0, 10.5, 0.0)
				if global_position.y >= climb_target_y:
					state = HeliState.PURSUIT
		HeliState.PURSUIT, HeliState.SEARCH:
			if GameManager.wanted_level < 3 or target == null:
				state = HeliState.RTB
			else:
				_update_aerial_los(target)
				var center_pos: Vector3
				if _spotted_player or GameManager.police_seeing_player:
					state = HeliState.PURSUIT
					center_pos = target.global_position
					_last_known_target = center_pos
				else:
					state = HeliState.SEARCH
					center_pos = GameManager.search_zone_center if GameManager.search_zone_active else _last_known_target
					if center_pos == Vector3.ZERO:
						center_pos = target.global_position

				_orbit_angle += (0.48 if state == HeliState.PURSUIT else 0.36) * delta
				var rad := ORBIT_RADIUS if state == HeliState.PURSUIT else 42.0
				var goal := Vector3(
					center_pos.x + cos(_orbit_angle) * rad,
					CRUISE_ALTITUDE + (0.0 if state == HeliState.PURSUIT else 4.0),
					center_pos.z + sin(_orbit_angle) * rad
				)
				var to_goal := goal - global_position
				var dist := to_goal.length()
				var spd := clampf(dist * 0.85, 4.0, MAX_SPEED)
				if dist > 1.5:
					desired_vel = to_goal.normalized() * spd
		HeliState.RTB:
			_spotted_player = false
			var away_goal := home_helipad_pos + Vector3(0.0, 58.0, 0.0)
			if target != null and away_goal.distance_to(target.global_position) < 220.0:
				var away_dir := (global_position - target.global_position)
				away_dir.y = 0.0
				away_dir = away_dir.normalized() if away_dir.length_squared() > 0.1 else Vector3.FORWARD
				away_goal = global_position + away_dir * 260.0 + Vector3(0.0, 26.0, 0.0)
			var to_away := away_goal - global_position
			desired_vel = to_away.normalized() * (MAX_SPEED * 0.95)
			if target == null or global_position.distance_to(target.global_position) > 250.0:
				queue_free()
				return

	velocity = velocity.lerp(desired_vel, clampf(delta * 2.4, 0.0, 1.0))
	global_position += velocity * delta

	# Плавный разворот носа и крен/тангаж корпуса
	var look_vec := Vector3(velocity.x, 0.0, velocity.z)
	if state == HeliState.PURSUIT and target != null and global_position.distance_to(target.global_position) < 62.0:
		var to_p := target.global_position - global_position
		to_p.y = 0.0
		if to_p.length_squared() > 1.0:
			look_vec = to_p.normalized()
	if look_vec.length_squared() > 0.6:
		var target_yaw := atan2(-look_vec.x, -look_vec.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 2.6, 0.0, 1.0))

	if is_instance_valid(_body_root):
		var local_v := global_transform.basis.inverse() * velocity
		var target_pitch := clampf(local_v.z * 0.014, -0.26, 0.22)
		var target_roll := clampf(-local_v.x * 0.022, -0.34, 0.34)
		_body_root.rotation.x = lerpf(_body_root.rotation.x, target_pitch, clampf(delta * 3.2, 0.0, 1.0))
		_body_root.rotation.z = lerpf(_body_root.rotation.z, target_roll, clampf(delta * 3.2, 0.0, 1.0))

	_update_searchlight(delta, target)


func _update_aerial_los(target: Node3D) -> void:
	var dist := global_position.distance_to(target.global_position)
	if dist > 86.0:
		_spotted_player = false
		return
	var space := get_world_3d().direct_space_state if (is_inside_tree() and get_world_3d() != null) else null
	if space == null:
		_spotted_player = false
		return
	var from := global_position + Vector3(0.0, -0.6, 0.0)
	var to := target.global_position + Vector3(0.0, 1.25, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	_spotted_player = hit.is_empty()


func _update_searchlight(delta: float, target: Node3D) -> void:
	var light_active := (state == HeliState.PURSUIT or state == HeliState.SEARCH) and not is_retreating_damaged
	if is_instance_valid(_spot_light):
		_spot_light.visible = light_active
	if is_instance_valid(_beam_cone):
		_beam_cone.visible = light_active
	if is_instance_valid(_ground_spot):
		_ground_spot.visible = light_active
	if not light_active or not is_instance_valid(_searchlight_pivot):
		return

	var desired_aim := global_position + Vector3(0.0, -CRUISE_ALTITUDE, 0.0)
	if _spotted_player and target != null:
		desired_aim = target.global_position + Vector3(0.0, 0.8, 0.0)
	else:
		_search_sweep_t += delta * 1.15
		var center := GameManager.search_zone_center if GameManager.search_zone_active else _last_known_target
		if center == Vector3.ZERO:
			center = Vector3(global_position.x, 0.0, global_position.z)
		desired_aim = Vector3(
			center.x + sin(_search_sweep_t) * 24.0,
			0.4,
			center.z + sin(_search_sweep_t * 1.7) * 20.0
		)

	_spotlight_aim_pos = _spotlight_aim_pos.lerp(desired_aim, clampf(delta * (5.5 if _spotted_player else 2.2), 0.0, 1.0))
	var pivot_pos := _searchlight_pivot.global_position
	if pivot_pos.distance_to(_spotlight_aim_pos) > 1.0:
		_searchlight_pivot.look_at(_spotlight_aim_pos, Vector3.UP)

	var beam_len := clampf(pivot_pos.distance_to(_spotlight_aim_pos), 6.0, SPOTLIGHT_RANGE)
	var hit_pt := _spotlight_aim_pos
	var space := get_world_3d().direct_space_state if (is_inside_tree() and get_world_3d() != null) else null
	if space != null:
		var dir := (_spotlight_aim_pos - pivot_pos).normalized()
		var q := PhysicsRayQueryParameters3D.create(pivot_pos, pivot_pos + dir * SPOTLIGHT_RANGE, 1)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			hit_pt = hit["position"]
			beam_len = clampf(pivot_pos.distance_to(hit_pt), 6.0, SPOTLIGHT_RANGE)

	if is_instance_valid(_beam_cone):
		_beam_cone.scale = Vector3(1.0, beam_len, 1.0)
		_beam_cone.position = Vector3(0.0, 0.0, -beam_len * 0.5)
	if is_instance_valid(_ground_spot):
		_ground_spot.global_position = Vector3(hit_pt.x, hit_pt.y + 0.08, hit_pt.z)
