extends Node
## Менеджер двух играбельных героев GTA 6 (Олег Соколов ↔ Алина «Аля» Громова).
## Реализует:
##  1. Свободное переключение по X (1.6 с взлёт над Барнаулом с розово-голубым импульсом
##     и приземление в живую бытовую сценку; 0.65 с короткий облёт, если герои рядом/в одной машине).
##  2. Принудительное сюжетное переключение внутри миссии (в т.ч. Drive-By Switch:
##     водитель -> пассажир-стрелок из окна за 0.75 с, AI-напарник ведёт строго по road_graph.gd!).
##  3. Демо-полигон Drive-By в 1 клик (для F9 DevDebugMenu).

signal switch_started(from_hero: String, to_hero: String, mode: String)
signal switch_finished(active_hero: String, mode: String)

const PartnerAIScript := preload("res://scenes/entities/partner_ai.gd")

var is_switching: bool = false
var _switch_cam: Camera3D = null
var _fx_layer: CanvasLayer = null
var _fx_flash: ColorRect = null
var _fx_label: Label = null

var _hero_states: Dictionary = {
	"oleg": {
		"pos": Vector3(-560.0, 0.5, -1218.0),
		"yaw": 0.0,
		"hp": 100.0,
		"living_anim": "Smoke_Lean",
	},
	"alya": {
		"pos": Vector3(-280.0, 0.5, 42.0),
		"yaw": 180.0,
		"hp": 100.0,
		"living_anim": "Phone_Check_Idle",
	},
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_switch_fx_overlay()


func _build_switch_fx_overlay() -> void:
	_fx_layer = CanvasLayer.new()
	_fx_layer.name = "CharacterSwitchFX"
	_fx_layer.layer = 40
	add_child(_fx_layer)

	_fx_flash = ColorRect.new()
	_fx_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_flash.color = Color(0.95, 0.25, 0.68, 0.0)
	_fx_layer.add_child(_fx_flash)

	_fx_label = Label.new()
	_fx_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_fx_label.offset_left = -360.0
	_fx_label.offset_top = -95.0
	_fx_label.offset_right = -32.0
	_fx_label.offset_bottom = -28.0
	_fx_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fx_label.add_theme_font_size_override("font_size", 24)
	_fx_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.78, 0.0))
	_fx_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.add_child(_fx_label)


func _input(event: InputEvent) -> void:
	if not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		var is_x := ke.physical_keycode == KEY_X or ke.keycode == KEY_X
		if ke.pressed and not ke.echo and is_x:
			if is_switching:
				return
			if GameManager.hero_switch_locked:
				GameManager.notify("Свич героев [X] временно заблокирован по сюжету этой миссии")
				get_viewport().set_input_as_handled()
				return
			# Быстрый свич Олег ↔ Аля (если игрок в Drive-By — возвращаемся за руль!)
			if GameManager.is_drive_by_active:
				var other := "oleg" if GameManager.active_hero_id == "alya" else "alya"
				force_switch_to(other, "return_driver")
			else:
				request_free_switch()
			get_viewport().set_input_as_handled()


func ensure_partner_in_safehouse(force_return: bool = false) -> PartnerAIScript:
	## Размещает второго (неактивного) героя в квартире-убежище Олега, когда он не на миссии и не следует за игроком!
	var sh := GameManager.safehouse_node
	if not is_instance_valid(sh):
		return ensure_partner_spawned(false)
	var p := ensure_partner_spawned(false)
	if p == null:
		return null
	var other_id := "alya" if GameManager.active_hero_id == "oleg" else "oleg"
	if p.hero_id != other_id:
		p.set_hero_identity(other_id)
	p.set_hp_from_state(float(_hero_states.get(other_id, {}).get("hp", p.max_hp)))
	if force_return or (p.mode != PartnerAIScript.PartnerMode.FOLLOW_AND_FIGHT and p.mode != PartnerAIScript.PartnerMode.CAR_PASSENGER and p.mode != PartnerAIScript.PartnerMode.DRIVE_BY_DRIVER):
		p.enter_safehouse_life(sh)
		_hero_states[other_id]["pos"] = p.global_position
	return p


func _enforce_single_partner() -> PartnerAIScript:
	var tree := get_tree()
	if tree == null:
		return GameManager.partner_node as PartnerAIScript if is_instance_valid(GameManager.partner_node) else null
	var keeper: PartnerAIScript = null
	var world := GameManager.world_node
	for raw in tree.get_nodes_in_group("partner_hero"):
		if not is_instance_valid(raw) or not (raw is PartnerAIScript):
			continue
		var cand := raw as PartnerAIScript
		var in_cur_world := (not is_instance_valid(world)) or cand.get_parent() == world
		if keeper == null and in_cur_world and not cand.is_queued_for_deletion():
			keeper = cand
		else:
			if cand.get_parent() != null:
				cand.get_parent().remove_child(cand)
			cand.queue_free()
	if keeper != null:
		GameManager.partner_node = keeper
	elif not is_instance_valid(GameManager.partner_node):
		GameManager.partner_node = null
	return keeper


func ensure_partner_spawned(near_player: bool = false) -> PartnerAIScript:
	var existing := _enforce_single_partner()
	if existing != null:
		return existing
	var world := GameManager.world_node
	if not is_instance_valid(world):
		return null
	var other_id := "alya" if GameManager.active_hero_id == "oleg" else "oleg"
	var p := PartnerAIScript.new() as PartnerAIScript
	p.name = "PartnerHero_" + other_id
	p.hero_id = other_id
	world.add_child(p)
	p.set_hp_from_state(float(_hero_states.get(other_id, {}).get("hp", p.max_hp)))
	var st: Dictionary = _hero_states.get(other_id, {})
	var pos: Vector3 = st.get("pos", Vector3(-280.0, 0.5, 42.0))
	if near_player and is_instance_valid(GameManager.player_node):
		pos = GameManager.player_node.global_position + Vector3(2.8, 0.1, 1.8)
		p.mode = PartnerAIScript.PartnerMode.FOLLOW_AND_FIGHT
		p.global_position = pos
	elif is_instance_valid(GameManager.safehouse_node) and not MissionManager.mission_active:
		p.enter_safehouse_life(GameManager.safehouse_node)
		_hero_states[other_id]["pos"] = p.global_position
	else:
		p.global_position = pos
		p.enter_living_idle(str(st.get("living_anim", "Phone_Check_Idle")))
	GameManager.partner_node = p
	return p


func place_partner_for_mission(other_hero_id: String, pos: Vector3, mode_name: String = "follow", custom_anim: String = "") -> PartnerAIScript:
	var p := ensure_partner_spawned(false)
	if p == null:
		return null
	p.set_hero_identity(other_hero_id)
	p.global_position = pos
	if mode_name == "living":
		p.enter_living_idle(custom_anim)
	else:
		p.exit_car_to_follow(pos)
	_hero_states[other_hero_id]["pos"] = pos
	return p


func request_free_switch() -> void:
	if is_switching or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	var target_id := "alya" if GameManager.active_hero_id == "oleg" else "oleg"
	force_switch_to(target_id, "free")


func force_switch_to(target_hero_id: String, mode: String = "free", context: Dictionary = {}) -> void:
	if is_switching:
		# Ручной свич при активной анимации сразу отклоняется; сюжетный ждёт завершения текущего
		if mode == "free":
			return
		var wait_t := 0.0
		while is_switching and wait_t < 2.5 and is_inside_tree():
			await get_tree().process_frame
			wait_t += get_process_delta_time()
		if is_switching:
			return
	var to_hero := "alya" if target_hero_id == "alya" else "oleg"
	var from_hero := GameManager.active_hero_id
	var player := GameManager.player_node
	if not is_instance_valid(player):
		return

	# Если уже играем за нужного героя, но требуется вход в Drive-By — всё равно выполняем!
	if to_hero == from_hero and mode != "drive_by" and mode != "drive_by_truck" and mode != "return_driver":
		return

	is_switching = true
	switch_started.emit(from_hero, to_hero, mode)

	var partner := ensure_partner_spawned(mode != "free")
	# Синхронизируем актуальное HP напарника перед свапом
	if is_instance_valid(partner) and partner.hero_id == to_hero:
		_hero_states[to_hero]["hp"] = clampf(partner.hp, 35.0, GameManager.max_hp)
	var vp := get_viewport()
	var prev_cam := vp.get_camera_3d() if vp != null else null
	var start_xf := prev_cam.global_transform if is_instance_valid(prev_cam) else Transform3D(Basis.IDENTITY, player.global_position + Vector3(0.0, 2.0, 4.0))
	var start_fov := prev_cam.fov if is_instance_valid(prev_cam) else 70.0

	# Спецрежим 1: DRIVE-BY SWITCH (Водитель -> Стрелок из окна / задних дверей Газели за 0.75 с)
	if mode == "drive_by" or mode == "drive_by_truck":
		var car: CarBase = context.get("car", GameManager.current_car) as CarBase
		if not is_instance_valid(car):
			car = GameManager.player_home_car as CarBase
		if not is_instance_valid(car):
			is_switching = false
			return
		await _execute_drive_by_switch(player, partner, car, to_hero, mode == "drive_by_truck", start_xf, start_fov, context)
		is_switching = false
		switch_finished.emit(GameManager.active_hero_id, mode)
		return

	# Спецрежим 2: RETURN_DRIVER (Из окна Drive-By обратно за руль за 0.65 с)
	if mode == "return_driver":
		var car: CarBase = GameManager.current_car as CarBase
		if not is_instance_valid(car) and player.get("current_car") != null:
			car = player.get("current_car") as CarBase
		if is_instance_valid(car):
			await _execute_return_to_driver(player, partner, car, to_hero, start_xf, start_fov)
			is_switching = false
			switch_finished.emit(GameManager.active_hero_id, mode)
			return

	# Сохраняем текущее состояние уходящего героя
	var old_pos := player.global_position
	var old_car := GameManager.current_car as CarBase
	_hero_states[from_hero] = {
		"pos": old_pos,
		"yaw": rad_to_deg(float(player.get("_yaw"))) if player.get("_yaw") != null else 0.0,
		"hp": clampf(GameManager.hp, 35.0, GameManager.max_hp),
		"living_anim": "Smoke_Lean" if from_hero == "oleg" else "Phone_Check_Idle",
	}
	var target_hp := clampf(float(_hero_states.get(to_hero, {}).get("hp", GameManager.max_hp)), 35.0, GameManager.max_hp)

	var dest_pos: Vector3 = context.get("pos", partner.global_position if is_instance_valid(partner) else (_hero_states[to_hero]["pos"] as Vector3))
	var same_car := is_instance_valid(old_car) and is_instance_valid(partner) and partner.assigned_car == old_car
	var dist := old_pos.distance_to(dest_pos)
	var is_close := same_car or dist <= 38.0 or mode == "instant"

	_trigger_chromatic_pulse(to_hero, 0.55 if is_close else 1.55)

	# Создаём камеру перелёта GTA 6
	var world := GameManager.world_node if is_instance_valid(GameManager.world_node) else get_tree().current_scene
	_switch_cam = Camera3D.new()
	_switch_cam.name = "CharacterSwitchCam"
	_switch_cam.near = 0.1
	_switch_cam.far = 2200.0
	_switch_cam.fov = start_fov
	world.add_child(_switch_cam)
	_switch_cam.global_transform = start_xf
	_switch_cam.current = true

	var prev_in_cs := GameManager.in_cutscene
	GameManager.in_cutscene = true

	if DisplayServer.get_name() != "headless":
		if is_close:
			# Короткий 0.65 с облёт через крышу / рядом без взлёта в небо
			var mid := start_xf.origin.lerp(dest_pos + Vector3(0.0, 2.6, 3.8), 0.5) + Vector3(0.0, 4.2, 0.0)
			var end_p := dest_pos + Vector3(0.0, 1.9, 3.4)
			var look_end := dest_pos + Vector3(0.0, 1.45, 0.0)
			await _animate_switch_arc(start_xf.origin, mid, end_p, old_pos + Vector3(0, 1.4, 0), look_end, 0.62, start_fov, 68.0)
		else:
			# Полноценный 1.60 с перелёт над крышами Барнаула GTA 6:
			# 0.0-0.45 с взлёт 55м -> 0.45-1.25 с пролёт -> 1.25-1.60 с спуск в живую бытовую сценку
			var sky_a := old_pos + Vector3(0.0, 56.0, 18.0)
			var sky_b := dest_pos + Vector3(0.0, 58.0, 18.0)
			var end_p := dest_pos + Vector3(0.0, 1.85, 3.25)
			await _animate_switch_arc(start_xf.origin, start_xf.origin.lerp(sky_a, 0.6), sky_a, old_pos + Vector3(0, 1.4, 0), old_pos, 0.45, start_fov, 54.0)
			await _animate_switch_arc(sky_a, sky_a.lerp(sky_b, 0.5) + Vector3(0.0, 12.0, 0.0), sky_b, old_pos, dest_pos, 0.78, 54.0, 54.0)
			await _animate_switch_arc(sky_b, sky_b.lerp(end_p, 0.55), end_p, dest_pos, dest_pos + Vector3(0.0, 1.45, 0.0), 0.37, 54.0, 70.0)

	# Выполняем подмену сущностей (Олег <-> Аля)
	if bool(player.get("is_drive_by_passenger")) and player.has_method("exit_drive_by_passenger"):
		player.call("exit_drive_by_passenger", false)
		old_car = GameManager.current_car as CarBase
	if is_instance_valid(old_car) and not same_car and player.has_method("force_exit_car"):
		player.call("force_exit_car")

	GameManager.active_hero_id = to_hero
	GameManager.hp = target_hp
	GameManager.hp_changed.emit(GameManager.hp, GameManager.max_hp)
	GameManager.active_hero_changed.emit(to_hero)
	if player.has_method("apply_hero_identity"):
		player.call("apply_hero_identity", to_hero)

	if same_car and is_instance_valid(old_car):
		# Пересаживаемся внутри одной машины
		if is_instance_valid(partner):
			partner.set_hero_identity(from_hero)
			partner.set_hp_from_state(float(_hero_states[from_hero]["hp"]))
			partner.enter_car_as_passenger(old_car)
	else:
		var sh := GameManager.safehouse_node
		var dest_in_sh := is_instance_valid(sh) and bool(sh.call("is_position_inside", dest_pos))
		var old_in_sh := is_instance_valid(sh) and bool(sh.call("is_position_inside", old_pos))
		player.global_position = dest_pos
		if is_instance_valid(sh):
			sh.set("is_player_inside", dest_in_sh)
		if is_instance_valid(partner):
			partner.set_hero_identity(from_hero)
			partner.set_hp_from_state(float(_hero_states[from_hero]["hp"]))
			if mode == "free" and not MissionManager.mission_active and is_instance_valid(sh):
				# Вне миссии неактивный герой живёт в квартире-убежище (никогда не поверх игрока!)
				partner.enter_safehouse_life(sh)
				_hero_states[from_hero]["pos"] = partner.global_position
			elif mode == "free":
				var stand_pos := old_pos + Vector3(2.2, 0.0, 1.4) if old_pos.distance_to(dest_pos) < 3.0 else old_pos
				partner.global_position = stand_pos
				partner.enter_living_idle(_hero_states[from_hero]["living_anim"])
			else:
				var follow_pos := old_pos + Vector3(2.4, 0.0, 1.6) if old_pos.distance_to(dest_pos) < 3.0 else old_pos
				partner.global_position = follow_pos
				partner.exit_car_to_follow(follow_pos)
			if old_in_sh and dest_in_sh and is_instance_valid(sh):
				# Оба героя в квартире — ставим уходящего на соседнюю точку в убежище (>= 2.5м от игрока)
				partner.enter_safehouse_life(sh)

	# Короткая живая бытовая сценка у нового героя, плавно перетекающая в Idle
	var entry_living := str(context.get("living_anim", _hero_states.get(to_hero, {}).get("living_anim", "")))
	if not same_car and entry_living != "" and player.has_method("play_action_anim"):
		player.call("play_action_anim", entry_living, 0.65)

	if is_instance_valid(_switch_cam):
		_switch_cam.current = false
		_switch_cam.queue_free()
		_switch_cam = null

	if is_instance_valid(old_car) and same_car:
		var ccam := old_car.get_node_or_null("CarCamPivot/SpringArm3D/Camera3D") as Camera3D
		if is_instance_valid(ccam):
			ccam.current = true
	else:
		var pcam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if is_instance_valid(pcam):
			pcam.current = true

	GameManager.in_cutscene = prev_in_cs
	if not prev_in_cs and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	var prof := GameManager.get_hero_profile(to_hero)
	GameManager.notify("Персонаж: %s (%s)" % [str(prof["short_name"]), str(prof["perk_name"])])
	is_switching = false
	switch_finished.emit(to_hero, mode)


func _execute_drive_by_switch(
	player: Node3D,
	partner: PartnerAIScript,
	car: CarBase,
	shooter_hero: String,
	is_truck_back: bool,
	start_xf: Transform3D,
	start_fov: float,
	context: Dictionary
) -> void:
	var driver_hero := "oleg" if shooter_hero == "alya" else "alya"
	_trigger_chromatic_pulse(shooter_hero, 0.85)

	# Убедимся, что у стрелка есть огнестрел (для Drive-By минимум ПМ)
	if GameManager.current_weapon_id == "fists" or not bool(GameManager.owned_weapons.get(GameManager.current_weapon_id, {}).get("owned", false)):
		if bool(GameManager.owned_weapons.get("aksu", {}).get("owned", false)):
			GameManager.select_weapon_by_slot(4)
		elif bool(GameManager.owned_weapons.get("shotgun", {}).get("owned", false)):
			GameManager.select_weapon_by_slot(3)
		elif bool(GameManager.owned_weapons.get("pm", {}).get("owned", false)):
			GameManager.select_weapon_by_slot(2)
		else:
			GameManager.grant_weapon("pm", 40)

	var prev_in_cs := GameManager.in_cutscene
	GameManager.in_cutscene = true

	# Останавливаем машину штатно (БЕЗ freeze=true, чтобы VehicleWheel3D подвеска не проваливалась под карту!)
	car.set_player_driving(false)
	car.ai_controlled = true
	car.ai_mode = "IDLE"
	car.engine_force = 0.0
	car.brake = car.base_brake_force
	car.linear_velocity *= 0.25
	car.angular_velocity = Vector3.ZERO

	# Плавный 0.75 с перелёт камеры вокруг капота на пассажирское окно (или к задним дверям Газели)
	if DisplayServer.get_name() != "headless":
		var world := GameManager.world_node if is_instance_valid(GameManager.world_node) else get_tree().current_scene
		_switch_cam = Camera3D.new()
		_switch_cam.name = "DriveBySwitchCam"
		_switch_cam.near = 0.08
		_switch_cam.far = 1800.0
		_switch_cam.fov = start_fov
		world.add_child(_switch_cam)
		_switch_cam.global_transform = start_xf
		_switch_cam.current = true

		var hood_arc := car.global_position + car.global_transform.basis.z * 3.8 + Vector3(0.0, 2.2, 0.0)
		var end_off := Vector3(0.0, 2.1, -3.6) if is_truck_back else Vector3(-2.4, 1.55, -0.6)
		var end_p := car.global_transform * end_off
		var look_car := car.global_position + Vector3(0.0, 1.25, 0.0)
		await _animate_switch_arc(start_xf.origin, hood_arc, end_p, look_car, look_car, 0.72, start_fov, 64.0)
		if is_instance_valid(_switch_cam):
			_switch_cam.current = false
			_switch_cam.queue_free()
			_switch_cam = null

	# Выводим машину ровно на проезжую часть только если далеко от дороги / перевёрнута / провалилась
	var dest: Vector3 = context.get("destination", Vector3.ZERO)
	if is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
		var rg := GameManager.world_node.call("get_road_graph") as RoadGraph
		if rg != null:
			var off_road := BarnaulMapLayout.distance_to_nearest_road(Vector2(car.global_position.x, car.global_position.z))
			var tilted := car.global_transform.basis.y.y < 0.72
			if off_road > 8.5 or car.global_position.y < -0.5 or tilted:
				var rp := rg.get_nearest_road_point(car.global_position)
				var look_to := dest if dest != Vector3.ZERO else (rp + car.global_transform.basis.z * 20.0)
				var dir := look_to - rp
				var yaw_deg := rad_to_deg(atan2(dir.x, dir.z)) if dir.length_squared() > 0.1 else rad_to_deg(car.global_rotation.y)
				car.teleport_to(Vector3(rp.x, rp.y + 0.36, rp.z), yaw_deg)

	# Прозрачные стёкла, чтобы обеих героев было хорошо видно в салоне
	car.set_cutscene_clear_glass(0.24)
	car.reset_suspension_and_wake()

	# Переводим машину на стабильный автопилот DRIVE_BY_ESCORT строго по road_graph.gd
	car.set_player_driving(false)
	car.ai_controlled = true
	car.ai_mode = "DRIVE_BY_ESCORT"
	car.ai_ram_mode = false
	car.ai_drive_by_speed_kmh = float(context.get("speed_kmh", 62.0))
	car.ai_drive_by_continuous = bool(context.get("continuous", true))
	car.ai_drive_by_dest = dest
	if dest != Vector3.ZERO and is_instance_valid(GameManager.world_node) and GameManager.world_node.has_method("get_road_graph"):
		var rg2 := GameManager.world_node.call("get_road_graph") as RoadGraph
		if rg2 != null:
			var route := rg2.find_smoothed_path(rg2.get_nearest_road_point(car.global_position), dest, 3.2)
			if route.size() >= 2:
				car.set_ai_route(route)
				car.ai_drive_by_continuous = false

	# Сначала сажаем обоих героев без коллизий
	if is_instance_valid(partner):
		partner.set_hero_identity(driver_hero)
		partner.enter_car_as_drive_by_driver(car)

	GameManager.active_hero_id = shooter_hero
	GameManager.active_hero_changed.emit(shooter_hero)
	GameManager.current_car = car
	GameManager.is_drive_by_active = true
	GameManager.drive_by_state_changed.emit(true, shooter_hero)

	if player.has_method("apply_hero_identity"):
		player.call("apply_hero_identity", shooter_hero)
	if player.has_method("enter_drive_by_passenger"):
		player.call("enter_drive_by_passenger", car, "truck_back" if is_truck_back else "window")

	GameManager.in_cutscene = prev_in_cs
	if not prev_in_cs and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var dname := "Олег" if driver_hero == "oleg" else "Аля"
	var sname := "Аля" if shooter_hero == "alya" else "Олег"
	GameManager.notify("DRIVE-BY: %s за рулём • %s стреляет из окна! [ПКМ/ЛКМ] Огонь • [X] За руль" % [dname, sname])


func _execute_return_to_driver(
	player: Node3D,
	partner: PartnerAIScript,
	car: CarBase,
	driver_hero: String,
	start_xf: Transform3D,
	start_fov: float
) -> void:
	var pax_hero := "alya" if driver_hero == "oleg" else "oleg"
	_trigger_chromatic_pulse(driver_hero, 0.65)
	var prev_in_cs := GameManager.in_cutscene
	GameManager.in_cutscene = true

	if DisplayServer.get_name() != "headless":
		var world := GameManager.world_node if is_instance_valid(GameManager.world_node) else get_tree().current_scene
		_switch_cam = Camera3D.new()
		_switch_cam.name = "ReturnDriverCam"
		_switch_cam.near = 0.08
		_switch_cam.far = 1800.0
		_switch_cam.fov = start_fov
		world.add_child(_switch_cam)
		_switch_cam.global_transform = start_xf
		_switch_cam.current = true
		var end_p := car.global_position - car.global_transform.basis.z * 6.0 + Vector3(0.0, 2.3, 0.0)
		var mid := start_xf.origin.lerp(end_p, 0.5) + Vector3(0.0, 1.8, 0.0)
		await _animate_switch_arc(start_xf.origin, mid, end_p, car.global_position + Vector3(0, 1.2, 0), car.global_position + Vector3(0, 1.2, 0), 0.58, start_fov, 72.0)
		if is_instance_valid(_switch_cam):
			_switch_cam.current = false
			_switch_cam.queue_free()
			_switch_cam = null

	GameManager.is_drive_by_active = false
	GameManager.drive_by_state_changed.emit(false, driver_hero)
	if player.has_method("exit_drive_by_passenger"):
		player.call("exit_drive_by_passenger", true)

	GameManager.active_hero_id = driver_hero
	GameManager.active_hero_changed.emit(driver_hero)
	if player.has_method("apply_hero_identity"):
		player.call("apply_hero_identity", driver_hero)

	car.ai_controlled = false
	car.ai_mode = "IDLE"
	if player.has_method("enter_car_immediate"):
		player.call("enter_car_immediate", car)
	else:
		car.set_player_driving(true)
		GameManager.current_car = car

	if is_instance_valid(partner):
		partner.set_hero_identity(pax_hero)
		partner.enter_car_as_passenger(car)

	GameManager.in_cutscene = prev_in_cs
	if not prev_in_cs and not GameManager.ui_modal_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	GameManager.notify("Вы снова за рулём (%s)!" % ("Олег" if driver_hero == "oleg" else "Аля"))


func _animate_switch_arc(
	p0: Vector3, p1: Vector3, p2: Vector3,
	look0: Vector3, look1: Vector3,
	dur: float, fov0: float, fov1: float
) -> void:
	var elapsed := 0.0
	while elapsed < dur:
		if not is_instance_valid(_switch_cam):
			return
		var t := clampf(elapsed / maxf(0.02, dur), 0.0, 1.0)
		var st := t * t * (3.0 - 2.0 * t)
		var omt := 1.0 - st
		var pos := omt * omt * p0 + 2.0 * omt * st * p1 + st * st * p2
		var lk := look0.lerp(look1, st)
		_switch_cam.global_position = pos
		if pos.distance_squared_to(lk) > 0.01:
			_switch_cam.look_at(lk, Vector3.UP)
		_switch_cam.fov = lerpf(fov0, fov1, st)
		await get_tree().process_frame
		elapsed += get_process_delta_time()


func _trigger_chromatic_pulse(to_hero: String, duration: float) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "wanted_star_bass", -6.5, 1.25 if to_hero == "alya" else 0.92)
	if not is_instance_valid(_fx_flash) or not is_instance_valid(_fx_label):
		return
	var col := Color(1.0, 0.24, 0.68, 0.0) if to_hero == "alya" else Color(0.20, 0.78, 1.0, 0.0)
	_fx_flash.color = Color(col.r, col.g, col.b, 0.24)
	_fx_label.text = "АЛИНА «АЛЯ» ГРОМОВА" if to_hero == "alya" else "ОЛЕГ СОКОЛОВ"
	_fx_label.add_theme_color_override("font_color", Color(col.r, col.g, col.b, 0.95))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_fx_flash, "color:a", 0.0, clampf(duration, 0.35, 1.4)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_fx_label, "modulate:a", 0.0, clampf(duration + 0.35, 0.6, 1.8)).from(1.0).set_trans(Tween.TRANS_SINE)


func start_drive_by_demo(truck_back: bool = false) -> void:
	## Мгновенный запуск тестовой сцены Drive-By из меню F9:
	## ставит седан (или Газель для truck_back) на ближайшую дорогу, Олег за рулём на автопилоте, Аля стреляет из окна/кузова с АКС-74У,
	## позади спавнятся 2 преследующих седана врагов!
	var world := GameManager.world_node
	var player := GameManager.player_node
	if not is_instance_valid(world) or not is_instance_valid(player):
		return
	var rg := world.call("get_road_graph") as RoadGraph if world.has_method("get_road_graph") else null
	var spawn_pos := player.global_position + Vector3(0.0, 0.7, 0.0)
	var yaw_deg := 0.0
	if rg != null:
		var rp := rg.get_nearest_road_point(player.global_position)
		spawn_pos = Vector3(rp.x, rp.y + 0.65, rp.z)
		var nid := rg.get_nearest_node_id(rp)
		var nbrs := rg.get_neighbors(nid)
		if not nbrs.is_empty():
			var np := rg.get_node_pos(int(nbrs[0]))
			yaw_deg = rad_to_deg(atan2(np.x - rp.x, np.z - rp.z))

	var veh_scene_path := "res://scenes/entities/car_gazelle.tscn" if truck_back else "res://scenes/entities/car_sedan.tscn"
	var pk := load(veh_scene_path) as PackedScene
	var chaser_pk := load("res://scenes/entities/car_sedan.tscn") as PackedScene
	if pk == null:
		return
	var car := pk.instantiate() as CarBase
	car.name = "DriveByTestTruck" if truck_back else "DriveByTestSedan"
	car.default_paint_color = Color(0.88, 0.16, 0.48)
	world.add_child(car)
	car.teleport_to(spawn_pos, yaw_deg)

	GameManager.give_all_weapons_and_armor()
	MusicManager.set_mission_music("checked_out", MusicManager.VAR_FULL_DROP, 0.7)

	# Спавним 2 машины преследователей позади на 24 и 40 м
	var fwd := Vector3(sin(deg_to_rad(yaw_deg)), 0.0, cos(deg_to_rad(yaw_deg))).normalized()
	if chaser_pk != null:
		for i in range(2):
			var chaser := chaser_pk.instantiate() as CarBase
			chaser.name = "DriveByChaser_%d" % i
			chaser.default_paint_color = Color(0.09, 0.09, 0.11)
			world.add_child(chaser)
			var cp := spawn_pos - fwd * (24.0 + float(i) * 16.0)
			chaser.teleport_to(cp, yaw_deg)
			chaser.ai_controlled = true
			chaser.ai_mode = "PURSUIT"
			chaser.ai_ram_mode = false
			chaser.ai_target = car.global_position

	var mode_str := "drive_by_truck" if truck_back else "drive_by"
	force_switch_to("alya", mode_str, {"car": car, "speed_kmh": 58.0 if truck_back else 64.0, "continuous": true})
