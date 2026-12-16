class_name NpcBase
extends CharacterBody3D
## Базовый класс для всех NPC (риг, анимации, навигация, модульное оружие с двуручным IK, урон и смерть).

signal died(npc: NpcBase)

const GRAVITY := 18.0
const WeaponPoseModScript := preload("res://scripts/weapon_pose_modifier.gd")
const HumanoidAnimCtrlScript := preload("res://scripts/humanoid_anim_controller.gd")
const CharacterAssetLoaderScript := preload("res://scripts/character_asset_loader.gd")
const NPC_WEAPON_SCENES := {
	"pm": "res://scenes/weapons/weapon_pm.tscn",
	"shotgun": "res://scenes/weapons/weapon_shotgun.tscn",
	"aksu": "res://scenes/weapons/weapon_aksu.tscn",
}
const NPC_HAND_MOUNT_POS := Vector3(0.0, 0.056, 0.018)
const NPC_HAND_MOUNT_ROT_DEG := Vector3(90.0, 0.0, 0.0)

static var _shared_appearance_mats: Dictionary = {}

@export var max_hp: float = 100.0
@export var walk_speed: float = 2.6
@export var run_speed: float = 5.6
@export var skin_color: Color = Color(0.86, 0.70, 0.58)
@export var jacket_color: Color = Color(0.35, 0.38, 0.42)
@export var pants_color: Color = Color(0.16, 0.17, 0.20)
@export var hair_color: Color = Color(0.18, 0.13, 0.09)
@export var shirt_color: Color = Color(0.75, 0.76, 0.74)
@export var shoes_color: Color = Color(0.14, 0.12, 0.11)
@export var hat_style: String = "none" # "none", "cap", "helmet", "ushanka"
@export var accessory_style: String = "none" # "none", "glasses", "dps_vest"
@export var equipped_weapon: String = "none" # "none", "pm", "shotgun", "aksu"
@export var character_model_id: String = "" # ID модели из CharacterAssetLoader (17 персонажей Blender)
@export var model_yaw_offset_deg: float = 0.0

var _using_blender_character_glb: bool = false

var hp: float = 100.0
var is_dead: bool = false
var _death_anim_played: bool = false
var _hit_react_timer: float = 0.0
var _shoot_anim_timer: float = 0.0
var _current_anim: String = ""

var _col_shape: CollisionShape3D
var _visual_root: Node3D
var _nav_agent: NavigationAgent3D
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _anim_ctrl: HumanoidAnimCtrlScript
var _hand_attachment: BoneAttachment3D
var _head_attachment: BoneAttachment3D
var _chest_attachment: BoneAttachment3D
var _hat_node: Node3D
var _accessory_node: Node3D
var _weapon_holder: Node3D
var _muzzle_point: Marker3D
var _weapon_pose_mod: WeaponPoseModScript
var _npc_aiming: bool = false
var _npc_in_cover: bool = false
var _npc_aim_pitch: float = 0.0


func _ready() -> void:
	if not is_in_group("npc"):
		add_to_group("npc")
	collision_layer = 8
	collision_mask = 15
	hp = max_hp

	_col_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	if _visual_root == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)
	_nav_agent = get_node_or_null("NavigationAgent3D") as NavigationAgent3D

	_setup_rig()
	_on_npc_ready()


func _on_npc_ready() -> void:
	pass


func _resolve_character_model_id() -> String:
	return character_model_id


func _setup_rig() -> void:
	_using_blender_character_glb = false
	var cid := _resolve_character_model_id()
	if cid != "" and CharacterAssetLoaderScript.has_character(cid):
		var loaded: Dictionary = CharacterAssetLoaderScript.instantiate_character(cid, true)
		var inst := loaded.get("root") as Node3D
		if inst != null:
			_using_blender_character_glb = true
			inst.rotation_degrees.y = model_yaw_offset_deg
			_visual_root.add_child(inst)
			_skeleton = loaded.get("skeleton") as Skeleton3D
			_anim_player = loaded.get("anim_player") as AnimationPlayer
			_bind_rig(inst)
			_attach_weapon(equipped_weapon)
			return

	var rig_path := "res://assets/blender/humanoid_rig.glb"
	if ResourceLoader.exists(rig_path):
		var packed := load(rig_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				inst.rotation_degrees.y = model_yaw_offset_deg
				_visual_root.add_child(inst)
				_bind_rig(inst)
				_attach_hat()
				_attach_accessory()
				_attach_weapon(equipped_weapon)
				return

	_build_fallback_mesh()
	_attach_weapon(equipped_weapon)


func _bind_rig(root_node: Node) -> void:
	for node in _get_all_descendants(root_node):
		if node is Skeleton3D and _skeleton == null:
			_skeleton = node as Skeleton3D
		elif node is AnimationPlayer and _anim_player == null:
			_anim_player = node as AnimationPlayer
		elif not _using_blender_character_glb and node is MeshInstance3D:
			apply_appearance_to_mesh(node as MeshInstance3D)

	if is_instance_valid(_anim_player):
		var loop_anims := [
			"Idle", "Idle_LookAround", "Idle_HandsInPockets", "Idle_CombatReady",
			"Walk", "Jog", "Run", "Sprint", "Fall_Loop",
			"Walk_Bwd", "Strafe_L", "Strafe_R", "Run_Bwd", "Run_Strafe_L", "Run_Strafe_R",
			"Cover_Idle_L", "Cover_Idle_R", "Cover_Move_L", "Cover_Move_R",
			"Aim_Pistol", "Aim_Rifle", "Drive_Idle", "Robbery_Crack",
			"Hands_Up", "Panic_Flee", "Talk_Gesture", "Block_Guard",
			"Phone_Call", "Car_Passenger_Idle", "Crouch_Idle", "Crouch_Aim_Rifle",
			"Smoke_Lean", "Phone_Check_Idle", "Wrench_Work", "Coffee_Sip"
		]
		for anim_name in loop_anims:
			if _anim_player.has_animation(anim_name):
				var anim := _anim_player.get_animation(anim_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		_anim_ctrl = HumanoidAnimCtrlScript.new() as HumanoidAnimCtrlScript
		_anim_ctrl.setup(_anim_player)

	if is_instance_valid(_skeleton):
		_hand_attachment = BoneAttachment3D.new()
		_hand_attachment.bone_name = "Hand_R"
		_skeleton.add_child(_hand_attachment)

		_head_attachment = BoneAttachment3D.new()
		_head_attachment.bone_name = "Head"
		_skeleton.add_child(_head_attachment)

		_chest_attachment = BoneAttachment3D.new()
		_chest_attachment.bone_name = "Chest"
		_skeleton.add_child(_chest_attachment)

		_weapon_pose_mod = WeaponPoseModScript.new() as WeaponPoseModScript
		_weapon_pose_mod.name = "NpcWeaponPoseModifier"
		_skeleton.add_child(_weapon_pose_mod)


func apply_appearance_to_mesh(mesh_inst: MeshInstance3D) -> void:
	if _using_blender_character_glb or mesh_inst.mesh == null:
		return
	if is_instance_valid(_hat_node) and (mesh_inst == _hat_node or _hat_node.is_ancestor_of(mesh_inst)):
		return
	if is_instance_valid(_accessory_node) and (mesh_inst == _accessory_node or _accessory_node.is_ancestor_of(mesh_inst)):
		return
	if is_instance_valid(_weapon_holder) and (mesh_inst == _weapon_holder or _weapon_holder.is_ancestor_of(mesh_inst)):
		return
	# Слоты 0..5: Skin, Jacket, Pants, Hair, Shirt, Shoes. Слоты 6..8 (глаза и металлическая фурнитура) не трогаем.
	var slot_specs := [
		{"color": skin_color, "roughness": 0.62},   # 0=Skin
		{"color": jacket_color, "roughness": 0.72}, # 1=Jacket
		{"color": pants_color, "roughness": 0.80},  # 2=Pants
		{"color": hair_color, "roughness": 0.82},   # 3=Hair
		{"color": shirt_color, "roughness": 0.78},  # 4=Shirt
		{"color": shoes_color, "roughness": 0.52},  # 5=Shoes
	]
	var cnt := mesh_inst.mesh.get_surface_count()
	for i in mini(cnt, slot_specs.size()):
		var spec: Dictionary = slot_specs[i]
		var col: Color = spec["color"]
		var rough := float(spec["roughness"])
		var mkey := "%d_%s_%.2f" % [i, col.to_html(false), rough]
		var mat := _shared_appearance_mats.get(mkey) as StandardMaterial3D
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.albedo_color = col
			mat.roughness = rough
			_shared_appearance_mats[mkey] = mat
		mesh_inst.set_surface_override_material(i, mat)


func _build_fallback_mesh() -> void:
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.27
	cap.height = 1.42
	body.mesh = cap
	body.position = Vector3(0.0, 0.85, 0.0)
	var jmat := StandardMaterial3D.new()
	jmat.albedo_color = jacket_color
	body.material_override = jmat
	_visual_root.add_child(body)

	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.18
	sph.height = 0.36
	head.mesh = sph
	head.position = Vector3(0.0, 1.66, 0.0)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = skin_color
	head.material_override = smat
	_visual_root.add_child(head)


func _attach_hat() -> void:
	if is_instance_valid(_hat_node):
		if _hat_node.get_parent() != null:
			_hat_node.get_parent().remove_child(_hat_node)
		_hat_node.queue_free()
		_hat_node = null
	if is_instance_valid(_head_attachment):
		var existing := _head_attachment.get_node_or_null("NpcHat")
		if is_instance_valid(existing):
			_head_attachment.remove_child(existing)
			existing.queue_free()
	if hat_style == "none" or hat_style == "" or not is_instance_valid(_head_attachment):
		return

	var hat_paths := {
		"helmet": "res://assets/blender/hat_helmet.glb",
		"cap": "res://assets/blender/hat_cap.glb",
		"ushanka": "res://assets/blender/hat_ushanka.glb",
	}
	var glb_path: String = hat_paths.get(hat_style, "")
	if glb_path != "" and ResourceLoader.exists(glb_path):
		var packed := load(glb_path) as PackedScene
		if packed != null:
			var hat_inst := packed.instantiate() as Node3D
			if hat_inst != null:
				hat_inst.name = "NpcHat"
				hat_inst.position = Vector3(0.0, 0.195, 0.0)
				hat_inst.rotation = Vector3.ZERO
				hat_inst.scale = Vector3.ONE
				_head_attachment.add_child(hat_inst)
				_hat_node = hat_inst
				return

	var hat := MeshInstance3D.new()
	hat.name = "NpcHat"
	var mat := StandardMaterial3D.new()
	if hat_style == "helmet":
		var sph := SphereMesh.new()
		sph.radius = 0.15
		sph.height = 0.16
		hat.mesh = sph
		hat.position = Vector3(0.0, 0.21, 0.0)
		mat.albedo_color = Color(0.12, 0.13, 0.15)
		mat.roughness = 0.4
	elif hat_style == "cap":
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.13
		cyl.bottom_radius = 0.14
		cyl.height = 0.09
		hat.mesh = cyl
		hat.position = Vector3(0.0, 0.23, 0.0)
		mat.albedo_color = Color(0.10, 0.18, 0.36)
	else: # ushanka
		var box := BoxMesh.new()
		box.size = Vector3(0.24, 0.13, 0.24)
		hat.mesh = box
		hat.position = Vector3(0.0, 0.22, 0.0)
		mat.albedo_color = Color(0.28, 0.24, 0.20)
	hat.material_override = mat
	_head_attachment.add_child(hat)
	_hat_node = hat


func _attach_accessory() -> void:
	if is_instance_valid(_accessory_node):
		if _accessory_node.get_parent() != null:
			_accessory_node.get_parent().remove_child(_accessory_node)
		_accessory_node.queue_free()
		_accessory_node = null
	for att in [_head_attachment, _chest_attachment]:
		if is_instance_valid(att):
			var existing := (att as Node).get_node_or_null("NpcAccessory")
			if is_instance_valid(existing):
				(att as Node).remove_child(existing)
				existing.queue_free()

	if accessory_style == "none" or accessory_style == "":
		return

	var target_attachment: BoneAttachment3D = null
	var glb_path := ""
	if accessory_style == "glasses":
		target_attachment = _head_attachment
		glb_path = "res://assets/blender/acc_glasses.glb"
	elif accessory_style == "dps_vest":
		target_attachment = _chest_attachment
		glb_path = "res://assets/blender/acc_dps_vest.glb"

	if not is_instance_valid(target_attachment) or glb_path == "":
		return
	if not ResourceLoader.exists(glb_path):
		return
	var packed := load(glb_path) as PackedScene
	if packed == null:
		return
	var acc_inst := packed.instantiate() as Node3D
	if acc_inst == null:
		return
	acc_inst.name = "NpcAccessory"
	acc_inst.position = Vector3.ZERO
	acc_inst.rotation = Vector3.ZERO
	acc_inst.scale = Vector3(1.04, 1.01, 1.06) if accessory_style == "dps_vest" else Vector3.ONE
	target_attachment.add_child(acc_inst)
	_accessory_node = acc_inst


func _attach_weapon(wid: String) -> void:
	if is_instance_valid(_weapon_holder):
		_weapon_holder.queue_free()
		_weapon_holder = null
		_muzzle_point = null

	if wid == "none" or wid == "" or wid == "fists":
		return

	var parent_node: Node3D = _hand_attachment if is_instance_valid(_hand_attachment) else _visual_root
	var scene_path: String = NPC_WEAPON_SCENES.get(wid, "res://scenes/weapons/weapon_pm.tscn")
	if ResourceLoader.exists(scene_path):
		var packed := load(scene_path) as PackedScene
		if packed != null:
			_weapon_holder = packed.instantiate() as Node3D

	if _weapon_holder == null:
		_weapon_holder = Node3D.new()
	_weapon_holder.name = "NpcWeapon_" + wid
	if is_instance_valid(_hand_attachment):
		# ИСПРАВЛЕНО: +90° по X ставит ствол строго вперёд по Hand_R (+Y) и в правую ладонь!
		_weapon_holder.rotation_degrees = NPC_HAND_MOUNT_ROT_DEG
		_weapon_holder.position = NPC_HAND_MOUNT_POS
	parent_node.add_child(_weapon_holder)

	if _weapon_holder.has_method("set_owner_is_player"):
		_weapon_holder.call("set_owner_is_player", false)
	if _weapon_holder.has_method("get_muzzle_marker"):
		_muzzle_point = _weapon_holder.call("get_muzzle_marker") as Marker3D
	if _muzzle_point == null:
		_muzzle_point = _weapon_holder.get_node_or_null("Muzzle") as Marker3D
	if _muzzle_point == null:
		_muzzle_point = Marker3D.new()
		_muzzle_point.position = Vector3(0.0, 0.03, -0.46 if wid != "pm" else -0.18)
		_weapon_holder.add_child(_muzzle_point)


func _physics_process(delta: float) -> void:
	if _hit_react_timer > 0.0:
		_hit_react_timer = maxf(0.0, _hit_react_timer - delta)
	if _shoot_anim_timer > 0.0:
		_shoot_anim_timer = maxf(0.0, _shoot_anim_timer - delta)

	if is_dead:
		if is_instance_valid(_weapon_pose_mod):
			_weapon_pose_mod.pose_enabled = false
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
			velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	_npc_physics(delta)
	move_and_slide()
	_sync_npc_weapon_pose()


func _sync_npc_weapon_pose() -> void:
	if not is_instance_valid(_weapon_pose_mod):
		return
	var has_gun := equipped_weapon in ["pm", "shotgun", "aksu"] and is_instance_valid(_weapon_holder) and _weapon_holder.visible
	_weapon_pose_mod.pose_enabled = has_gun and not is_dead and not GameManager.in_cutscene
	if not _weapon_pose_mod.pose_enabled:
		return
	var spd := Vector2(velocity.x, velocity.z).length()
	_weapon_pose_mod.weapon_id = equipped_weapon
	_weapon_pose_mod.weapon_rig = _weapon_holder
	_weapon_pose_mod.aiming = _npc_aiming or _shoot_anim_timer > 0.0
	_weapon_pose_mod.firing_recent = _shoot_anim_timer > 0.0
	_weapon_pose_mod.aim_pitch = _npc_aim_pitch
	_weapon_pose_mod.move_speed_norm = clampf(spd / maxf(0.5, walk_speed), 0.0, 1.3)
	_weapon_pose_mod.is_sprinting = spd > walk_speed * 1.45
	_weapon_pose_mod.in_cover = _npc_in_cover
	_weapon_pose_mod.cover_peek_blend = 1.0 if (_npc_in_cover and _npc_aiming) else 0.0


func _npc_physics(_delta: float) -> void:
	pass


func steer_towards(target_pos: Vector3, move_speed: float, delta: float) -> void:
	var next_pt := target_pos
	if is_instance_valid(_nav_agent):
		_nav_agent.target_position = target_pos
		var nav_pt := _nav_agent.get_next_path_position()
		if nav_pt.distance_squared_to(global_position) > 0.04:
			next_pt = nav_pt

	# Лёгкая хромота при тяжёлом ранении (< 35% HP)
	var eff_speed := move_speed * (0.80 if (hp < max_hp * 0.35 and not is_dead) else 1.0)
	var dir := next_pt - global_position
	dir.y = 0.0
	if dir.length_squared() > 0.01:
		dir = dir.normalized()
		var sep := _compute_npc_separation()
		var combined := dir + sep * 0.72
		combined.y = 0.0
		if combined.length_squared() > 0.001:
			combined = combined.normalized()
		else:
			combined = dir
		velocity.x = lerpf(velocity.x, combined.x * eff_speed, 10.0 * delta)
		velocity.z = lerpf(velocity.z, combined.z * eff_speed, 10.0 * delta)
		face_direction(dir, delta)
	else:
		stop_moving(delta)


var _pop_mgr_cache: Node = null


func _compute_npc_separation() -> Vector3:
	if not is_inside_tree():
		return Vector3.ZERO
	if not is_instance_valid(_pop_mgr_cache):
		_pop_mgr_cache = get_tree().get_first_node_in_group("city_population")
	if is_instance_valid(_pop_mgr_cache) and _pop_mgr_cache.has_method("get_npc_separation_cached"):
		var mt_sep: Dictionary = _pop_mgr_cache.call("get_npc_separation_cached", get_instance_id())
		if bool(mt_sep.get("has_data", false)):
			return mt_sep.get("vec", Vector3.ZERO) as Vector3
	var push := Vector3.ZERO
	var count := 0
	for n in get_tree().get_nodes_in_group("npc"):
		if n == self or not is_instance_valid(n) or not (n is Node3D):
			continue
		if bool(n.get("is_dead")):
			continue
		var diff := global_position - (n as Node3D).global_position
		diff.y = 0.0
		var d_sq := diff.length_squared()
		if d_sq > 0.001 and d_sq < 1.35 * 1.35:
			var d := sqrt(d_sq)
			push += (diff / d) * ((1.35 - d) / 1.35)
			count += 1
			if count >= 4:
				break
	return push.limit_length(1.2)


func find_tactical_cover_spot(threat_pos: Vector3, faction: String, flank_bias: float = 0.0, preferred_dist: float = 15.0) -> Vector3:
	## Единый тактический поиск реального укрытия (стены, углы, машины) с бронированием в TacticalAICoordinator!
	if not is_inside_tree() or get_world_3d() == null:
		return Vector3.ZERO
	var space := get_world_3d().direct_space_state
	var coord := TacticalAICoordinator.get_or_create(get_tree())
	var my_id := get_instance_id()
	var to_threat := threat_pos - global_position
	to_threat.y = 0.0
	if to_threat.length_squared() < 1.0:
		return Vector3.ZERO
	var base_dir := to_threat.normalized()
	var right_dir := Vector3(-base_dir.z, 0.0, base_dir.x)

	var best_spot := Vector3.ZERO
	var best_score := -9999.0
	var ray_angles: Array[float] = [-1.45, -1.10, -0.75, -0.40, 0.0, 0.40, 0.75, 1.10, 1.45, 2.20, -2.20]
	var origin := global_position + Vector3(0.0, 1.0, 0.0)

	for ang in ray_angles:
		var probe_dir := base_dir.rotated(Vector3.UP, ang)
		var q := PhysicsRayQueryParameters3D.create(origin, origin + probe_dir * 16.0, 1 | 4)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var hpos: Vector3 = hit["position"]
		var hnorm: Vector3 = hit["normal"]
		hnorm.y = 0.0
		if hnorm.length_squared() < 0.01:
			continue
		hnorm = hnorm.normalized()
		# Ставим точку укрытия с обратной от угрозы стороны (или за нормалью препятствия)
		var cand := Vector3(hpos.x, global_position.y, hpos.z) + hnorm * 0.95
		var cand_to_threat := threat_pos - cand
		cand_to_threat.y = 0.0
		var c_dist := cand_to_threat.length()
		if c_dist < 6.0 or c_dist > 34.0:
			continue
		if coord != null and coord.is_cover_taken(cand, my_id):
			continue
		# Проверяем, что точка действительно закрыта от линии огня угрозы на уровне груди (Y=1.05)!
		var los_q := PhysicsRayQueryParameters3D.create(cand + Vector3(0.0, 1.05, 0.0), threat_pos + Vector3(0.0, 1.2, 0.0), 1 | 4)
		los_q.exclude = [get_rid()]
		if space.intersect_ray(los_q).is_empty():
			continue

		var move_cost := global_position.distance_to(cand)
		var dist_err := absf(c_dist - preferred_dist)
		var flank_score := 0.0
		if absf(flank_bias) > 0.1:
			var lat := (cand - global_position).dot(right_dir)
			flank_score = clampf(lat * flank_bias * 0.45, -4.0, 6.0)
		var score := 25.0 - move_cost * 0.75 - dist_err * 0.55 + flank_score
		if score > best_score:
			best_score = score
			best_spot = cand

	if best_spot != Vector3.ZERO and coord != null:
		coord.reserve_cover(my_id, best_spot, faction)
	return best_spot


func stop_moving(delta: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, 12.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 12.0 * delta)


func face_direction(dir: Vector3, delta: float) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.001:
		return
	flat = flat.normalized()
	var target_yaw := atan2(-flat.x, -flat.z)
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, minf(1.0, 7.5 * delta))


func cutscene_face_point(target: Vector3, blend_weight: float = 1.0) -> void:
	var flat := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if flat.length_squared() < 0.0004:
		return
	var target_yaw := atan2(-flat.x, -flat.z)
	if is_instance_valid(_visual_root):
		if blend_weight >= 0.99:
			_visual_root.rotation.y = target_yaw
		else:
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, clampf(blend_weight, 0.0, 1.0))


func get_cutscene_skeleton() -> Skeleton3D:
	return _skeleton


func shoot_at(target_pos: Vector3, spread: float, damage: float) -> void:
	if is_dead:
		return
	_shoot_anim_timer = 0.32
	_npc_aiming = true
	var muzzle := _muzzle_point.global_position if is_instance_valid(_muzzle_point) else (global_position + Vector3(0, 1.38, 0) - _visual_root.global_transform.basis.z * 0.5)
	var to_t := target_pos - muzzle
	var horiz_d := maxf(0.5, Vector2(to_t.x, to_t.z).length())
	_npc_aim_pitch = clampf(atan2(to_t.y, horiz_d), -0.45, 0.45)

	if is_instance_valid(_weapon_holder) and _weapon_holder.has_method("trigger_fire"):
		_weapon_holder.call("trigger_fire", 1, true)
	if is_instance_valid(_weapon_pose_mod):
		_weapon_pose_mod.add_recoil_impulse(equipped_weapon if equipped_weapon != "none" else "pm")

	var vfx := VfxManager.get_or_create(get_tree())
	_play_sfx("shot_" + (equipped_weapon if equipped_weapon != "none" else "pm"), muzzle)

	var pellets := 5 if equipped_weapon == "shotgun" else 1
	var pellet_dmg := (damage / 3.2) if pellets > 1 else damage
	var space := get_world_3d().direct_space_state
	for _p in range(pellets):
		var dir := to_t.normalized()
		dir = (dir + Vector3(randf_range(-spread, spread), randf_range(-spread * 0.6, spread * 0.6), randf_range(-spread, spread))).normalized()
		var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + dir * 65.0, 1 | 2 | 4 | 8)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		var end_pt := muzzle + dir * 65.0
		if not hit.is_empty():
			end_pt = hit["position"]
			var col: Object = hit["collider"]
			var surf := "concrete"
			if col is Node:
				var n := col as Node
				if n.is_in_group("player") or n.is_in_group("npc"):
					surf = "blood"
				elif n.is_in_group("vehicles") or n is VehicleBody3D:
					surf = "metal"
			if vfx != null:
				vfx.spawn_impact(end_pt, hit["normal"], surf)
			if col is Node:
				var target := _find_damageable(col as Node)
				if target != null and target.has_method("take_damage") and target != self:
					target.call("take_damage", pellet_dmg, global_position, dir)

		if vfx != null:
			vfx.spawn_tracer(muzzle, end_pt)


func play_npc_reload_vfx(_duration: float = 1.35) -> void:
	if is_instance_valid(_weapon_holder) and _weapon_holder.has_method("start_reload"):
		_weapon_holder.call("start_reload", true, 2)
	else:
		_play_sfx("reload", global_position)


func _find_damageable(node: Node) -> Node:
	var cur := node
	while cur != null:
		if cur.has_method("take_damage"):
			return cur
		cur = cur.get_parent()
	return null


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO) -> bool:
	if is_dead or amount <= 0.0:
		return false
	hp -= amount
	_hit_react_timer = 0.28
	if _current_anim == "Hit_React":
		_current_anim = ""
	if hit_dir.length_squared() > 0.01:
		velocity += Vector3(hit_dir.x, 0.15, hit_dir.z).normalized() * 3.2
	_on_damaged(from_pos)

	if hp <= 0.0:
		_die()
		return true
	return false


func _on_damaged(_from_pos: Vector3) -> void:
	pass


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	if is_inside_tree():
		var coord := get_tree().get_first_node_in_group("tactical_coordinator") as TacticalAICoordinator
		if is_instance_valid(coord):
			coord.release_cover(get_instance_id())
	set_collision_layer(0)
	set_collision_mask(1)
	play_anim("Death")
	_death_anim_played = true
	_on_died()
	died.emit(self)
	get_tree().create_timer(10.0).timeout.connect(func() -> void:
		if is_instance_valid(self):
			queue_free()
	)


func _exit_tree() -> void:
	if is_inside_tree():
		var coord := get_tree().get_first_node_in_group("tactical_coordinator") as TacticalAICoordinator
		if is_instance_valid(coord):
			coord.release_cover(get_instance_id())


func _on_died() -> void:
	pass


func _resolve_anim_name(anim_name: String) -> String:
	if not is_instance_valid(_anim_player):
		return ""
	if _anim_player.has_animation(anim_name):
		return anim_name
	var fallbacks := {
		"Idle_LookAround": "Idle",
		"Idle_HandsInPockets": "Idle",
		"Idle_CombatReady": "Idle",
		"Jog": "Walk",
		"Sprint": "Run",
		"Fall_Loop": "Jump",
		"Land_Soft": "Idle",
		"Land_Heavy": "Idle",
		"Punch_Combo_1": "Melee_Swing",
		"Punch_Combo_2": "Melee_Swing",
		"Punch_Combo_3": "Melee_Swing",
		"Block_Guard": "Idle",
		"Car_Passenger_Idle": "Idle",
		"Phone_Call": "Idle",
		"Interact_Grab": "Idle",
	}
	var fb: String = fallbacks.get(anim_name, "")
	if fb != "" and _anim_player.has_animation(fb):
		return fb
	return ""


func play_anim(anim_name: String, blend: float = 0.18, speed: float = 1.0) -> void:
	if _death_anim_played:
		return
	if not is_instance_valid(_anim_player):
		return
	# Когда не в кат-сцене — используем плавный AnimationTree (BlendSpace1D / 8-way BlendSpace2D + Transition)
	if _anim_ctrl != null and _anim_ctrl.is_ready() and not GameManager.in_cutscene:
		_anim_ctrl.set_bypass(false)
		if anim_name in ["Idle", "Walk", "Jog", "Run", "Sprint"]:
			var h_vel := Vector3(velocity.x, 0.0, velocity.z)
			var h_spd := h_vel.length()
			var max_spd := maxf(run_speed, 5.6)
			var speed_norm := clampf(h_spd / max_spd, 0.0, 1.0)
			if anim_name == "Idle" and h_spd < 0.2:
				speed_norm = 0.0
			var use_strafe := _npc_aiming and h_spd > 0.25
			var local_vec := Vector2(0.0, speed_norm)
			if use_strafe and is_instance_valid(_visual_root):
				var vf := -_visual_root.global_transform.basis.z
				var vr := _visual_root.global_transform.basis.x
				vf.y = 0.0
				vr.y = 0.0
				vf = vf.normalized() if vf.length_squared() > 0.001 else Vector3.FORWARD
				vr = vr.normalized() if vr.length_squared() > 0.001 else Vector3.RIGHT
				var ref_s := maxf(walk_speed, 2.2)
				local_vec = Vector2(clampf(h_vel.dot(vr) / ref_s, -1.0, 1.0), clampf(h_vel.dot(vf) / ref_s, -1.0, 1.0))
			_anim_ctrl.update_locomotion(speed_norm, local_vec, use_strafe, clampf(speed, 0.75, 1.25), 0.033)
			_current_anim = anim_name
			return
		var resolved_st := _resolve_anim_name(anim_name)
		if resolved_st != "" and _anim_ctrl.has_state(resolved_st):
			var restart := resolved_st in ["Hit_React", "Melee_Swing", "Punch_Combo_1", "Punch_Combo_2", "Punch_Combo_3"]
			if resolved_st == "Hit_React" and _current_anim == "Hit_React":
				return
			_anim_ctrl.set_override_state(resolved_st, restart)
			_current_anim = resolved_st
			return
	elif _anim_ctrl != null and _anim_ctrl.is_ready():
		_anim_ctrl.set_bypass(true)

	var resolved := _resolve_anim_name(anim_name)
	if resolved == "":
		return
	if resolved == "Hit_React" and _current_anim == "Hit_React":
		return
	if _current_anim == resolved and _anim_player.is_playing():
		return
	_current_anim = resolved
	var effective_blend := blend
	if is_equal_approx(blend, 0.18):
		if resolved == "Hit_React" or resolved == "Death" or resolved.begins_with("Shoot_"):
			effective_blend = 0.10
		elif resolved == "Panic_Flee":
			effective_blend = 0.14
	_anim_player.play(resolved, effective_blend, speed)


func _get_all_descendants(node: Node) -> Array[Node]:
	var res: Array[Node] = []
	for c in node.get_children():
		res.append(c)
		res.append_array(_get_all_descendants(c))
	return res


func _play_sfx(sfx_name: String, pos: Vector3) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	if pos != Vector3.ZERO and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", sfx_name, pos)
	elif vm.has_method("play_sfx"):
		vm.call("play_sfx", sfx_name)


func _play_bark(category: String, pos: Vector3) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm == null:
		return
	if vm.has_method("play_bark"):
		vm.call("play_bark", category, pos)
