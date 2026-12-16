class_name HumanoidAnimController
extends RefCounted
## Единый контроллер анимаций на базе AnimationTree (BlendSpace1D + 8-Way BlendSpace2D + Transition)
## для игрока Олега и всех NPC. Автоматически отдаёт управление AnimationPlayer во время кат-сцен.

const OVERRIDE_STATES: Array[String] = [
	"Jump",
	"Fall_Loop",
	"Land_Soft",
	"Land_Heavy",
	"Sprint_Stop_Skid",
	"Turn_180_Pivot",
	"Walk_Start",
	"Walk_Stop",
	"Drive_Idle",
	"Punch_Combo_1",
	"Punch_Combo_2",
	"Punch_Combo_3",
	"Melee_Swing",
	"Hit_React",
	"Death",
	"Cover_Idle_L",
	"Cover_Idle_R",
	"Cover_Move_L",
	"Cover_Move_R",
	"Car_Enter_L",
	"Car_Exit_L",
	"Equip_Pistol",
	"Equip_Rifle",
	"Holster_Weapon",
	"Idle_LookAround",
	"Idle_HandsInPockets",
	"Idle_CombatReady",
	"Panic_Flee",
	"Talk_Gesture",
	"Phone_Call",
	"Hands_Up",
	"Eat_Drink",
	"Robbery_Crack",
	"Car_Passenger_Idle",
	"Car_Passenger_LeanOut_Aim",
	"Car_Passenger_LeanOut_Fire",
	"Car_Passenger_Duck",
	"Truck_Back_Aim_Fire",
	"Cover_Peek_Fire_L",
	"Cover_Peek_Fire_R",
	"Crouch_Idle",
	"Crouch_Walk",
	"Interact_Grab",
	"Block_Guard",
]

const NON_LOOP_STATES: Array[String] = [
	"Jump",
	"Land_Soft",
	"Land_Heavy",
	"Sprint_Stop_Skid",
	"Turn_180_Pivot",
	"Walk_Start",
	"Walk_Stop",
	"Punch_Combo_1",
	"Punch_Combo_2",
	"Punch_Combo_3",
	"Melee_Swing",
	"Hit_React",
	"Death",
	"Car_Enter_L",
	"Car_Exit_L",
	"Equip_Pistol",
	"Equip_Rifle",
	"Holster_Weapon",
	"Eat_Drink",
	"Interact_Grab",
]

var anim_tree: AnimationTree = null
var _anim_player: AnimationPlayer = null
var _available_states: Dictionary = {}
var _resolved_cache: Dictionary = {}
var _current_transition: String = "loco"
var _speed_smooth: float = 0.0
var _strafe_vec_smooth: Vector2 = Vector2.ZERO
var _strafe_mode_smooth: float = 0.0
var _bypassed: bool = false
var _initialized: bool = false


func setup(anim_player: AnimationPlayer) -> bool:
	if not is_instance_valid(anim_player):
		return false
	var parent := anim_player.get_parent()
	if not is_instance_valid(parent):
		return false
	_anim_player = anim_player
	_resolved_cache.clear()
	_available_states.clear()

	# Настраиваем корректный loop_mode для всех циклов ходьбы/бега/стрейфа/укрытий
	var loop_names := [
		"Idle", "Walk", "Jog", "Run", "Sprint",
		"Walk_Bwd", "Strafe_L", "Strafe_R",
		"Run_Bwd", "Run_Strafe_L", "Run_Strafe_R",
		"Cover_Idle_L", "Cover_Idle_R", "Cover_Move_L", "Cover_Move_R",
		"Idle_LookAround", "Idle_HandsInPockets", "Idle_CombatReady",
		"Fall_Loop", "Drive_Idle", "Panic_Flee", "Talk_Gesture",
		"Phone_Call", "Hands_Up", "Robbery_Crack", "Car_Passenger_Idle",
		"Car_Passenger_LeanOut_Aim", "Car_Passenger_Duck", "Crouch_Idle", "Crouch_Walk", "Block_Guard",
	]
	for lname in loop_names:
		var rname := _resolve(lname)
		if rname != "":
			var a := _anim_player.get_animation(rname)
			if a != null:
				a.loop_mode = Animation.LOOP_LINEAR

	for nlname in NON_LOOP_STATES:
		var rname := _resolve(nlname)
		if rname != "":
			var a := _anim_player.get_animation(rname)
			if a != null:
				a.loop_mode = Animation.LOOP_NONE

	# Собираем AnimationNodeBlendTree
	var bt := AnimationNodeBlendTree.new()

	# 1. Free Locomotion (BlendSpace1D: Idle -> Walk -> Jog -> Run -> Sprint)
	var free_bs := AnimationNodeBlendSpace1D.new()
	free_bs.min_space = 0.0
	free_bs.max_space = 1.0
	free_bs.sync = true
	free_bs.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	_add_bs1d_point(free_bs, "Idle", 0.0)
	_add_bs1d_point(free_bs, "Walk", 0.28)
	_add_bs1d_point(free_bs, "Jog", 0.54)
	_add_bs1d_point(free_bs, "Run", 0.78)
	_add_bs1d_point(free_bs, "Sprint", 1.0)
	bt.add_node(&"free_bs", free_bs, Vector2(-620, -140))

	# 2. 8-Way Combat Strafe Locomotion (BlendSpace2D: X = strafe L/R, Y = fwd/bwd)
	var strafe_bs := AnimationNodeBlendSpace2D.new()
	strafe_bs.min_space = Vector2(-1.0, -1.0)
	strafe_bs.max_space = Vector2(1.0, 1.0)
	strafe_bs.sync = true
	strafe_bs.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	_add_bs2d_point(strafe_bs, "Idle", Vector2(0.0, 0.0))
	_add_bs2d_point(strafe_bs, "Walk", Vector2(0.0, 0.55))
	_add_bs2d_point(strafe_bs, "Run", Vector2(0.0, 1.0))
	_add_bs2d_point(strafe_bs, "Walk_Bwd", Vector2(0.0, -0.55))
	_add_bs2d_point(strafe_bs, "Run_Bwd", Vector2(0.0, -1.0))
	_add_bs2d_point(strafe_bs, "Strafe_L", Vector2(-0.55, 0.0))
	_add_bs2d_point(strafe_bs, "Run_Strafe_L", Vector2(-1.0, 0.0))
	_add_bs2d_point(strafe_bs, "Strafe_R", Vector2(0.55, 0.0))
	_add_bs2d_point(strafe_bs, "Run_Strafe_R", Vector2(1.0, 0.0))
	bt.add_node(&"strafe_bs", strafe_bs, Vector2(-620, 120))

	# 3. Blend между свободным бегом и 8-сторонним стрейфом
	var mode_blend := AnimationNodeBlend2.new()
	bt.add_node(&"mode_blend", mode_blend, Vector2(-340, 0))
	bt.connect_node(&"mode_blend", 0, &"free_bs")
	bt.connect_node(&"mode_blend", 1, &"strafe_bs")

	# 4. Подстройка скорости шага под реальную скорость движения
	var loco_scale := AnimationNodeTimeScale.new()
	bt.add_node(&"loco_scale", loco_scale, Vector2(-140, 0))
	bt.connect_node(&"loco_scale", 0, &"mode_blend")

	# 5. Главный Transition: "loco" + все override-состояния
	var trans := AnimationNodeTransition.new()
	trans.xfade_time = 0.14
	trans.allow_transition_to_self = false
	var input_names: Array[String] = ["loco"]
	for st in OVERRIDE_STATES:
		if _resolve(st) != "":
			input_names.append(st)
			_available_states[st] = true

	trans.input_count = input_names.size()
	for i in range(input_names.size()):
		var iname := input_names[i]
		trans.set_input_name(i, iname)
		trans.set_input_reset(i, iname in NON_LOOP_STATES)

	bt.add_node(&"state", trans, Vector2(120, 0))
	bt.connect_node(&"state", 0, &"loco_scale")

	for i in range(1, input_names.size()):
		var st := input_names[i]
		var an := AnimationNodeAnimation.new()
		an.animation = StringName(_resolve(st))
		var node_id := StringName("st_" + st)
		bt.add_node(node_id, an, Vector2(-140, 90 + i * 28))
		bt.connect_node(&"state", i, node_id)

	bt.connect_node(&"output", 0, &"state")

	anim_tree = AnimationTree.new()
	anim_tree.name = "HumanoidAnimationTree"
	anim_tree.tree_root = bt
	parent.add_child(anim_tree)
	anim_tree.root_node = anim_tree.get_path_to(parent)
	anim_tree.anim_player = anim_tree.get_path_to(_anim_player)
	anim_tree.active = true
	anim_tree.set("parameters/state/transition_request", "loco")
	anim_tree.set("parameters/mode_blend/blend_amount", 0.0)
	anim_tree.set("parameters/loco_scale/scale", 1.0)

	_current_transition = "loco"
	_bypassed = false
	_initialized = true
	return true


func is_ready() -> bool:
	return _initialized and is_instance_valid(anim_tree) and is_instance_valid(_anim_player)


func set_bypass(active: bool) -> void:
	_bypassed = active
	if is_instance_valid(anim_tree):
		anim_tree.active = not active


func set_active(enabled: bool) -> void:
	if is_instance_valid(anim_tree):
		anim_tree.active = enabled and not _bypassed


func has_state(state_name: String) -> bool:
	return _available_states.has(state_name)


func update_locomotion(speed_norm: float, local_move_dir: Vector2, use_strafe: bool, time_scale: float, delta: float) -> void:
	if not is_ready() or _bypassed:
		return
	var dt := clampf(delta, 0.001, 0.08)
	_speed_smooth = lerpf(_speed_smooth, clampf(speed_norm, 0.0, 1.0), minf(1.0, 11.0 * dt))
	_strafe_vec_smooth = _strafe_vec_smooth.lerp(local_move_dir.limit_length(1.0), minf(1.0, 12.0 * dt))
	_strafe_mode_smooth = lerpf(_strafe_mode_smooth, 1.0 if use_strafe else 0.0, minf(1.0, 11.0 * dt))

	anim_tree.set("parameters/free_bs/blend_position", _speed_smooth)
	anim_tree.set("parameters/strafe_bs/blend_position", _strafe_vec_smooth)
	anim_tree.set("parameters/mode_blend/blend_amount", _strafe_mode_smooth)
	anim_tree.set("parameters/loco_scale/scale", clampf(time_scale, 0.65, 1.35))

	if _current_transition != "loco":
		anim_tree.set("parameters/state/transition_request", "loco")
		_current_transition = "loco"


func set_override_state(state_name: String, force_restart: bool = false) -> bool:
	if not is_ready() or _bypassed:
		return false
	if not _available_states.has(state_name):
		return false
	if force_restart or _current_transition != state_name:
		if force_restart and _current_transition == state_name:
			anim_tree.set("parameters/state/transition_request", "loco")
		anim_tree.set("parameters/state/transition_request", state_name)
		_current_transition = state_name
	return true


func get_current_state() -> String:
	return _current_transition


func _add_bs1d_point(bs: AnimationNodeBlendSpace1D, anim_name: String, pos: float) -> void:
	var rname := _resolve(anim_name)
	if rname == "":
		rname = _resolve("Idle")
	if rname == "":
		return
	var an := AnimationNodeAnimation.new()
	an.animation = StringName(rname)
	bs.add_blend_point(an, pos, -1, StringName(anim_name))


func _add_bs2d_point(bs: AnimationNodeBlendSpace2D, anim_name: String, pos: Vector2) -> void:
	var rname := _resolve(anim_name)
	if rname == "":
		rname = _resolve("Walk") if pos.length() > 0.1 else _resolve("Idle")
	if rname == "":
		return
	var an := AnimationNodeAnimation.new()
	an.animation = StringName(rname)
	bs.add_blend_point(an, pos, -1, StringName(anim_name))


func _resolve(anim_name: String) -> String:
	if _resolved_cache.has(anim_name):
		return str(_resolved_cache[anim_name])
	if not is_instance_valid(_anim_player):
		return ""
	if _anim_player.has_animation(anim_name):
		_resolved_cache[anim_name] = anim_name
		return anim_name
	var low := anim_name.to_lower()
	for a in _anim_player.get_animation_list():
		if a.to_lower() == low or a.to_lower().ends_with("/" + low):
			_resolved_cache[anim_name] = a
			return a
	_resolved_cache[anim_name] = ""
	return ""
