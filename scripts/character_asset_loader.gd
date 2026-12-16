class_name CharacterAssetLoader
extends RefCounted
## Единый загрузчик всех 17 моделей персонажей (assets/blender/characters/),
## 12 пропсов кат-сцен (assets/blender/props/) и 158 анимаций из humanoid_rig_master.glb
## (анимация Sit_Tram_Window намеренно исключена согласно директиве).

const MASTER_RIG_PATH := "res://assets/blender/humanoid_rig_master.glb"
const FALLBACK_RIG_PATH := "res://assets/blender/humanoid_rig.glb"

const BANNED_ANIMS: Array[String] = ["Sit_Tram_Window"]

const CHARACTER_PATHS := {
	"oleg": "res://assets/blender/characters/char_oleg.glb",
	"alya": "res://assets/blender/characters/char_alya.glb",
	"kolya": "res://assets/blender/characters/char_kolya.glb",
	"valerchik": "res://assets/blender/characters/char_valerchik.glb",
	"semyonych": "res://assets/blender/characters/char_semyonych.glb",
	"marina": "res://assets/blender/characters/char_marina.glb",
	"silikon": "res://assets/blender/characters/char_silikon.glb",
	"khrom": "res://assets/blender/characters/char_khrom.glb",
	"shchukin_uniform": "res://assets/blender/characters/char_shchukin_uniform.glb",
	"shchukin_suit": "res://assets/blender/characters/char_shchukin_suit.glb",
	"dps": "res://assets/blender/characters/npc_dps.glb",
	"omon": "res://assets/blender/characters/npc_omon.glb",
	"bandit": "res://assets/blender/characters/npc_bandit.glb",
	"guard": "res://assets/blender/characters/npc_guard.glb",
	"cashier": "res://assets/blender/characters/npc_cashier.glb",
	"civilian_m": "res://assets/blender/characters/npc_civilian_m.glb",
	"civilian_f": "res://assets/blender/characters/npc_civilian_f.glb",
}

const PROP_PATHS := {
	"cigarette": "res://assets/blender/props/prop_cigarette.glb",
	"coffee_cup": "res://assets/blender/props/prop_coffee_cup.glb",
	"crowbar_small": "res://assets/blender/props/prop_crowbar_small.glb",
	"folder_docs": "res://assets/blender/props/prop_folder_docs.glb",
	"hat_cap_kolya": "res://assets/blender/props/prop_hat_cap_kolya.glb",
	"keys": "res://assets/blender/props/prop_keys.glb",
	"laptop": "res://assets/blender/props/prop_laptop.glb",
	"phone": "res://assets/blender/props/prop_phone.glb",
	"thermos": "res://assets/blender/props/prop_thermos.glb",
	"tracker": "res://assets/blender/props/prop_tracker.glb",
	"usb_drive": "res://assets/blender/props/prop_usb_drive.glb",
	"wrench": "res://assets/blender/props/prop_wrench.glb",
}

const LOOP_ANIMS: Array[String] = [
	"Idle", "Idle_Alya", "Idle_LookAround", "Idle_HandsInPockets", "Idle_CombatReady", "Idle_Tired",
	"Walk", "Walk_Alya", "Walk_Bwd", "Jog", "Run", "Sprint",
	"Strafe_L", "Strafe_R", "Run_Bwd", "Run_Strafe_L", "Run_Strafe_R",
	"Crouch_Idle", "Crouch_Walk", "Fall_Loop", "Ladder_Climb",
	"Cover_Idle_L", "Cover_Idle_R", "Cover_Move_L", "Cover_Move_R",
	"Block_Guard", "Injured_Walk", "Panic_Flee", "Hands_Up",
	"Pistol_Idle", "Pistol_Aim", "Pistol_Walk", "Pistol_Run",
	"Shotgun_Idle", "Shotgun_Aim", "Shotgun_Walk", "Shotgun_Run",
	"Rifle_Idle", "Rifle_Aim", "Rifle_Walk", "Rifle_Run",
	"Drive_Idle", "Drive_OneHand", "Drive_Intense_Grit", "Drive_Talk_Gesture",
	"Car_Passenger_Idle", "Car_Passenger_LeanOut_Aim", "Car_Passenger_Duck",
	"Robbery_Crack", "Hack_Panel_Kneel", "Laptop_Type_Fast", "Carry_Heavy_Box",
	"Talk_Calm", "Talk_Explain", "Talk_Emphatic", "Talk_Listen_Nod", "Talk_CrossedArms",
	"Sit_Hood_Relaxed", "Lean_Car_Door", "Smoke_Lean", "Phone_Call", "Phone_Check_Idle",
	"Sit_Stir_Coffee", "Drink_Thermos", "Wipe_Hands_Rag", "Hold_Paper_Fidget",
	"Kneel_Inspect_Debris", "Stand_Side_By_Side_Lookout", "Hold_Hands_Hood", "Rest_Head_Shoulder",
	"Press_Wound_Backseat", "Weld_Sparks_Visor", "Binoculars_Scan", "Back_To_Back_Reload",
]

static var _cached_anim_lib: AnimationLibrary = null
static var _cached_anim_names: Array[String] = []
static var _scene_cache: Dictionary = {}


static func _load_scene_cached(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	if not ResourceLoader.exists(path):
		_scene_cache[path] = null
		return null
	var pk := load(path) as PackedScene
	_scene_cache[path] = pk
	return pk


static func has_character(char_id: String) -> bool:
	return CHARACTER_PATHS.has(char_id) and ResourceLoader.exists(str(CHARACTER_PATHS[char_id]))


static func has_prop(prop_id: String) -> bool:
	return PROP_PATHS.has(prop_id) and ResourceLoader.exists(str(PROP_PATHS[prop_id]))


static func get_master_animation_library() -> AnimationLibrary:
	if _cached_anim_lib != null:
		return _cached_anim_lib
	var lib := AnimationLibrary.new()
	var pk := _load_scene_cached(MASTER_RIG_PATH)
	if pk == null:
		pk = _load_scene_cached(FALLBACK_RIG_PATH)
	if pk != null:
		var inst := pk.instantiate()
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null:
			var loop_set: Dictionary = {}
			for ln in LOOP_ANIMS:
				loop_set[ln] = true
			for raw_name in ap.get_animation_list():
				var aname := str(raw_name)
				if aname in BANNED_ANIMS:
					continue
				var anim := ap.get_animation(raw_name)
				if anim == null:
					continue
				var dup := anim.duplicate() as Animation
				if loop_set.has(aname):
					dup.loop_mode = Animation.LOOP_LINEAR
				else:
					dup.loop_mode = Animation.LOOP_NONE
				lib.add_animation(StringName(aname), dup)
		inst.free()
	_cached_anim_lib = lib
	_cached_anim_names.clear()
	for n in lib.get_animation_list():
		_cached_anim_names.append(str(n))
	_cached_anim_names.sort()
	return _cached_anim_lib


static func get_all_animation_names() -> Array[String]:
	get_master_animation_library()
	return _cached_anim_names.duplicate()


static func get_character_ids() -> Array[String]:
	var out: Array[String] = []
	for k in CHARACTER_PATHS.keys():
		out.append(str(k))
	out.sort()
	return out


static func get_prop_ids() -> Array[String]:
	var out: Array[String] = []
	for k in PROP_PATHS.keys():
		out.append(str(k))
	out.sort()
	return out


static func instantiate_character(char_id: String, attach_master_anims: bool = true) -> Dictionary:
	var path: String = CHARACTER_PATHS.get(char_id, "")
	if path == "" and char_id.begins_with("res://"):
		path = char_id
	if path == "":
		path = CHARACTER_PATHS["oleg"]

	var pk := _load_scene_cached(path)
	if pk == null:
		pk = _load_scene_cached(FALLBACK_RIG_PATH)
	if pk == null:
		return {"root": null, "skeleton": null, "anim_player": null}

	var root := pk.instantiate() as Node3D
	if root == null:
		return {"root": null, "skeleton": null, "anim_player": null}

	var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if attach_master_anims:
		if ap == null:
			ap = AnimationPlayer.new()
			ap.name = "AnimationPlayer"
			root.add_child(ap)
		var lib := get_master_animation_library()
		if ap.has_animation_library(&""):
			ap.remove_animation_library(&"")
		ap.add_animation_library(&"", lib)

	return {
		"root": root,
		"skeleton": skel,
		"anim_player": ap,
	}


static func instantiate_prop(prop_id: String) -> Node3D:
	var path: String = PROP_PATHS.get(prop_id, "")
	if path == "" and prop_id.begins_with("res://"):
		path = prop_id
	if path == "":
		return null
	var pk := _load_scene_cached(path)
	if pk == null:
		return null
	return pk.instantiate() as Node3D


static func attach_prop_to_bone(
	skeleton: Skeleton3D,
	bone_name: String,
	prop_id: String,
	local_offset: Vector3 = Vector3(0.0, 0.05, 0.02),
	local_rot_deg: Vector3 = Vector3.ZERO,
	prop_scale: float = 1.0
) -> BoneAttachment3D:
	if not is_instance_valid(skeleton):
		return null
	var prop := instantiate_prop(prop_id)
	if prop == null:
		return null
	var attach := BoneAttachment3D.new()
	attach.name = "PropAttach_" + prop_id
	attach.bone_name = bone_name
	skeleton.add_child(attach)
	prop.position = local_offset
	prop.rotation_degrees = local_rot_deg
	prop.scale = Vector3.ONE * prop_scale
	attach.add_child(prop)
	return attach
