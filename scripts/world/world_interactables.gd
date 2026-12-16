extends Node
## Магазины, СТО, ларьки, вертолётные площадки ОВД, Колледж сыроделия с пасхалкой и подача личного авто.

const ROBBERY_SCENE := preload("res://scenes/shops/robbery_zone.tscn")
const STO_SCENE := preload("res://scenes/shops/sto_garage.tscn")
const WEAPON_SHOP_SCENE := preload("res://scenes/shops/weapon_shop.tscn")
const FOOD_KIOSK_SCENE := preload("res://scenes/shops/food_kiosk.tscn")

var _w: Node3D
var _car_delivery_busy: bool = false


func setup(world: Node3D) -> void:
	_w = world


func spawn_robbery(nname: String, pos: Vector3, yaw: float, shop_name: String, cash: int, stars: int, dur: float) -> void:
	var shops_root: Node3D = _w._shops_root
	var rz := ROBBERY_SCENE.instantiate()
	rz.name = nname
	rz.set("shop_name", shop_name)
	rz.set("reward_cash", cash)
	rz.set("wanted_stars", stars)
	rz.set("robbery_duration", dur)
	shops_root.add_child(rz)
	(rz as Node3D).position = pos
	(rz as Node3D).rotation_degrees.y = yaw


func spawn_sto(nname: String, pos: Vector3, yaw: float, gname: String) -> void:
	var shops_root: Node3D = _w._shops_root
	var sto := STO_SCENE.instantiate()
	sto.name = nname
	sto.set("garage_name", gname)
	shops_root.add_child(sto)
	(sto as Node3D).position = pos
	(sto as Node3D).rotation_degrees.y = yaw


func spawn_weapon_shop(nname: String, pos: Vector3, yaw: float, sname: String) -> void:
	var shops_root: Node3D = _w._shops_root
	var ws := WEAPON_SHOP_SCENE.instantiate()
	ws.name = nname
	ws.set("shop_name", sname)
	shops_root.add_child(ws)
	(ws as Node3D).position = pos
	(ws as Node3D).rotation_degrees.y = yaw


func spawn_food_kiosk(nname: String, pos: Vector3, yaw: float, ktype: String, sname: String, price: int, heal: float, buff: float) -> void:
	var shops_root: Node3D = _w._shops_root
	var fk := FOOD_KIOSK_SCENE.instantiate()
	fk.name = nname
	fk.set("kiosk_type", ktype)
	fk.set("shop_name", sname)
	fk.set("price", price)
	fk.set("heal_amount", heal)
	fk.set("buff_duration", buff)
	shops_root.add_child(fk)
	(fk as Node3D).position = pos
	(fk as Node3D).rotation_degrees.y = yaw


func build_police_helipad(station_pos: Vector3, yaw_deg: float, idx: int) -> void:
	var buildings_root: Node3D = _w._buildings_root
	var pad_root := Node3D.new()
	pad_root.name = "PoliceHelipad_%d" % idx
	pad_root.position = station_pos
	pad_root.rotation_degrees.y = yaw_deg
	buildings_root.add_child(pad_root)

	var pad_center := Vector3(-1.6, 9.28, -0.4)
	var pad_w := 11.4
	var pad_d := 11.4
	var mat_deck := StandardMaterial3D.new()
	mat_deck.albedo_color = Color(0.18, 0.20, 0.22)
	mat_deck.roughness = 0.88
	var mat_yellow := StandardMaterial3D.new()
	mat_yellow.albedo_color = Color(0.92, 0.76, 0.14)

	var deck_body := StaticBody3D.new()
	deck_body.collision_layer = 1
	deck_body.collision_mask = 0
	deck_body.position = pad_center
	var deck_col := CollisionShape3D.new()
	var deck_shape := BoxShape3D.new()
	deck_shape.size = Vector3(pad_w, 0.34, pad_d)
	deck_col.shape = deck_shape
	deck_body.add_child(deck_col)
	var deck_mi := MeshInstance3D.new()
	var deck_bm := BoxMesh.new()
	deck_bm.size = Vector3(pad_w, 0.34, pad_d)
	deck_mi.mesh = deck_bm
	deck_mi.material_override = mat_deck
	deck_body.add_child(deck_mi)
	pad_root.add_child(deck_body)

	var top_y := pad_center.y + 0.19
	for h_spec in [
		[Vector3(0.55, 0.045, 3.8), Vector3(-1.25, top_y + 0.015, 0.0)],
		[Vector3(0.55, 0.045, 3.8), Vector3(1.25, top_y + 0.015, 0.0)],
		[Vector3(2.80, 0.045, 0.55), Vector3(0.0, top_y + 0.015, 0.0)],
	]:
		var hm := MeshInstance3D.new()
		var hbm := BoxMesh.new()
		hbm.size = h_spec[0]
		hm.mesh = hbm
		hm.material_override = mat_yellow
		hm.position = Vector3(pad_center.x + h_spec[1].x, h_spec[1].y, pad_center.z + h_spec[1].z)
		pad_root.add_child(hm)


func spawn_cheese_college_node(pos: Vector3) -> void:
	var buildings_root: Node3D = _w._buildings_root
	var root_node := Node3D.new()
	root_node.name = "CheeseCollege_EasterEgg"
	root_node.position = pos
	buildings_root.add_child(root_node)

	var pk: PackedScene = _w._load_cached_scene(BarnaulWorldConstants.BLD_CHEESE_COLLEGE)
	if pk != null:
		var vis := pk.instantiate() as Node3D
		if vis != null:
			root_node.add_child(vis)

	var sb := StaticBody3D.new()
	sb.name = "CollegeCollision"
	sb.collision_layer = 1
	sb.collision_mask = 0
	root_node.add_child(sb)
	var wall_boxes := [
		[Vector3(0.0, 7.2, -6.8), Vector3(28.0, 14.4, 0.5)],
		[Vector3(-13.8, 7.2, 0.0), Vector3(0.5, 14.4, 14.0)],
		[Vector3(13.8, 7.2, 0.0), Vector3(0.5, 14.4, 14.0)],
		[Vector3(-8.3, 1.85, 6.8), Vector3(11.4, 3.7, 0.5)],
		[Vector3(8.3, 1.85, 6.8), Vector3(11.4, 3.7, 0.5)],
		[Vector3(0.0, 9.05, 6.8), Vector3(28.0, 10.7, 0.5)],
		[Vector3(0.0, 3.85, 0.0), Vector3(27.6, 0.3, 13.6)],
	]
	for wb in wall_boxes:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = wb[1] as Vector3
		cs.shape = bx
		cs.position = wb[0] as Vector3
		sb.add_child(cs)

	for lpos in [Vector3(0.0, 3.2, 0.0), Vector3(-9.2, 3.2, 0.0), Vector3(9.2, 3.2, 0.0)]:
		var lt := OmniLight3D.new()
		lt.position = lpos
		lt.light_color = Color(1.0, 0.94, 0.82)
		lt.light_energy = 1.65
		lt.omni_range = 12.0
		lt.shadow_enabled = false
		root_node.add_child(lt)

	var cheese_area := _CheeseEasterEggArea.new()
	cheese_area.name = "CheeseTastingEasterEgg"
	cheese_area.position = Vector3(9.2, 1.0, -0.2)
	root_node.add_child(cheese_area)


class _CheeseEasterEggArea extends Area3D:
	var _in_zone: bool = false
	var _tasted: bool = false

	func _ready() -> void:
		collision_layer = 16
		collision_mask = 2
		monitoring = true
		set_process(false)
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 2.6
		cs.shape = sph
		add_child(cs)
		body_entered.connect(func(b: Node) -> void:
			if b.is_in_group("player"):
				_in_zone = true
				set_process(true)
				GameManager.set_interaction_prompt("cheese_egg", "[E] Попробовать Алтайский сыр", true, 12)
		)
		body_exited.connect(func(b: Node) -> void:
			if b.is_in_group("player"):
				_in_zone = false
				set_process(false)
				GameManager.set_interaction_prompt("cheese_egg", "", false, 12)
		)

	func _process(_delta: float) -> void:
		if not _in_zone or GameManager.ui_modal_open or GameManager.in_cutscene:
			return
		if Input.is_action_just_pressed("interact"):
			GameManager.set_hp(GameManager.max_hp)
			GameManager.set_stamina(GameManager.max_stamina)
			var vm := get_node_or_null("/root/VoiceManager")
			if vm != null and vm.has_method("play_sfx"):
				vm.call("play_sfx", "eat_drink", -2.0)
			if not _tasted:
				_tasted = true
				GameManager.add_money(500)
				GameManager.notify("Свежий Алтайский сыр! HP и стамина 100%, +500 ₽")
			else:
				GameManager.notify("Свежий Алтайский сыр! HP и стамина восстановлены")


func request_car_delivery_nearby(delay_sec: float = 3.0, vehicle_scene: String = "res://scenes/entities/car_2109.tscn") -> bool:
	if _car_delivery_busy and delay_sec > 0.0:
		GameManager.notify("Машина уже в пути — подождите пару секунд!")
		return false
	if is_instance_valid(GameManager.current_car) and delay_sec > 0.0:
		GameManager.notify("Вы уже за рулём автомобиля!")
		return false
	if delay_sec > 0.0:
		_car_delivery_busy = true
		GameManager.notify("Машина заказана! Подача рядом через %.0f сек..." % ceilf(delay_sec))
		var tw := _w.create_tween()
		tw.tween_interval(delay_sec)
		tw.tween_callback(func() -> void:
			if is_instance_valid(self):
				_car_delivery_busy = false
				_deliver_car_now(vehicle_scene)
		)
	else:
		_deliver_car_now(vehicle_scene)
	return true


func _deliver_car_now(vehicle_scene: String = "res://scenes/entities/car_2109.tscn") -> void:
	if not is_instance_valid(GameManager.player_node):
		return
	var p := GameManager.player_node
	var ppos := p.global_position
	var spawn_pos := ppos + (-p.global_transform.basis.z * 7.5) + Vector3(0.0, 0.75, 0.0)
	spawn_pos.y = 0.75
	var road_graph: RoadGraph = _w.road_graph
	if road_graph != null and road_graph.has_method("get_nearest_road_point"):
		var nearest: Vector3 = road_graph.call("get_nearest_road_point", ppos)
		var d := Vector2(nearest.x - ppos.x, nearest.z - ppos.z).length()
		if d >= 5.5 and d <= 36.0:
			spawn_pos = Vector3(nearest.x, nearest.y + 0.7, nearest.z)
		elif d < 5.5:
			var push_dir := -p.global_transform.basis.z
			push_dir.y = 0.0
			push_dir = push_dir.normalized() if push_dir.length_squared() > 0.001 else Vector3.FORWARD
			var shifted: Vector3 = road_graph.call("get_nearest_road_point", ppos + push_dir * 7.5)
			if Vector2(shifted.x - ppos.x, shifted.z - ppos.z).length() >= 4.5:
				spawn_pos = Vector3(shifted.x, shifted.y + 0.7, shifted.z)
			else:
				spawn_pos = Vector3(nearest.x + push_dir.x * 6.5, nearest.y + 0.7, nearest.z + push_dir.z * 6.5)
	var yaw_deg := rad_to_deg(p.rotation.y)

	var use_home := (vehicle_scene == "res://scenes/entities/car_2109.tscn")
	var car: Node3D = GameManager.player_home_car if use_home else null
	if use_home and (not is_instance_valid(car) or car.is_queued_for_deletion()):
		var pk := load(vehicle_scene) as PackedScene
		if pk != null:
			car = pk.instantiate() as Node3D
			car.name = "OlegVaz2109"
			car.set("is_player_home_car", true)
			_w.add_child(car)
			GameManager.player_home_car = car
	elif not use_home:
		var pk := load(vehicle_scene) as PackedScene
		if pk != null:
			car = pk.instantiate() as Node3D
			_w.add_child(car)

	if is_instance_valid(car):
		car.set("is_destroyed", false)
		if car.get("max_hp") != null:
			car.set("hp", float(car.get("max_hp")))
		if car.has_method("repair_and_restore"):
			car.call("repair_and_restore")
		if car.has_method("teleport_to"):
			car.call("teleport_to", spawn_pos, yaw_deg)
		else:
			car.global_position = spawn_pos
			car.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
		if use_home and car.has_method("apply_tuning"):
			car.call("apply_tuning", GameManager.car_tuning)
		var vm := _w.get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_sfx_3d"):
			vm.call("play_sfx_3d", "car_horn", spawn_pos, -4.0, 1.0)
		GameManager.notify("Автомобиль подан рядом!")
