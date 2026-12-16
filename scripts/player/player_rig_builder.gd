extends Node
## Сборка 3D-рига игрока (Олег/Аля), fallback-модель, навешивание оружия и воспроизведение анимаций.

const WeaponPoseModScript := preload("res://scripts/weapon_pose_modifier.gd")
const HumanoidAnimCtrlScript := preload("res://scripts/humanoid_anim_controller.gd")
const CharacterAssetLoaderScript := preload("res://scripts/character_asset_loader.gd")

const WEAPON_SCENE_PATHS := {
	"pm": "res://scenes/weapons/weapon_pm.tscn",
	"shotgun": "res://scenes/weapons/weapon_shotgun.tscn",
	"aksu": "res://scenes/weapons/weapon_aksu.tscn",
}
const HAND_MOUNT_POS := Vector3(0.0, 0.056, 0.018)
const HAND_MOUNT_ROT_DEG := Vector3(90.0, 0.0, 0.0)

var skeleton: Skeleton3D = null
var anim_player: AnimationPlayer = null
var anim_ctrl: HumanoidAnimCtrlScript = null
var hand_attachment: BoneAttachment3D = null
var weapon_pose_mod: WeaponPoseModScript = null
var weapon_nodes: Dictionary = {}
var muzzle_points: Dictionary = {}
var current_anim: String = ""
var using_blender_character_glb: bool = false

var _visual_root: Node3D = null


func setup(visual_root: Node3D) -> void:
	_visual_root = visual_root


func apply_hero_identity(hero_id: String, model_yaw_offset_deg: float) -> String:
	var target_id := hero_id if hero_id != "" else "oleg"
	using_blender_character_glb = false

	anim_ctrl = null
	skeleton = null
	anim_player = null
	hand_attachment = null
	weapon_pose_mod = null
	weapon_nodes.clear()
	muzzle_points.clear()
	current_anim = ""

	for child in _visual_root.get_children():
		_visual_root.remove_child(child)
		child.queue_free()
	_visual_root.position = Vector3.ZERO
	_visual_root.rotation = Vector3.ZERO
	_visual_root.scale = Vector3.ONE

	var loaded_char: Dictionary = CharacterAssetLoaderScript.instantiate_character(target_id, true)
	var inst := loaded_char.get("root") as Node3D
	if inst != null:
		using_blender_character_glb = true
		inst.rotation_degrees.y = model_yaw_offset_deg
		_visual_root.add_child(inst)
		skeleton = loaded_char.get("skeleton") as Skeleton3D
		anim_player = loaded_char.get("anim_player") as AnimationPlayer
		_bind_rig_nodes(inst, false)
		_attach_weapons_to_hand()
		return target_id

	var rig_path := "res://assets/blender/humanoid_rig.glb"
	if ResourceLoader.exists(rig_path):
		var packed := load(rig_path) as PackedScene
		if packed != null:
			var leg_inst := packed.instantiate() as Node3D
			if leg_inst != null:
				leg_inst.rotation_degrees.y = model_yaw_offset_deg
				_visual_root.add_child(leg_inst)
				_bind_rig_nodes(leg_inst, true)
				_attach_weapons_to_hand()
				return target_id

	_build_fallback_humanoid()
	_attach_weapons_to_hand()
	return target_id


func play_custom_anim(anim_name: String, loop: bool = false) -> Dictionary:
	if not is_instance_valid(anim_player) or not anim_player.has_animation(anim_name):
		return {"ok": false, "dur": 0.0}
	var anim := anim_player.get_animation(anim_name)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if anim_ctrl != null and anim_ctrl.is_ready():
		anim_ctrl.set_bypass(true)
	var dur := 999.0 if loop else maxf(0.5, anim.length if anim != null else 1.5)
	current_anim = anim_name
	anim_player.stop()
	anim_player.play(anim_name, 0.15, 1.0)
	return {"ok": true, "dur": dur}


func _bind_rig_nodes(root_node: Node, override_materials: bool = false) -> void:
	for node in _get_all_descendants(root_node):
		if node is Skeleton3D and skeleton == null:
			skeleton = node as Skeleton3D
		elif node is AnimationPlayer and anim_player == null:
			anim_player = node as AnimationPlayer
		elif override_materials and node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.name == "CharacterMesh" or mi.get_surface_override_material_count() >= 0:
				_apply_oleg_materials(mi)

	if is_instance_valid(anim_player):
		var loop_anims := [
			"Idle", "Idle_LookAround", "Idle_HandsInPockets", "Idle_CombatReady",
			"Walk", "Jog", "Run", "Sprint", "Fall_Loop",
			"Walk_Bwd", "Strafe_L", "Strafe_R", "Run_Bwd", "Run_Strafe_L", "Run_Strafe_R",
			"Cover_Idle_L", "Cover_Idle_R", "Cover_Move_L", "Cover_Move_R",
			"Aim_Pistol", "Aim_Rifle", "Drive_Idle", "Robbery_Crack",
			"Hands_Up", "Panic_Flee", "Talk_Gesture", "Block_Guard",
			"Phone_Call", "Car_Passenger_Idle", "Car_Passenger_LeanOut_Aim",
			"Car_Passenger_LeanOut_Fire", "Car_Passenger_Duck", "Truck_Back_Aim_Fire",
			"Crouch_Idle", "Crouch_Aim_Rifle"
		]
		for anim_name in loop_anims:
			if anim_player.has_animation(anim_name):
				var anim := anim_player.get_animation(anim_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		anim_ctrl = HumanoidAnimCtrlScript.new() as HumanoidAnimCtrlScript
		anim_ctrl.setup(anim_player)

	if is_instance_valid(skeleton):
		hand_attachment = BoneAttachment3D.new()
		hand_attachment.name = "HandR_Attachment"
		hand_attachment.bone_name = "Hand_R"
		skeleton.add_child(hand_attachment)

		weapon_pose_mod = WeaponPoseModScript.new() as WeaponPoseModScript
		weapon_pose_mod.name = "WeaponPoseModifier"
		skeleton.add_child(weapon_pose_mod)


func _apply_oleg_materials(mesh_inst: MeshInstance3D) -> void:
	if mesh_inst.mesh == null:
		return
	var mat_count := mesh_inst.mesh.get_surface_count()
	var slot_specs := [
		{"color": Color(0.86, 0.70, 0.58), "roughness": 0.62},
		{"color": Color(0.14, 0.24, 0.40), "roughness": 0.72},
		{"color": Color(0.14, 0.18, 0.26), "roughness": 0.80},
		{"color": Color(0.18, 0.12, 0.08), "roughness": 0.82},
		{"color": Color(0.36, 0.39, 0.35), "roughness": 0.78},
		{"color": Color(0.13, 0.11, 0.10), "roughness": 0.52},
	]
	for i in mini(mat_count, slot_specs.size()):
		var spec: Dictionary = slot_specs[i]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec["color"]
		mat.roughness = float(spec["roughness"])
		mesh_inst.set_surface_override_material(i, mat)


func _build_fallback_humanoid() -> void:
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.28
	cap.height = 1.45
	body.mesh = cap
	body.position = Vector3(0.0, 0.85, 0.0)
	var jmat := StandardMaterial3D.new()
	jmat.albedo_color = Color(0.16, 0.28, 0.48)
	body.material_override = jmat
	_visual_root.add_child(body)

	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.19
	sph.height = 0.38
	head.mesh = sph
	head.position = Vector3(0.0, 1.68, 0.0)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.86, 0.70, 0.58)
	head.material_override = smat
	_visual_root.add_child(head)

	var hand_anchor := Node3D.new()
	hand_anchor.name = "FallbackHandR"
	hand_anchor.position = Vector3(0.32, 1.25, -0.32)
	_visual_root.add_child(hand_anchor)
	weapon_nodes["_hand_anchor"] = hand_anchor


func _attach_weapons_to_hand() -> void:
	var parent_node: Node3D = hand_attachment if is_instance_valid(hand_attachment) else (weapon_nodes.get("_hand_anchor") as Node3D)
	if parent_node == null:
		parent_node = _visual_root

	for wid in WEAPON_SCENE_PATHS.keys():
		var scene_path: String = WEAPON_SCENE_PATHS[wid]
		var rig: Node3D = null
		if ResourceLoader.exists(scene_path):
			var packed := load(scene_path) as PackedScene
			if packed != null:
				rig = packed.instantiate() as Node3D
		if rig == null:
			rig = Node3D.new()
		rig.name = "Weapon_" + wid
		if is_instance_valid(hand_attachment):
			rig.rotation_degrees = HAND_MOUNT_ROT_DEG
			rig.position = HAND_MOUNT_POS
		parent_node.add_child(rig)
		if rig.has_method("set_owner_is_player"):
			rig.call("set_owner_is_player", true)

		var muzzle: Marker3D = null
		if rig.has_method("get_muzzle_marker"):
			muzzle = rig.call("get_muzzle_marker") as Marker3D
		if muzzle == null:
			muzzle = rig.get_node_or_null("Muzzle") as Marker3D

		weapon_nodes[wid] = rig
		if muzzle != null:
			muzzle_points[wid] = muzzle


func get_weapon_rig(wid: String = "") -> Node3D:
	var target_id := wid if wid != "" else GameManager.current_weapon_id
	return weapon_nodes.get(target_id, null) as Node3D


func get_muzzle_pos(wid: String, fallback_origin: Vector3) -> Vector3:
	var m := muzzle_points.get(wid) as Node3D
	if is_instance_valid(m):
		return m.global_position
	return fallback_origin + Vector3(0.0, 1.38, 0.0) - _visual_root.global_transform.basis.z * 0.55


func refresh_weapon_visibility(hide_weapon: bool) -> void:
	var active_wid := GameManager.current_weapon_id
	for wid in weapon_nodes.keys():
		if wid == "_hand_anchor":
			continue
		var node := weapon_nodes[wid] as Node3D
		if not is_instance_valid(node):
			continue
		if hide_weapon:
			node.visible = false
		else:
			node.visible = (wid == active_wid)


func resolve_anim_name(anim_name: String) -> String:
	if not is_instance_valid(anim_player):
		return ""
	if anim_player.has_animation(anim_name):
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
		"Walk_Start": "Walk",
		"Walk_Stop": "Walk",
		"Sprint_Stop_Skid": "Run",
		"Turn_Left_90": "Idle",
		"Turn_Right_90": "Idle",
		"Turn_180_Pivot": "Idle",
		"Phone_Call": "Idle",
		"Interact_Grab": "Idle",
	}
	var fb: String = fallbacks.get(anim_name, "")
	if fb != "" and anim_player.has_animation(fb):
		return fb
	return ""


func play_anim(anim_name: String, death_anim_played: bool, cutscene_driven: bool, blend: float = 0.18, speed: float = 1.0) -> void:
	if death_anim_played or not is_instance_valid(anim_player):
		return
	if anim_ctrl != null and anim_ctrl.is_ready():
		if GameManager.in_cutscene or cutscene_driven:
			anim_ctrl.set_bypass(true)
		else:
			anim_ctrl.set_bypass(false)
			var resolved_st := resolve_anim_name(anim_name)
			if resolved_st != "" and anim_ctrl.has_state(resolved_st):
				if resolved_st == "Hit_React" and current_anim == "Hit_React":
					return
				var restart := resolved_st in [
					"Punch_Combo_1", "Punch_Combo_2", "Punch_Combo_3",
					"Hit_React", "Jump", "Car_Enter_L", "Car_Exit_L",
					"Sprint_Stop_Skid", "Turn_180_Pivot", "Land_Soft", "Land_Heavy"
				]
				anim_ctrl.set_override_state(resolved_st, restart)
				current_anim = resolved_st
				return
			elif resolved_st == "Idle":
				anim_ctrl.update_locomotion(0.0, Vector2.ZERO, false, 1.0, 0.033)
				current_anim = "loco"
				return

	var resolved := resolve_anim_name(anim_name)
	if resolved == "":
		return
	if resolved == "Hit_React" and current_anim == "Hit_React":
		return
	if current_anim == resolved and anim_player.is_playing():
		anim_player.speed_scale = speed
		return
	current_anim = resolved
	anim_player.speed_scale = speed
	anim_player.play(resolved, blend, 1.0)


func _get_all_descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for c in node.get_children():
		result.append(c)
		result.append_array(_get_all_descendants(c))
	return result
