class_name SafehouseApartment
extends Node3D
## Полноценная квартира-убежище Олега на Потоке («Барнаул: Смена окончена» — GTA 6 Safehouse).
## - Построена на базе 3D-модели assets/blender/int_oleg_apartment.glb с полными коллизиями и тёплым светом.
## - Вход/выход [E] во дворе Олега на Потоке (POIS["oleg_yard"]).
## - 7 интерактивных занятий (сон +6ч/сохранение, кофе на кухне, диван с ТВ-новостями/музцентром,
##   балкон с сигаретой и мыслями, ноутбук и доска дел, оружейный сейф/гардероб, турник в прихожей).
## - Вне миссий неактивный герой (Аля или Олег) живёт прямо здесь: ходит по комнатам, пьёт кофе,
##   сидит с телефоном, курит на балконе; с ним можно поговорить [E] или позвать с собой в город [G].

signal player_entered_safehouse
signal player_exited_safehouse
signal activity_completed(activity_id: String)

const INTERIOR_GLB_PATH := "res://assets/blender/int_oleg_apartment.glb"
const CharacterAssetLoaderScript := preload("res://scripts/character_asset_loader.gd")

# Располагаем интерьер глубоко под землёй (Y=-90) и скрываем снаружи, чтобы дом НИКОГДА не летал в воздухе!
# За окнами и балконом внутри установлена уютная панорама-диорама заката/огней Потока.
const SAFEHOUSE_ORIGIN := Vector3(440.0, -90.0, -1020.0)
const EXTERIOR_DOOR_POS := Vector3(440.0, 0.0, -1027.5)
const EXTERIOR_EXIT_SPAWN := Vector3(440.0, 0.35, -1024.5)

# Напоминание координат Blender (bx, by, bz) -> Godot (gx = bx, gy = bz, gz = -by):
const INSIDE_ENTRY_SPAWN := Vector3(-4.15, 0.15, 2.0)

const HOME_JUKEBOX_TRACKS := [
	"my_only_vice",
	"starting_from_zero",
	"party_down",
	"pineapples",
	"nights_coming",
	"flower_in_hurricane",
	"la_mano_de_la_suerte",
]

var is_player_inside: bool = false
var _interior_root: Node3D = null
var _exterior_marker: Node3D = null
var _activity_busy: bool = false
var _tv_news_idx: int = 0
var _jukebox_idx: int = 0
var _active_prompt_id: String = ""
var _nearby_activity: Dictionary = {}
var _nearby_partner_prompt: bool = false
var _fade_layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _temp_prop: Node3D = null
var _vista_mat: StandardMaterial3D = null

# Координаты 8 точек взаимодействия внутри квартиры (в локальных координатах SAFEHOUSE_ORIGIN)
var _activities: Array[Dictionary] = [
	{
		"id": "exit_door",
		"pos": Vector3(-4.75, 0.0, 2.00),
		"radius": 1.65,
		"prompt": "[E] Выйти во двор на Потоке",
		"label": "ВЫХОД",
	},
	{
		"id": "bed_sleep",
		"pos": Vector3(3.15, 0.0, 2.20),
		"radius": 1.95,
		"prompt": "[E] Поспать (+6ч, сохранение, 100% HP)",
		"label": "КРОВАТЬ",
	},
	{
		"id": "kitchen_coffee",
		"pos": Vector3(3.15, 0.0, -2.45),
		"radius": 1.95,
		"prompt": "[E] Выпить горячий кофе из термоса (HP + стамина)",
		"label": "КУХНЯ",
	},
	{
		"id": "sofa_tv_music",
		"pos": Vector3(0.0, 0.0, 2.25),
		"radius": 2.05,
		"prompt": "[E] Диван: ТВ-новости Барнаула  •  [G] Переключить музыку дома",
		"label": "ДИВАН / ТВ",
	},
	{
		"id": "balcony_smoke",
		"pos": Vector3(0.40, 0.05, -4.85),
		"radius": 1.85,
		"prompt": "[E] Покурить на балконе и подумать о делах",
		"label": "БАЛКОН",
	},
	{
		"id": "desk_board",
		"pos": Vector3(-1.55, 0.0, -2.20),
		"radius": 1.85,
		"prompt": "[E] Ноутбук и доска дел (прогресс глав и зацепки)",
		"label": "ДОСКА ДЕЛ",
	},
	{
		"id": "gun_safe",
		"pos": Vector3(-1.35, 0.0, -0.55),
		"radius": 1.75,
		"prompt": "[E] Оружейный сейф и шкаф (патроны + сброс примет)",
		"label": "СЕЙФ / ШКАФ",
	},
	{
		"id": "pullup_bar",
		"pos": Vector3(-2.60, 0.0, 1.60),
		"radius": 1.45,
		"prompt": "[E] Размяться на турнике (бафф скорости и стамины)",
		"label": "ТУРНИК",
	},
]


func _ready() -> void:
	if not is_in_group("safehouse"):
		add_to_group("safehouse")
	_build_fade_overlay()
	_build_interior()
	_build_exterior_portal()


func _build_fade_overlay() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "SafehouseFade"
	_fade_layer.layer = 42
	add_child(_fade_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.03, 0.02, 0.04, 0.0)
	_fade_layer.add_child(_fade_rect)


func _build_interior() -> void:
	_interior_root = Node3D.new()
	_interior_root.name = "ApartmentInteriorRoot"
	_interior_root.position = SAFEHOUSE_ORIGIN
	_interior_root.visible = false # Скрыто, пока игрок снаружи — никаких лишних объектов в мире!
	add_child(_interior_root)

	# Уютная панорама-диорама Барнаула вокруг окон и балкона (меняет цвет по времени суток)
	_build_window_vista_backdrop()

	if ResourceLoader.exists(INTERIOR_GLB_PATH):
		var pk := load(INTERIOR_GLB_PATH) as PackedScene
		if pk != null:
			var inst := pk.instantiate() as Node3D
			if inst != null:
				inst.name = "IntOlegApartmentMesh"
				_interior_root.add_child(inst)
				_attach_interior_collisions(inst)

	# Невидимый страховочный пол под всей квартирой и балконом, чтобы никто никогда не провалился
	var safe_floor := StaticBody3D.new()
	safe_floor.name = "SafehouseSafetyFloor"
	safe_floor.collision_layer = 1
	safe_floor.collision_mask = 0
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(13.0, 0.25, 11.5)
	fcol.shape = fbox
	fcol.position = Vector3(0.0, -0.13, -0.6)
	safe_floor.add_child(fcol)
	_interior_root.add_child(safe_floor)

	# Многослойное тёплое освещение квартиры (люстра, кухня, спальня, лампа стола, прихожая, экран ТВ)
	var lights := [
		{"name": "Light_LivingChandelier", "pos": Vector3(-0.1, 2.28, 0.4), "col": Color(1.0, 0.86, 0.66), "energy": 2.1, "range": 10.0},
		{"name": "Light_KitchenPendant", "pos": Vector3(3.52, 2.08, -2.48), "col": Color(1.0, 0.91, 0.76), "energy": 1.8, "range": 7.5},
		{"name": "Light_BedroomLamp", "pos": Vector3(4.65, 1.15, 1.25), "col": Color(1.0, 0.78, 0.50), "energy": 1.3, "range": 6.0},
		{"name": "Light_DeskLamp", "pos": Vector3(-1.85, 1.35, -3.25), "col": Color(1.0, 0.84, 0.58), "energy": 1.25, "range": 5.0},
		{"name": "Light_Hallway", "pos": Vector3(-4.0, 2.45, 1.6), "col": Color(0.95, 0.88, 0.75), "energy": 1.35, "range": 6.5},
		{"name": "Light_TVGlow", "pos": Vector3(1.35, 1.10, 0.18), "col": Color(0.45, 0.72, 1.0), "energy": 0.65, "range": 4.5},
		{"name": "Light_Balcony", "pos": Vector3(0.2, 2.35, -4.85), "col": Color(1.0, 0.76, 0.84), "energy": 1.0, "range": 6.0},
	]
	for ld in lights:
		var ol := OmniLight3D.new()
		ol.name = str(ld["name"])
		ol.position = ld["pos"] as Vector3
		ol.light_color = ld["col"] as Color
		ol.light_energy = float(ld["energy"])
		ol.omni_range = float(ld["range"])
		ol.omni_attenuation = 1.25
		ol.shadow_enabled = false
		_interior_root.add_child(ol)

	# Мягкие световые метки интерактивных точек на полу/мебели
	for act in _activities:
		var marker := MeshInstance3D.new()
		marker.name = "ActMarker_" + str(act["id"])
		var torus := TorusMesh.new()
		torus.inner_radius = 0.24
		torus.outer_radius = 0.30
		marker.mesh = torus
		marker.position = (act["pos"] as Vector3) + Vector3(0.0, 0.04, 0.0)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.34, 0.68, 0.55) if str(act["id"]) != "exit_door" else Color(0.32, 0.90, 1.0, 0.65)
		marker.material_override = mat
		_interior_root.add_child(marker)


func _attach_interior_collisions(root_node: Node) -> void:
	# Создаём статические коллайдеры на стенах, полах и крупной мебели (ковры и мелкий декор пропускаем)
	var skip_keywords := [
		"rug", "mat", "curtain", "mug", "cup", "newspaper", "ashtray", "book",
		"pin", "paper", "bulb", "cord", "shade", "handle", "peephole", "hook",
		"burner", "faucet", "led", "mirror", "cloth", "kettle", "board", "pillow", "blanket",
		"pullupbar"
	]
	for child in _get_all_descendants(root_node):
		if not (child is MeshInstance3D):
			continue
		var mi := child as MeshInstance3D
		var lname := mi.name.to_lower()
		var skip := false
		for kw in skip_keywords:
			if kw in lname:
				skip = true
				break
		if skip:
			continue
		mi.create_trimesh_collision()
		for sub in mi.get_children():
			if sub is StaticBody3D:
				(sub as StaticBody3D).collision_layer = 1
				(sub as StaticBody3D).collision_mask = 0


func _build_exterior_portal() -> void:
	_exterior_marker = Node3D.new()
	_exterior_marker.name = "SafehouseExteriorDoor"
	_exterior_marker.position = EXTERIOR_DOOR_POS
	add_child(_exterior_marker)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.90
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.08, 0.0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.28, 0.64, 0.85)
	ring.material_override = rmat
	_exterior_marker.add_child(ring)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "КВАРТИРА ОЛЕГА\nУБЕЖИЩЕ [E]"
	sign_lbl.position = Vector3(0.0, 2.25, 0.0)
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.font_size = 44
	sign_lbl.modulate = Color(1.0, 0.48, 0.78)
	sign_lbl.outline_modulate = Color(0.06, 0.02, 0.08)
	sign_lbl.outline_size = 8
	_exterior_marker.add_child(sign_lbl)


func _build_window_vista_backdrop() -> void:
	## Атмосферная закатная/ночная панорама Потока за окнами и балконом подземного интерьера.
	var vista_root := Node3D.new()
	vista_root.name = "SafehouseWindowBackdrop"
	_interior_root.add_child(vista_root)

	_vista_mat = StandardMaterial3D.new()
	_vista_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vista_mat.albedo_color = Color(0.88, 0.46, 0.42)
	_vista_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Окружающая панорама за Северным (балкон/окно) и Восточным (спальня/кухня) окнами
	var north_sky := MeshInstance3D.new()
	var nbox := BoxMesh.new()
	nbox.size = Vector3(24.0, 12.0, 0.2)
	north_sky.mesh = nbox
	north_sky.position = Vector3(0.0, 2.2, -9.5)
	north_sky.material_override = _vista_mat
	vista_root.add_child(north_sky)

	var east_sky := MeshInstance3D.new()
	var ebox := BoxMesh.new()
	ebox.size = Vector3(0.2, 12.0, 20.0)
	east_sky.mesh = ebox
	east_sky.position = Vector3(9.8, 2.2, -1.0)
	east_sky.material_override = _vista_mat
	vista_root.add_child(east_sky)

	# Силуэты панелек Потока с тёплыми огнями окон вдалеке
	var bld_mat := StandardMaterial3D.new()
	bld_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bld_mat.albedo_color = Color(0.11, 0.10, 0.16)
	var win_glow := StandardMaterial3D.new()
	win_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	win_glow.albedo_color = Color(1.0, 0.80, 0.44)
	for i in range(6):
		var bx := -7.5 + float(i) * 3.2
		var bh := 4.5 + float((i * 7) % 4) * 0.9
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.4, bh, 0.6)
		b.mesh = bm
		b.position = Vector3(bx, bh * 0.5 - 2.0, -8.2)
		b.material_override = bld_mat
		vista_root.add_child(b)
		for wy in range(3):
			var w := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(0.45, 0.35, 0.08)
			w.mesh = wm
			w.position = Vector3(bx + (-0.5 if wy % 2 == 0 else 0.5), 0.2 + float(wy) * 0.95, -7.85)
			w.material_override = win_glow
			vista_root.add_child(w)


func _update_vista_sky_color() -> void:
	if _vista_mat == null:
		return
	var wm := get_node_or_null("/root/WeatherManager")
	var h := float(wm.get("time_of_day_hours")) if (wm != null and wm.get("time_of_day_hours") != null) else 18.5
	if h >= 6.0 and h < 17.0:
		_vista_mat.albedo_color = Color(0.56, 0.74, 0.92)
	elif h >= 17.0 and h < 21.0:
		_vista_mat.albedo_color = Color(0.92, 0.44, 0.48)
	else:
		_vista_mat.albedo_color = Color(0.08, 0.10, 0.20)


func _process(_delta: float) -> void:
	if not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open or _activity_busy:
		_clear_prompt()
		return
	var player := GameManager.player_node
	if not is_instance_valid(player):
		_clear_prompt()
		return
	if bool(player.get("is_in_car")):
		_clear_prompt()
		return

	var ppos := player.global_position
	is_player_inside = is_position_inside(ppos)
	if is_instance_valid(_interior_root) and _interior_root.visible != is_player_inside:
		_interior_root.visible = is_player_inside
	if is_player_inside:
		_update_vista_sky_color()

	if not is_player_inside:
		# Проверяем вход во дворе на Потоке
		var d_ext := Vector2(ppos.x - EXTERIOR_DOOR_POS.x, ppos.z - EXTERIOR_DOOR_POS.z).length()
		if d_ext <= 2.8 and absf(ppos.y - EXTERIOR_DOOR_POS.y) < 3.5:
			_nearby_activity = {"id": "enter_door"}
			_nearby_partner_prompt = false
			_set_prompt("[E] Войти в квартиру Олега (Убежище)")
		else:
			_nearby_activity = {}
			_nearby_partner_prompt = false
			_clear_prompt()
		return

	# Внутри квартиры: сначала проверяем близость ко второму герою (если он здесь отдыхает)
	var partner := GameManager.partner_node as Node3D
	if is_instance_valid(partner) and is_position_inside(partner.global_position):
		if ppos.distance_to(partner.global_position) <= 2.05:
			var pname := "Алей" if GameManager.active_hero_id == "oleg" else "Олегом"
			var is_following := int(partner.get("mode")) == 0 # PartnerMode.FOLLOW_AND_FIGHT
			var follow_txt := "[G] Оставить отдыхать дома" if is_following else "[G] Позвать с собой в город"
			_nearby_partner_prompt = true
			_nearby_activity = {}
			_set_prompt("[E] Поговорить с %s  •  %s" % [pname, follow_txt])
			return

	_nearby_partner_prompt = false
	var best_act: Dictionary = {}
	var best_d := 999.0
	for act in _activities:
		var world_p := SAFEHOUSE_ORIGIN + (act["pos"] as Vector3)
		var d := Vector2(ppos.x - world_p.x, ppos.z - world_p.z).length()
		if d <= float(act["radius"]) and d < best_d:
			best_d = d
			best_act = act
	if not best_act.is_empty():
		_nearby_activity = best_act
		_set_prompt(str(best_act["prompt"]))
	else:
		_nearby_activity = {}
		_clear_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open or _activity_busy:
		return
	if event.is_action_pressed("interact", false, true):
		if _nearby_partner_prompt:
			_talk_to_partner_in_safehouse()
			get_viewport().set_input_as_handled()
			return
		if not _nearby_activity.is_empty():
			var act_id := str(_nearby_activity.get("id", ""))
			if act_id == "enter_door":
				enter_safehouse(GameManager.player_node)
			else:
				interact_with_activity(act_id)
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_G:
			if _nearby_partner_prompt:
				_toggle_partner_follow_from_safehouse()
				get_viewport().set_input_as_handled()
			elif str(_nearby_activity.get("id", "")) == "sofa_tv_music":
				_cycle_home_jukebox()
				get_viewport().set_input_as_handled()


func is_position_inside(pos: Vector3) -> bool:
	return absf(pos.y - SAFEHOUSE_ORIGIN.y) < 12.0 and Vector2(pos.x - SAFEHOUSE_ORIGIN.x, pos.z - SAFEHOUSE_ORIGIN.z).length() < 16.0


func get_inside_spawn_pos() -> Vector3:
	return SAFEHOUSE_ORIGIN + INSIDE_ENTRY_SPAWN


func get_outside_spawn_pos() -> Vector3:
	return EXTERIOR_EXIT_SPAWN


func get_activity_spots() -> Array[Dictionary]:
	## Точки внутри убежища, между которыми самостоятельно гуляет и занимается делами второй герой!
	return [
		{
			"id": "kitchen",
			"pos": SAFEHOUSE_ORIGIN + Vector3(3.05, 0.05, -2.45),
			"face": SAFEHOUSE_ORIGIN + Vector3(3.60, 0.05, -2.48),
			"anim": "Drink_Thermos",
			"prop": "thermos",
		},
		{
			"id": "sofa",
			"pos": SAFEHOUSE_ORIGIN + Vector3(0.0, 0.05, 2.30),
			"face": SAFEHOUSE_ORIGIN + Vector3(1.85, 0.05, 0.18),
			"anim": "Phone_Check_Idle",
			"prop": "phone",
		},
		{
			"id": "desk",
			"pos": SAFEHOUSE_ORIGIN + Vector3(-1.55, 0.05, -2.25),
			"face": SAFEHOUSE_ORIGIN + Vector3(-1.55, 0.05, -3.28),
			"anim": "Laptop_Type_Fast",
			"prop": "",
		},
		{
			"id": "balcony",
			"pos": SAFEHOUSE_ORIGIN + Vector3(0.40, 0.08, -4.88),
			"face": SAFEHOUSE_ORIGIN + Vector3(0.40, 0.08, -6.5),
			"anim": "Smoke_Lean",
			"prop": "cigarette",
		},
		{
			"id": "coffee_table",
			"pos": SAFEHOUSE_ORIGIN + Vector3(-0.95, 0.05, 1.55),
			"face": SAFEHOUSE_ORIGIN + Vector3(0.0, 0.05, 1.65),
			"anim": "Hold_Paper_Fidget",
			"prop": "folder_docs",
		},
	]


func enter_safehouse(player: Node3D, instant: bool = false) -> void:
	if not is_instance_valid(player):
		return
	if GameManager.wanted_level > 0 and GameManager.police_seeing_player:
		GameManager.notify("Полиция видит вас! Сначала оторвитесь от хвоста, прежде чем заходить домой.")
		return
	_activity_busy = true
	_clear_prompt()
	if not instant and DisplayServer.get_name() != "headless":
		await _fade_screen(1.0, 0.24)
	if player.has_method("force_exit_car") and bool(player.get("is_in_car")):
		player.call("force_exit_car")
	if is_instance_valid(_interior_root):
		_interior_root.visible = true
		_update_vista_sky_color()
	player.global_position = get_inside_spawn_pos()
	player.set("_yaw", -PI * 0.5)
	is_player_inside = true
	if GameManager.wanted_level > 0:
		GameManager.clear_wanted()
		GameManager.notify("Вы переждали облаву в квартире — розыск снят!")
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "car_door", -6.0, 0.85)
	# Если второй герой ещё не создан — обязательно размещаем его жить в убежище!
	var csm := get_node_or_null("/root/CharacterSwitchManager")
	if csm != null and csm.has_method("ensure_partner_in_safehouse"):
		csm.call("ensure_partner_in_safehouse")
	player_entered_safehouse.emit()
	if not instant and DisplayServer.get_name() != "headless":
		await _fade_screen(0.0, 0.28)
	_activity_busy = false
	GameManager.notify("Квартира Олега (Убежище) • Свободное время и занятия")


func exit_safehouse(player: Node3D, instant: bool = false) -> void:
	if not is_instance_valid(player):
		return
	_activity_busy = true
	_clear_prompt()
	if not instant and DisplayServer.get_name() != "headless":
		await _fade_screen(1.0, 0.22)
	player.global_position = get_outside_spawn_pos()
	player.set("_yaw", 0.0)
	is_player_inside = false
	if is_instance_valid(_interior_root):
		_interior_root.visible = false
	# Если напарник в режиме сопровождения — выводим его во двор вместе с игроком!
	var partner := GameManager.partner_node as Node3D
	if is_instance_valid(partner) and int(partner.get("mode")) == 0:
		partner.global_position = get_outside_spawn_pos() + Vector3(1.8, 0.0, 1.2)
	player_exited_safehouse.emit()
	if not instant and DisplayServer.get_name() != "headless":
		await _fade_screen(0.0, 0.26)
	_activity_busy = false


func interact_with_activity(act_id: String) -> void:
	var player := GameManager.player_node
	if not is_instance_valid(player) or _activity_busy:
		return
	match act_id:
		"exit_door":
			await exit_safehouse(player)
		"bed_sleep":
			await _do_sleep(player)
		"kitchen_coffee":
			await _do_kitchen_coffee(player)
		"sofa_tv_music":
			await _do_sofa_tv_news(player)
		"balcony_smoke":
			await _do_balcony_smoke(player)
		"desk_board":
			await _do_desk_case_board(player)
		"gun_safe":
			await _do_gun_safe(player)
		"pullup_bar":
			await _do_pullup_workout(player)
	activity_completed.emit(act_id)


func _do_sleep(player: Node3D) -> void:
	_activity_busy = true
	_clear_prompt()
	if DisplayServer.get_name() != "headless":
		await _fade_screen(1.0, 0.45)
	# Сдвигаем время на +6 часов, сохраняем прогресс, восстанавливаем 100% HP/стамины
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null:
		var cur_h := float(wm.get("time_of_day_hours")) if wm.get("time_of_day_hours") != null else 10.0
		var next_h := fmod(cur_h + 6.0, 24.0)
		if wm.has_method("set_time_of_day"):
			wm.call("set_time_of_day", next_h)
		else:
			wm.set("time_of_day_hours", next_h)
		var presets := ["CLEAR_SUNNY", "GOLDEN_HOUR", "OVERCAST_AUTUMN", "MORNING_FOG", "LIGHT_RAIN"]
		if wm.has_method("set_weather_by_name"):
			wm.call("set_weather_by_name", presets[randi() % presets.size()], 1.0)
	GameManager.set_hp(GameManager.max_hp)
	GameManager.set_stamina(GameManager.max_stamina)
	GameManager.save_checkpoint("safehouse_sleep")
	player.global_position = SAFEHOUSE_ORIGIN + Vector3(3.10, 0.12, 2.20)
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(0.35).timeout
		await _fade_screen(0.0, 0.50)
	_activity_busy = false
	GameManager.notify("Прошло 6 часов • Игра сохранена • Здоровье и силы 100%")


func _do_kitchen_coffee(player: Node3D) -> void:
	_activity_busy = true
	_clear_prompt()
	_play_player_prop_anim(player, "Drink_Thermos", "coffee_cup", 2.2)
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "eat_drink", -4.0)
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(2.2).timeout
	_clear_temp_prop(player)
	GameManager.set_hp(GameManager.max_hp)
	GameManager.set_stamina(GameManager.max_stamina)
	GameManager.speed_buff_timer = maxf(GameManager.speed_buff_timer, 60.0)
	_activity_busy = false
	GameManager.notify("Крепкий кофе из термоса • HP 100% + бодрость на 60 сек")


func _do_sofa_tv_news(player: Node3D) -> void:
	_activity_busy = true
	_clear_prompt()
	var ch := clampi(int(ceilf(float(maxi(1, MissionManager.current_mission_id)) / 8.0)), 1, 5)
	var headlines := [
		"НОВОСТИ БАРНАУЛА: Завод «Барнаулмаш» официально остановлен. Рабочим задерживают расчёт уже третий месяц.",
		"НОВОСТИ БАРНАУЛА: На Потоке участились ночные гонки и разборки — жители жалуются на чёрные седаны.",
		"НОВОСТИ БАРНАУЛА: Силовики проверяют промбазы и грузовые терминалы. Артур Белов (Силикон) от комментариев отказался.",
		"НОВОСТИ БАРНАУЛА: В центре города усилены патрули ДПС, майор Щукин обещает навести «полный порядок» к концу недели.",
		"НОВОСТИ БАРНАУЛА: На Новом мосту через Обь введены усиленные посты ОМОНа. Водителей просят объезжать центр.",
	]
	var extra_news := [
		"ПОГОДА В АЛТАЙСКОМ КРАЕ: Над Обью закатный ветер, видимость хорошая — идеальный вечер для поездок по проспекту Ленина.",
		"КРИМИНАЛЬНАЯ ХРОНИКА: Неизвестные в белой «девятке» снова ушли от экипажа ДПС во дворах Потока.",
	]
	var txt: String = headlines[ch - 1] if _tv_news_idx % 2 == 0 else extra_news[(_tv_news_idx / 2) % extra_news.size()]
	_tv_news_idx += 1
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null:
		vm.emit_signal("subtitle_changed", "ТВ • ВЕСТИ-АЛТАЙ", txt, true)
	if player.has_method("play_action_anim"):
		player.call("play_action_anim", "Idle_LookAround", 2.8)
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(2.8).timeout
	if vm != null:
		vm.emit_signal("subtitle_changed", "", "", false)
	_activity_busy = false


func _cycle_home_jukebox() -> void:
	var tk: String = HOME_JUKEBOX_TRACKS[_jukebox_idx % HOME_JUKEBOX_TRACKS.size()]
	_jukebox_idx += 1
	MusicManager.set_mission_music(tk, MusicManager.VAR_FILTERED_CUTSCENE, 0.6)
	GameManager.notify("Музцентр дома: " + MusicManager.get_track_display_name(tk))


func _do_balcony_smoke(player: Node3D) -> void:
	_activity_busy = true
	_clear_prompt()
	_play_player_prop_anim(player, "Smoke_Lean", "cigarette", 3.0)
	var is_alya := GameManager.active_hero_id == "alya"
	var thoughts := [
		"Олег: «Двенадцать лет смотрел на этот двор из окна. Пора уже не выживать, а жить.»",
		"Олег: «Весь Поток спит, а у Силикона на промбазе свет до утра горит. Ничего, доберёмся.»",
	] if not is_alya else [
		"Аля: «Неплохой у тебя балкон, Соколов. Только сквозит, как в моей старой девятке.»",
		"Аля: «Сверху Барнаул даже красивый... Пока вниз не спустишься.»",
	]
	var line: String = thoughts[randi() % thoughts.size()]
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null:
		vm.emit_signal("subtitle_changed", "Аля" if is_alya else "Олег", line, true)
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(3.0).timeout
	if vm != null:
		vm.emit_signal("subtitle_changed", "", "", false)
	_clear_temp_prop(player)
	GameManager.set_stamina(GameManager.max_stamina)
	_activity_busy = false


func _do_desk_case_board(player: Node3D) -> void:
	_activity_busy = true
	_clear_prompt()
	if player.has_method("play_action_anim"):
		player.call("play_action_anim", "Laptop_Type_Fast", 2.4)
	var cur_m := maxi(1, MissionManager.current_mission_id)
	var ch := clampi(int(ceilf(float(cur_m) / 8.0)), 1, 5)
	var summary := "ДОСКА ДЕЛ • Глава %d/5 • Миссия %d/40 • Баланс: %d ₽ • Активный герой: %s" % [
		ch, cur_m, GameManager.money, "Аля" if GameManager.active_hero_id == "alya" else "Олег"
	]
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null:
		vm.emit_signal("subtitle_changed", "ДОСКА РАССЛЕДОВАНИЯ", summary, true)
	GameManager.notify(summary)
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(2.4).timeout
	if vm != null:
		vm.emit_signal("subtitle_changed", "", "", false)
	_activity_busy = false


func _do_gun_safe(player: Node3D) -> void:
	_activity_busy = true
	_clear_prompt()
	if player.has_method("play_action_anim"):
		player.call("play_action_anim", "Check_Ammo_Sync", 1.8)
	var refilled := 0
	var max_res := {"pm": 48, "shotgun": 24, "aksu": 120}
	for wid in ["pm", "shotgun", "aksu"]:
		if GameManager.owned_weapons.has(wid) and bool(GameManager.owned_weapons[wid].get("owned", false)):
			var w: Dictionary = GameManager.owned_weapons[wid]
			var target_r := int(max_res[wid])
			if int(w["reserve"]) < target_r:
				w["reserve"] = target_r
				refilled += 1
			w["clip"] = int(GameManager.WEAPON_DATA[wid]["clip_size"])
			GameManager.ammo_changed.emit(wid, int(w["clip"]), int(w["reserve"]))
	GameManager.clear_vehicle_trait()
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(1.5).timeout
	_activity_busy = false
	if refilled > 0:
		GameManager.notify("Сейф: боезапас пополнен, одежда сменена (ориентировка сброшена)")
	else:
		GameManager.notify("Шкаф: одежда сменена (приметы сброшены), патроны в норме")


func _do_pullup_workout(player: Node3D) -> void:
	_activity_busy = true
	_clear_prompt()
	if player.has_method("play_action_anim"):
		player.call("play_action_anim", "Ladder_Climb", 2.2)
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(2.2).timeout
	GameManager.set_stamina(GameManager.max_stamina)
	GameManager.speed_buff_timer = maxf(GameManager.speed_buff_timer, 120.0)
	_activity_busy = false
	GameManager.notify("Разминка на турнике • Ускорение и выносливость +120 сек!")


func _talk_to_partner_in_safehouse() -> void:
	var partner := GameManager.partner_node as Node3D
	if not is_instance_valid(partner):
		return
	var other_name := "Аля" if GameManager.active_hero_id == "oleg" else "Олег"
	var ch := clampi(int(ceilf(float(maxi(1, MissionManager.current_mission_id)) / 8.0)), 1, 5)
	var lines_alya := [
		"Олег, чайник уже остыл. Погнали кататься или посмотрим доску дел?",
		"Я пробила тачки Силикона по району. Когда будешь готов — жми [G], поеду с тобой!",
		"С Валерчиком созванивалась — сказал, гараж в порядке. Если надо, прикрою с окна!",
		"Щукин мутный тип, Олег. Держи ПМ заряженным, сейф прямо у шкафа.",
		"Последний рывок, Соколов. Отдохни, поспи, и выходим на Новый мост.",
	]
	var lines_oleg := [
		"Аля, я тут набросал маршрут на доске. Поедем вдвоём — жми [G].",
		"Кофе в термосе свежий, наливай. Заодно патроны в сейфе проверь.",
		"Поток сегодня тихий, но люди Хрома где-то рядом. Не расслабляйся.",
		"Если захочешь сменить руль — просто жми [X], я на связи.",
		"Смена скоро закончится, Громова. Главное — держимся вместе.",
	]
	var txt: String = lines_alya[ch - 1] if other_name == "Аля" else lines_oleg[ch - 1]
	if partner.has_method("play_anim"):
		partner.call("play_anim", "Talk_Calm", 0.16)
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null:
		vm.emit_signal("subtitle_changed", other_name, txt, true)
	GameManager.notify("%s: «%s»" % [other_name, txt])
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(3.2).timeout
	if vm != null:
		vm.emit_signal("subtitle_changed", "", "", false)


func _toggle_partner_follow_from_safehouse() -> void:
	var partner := GameManager.partner_node as Node3D
	if not is_instance_valid(partner):
		return
	var other_name := "Аля" if GameManager.active_hero_id == "oleg" else "Олег"
	if int(partner.get("mode")) == 0: # FOLLOW_AND_FIGHT -> вернуть отдыхать в убежище
		if partner.has_method("enter_safehouse_life"):
			partner.call("enter_safehouse_life", self)
		GameManager.notify("%s остаётся отдыхать в квартире" % other_name)
	else:
		if partner.has_method("exit_car_to_follow"):
			partner.call("exit_car_to_follow", partner.global_position)
		GameManager.notify("%s идёт с вами в город!" % other_name)


func _play_player_prop_anim(player: Node3D, anim_name: String, prop_id: String, dur: float) -> void:
	_clear_temp_prop(player)
	if player.has_method("play_action_anim"):
		player.call("play_action_anim", anim_name, dur)
	if prop_id != "" and player.has_method("get_cutscene_skeleton"):
		var skel := player.call("get_cutscene_skeleton") as Skeleton3D
		if skel != null:
			_temp_prop = CharacterAssetLoaderScript.attach_prop_to_bone(skel, "Hand_R", prop_id, Vector3(0.0, 0.05, 0.02))


func _clear_temp_prop(player: Node3D) -> void:
	if is_instance_valid(_temp_prop):
		_temp_prop.queue_free()
	_temp_prop = null
	if is_instance_valid(player) and player.has_method("reset_action_anim"):
		player.call("reset_action_anim")


func _fade_screen(target_alpha: float, dur: float) -> void:
	if not is_instance_valid(_fade_rect):
		return
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", target_alpha, dur).set_trans(Tween.TRANS_SINE)
	await tw.finished


func _set_prompt(txt: String) -> void:
	if _active_prompt_id != txt:
		_active_prompt_id = txt
		GameManager.set_interaction_prompt("safehouse", txt, true, 8)


func _clear_prompt() -> void:
	if _active_prompt_id != "":
		_active_prompt_id = ""
		GameManager.set_interaction_prompt("safehouse", "", false, 8)


func _get_all_descendants(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	for c in node.get_children():
		out.append(c)
		out.append_array(_get_all_descendants(c))
	return out
