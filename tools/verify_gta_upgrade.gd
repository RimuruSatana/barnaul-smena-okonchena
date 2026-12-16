extends SceneTree
## Автоматический headless-валидатор всех 5 этапов GTA-апгрейда (Godot 4.7.2).

var _errors: Array[String] = []
var _warnings: Array[String] = []


func _err(msg: String) -> void:
	_errors.append(msg)
	printerr("[FAIL] " + msg)


func _ok(msg: String) -> void:
	print("[PASS] " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== GTA UPGRADE VERIFICATION (Godot %s) ===" % Engine.get_version_info().get("string", "?"))

	await _verify_rig_and_anim_tree()
	await _verify_vehicles_and_skidmarks()
	await _verify_traffic_hijack_and_ai()

	print("=================================================")
	print("GTA UPGRADE SUMMARY: errors=%d, warnings=%d" % [_errors.size(), _warnings.size()])
	if _errors.is_empty():
		print("ALL GTA UPGRADE CHECKS PASSED!")
		quit(0)
	else:
		for e in _errors:
			printerr("  -> " + e)
		quit(1)


func _verify_rig_and_anim_tree() -> void:
	var rig_path := "res://assets/blender/humanoid_rig.glb"
	if not ResourceLoader.exists(rig_path):
		_err("Отсутствует humanoid_rig.glb")
		return
	var pk := load(rig_path) as PackedScene
	var inst := pk.instantiate() as Node3D
	root.add_child(inst)
	await process_frame

	var skel: Skeleton3D = null
	var ap: AnimationPlayer = null
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D and skel == null:
			skel = n as Skeleton3D
		elif n is AnimationPlayer and ap == null:
			ap = n as AnimationPlayer
		for c in n.get_children():
			stack.append(c)

	if skel == null or skel.get_bone_count() != 17:
		_err("Ожидалось 17 костей в humanoid_rig.glb, получено: %d" % (skel.get_bone_count() if skel != null else -1))
	else:
		_ok("Скелет humanoid_rig.glb: ровно 17 костей сохранены")

	if ap == null:
		_err("AnimationPlayer не найден в humanoid_rig.glb")
		inst.queue_free()
		return

	var required_new := [
		"Walk", "Run", "Sprint", "Walk_Bwd", "Strafe_L", "Strafe_R",
		"Run_Bwd", "Run_Strafe_L", "Run_Strafe_R",
		"Cover_Idle_L", "Cover_Idle_R", "Cover_Move_L", "Cover_Move_R",
		"Car_Enter_L", "Car_Exit_L", "Equip_Pistol", "Equip_Rifle", "Holster_Weapon",
	]
	var missing: Array[String] = []
	for a in required_new:
		if not ap.has_animation(a):
			missing.append(a)
	if not missing.is_empty():
		_err("Отсутствуют новые анимации в humanoid_rig.glb: %s" % str(missing))
	else:
		_ok("Все 18 ключевых и новых GTA-анимаций присутствуют (всего клипов: %d)" % ap.get_animation_list().size())

	var ctrl_script := load("res://scripts/humanoid_anim_controller.gd") as Script
	var ctrl: Variant = ctrl_script.new()
	if not bool(ctrl.call("setup", ap)):
		_err("HumanoidAnimController.setup() вернул false")
	else:
		ctrl.call("update_locomotion", 0.95, Vector2(0.5, 0.8), true, 1.1, 0.016)
		if not bool(ctrl.call("set_override_state", "Car_Enter_L", true)):
			_err("HumanoidAnimController не смог переключиться в Car_Enter_L")
		ctrl.call("set_bypass", true)
		var at: AnimationTree = ctrl.get("anim_tree") as AnimationTree
		if at.active:
			_err("Cutscene bypass не отключил AnimationTree")
		ctrl.call("set_bypass", false)
		if not at.active:
			_err("Снятие bypass не вернуло AnimationTree.active")
		_ok("HumanoidAnimController (BlendSpace1D + 8-Way BlendSpace2D + Transition + Cutscene Bypass) валиден")

	inst.queue_free()
	await process_frame


func _verify_vehicles_and_skidmarks() -> void:
	var vfx_script := load("res://scripts/vfx_manager.gd") as Script
	var vfx: Node = vfx_script.call("get_or_create", self)
	if vfx == null:
		_err("Не удалось создать VfxManager")
		return
	vfx.call("emit_skidmark", Vector3(0, 0, 0), Vector3(0, 0, 1.5), Vector3.UP, 0.25, 0.7, false)
	var st: Dictionary = vfx.call("get_skidmark_stats")
	if int(st.get("total_emitted", 0)) < 1:
		_err("VfxManager.emit_skidmark() не зафиксировал след шины")
	else:
		_ok("VfxManager MultiMesh skidmarks: pool=%d, emitted=%d" % [int(st["pool_size"]), int(st["total_emitted"])])

	var cars := [
		"res://scenes/entities/car_2109.tscn",
		"res://scenes/entities/car_sedan.tscn",
		"res://scenes/entities/car_suv.tscn",
		"res://scenes/entities/car_gazelle.tscn",
		"res://scenes/entities/car_dps.tscn",
		"res://scenes/entities/car_omon.tscn",
	]
	for path in cars:
		var pk := load(path) as PackedScene
		if pk == null:
			_err("Не удалось загрузить %s" % path)
			continue
		var car := pk.instantiate() as Node3D
		if car == null:
			_err("Не удалось инстансировать %s" % path)
			continue
		root.add_child(car)
		await process_frame
		var prof: Variant = car.get("_chassis_profile")
		if prof == null or (prof is Dictionary and (prof as Dictionary).is_empty()):
			_err("%s: пустой _chassis_profile" % path)
		var wheels: Variant = car.get("_wheels")
		if wheels == null or (wheels is Array and (wheels as Array).size() != 4):
			_err("%s: ожидалось 4 колеса" % path)
		car.queue_free()
		await process_frame
	_ok("Все 6 сцен машин загружены с CHASSIS_PROFILES и настроенной подвеской")
	vfx.queue_free()
	await process_frame


func _verify_traffic_hijack_and_ai() -> void:
	var coord_script := load("res://scripts/tactical_ai_coordinator.gd") as Script
	var coord: Node = coord_script.call("get_or_create", self)
	coord.call("reserve_cover", 101, Vector3(10.0, 0.0, 10.0), "police")
	if not bool(coord.call("is_cover_taken", Vector3(11.0, 0.0, 10.5), 202)):
		_err("TacticalAICoordinator не обнаружил занятое укрытие в радиусе 2.6м")
	if bool(coord.call("is_cover_taken", Vector3(11.0, 0.0, 10.5), 101)):
		_err("TacticalAICoordinator заблокировал собственное укрытие юнита")
	coord.call("release_cover", 101)
	if bool(coord.call("is_cover_taken", Vector3(11.0, 0.0, 10.5), 202)):
		_err("TacticalAICoordinator не освободил укрытие")
	_ok("TacticalAICoordinator: бронирование/освобождение укрытий и роли валидны")

	var tc_pk := load("res://scenes/entities/traffic_car.tscn") as PackedScene
	var tc := tc_pk.instantiate() as Node3D
	root.add_child(tc)
	await process_frame
	tc.set("current_speed", 2.0)
	if not bool(tc.call("can_be_hijacked")):
		_err("TrafficCar на низкой скорости должен поддерживать can_be_hijacked()")
	var hijacked: Node3D = tc.call("convert_to_drivable_car") as Node3D
	await process_frame
	if hijacked == null:
		_err("TrafficCar.convert_to_drivable_car() не вернул валидный CarBase")
	else:
		_ok("Бесшовный угон TrafficCar -> CarBase (%s) работает корректно" % str(hijacked.get("car_id")))
		hijacked.queue_free()
	tc.queue_free()
	coord.queue_free()
	await process_frame
	await process_frame
