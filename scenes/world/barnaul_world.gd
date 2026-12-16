extends Node3D
## Открытый 3D-мир Барнаула 3.0 (~3.6 × 3.2 км):
## 5 официальных районов, реальная дуга реки Обь на СВ/В, Новый мост на Правый берег,
## диагональные магистрали, ж/д ветка, 65+ живых дворов, чанк-батчинг 400×400м, трамваи и стриминг населения.

const ROBBERY_SCENE := preload("res://scenes/shops/robbery_zone.tscn")
const STO_SCENE := preload("res://scenes/shops/sto_garage.tscn")
const WEAPON_SHOP_SCENE := preload("res://scenes/shops/weapon_shop.tscn")
const FOOD_KIOSK_SCENE := preload("res://scenes/shops/food_kiosk.tscn")

const PLAYER_SCENE := preload("res://scenes/entities/player.tscn")
const CAR_2109_SCENE := preload("res://scenes/entities/car_2109.tscn")
const TRAFFIC_CAR_SCENE := preload("res://scenes/entities/traffic_car.tscn")
const PEDESTRIAN_SCENE := preload("res://scenes/entities/npc_pedestrian.tscn")

@export var menu_flyover_mode: bool = false

var _world_geom: Node3D
var _buildings_root: Node3D
var _shops_root: Node3D
var _props_root: Node3D
var _mud_root: Node3D
var _traffic_root: Node3D
var _peds_root: Node3D
var _police_spawner: PoliceSpawner
var road_graph: RoadGraph = RoadGraph.new()

var _road_builder: BarnaulRoadBuilder = BarnaulRoadBuilder.new()
var _chunk_batcher: BarnaulChunkBatcher = BarnaulChunkBatcher.new()
var _block_generator: BarnaulBlockGenerator = BarnaulBlockGenerator.new()

var _minimap_vp: SubViewport
var _minimap_cam: Camera3D
var _minimap_timer: float = 0.0
var _water_rescue_cooldown_ms: int = 0

var _mat_asphalt: Material
var _mat_lane: StandardMaterial3D
var _mat_sidewalk: Material
var _mat_grass: Material
var _mat_park_grass: Material
var _mat_concrete: Material
var _mat_stone_pave: Material
var _mat_gravel: Material
var _mat_mud: StandardMaterial3D
var _mat_water: Material

var _occupied_rects: Array[Rect2] = []
var _fence_exclusion_rects: Array[Rect2] = []
var _placed_building_rects: Array[Rect2] = []
var _building_cell_buckets: Dictionary = {} # Vector2i -> Array[Rect2]
var _pending_nav_bakes: Array[Dictionary] = []
var _shared_nav_source_geom: NavigationMeshSourceGeometryData3D = null
var _spawn_frame_skip: int = 0
var _ped_spawn_points: Array[Vector3] = []
var _opt_building_entries: Array[Dictionary] = []
var _opt_prop_meshes: Array[GeometryInstance3D] = []
var _opt_decor_lights: Array[OmniLight3D] = []
var _occluders_root: Node3D = null
var _minimap_interval: float = 0.18
var _native_engine: RefCounted = null
var _rect_grid: RefCounted = null
var _fence_grid: RefCounted = null
var _scene_cache: Dictionary = {}
var _glb_aabb_cache: Dictionary = {}
var _building_world_bounds: Dictionary = {}
var _saved_canvas_states: Dictionary = {}
var _gameplay_activated: bool = false
var _flyover_traffic_count: int = 0
var _pending_traffic_spawns: Array[Dictionary] = []
var _pending_ped_spawns: Array[Dictionary] = []
var _car_delivery_busy: bool = false


func _init_native_helpers() -> void:
	if _native_engine == null and ClassDB.class_exists("BarnaulNativeEngine"):
		_native_engine = ClassDB.instantiate("BarnaulNativeEngine") as RefCounted
	if _rect_grid == null and ClassDB.class_exists("BarnaulRectGridNative"):
		_rect_grid = ClassDB.instantiate("BarnaulRectGridNative") as RefCounted
		if _rect_grid != null and _rect_grid.has_method("set_world_bounds"):
			_rect_grid.call("set_world_bounds", BarnaulMapLayout.WORLD_MIN_X, BarnaulMapLayout.WORLD_MIN_Z, BarnaulMapLayout.WORLD_MAX_X, BarnaulMapLayout.WORLD_MAX_Z)
	if _fence_grid == null and ClassDB.class_exists("BarnaulRectGridNative"):
		_fence_grid = ClassDB.instantiate("BarnaulRectGridNative") as RefCounted
		if _fence_grid != null and _fence_grid.has_method("set_world_bounds"):
			_fence_grid.call("set_world_bounds", BarnaulMapLayout.WORLD_MIN_X, BarnaulMapLayout.WORLD_MIN_Z, BarnaulMapLayout.WORLD_MAX_X, BarnaulMapLayout.WORLD_MAX_Z)


func _load_cached_scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	if not ResourceLoader.exists(path):
		_scene_cache[path] = null
		return null
	var packed := load(path) as PackedScene
	_scene_cache[path] = packed
	return packed


func _ready() -> void:
	_init_native_helpers()
	if not menu_flyover_mode:
		GameManager.world_node = self
		_gameplay_activated = true
	_init_materials()
	_setup_containers()
	_setup_environment()

	var mats := {
		"asphalt": _mat_asphalt,
		"lane": _mat_lane,
		"sidewalk": _mat_sidewalk,
		"grass": _mat_grass,
		"park_grass": _mat_park_grass,
		"concrete": _mat_concrete,
		"stone_pave": _mat_stone_pave,
		"gravel": _mat_gravel,
		"mud": _mat_mud,
		"water": _mat_water,
	}

	_occluders_root = Node3D.new()
	_occluders_root.name = "BuildingOccluders"
	add_child(_occluders_root)

	_chunk_batcher.setup(self, _buildings_root, _props_root, _native_engine, Callable(self, "_load_cached_scene"), Callable(self, "_collect_meshes_with_xforms"))
	_road_builder.setup(self, _world_geom, _props_root, _traffic_root, _peds_root, mats, _rect_grid, _fence_grid)
	_block_generator.setup(self, _world_geom, _buildings_root, _props_root, mats, _chunk_batcher, _rect_grid, _fence_grid)

	_road_builder.build_ground_and_river(Callable(self, "_on_ob_water_rescue_entered"))
	_road_builder.build_new_bridge(Callable(_chunk_batcher, "queue_prop"), Callable(self, "_place_glb_static"))
	_road_builder.build_road_network(Callable(_chunk_batcher, "queue_prop"), _ped_spawn_points)
	_block_generator.generate_city()
	_road_builder.build_roadside_fences(Callable(_chunk_batcher, "queue_prop"))

	_chunk_batcher.flush_all(_occluders_root)
	_batch_world_geometry_boxes()

	if menu_flyover_mode:
		_setup_ambient_traffic(0, 18)
		_apply_world_render_optimizations()
		for child in get_children():
			if child is CanvasLayer:
				var cl := child as CanvasLayer
				_saved_canvas_states[cl.get_instance_id()] = {
					"mode": cl.process_mode,
					"vis": cl.visible,
				}
				cl.visible = false
				cl.process_mode = Node.PROCESS_MODE_DISABLED
		return

	_build_navigation()
	_setup_ambient_traffic()
	_spawn_pedestrians()
	_spawn_player_and_home_car()
	_apply_world_render_optimizations()
	_finish_gameplay_world_setup()


func _finish_gameplay_world_setup() -> void:
	_police_spawner = PoliceSpawner.new()
	_police_spawner.name = "PoliceSpawner"
	add_child(_police_spawner)

	var pop_script := load("res://scripts/city_population_manager.gd") as GDScript
	if pop_script != null:
		var pop_mgr: Node = pop_script.new()
		pop_mgr.name = "CityPopulationManager"
		add_child(pop_mgr)

	# Полноценная квартира-убежище Олега на Потоке (7 занятий + живое присутствие второго героя)
	var sh_script := load("res://scenes/world/safehouse_apartment.gd") as GDScript
	if sh_script != null:
		var safehouse := sh_script.new() as Node3D
		safehouse.name = "SafehouseApartment"
		add_child(safehouse)
		GameManager.safehouse_node = safehouse

	# Подземный клуб и хранилище под «Семёркой» в центре (Миссия 26 и свободное исследование)
	var sb_script := load("res://scenes/world/seven_basement.gd") as GDScript
	if sb_script != null:
		var basement := sb_script.new() as Node3D
		basement.name = "SevenBasement"
		add_child(basement)

	if not GameManager.wanted_level_changed.is_connected(_on_wanted_level_bark):
		GameManager.wanted_level_changed.connect(_on_wanted_level_bark)

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("start_city_ambience"):
		vm.call("start_city_ambience")

	if not GameManager.game_started:
		GameManager.reset_new_game(false)
	call_deferred("_deferred_start_mode")


func activate_from_menu_flyover() -> void:
	if _gameplay_activated:
		return
	_gameplay_activated = true
	menu_flyover_mode = false
	GameManager.world_node = self

	for child in get_children():
		if child is CanvasLayer:
			var cl := child as CanvasLayer
			var st: Dictionary = _saved_canvas_states.get(cl.get_instance_id(), {})
			cl.process_mode = int(st.get("mode", Node.PROCESS_MODE_PAUSABLE))
			if cl.name == "BigMap":
				cl.visible = false
			else:
				cl.visible = bool(st.get("vis", true))
	_saved_canvas_states.clear()

	var env_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("SunLight") as DirectionalLight3D
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null and wm.has_method("attach_world"):
		wm.call("attach_world", self, env_node, sun)
	if wm != null and wm.has_method("apply_graphics_quality"):
		wm.call("apply_graphics_quality")

	_build_navigation()
	_setup_ambient_traffic(_flyover_traffic_count, -1)
	_spawn_pedestrians()
	_spawn_player_and_home_car()
	_finish_gameplay_world_setup()


func _exit_tree() -> void:
	if menu_flyover_mode:
		return
	if is_instance_valid(_police_spawner):
		_police_spawner.queue_free()
		_police_spawner = null
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null:
		if vm.has_method("stop_all_gameplay_audio"):
			vm.call("stop_all_gameplay_audio")
		if vm.has_method("stop_city_ambience"):
			vm.call("stop_city_ambience")
	var rm := get_node_or_null("/root/RadioManager")
	if rm != null and rm.has_method("stop_and_reset"):
		rm.call("stop_and_reset")


func _on_wanted_level_bark(lvl: int) -> void:
	if lvl <= 0:
		return
	VoiceManager.play_bark("dps_%d" % clampi(lvl, 1, 4), Vector3.ZERO, 6.0)


func _deferred_start_mode() -> void:
	var resumed_save := false
	if GameManager.has_pending_save_load:
		GameManager.apply_saved_state()
		resumed_save = GameManager.loaded_from_save

	var entry_data: Dictionary = GameManager.pending_entry_cam_data.duplicate(true)
	GameManager.pending_entry_cam_data.clear()
	if bool(entry_data.get("active", false)) and DisplayServer.get_name() != "headless":
		_play_gta_entry_swoop(entry_data, resumed_save)
		return
	_finish_start_mode(resumed_save)


func _play_gta_entry_swoop(entry_data: Dictionary, resumed_save: bool) -> void:
	var player := GameManager.player_node
	var target_cam: Camera3D = null
	if is_instance_valid(player):
		target_cam = player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if target_cam == null:
		_finish_start_mode(resumed_save)
		return

	var ppos := player.global_position
	var start_pos: Vector3 = entry_data.get("cam_pos", ppos + Vector3(0.0, 145.0, 62.0))
	var start_look: Vector3 = entry_data.get("look_pos", ppos + Vector3(0.0, 1.4, 0.0))
	var start_fov: float = float(entry_data.get("fov", 52.0))

	var swoop_cam := Camera3D.new()
	swoop_cam.name = "EntrySwoopCamera"
	swoop_cam.fov = start_fov
	swoop_cam.near = 0.2
	swoop_cam.far = 1800.0
	add_child(swoop_cam)
	swoop_cam.look_at_from_position(start_pos, start_look, Vector3.UP)
	swoop_cam.current = true

	var start_quat := swoop_cam.global_transform.basis.get_rotation_quaternion()
	var hud_layer := get_node_or_null("HUD") as CanvasLayer
	if is_instance_valid(hud_layer):
		hud_layer.visible = false
	GameManager.in_cutscene = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", "ui_map_close", -5.0)

	var end_xf := target_cam.global_transform
	var end_pos := end_xf.origin
	var end_quat := end_xf.basis.get_rotation_quaternion()
	var end_fov := target_cam.fov
	var mid_pos := start_pos.lerp(end_pos, 0.55) + Vector3(0.0, 18.0, 0.0)

	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(swoop_cam):
			return
		var cur_end_pos := target_cam.global_transform.origin if is_instance_valid(target_cam) else end_pos
		var cur_end_quat := target_cam.global_transform.basis.get_rotation_quaternion() if is_instance_valid(target_cam) else end_quat
		var omt := 1.0 - t
		var pos := omt * omt * start_pos + 2.0 * omt * t * mid_pos + t * t * cur_end_pos
		var rot_t := smoothstep(0.10, 1.0, t)
		var q := start_quat.slerp(cur_end_quat, rot_t)
		swoop_cam.global_transform = Transform3D(Basis(q), pos)
		swoop_cam.fov = lerpf(start_fov, end_fov, t)
	, 0.0, 1.0, 2.05)

	tw.tween_callback(func() -> void:
		if is_instance_valid(target_cam):
			target_cam.current = true
		if is_instance_valid(swoop_cam):
			swoop_cam.queue_free()
		if is_instance_valid(hud_layer):
			hud_layer.visible = true
		GameManager.in_cutscene = false
		var wm := get_node_or_null("/root/WeatherManager")
		if wm != null and wm.has_method("apply_graphics_quality"):
			wm.call("apply_graphics_quality")
		_finish_start_mode(resumed_save)
	)


func exit_to_main_menu_smooth() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameManager.set_ui_modal(false)

	if DisplayServer.get_name() == "headless":
		GameManager.game_started = false
		GameManager.pending_menu_cam_data.clear()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
		return

	var focus_pos := _get_player_or_car_pos()
	var vp := get_viewport()
	var active_cam: Camera3D = vp.get_camera_3d() if vp != null else null
	var start_pos := active_cam.global_position if is_instance_valid(active_cam) else (focus_pos + Vector3(0.0, 2.2, 4.5))
	var start_quat := active_cam.global_transform.basis.get_rotation_quaternion() if is_instance_valid(active_cam) else Quaternion.IDENTITY
	var start_fov := active_cam.fov if is_instance_valid(active_cam) else 70.0

	var end_pos := focus_pos + Vector3(0.0, 175.0, 85.0)
	var end_look := focus_pos + Vector3(0.0, 2.0, 0.0)

	var ascend_cam := Camera3D.new()
	ascend_cam.name = "ExitAscentCamera"
	ascend_cam.fov = start_fov
	ascend_cam.near = 0.25
	ascend_cam.far = 1800.0
	add_child(ascend_cam)
	ascend_cam.global_transform = Transform3D(Basis(start_quat), start_pos)
	ascend_cam.current = true

	var end_ref_xf := Transform3D().looking_at((end_look - end_pos).normalized(), Vector3.UP)
	var end_quat := end_ref_xf.basis.get_rotation_quaternion()
	var mid_pos := start_pos.lerp(end_pos, 0.45) + Vector3(0.0, 32.0, 14.0)

	var hud_layer := get_node_or_null("HUD") as CanvasLayer
	if is_instance_valid(hud_layer):
		hud_layer.visible = false
	GameManager.in_cutscene = true
	GameManager.set_map_menu_audio_isolation(true, 1.15)
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", "ui_map_open", -5.0)

	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(ascend_cam):
			return
		var omt := 1.0 - t
		var pos := omt * omt * start_pos + 2.0 * omt * t * mid_pos + t * t * end_pos
		var q := start_quat.slerp(end_quat, smoothstep(0.0, 0.92, t))
		ascend_cam.global_transform = Transform3D(Basis(q), pos)
		ascend_cam.fov = lerpf(start_fov, 52.0, t)
	, 0.0, 1.0, 1.45)

	tw.tween_callback(func() -> void:
		GameManager.game_started = false
		GameManager.in_cutscene = false
		GameManager.pending_menu_cam_data = {
			"active": true,
			"cam_pos": end_pos,
			"look_pos": end_look,
			"fov": 52.0,
		}
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")
	)


func _finish_start_mode(resumed_save: bool) -> void:
	var mm := get_node_or_null("/root/MissionManager")
	if mm == null:
		return
	if GameManager.free_roam_mode:
		if not GameManager.ui_modal_open and not GameManager.in_cutscene:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mm.call("start_free_roam")
	elif resumed_save and GameManager.loaded_mission_id >= 1:
		if not GameManager.ui_modal_open and not GameManager.in_cutscene:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mm.call("resume_from_checkpoint", GameManager.loaded_mission_id)
	else:
		mm.call("start_campaign")


func get_minimap_texture() -> ViewportTexture:
	return null


func get_minimap_world_data() -> Dictionary:
	return {
		"roads": BarnaulMapLayout.get_all_roads(),
		"roundabouts": BarnaulMapLayout.ROUNDABOUTS,
		"ob_west_bank": BarnaulMapLayout.OB_WEST_BANK,
		"ob_east_bank": BarnaulMapLayout.OB_EAST_BANK,
		"parks": BarnaulMapLayout.PARKS,
		"buildings": _placed_building_rects,
	}


func get_chunk_batcher() -> BarnaulChunkBatcher:
	return _chunk_batcher


func get_block_generator() -> BarnaulBlockGenerator:
	return _block_generator


func get_courtyard_records() -> Array[Dictionary]:
	return _block_generator.courtyard_records


func get_police_stations() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for st in BarnaulMapLayout.POLICE_STATIONS:
		var d: Dictionary = st.duplicate(true)
		var base_pos: Vector3 = d.get("pos", Vector3.ZERO)
		var yaw_rad := deg_to_rad(float(d.get("yaw", 0.0)))
		var local_pad := Vector3(-1.6, 9.52, -0.4).rotated(Vector3.UP, yaw_rad)
		d["helipad_pos"] = base_pos + local_pad
		out.append(d)
	return out


func get_road_graph() -> RoadGraph:
	if road_graph == null:
		road_graph = RoadGraph.new()
	return road_graph


func get_district_name(pos: Vector3) -> String:
	return BarnaulMapLayout.get_district_name(pos)


func respawn_player_at_hospital() -> void:
	GameManager.reset_time_scale()
	var hosp: Vector3 = BarnaulMapLayout.POIS["hospital"]
	var respawn_pos := hosp + Vector3(0.0, 0.5, 19.0)
	if is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		if p.has_method("force_exit_car"):
			p.call("force_exit_car")
		if p.has_method("revive_at"):
			p.call("revive_at", respawn_pos)
		else:
			p.set("_is_dead", false)
			p.global_position = respawn_pos
	GameManager.set_hp(GameManager.max_hp)
	GameManager.set_stamina(GameManager.max_stamina)
	GameManager.clear_wanted()

	if is_instance_valid(GameManager.player_home_car):
		var c := GameManager.player_home_car
		if bool(c.get("is_destroyed")):
			c.set("is_destroyed", false)
		c.set("hp", float(c.get("max_hp")))
		var car_p: Vector3 = BarnaulMapLayout.POIS["oleg_yard"] + Vector3(9.0, 0.65, 2.0)
		if c.has_method("teleport_to"):
			c.call("teleport_to", car_p, 180.0)
		else:
			c.global_position = car_p
			c.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		c.call("apply_tuning", GameManager.car_tuning)


func respawn_player_arrested(fine: int) -> void:
	var respawn_pos: Vector3 = BarnaulMapLayout.POIS["dom_shpil"] + Vector3(-16.0, 0.5, 16.0)
	if is_instance_valid(GameManager.player_node):
		var p := GameManager.player_node
		if p.has_method("force_exit_car"):
			p.call("force_exit_car")
		if p.has_method("revive_at"):
			p.call("revive_at", respawn_pos)
		else:
			p.set("_is_dead", false)
			p.global_position = respawn_pos
	GameManager.clear_wanted()
	GameManager.notify("Вас доставили в отделение. Штраф: %d ₽" % fine)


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
		var tw := create_tween()
		tw.tween_interval(delay_sec)
		tw.tween_callback(func() -> void:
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
			add_child(car)
			GameManager.player_home_car = car
	elif not use_home:
		var pk := load(vehicle_scene) as PackedScene
		if pk != null:
			car = pk.instantiate() as Node3D
			add_child(car)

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
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_sfx_3d"):
			vm.call("play_sfx_3d", "car_horn", spawn_pos, -4.0, 1.0)
		GameManager.notify("Автомобиль подан рядом!")


func _process(_delta: float) -> void:
	_spawn_frame_skip = (_spawn_frame_skip + 1) % 3
	if _spawn_frame_skip != 0:
		return
	var focus := _get_player_or_car_pos()
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if not _pending_traffic_spawns.is_empty():
		var sp: Dictionary = _pending_traffic_spawns.pop_front()
		var sp_pos: Vector3 = sp.get("pos", Vector3.ZERO)
		var d := sp_pos.distance_to(focus)
		var in_view := cam != null and d < 160.0 and cam.is_position_in_frustum(sp_pos + Vector3(0.0, 1.2, 0.0))
		if d >= 55.0 and not in_view:
			_spawn_single_traffic_car(sp)
		else:
			var alt := road_graph.get_random_road_point_annulus(focus, 130.0, 260.0)
			if alt != Vector3.ZERO and (cam == null or not cam.is_position_in_frustum(alt + Vector3(0.0, 1.2, 0.0))):
				sp["nid"] = road_graph.get_nearest_node_id(alt)
				sp["frac"] = randf_range(0.2, 0.7)
				_spawn_single_traffic_car(sp)
		return
	if not _pending_ped_spawns.is_empty():
		var pdef: Dictionary = _pending_ped_spawns.pop_front()
		var ppos: Vector3 = pdef["pos"]
		var dp := ppos.distance_to(focus)
		var ped_in_view := cam != null and dp < 120.0 and cam.is_position_in_frustum(ppos + Vector3(0.0, 1.0, 0.0))
		if dp >= 50.0 and not ped_in_view:
			_spawn_single_pedestrian(pdef, int(pdef.get("idx", 0)))


func _make_urban_material(base_col: Color, detail_col: Color, rough: float, detail_scale: float, wet_shine: float) -> Material:
	var sh_path := "res://assets/shaders/urban_stylized.gdshader"
	if ResourceLoader.exists(sh_path):
		var sh := load(sh_path) as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter("base_color", base_col)
			sm.set_shader_parameter("detail_color", detail_col)
			sm.set_shader_parameter("base_roughness", rough)
			sm.set_shader_parameter("detail_scale", detail_scale)
			sm.set_shader_parameter("wet_shininess", wet_shine)
			return sm
	var std := StandardMaterial3D.new()
	std.albedo_color = base_col
	std.roughness = rough
	return std


func _init_materials() -> void:
	var asphalt_sh_path := "res://assets/shaders/asphalt_wet.gdshader"
	if ResourceLoader.exists(asphalt_sh_path):
		var ash := load(asphalt_sh_path) as Shader
		if ash != null:
			var amat := ShaderMaterial.new()
			amat.shader = ash
			amat.set_shader_parameter("base_color", Color(0.14, 0.15, 0.17))
			_mat_asphalt = amat
	if _mat_asphalt == null:
		var fallback_asphalt := StandardMaterial3D.new()
		fallback_asphalt.albedo_color = Color(0.14, 0.15, 0.17)
		fallback_asphalt.roughness = 0.88
		_mat_asphalt = fallback_asphalt

	_mat_lane = StandardMaterial3D.new()
	_mat_lane.albedo_color = Color(0.90, 0.90, 0.85)
	_mat_lane.roughness = 0.62

	_mat_sidewalk = _make_urban_material(Color(0.56, 0.55, 0.52), Color(0.46, 0.45, 0.42), 0.86, 1.8, 0.55)
	_mat_grass = _make_urban_material(Color(0.24, 0.36, 0.18), Color(0.17, 0.28, 0.12), 0.94, 0.45, 0.18)
	_mat_park_grass = _make_urban_material(Color(0.21, 0.42, 0.17), Color(0.14, 0.32, 0.11), 0.90, 0.55, 0.22)
	_mat_concrete = _make_urban_material(Color(0.68, 0.67, 0.63), Color(0.56, 0.55, 0.51), 0.84, 1.2, 0.45)
	_mat_stone_pave = _make_urban_material(Color(0.54, 0.50, 0.45), Color(0.42, 0.38, 0.34), 0.85, 2.6, 0.62)
	_mat_gravel = _make_urban_material(Color(0.42, 0.38, 0.31), Color(0.32, 0.28, 0.22), 0.93, 3.2, 0.25)

	_mat_mud = StandardMaterial3D.new()
	_mat_mud.albedo_color = Color(0.22, 0.15, 0.09)
	_mat_mud.roughness = 0.42

	var water_sh_path := "res://assets/shaders/water_ob.gdshader"
	if ResourceLoader.exists(water_sh_path):
		var wsh := load(water_sh_path) as Shader
		if wsh != null:
			var wmat := ShaderMaterial.new()
			wmat.shader = wsh
			wmat.set_shader_parameter("shallow_color", Color(0.12, 0.34, 0.42))
			wmat.set_shader_parameter("deep_color", Color(0.05, 0.14, 0.22))
			wmat.set_shader_parameter("sky_reflect_color", Color(0.72, 0.78, 0.86))
			_mat_water = wmat
	if _mat_water == null:
		var fallback_water := StandardMaterial3D.new()
		fallback_water.albedo_color = Color(0.08, 0.24, 0.34, 0.92)
		fallback_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback_water.metallic = 0.25
		fallback_water.roughness = 0.14
		_mat_water = fallback_water


func _setup_containers() -> void:
	_world_geom = _ensure_child("WorldGeometry")
	_buildings_root = _ensure_child("Buildings")
	_shops_root = _ensure_child("Shops")
	_props_root = _ensure_child("Props")
	_mud_root = _ensure_child("MudZones")
	_traffic_root = _ensure_child("Traffic")
	_peds_root = _ensure_child("Pedestrians")
	# В nav_source включаем только здания и землю (без 900+ заборов RoadFenceCol_*)
	if not _buildings_root.is_in_group("nav_source"):
		_buildings_root.add_to_group("nav_source")


func _ensure_child(node_name: String) -> Node3D:
	var n := get_node_or_null(node_name) as Node3D
	if n == null:
		n = Node3D.new()
		n.name = node_name
		add_child(n)
	return n


func _setup_environment() -> void:
	var env_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node == null:
		env_node = WorldEnvironment.new()
		env_node.name = "WorldEnvironment"
		var env := Environment.new()
		var sky := Sky.new()
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.24, 0.45, 0.74)
		sky_mat.sky_horizon_color = Color(0.88, 0.72, 0.55)
		sky_mat.ground_bottom_color = Color(0.18, 0.16, 0.14)
		sky_mat.ground_horizon_color = Color(0.75, 0.64, 0.52)
		sky_mat.sun_angle_max = 28.0
		sky.sky_material = sky_mat
		env.sky = sky
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.55
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.fog_enabled = true
		env.fog_light_color = Color(0.80, 0.74, 0.68)
		env.fog_density = 0.00075
		env.fog_aerial_perspective = 0.35
		env_node.environment = env
		add_child(env_node)

	var sun := get_node_or_null("SunLight") as DirectionalLight3D
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.name = "SunLight"
		sun.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
		sun.light_color = Color(1.0, 0.88, 0.72)
		sun.light_energy = 1.65
		sun.shadow_enabled = true
		add_child(sun)

	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 135.0
	sun.directional_shadow_fade_start = 0.80
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2

	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null and wm.has_method("attach_world"):
		wm.call("attach_world", self, env_node, sun)


# ==============================================================================
# РЕЕСТР ЗАНЯТОСТИ
# ==============================================================================
func _reserve_rect(cx: float, cz: float, sx: float, sz: float, pad: float = 0.0) -> void:
	_occupied_rects.append(Rect2(cx - sx * 0.5 - pad, cz - sz * 0.5 - pad, sx + pad * 2.0, sz + pad * 2.0))
	if _rect_grid != null:
		_rect_grid.call("reserve_rect", cx, cz, sx, sz, pad)


func _reserve_box(x0: float, z0: float, x1: float, z1: float, pad: float = 0.0) -> void:
	var min_x := minf(x0, x1) - pad
	var min_z := minf(z0, z1) - pad
	_occupied_rects.append(Rect2(min_x, min_z, absf(x1 - x0) + pad * 2.0, absf(z1 - z0) + pad * 2.0))
	if _rect_grid != null:
		_rect_grid.call("reserve_box", x0, z0, x1, z1, pad)


func _reserve_fence_excl_box(x0: float, z0: float, x1: float, z1: float, pad: float = 0.0) -> void:
	var min_x := minf(x0, x1) - pad
	var min_z := minf(z0, z1) - pad
	_fence_exclusion_rects.append(Rect2(min_x, min_z, absf(x1 - x0) + pad * 2.0, absf(z1 - z0) + pad * 2.0))
	if _fence_grid != null:
		_fence_grid.call("reserve_box", x0, z0, x1, z1, pad)


func _is_free_rect(cx: float, cz: float, sx: float, sz: float, pad: float = 1.5) -> bool:
	if _rect_grid != null:
		return bool(_rect_grid.call("is_free_rect", cx, cz, sx, sz, pad))
	var half_x := sx * 0.5 + pad
	var half_z := sz * 0.5 + pad
	if cx - half_x < BarnaulMapLayout.WORLD_MIN_X or cx + half_x > BarnaulMapLayout.WORLD_MAX_X or cz - half_z < BarnaulMapLayout.WORLD_MIN_Z or cz + half_z > BarnaulMapLayout.WORLD_MAX_Z:
		return false
	var test := Rect2(cx - half_x, cz - half_z, half_x * 2.0, half_z * 2.0)
	for r in _occupied_rects:
		if test.intersects(r):
			return false
	return true


func _register_building_rect(cx: float, cz: float, sx: float, sz: float) -> void:
	var r := Rect2(cx - sx * 0.5, cz - sz * 0.5, sx, sz)
	_placed_building_rects.append(r)
	const BCELL := 64.0
	var gx0 := int(floor(r.position.x / BCELL))
	var gz0 := int(floor(r.position.y / BCELL))
	var gx1 := int(floor(r.end.x / BCELL))
	var gz1 := int(floor(r.end.y / BCELL))
	for gx in range(gx0, gx1 + 1):
		for gz in range(gz0, gz1 + 1):
			var k := Vector2i(gx, gz)
			if not _building_cell_buckets.has(k):
				_building_cell_buckets[k] = [r]
			else:
				(_building_cell_buckets[k] as Array).append(r)


func is_point_in_any_building(pt: Vector2, pad: float = 0.5) -> bool:
	return _is_point_in_any_building(pt, pad)


func get_clear_surface_pos(pos: Vector3, min_clearance: float = 2.8) -> Vector3:
	if pos.y < -20.0:
		return pos
	var p2 := Vector2(pos.x, pos.z)
	if not _is_point_in_any_building(p2, min_clearance):
		return pos
	var best_pt := pos
	var best_score := 999999.0
	for r in [3.5, 6.5, 10.0, 14.5, 20.0, 26.0, 34.0]:
		for ai in range(16):
			var ang := float(ai) * (TAU / 16.0)
			var cx := pos.x + cos(ang) * float(r)
			var cz := pos.z + sin(ang) * float(r)
			var c2 := Vector2(cx, cz)
			if _is_point_in_any_building(c2, min_clearance):
				continue
			if BarnaulMapLayout.is_in_ob_river(c2):
				continue
			# Небольшой приоритет южному двору (+Z) и не-перекрытию проезжей части по возможности
			var score := float(r) + (4.0 if BarnaulMapLayout.is_on_roadway(c2, 1.0) else 0.0) - (1.2 if sin(ang) > 0.3 else 0.0)
			if score < best_score:
				best_score = score
				best_pt = Vector3(cx, maxf(0.0, pos.y) if pos.y < 3.0 else pos.y, cz)
		if best_score < 999990.0:
			break
	return best_pt


func _is_point_in_any_building(pt: Vector2, pad: float = 0.5) -> bool:
	const BCELL := 64.0
	var gx0 := int(floor((pt.x - pad) / BCELL))
	var gz0 := int(floor((pt.y - pad) / BCELL))
	var gx1 := int(floor((pt.x + pad) / BCELL))
	var gz1 := int(floor((pt.y + pad) / BCELL))
	for gx in range(gx0, gx1 + 1):
		for gz in range(gz0, gz1 + 1):
			var bucket_v: Variant = _building_cell_buckets.get(Vector2i(gx, gz))
			if bucket_v is Array:
				for br_var in (bucket_v as Array):
					var br: Rect2 = br_var
					if pt.x >= br.position.x - pad and pt.x <= br.end.x + pad and pt.y >= br.position.y - pad and pt.y <= br.end.y + pad:
						return true
	return false


func _on_ob_water_rescue_entered(body: Node3D) -> void:
	if not is_instance_valid(body):
		return
	var is_player_car: bool = (body == GameManager.current_car) or (body.get("player_driving") == true)
	var is_player_foot: bool = (body == GameManager.player_node or body.is_in_group("player")) and not is_instance_valid(GameManager.current_car)
	if not is_player_car and not is_player_foot:
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _water_rescue_cooldown_ms < 1200:
		return
	_water_rescue_cooldown_ms = now_ms

	var rescue_pos := BarnaulMapLayout.get_water_rescue_point(body.global_position)
	if is_player_car:
		if body.has_method("teleport_to"):
			body.call("teleport_to", rescue_pos, 90.0)
		else:
			body.global_position = rescue_pos
			if body is RigidBody3D:
				(body as RigidBody3D).linear_velocity = Vector3.ZERO
				(body as RigidBody3D).angular_velocity = Vector3.ZERO
	else:
		body.global_position = rescue_pos
		if body is CharacterBody3D:
			(body as CharacterBody3D).velocity = Vector3.ZERO
	GameManager.notify("Выбрались из Оби на берег")


# ==============================================================================
# СЕКТОРНАЯ НАВИГАЦИЯ (3x3 ТАЙЛА, БЕЗ ФРИЗОВ)
# ==============================================================================
func _build_navigation() -> void:
	var nav_root := Node3D.new()
	nav_root.name = "CityNavigation"
	add_child(nav_root)

	if DisplayServer.get_name() == "headless":
		var nav_region := NavigationRegion3D.new()
		nav_region.name = "NavTile_Headless"
		nav_root.add_child(nav_region)
		var fallback := NavigationMesh.new()
		fallback.vertices = PackedVector3Array([
			Vector3(-1800.0, 0.05, -1550.0),
			Vector3(1800.0, 0.05, -1550.0),
			Vector3(1800.0, 0.05, 1550.0),
			Vector3(-1800.0, 0.05, 1550.0),
		])
		fallback.add_polygon(PackedInt32Array([0, 1, 2, 3]))
		nav_region.navigation_mesh = fallback
		return

	_pending_nav_bakes.clear()
	var spawn_p: Vector3 = BarnaulMapLayout.POIS["oleg_spawn"]
	var spawn_2d := Vector2(spawn_p.x, spawn_p.z)
	var x_splits := [-1850.0, -600.0, 650.0, 1850.0]
	var z_splits := [-1600.0, -530.0, 530.0, 1600.0]
	for xi in range(3):
		for zi in range(3):
			var nav_region := NavigationRegion3D.new()
			nav_region.name = "NavTile_%d_%d" % [xi, zi]
			nav_root.add_child(nav_region)

			var x0: float = x_splits[xi]
			var x1: float = x_splits[xi + 1]
			var z0: float = z_splits[zi]
			var z1: float = z_splits[zi + 1]

			var fallback_nav := NavigationMesh.new()
			fallback_nav.vertices = PackedVector3Array([
				Vector3(x0, 0.05, z0),
				Vector3(x1, 0.05, z0),
				Vector3(x1, 0.05, z1),
				Vector3(x0, 0.05, z1),
			])
			fallback_nav.add_polygon(PackedInt32Array([0, 1, 2, 3]))
			nav_region.navigation_mesh = fallback_nav

			var nav_mesh := NavigationMesh.new()
			nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
			nav_mesh.geometry_collision_mask = 1
			nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
			nav_mesh.geometry_source_group_name = &"nav_source"
			nav_mesh.cell_size = 1.60
			nav_mesh.cell_height = 0.40
			nav_mesh.agent_radius = 0.75
			nav_mesh.agent_height = 1.75
			nav_mesh.agent_max_climb = 0.5
			nav_mesh.agent_max_slope = 42.0
			nav_mesh.filter_baking_aabb = AABB(Vector3(x0 - 8.0, -1.0, z0 - 8.0), Vector3((x1 - x0) + 16.0, 35.0, (z1 - z0) + 16.0))

			var tile_ctr := Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5)
			_pending_nav_bakes.append({
				"region": nav_region,
				"mesh": nav_mesh,
				"dist_sq": tile_ctr.distance_squared_to(spawn_2d),
			})

	# Единоразовый парсинг геометрии навигации перед очередью 9 тайлов (убирает 9 лагов главного потока)
	for gname: String in ["CityGround", "FarShoreGround", "NewBridgeRamp"]:
		var gn := _world_geom.get_node_or_null(gname)
		if gn != null and not gn.is_in_group("nav_source"):
			gn.add_to_group("nav_source")
	var base_nav_mesh := NavigationMesh.new()
	base_nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	base_nav_mesh.geometry_collision_mask = 1
	base_nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	base_nav_mesh.geometry_source_group_name = &"nav_source"
	base_nav_mesh.agent_radius = 0.75
	base_nav_mesh.agent_height = 1.75
	base_nav_mesh.agent_max_climb = 0.5
	base_nav_mesh.agent_max_slope = 42.0
	_shared_nav_source_geom = NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(base_nav_mesh, _shared_nav_source_geom, self)

	_pending_nav_bakes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)
	call_deferred("_bake_next_nav_tile")


func _bake_next_nav_tile() -> void:
	if _pending_nav_bakes.is_empty():
		return
	var item: Dictionary = _pending_nav_bakes.pop_front()
	var nav_region := item["region"] as NavigationRegion3D
	var nav_mesh := item["mesh"] as NavigationMesh
	if not is_instance_valid(nav_region) or nav_mesh == null or _shared_nav_source_geom == null:
		call_deferred("_bake_next_nav_tile")
		return
	NavigationServer3D.bake_from_source_geometry_data_async(nav_mesh, _shared_nav_source_geom, func() -> void:
		call_deferred("_on_nav_bake_finished", nav_region, nav_mesh)
	)


func _on_nav_bake_finished(nav_region: NavigationRegion3D, baked_mesh: NavigationMesh) -> void:
	if is_instance_valid(nav_region) and baked_mesh != null and baked_mesh.get_polygon_count() > 0:
		nav_region.navigation_mesh = baked_mesh
	call_deferred("_bake_next_nav_tile")


# ==============================================================================
# ИНТЕРАКТИВНЫЕ ТРИГГЕРЫ, ПОЛИЦИЯ И ПАСХАЛКА КОЛЛЕДЖА СЫРОДЕЛИЯ
# ==============================================================================
func _spawn_robbery(nname: String, pos: Vector3, yaw: float, shop_name: String, cash: int, stars: int, dur: float) -> void:
	var rz := ROBBERY_SCENE.instantiate()
	rz.name = nname
	rz.set("shop_name", shop_name)
	rz.set("reward_cash", cash)
	rz.set("wanted_stars", stars)
	rz.set("robbery_duration", dur)
	_shops_root.add_child(rz)
	(rz as Node3D).position = pos
	(rz as Node3D).rotation_degrees.y = yaw


func _spawn_sto(nname: String, pos: Vector3, yaw: float, gname: String) -> void:
	var sto := STO_SCENE.instantiate()
	sto.name = nname
	sto.set("garage_name", gname)
	_shops_root.add_child(sto)
	(sto as Node3D).position = pos
	(sto as Node3D).rotation_degrees.y = yaw


func _spawn_weapon_shop(nname: String, pos: Vector3, yaw: float, sname: String) -> void:
	var ws := WEAPON_SHOP_SCENE.instantiate()
	ws.name = nname
	ws.set("shop_name", sname)
	_shops_root.add_child(ws)
	(ws as Node3D).position = pos
	(ws as Node3D).rotation_degrees.y = yaw


func _spawn_food_kiosk(nname: String, pos: Vector3, yaw: float, ktype: String, sname: String, price: int, heal: float, buff: float) -> void:
	var fk := FOOD_KIOSK_SCENE.instantiate()
	fk.name = nname
	fk.set("kiosk_type", ktype)
	fk.set("shop_name", sname)
	fk.set("price", price)
	fk.set("heal_amount", heal)
	fk.set("buff_duration", buff)
	_shops_root.add_child(fk)
	(fk as Node3D).position = pos
	(fk as Node3D).rotation_degrees.y = yaw


func _build_police_helipad(station_pos: Vector3, yaw_deg: float, idx: int) -> void:
	var pad_root := Node3D.new()
	pad_root.name = "PoliceHelipad_%d" % idx
	pad_root.position = station_pos
	pad_root.rotation_degrees.y = yaw_deg
	_buildings_root.add_child(pad_root)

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


func _spawn_cheese_college_node(pos: Vector3) -> void:
	var root_node := Node3D.new()
	root_node.name = "CheeseCollege_EasterEgg"
	root_node.position = pos
	_buildings_root.add_child(root_node)

	var pk := _load_cached_scene(BarnaulWorldConstants.BLD_CHEESE_COLLEGE)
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
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 2.6
		cs.shape = sph
		add_child(cs)
		body_entered.connect(func(b: Node) -> void:
			if b.is_in_group("player"):
				_in_zone = true
				GameManager.set_interaction_prompt("cheese_egg", "[E] Попробовать Алтайский сыр", true, 12)
		)
		body_exited.connect(func(b: Node) -> void:
			if b.is_in_group("player"):
				_in_zone = false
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


# ==============================================================================
# ТРАНСПОРТ, ТРАФИК И ПЕШЕХОДЫ
# ==============================================================================
class TrafficLightController extends Node3D:
	const PHASE_DURATIONS: Array[float] = [9.5, 2.0, 9.5, 2.0]
	var phase: int = 0
	var _timer: float = 0.0

	func _ready() -> void:
		add_to_group("traffic_lights")

	func _process(delta: float) -> void:
		_timer += delta
		if _timer >= PHASE_DURATIONS[phase]:
			_timer -= PHASE_DURATIONS[phase]
			phase = (phase + 1) % 4

	func is_red_for_direction(dir_xz: Vector2) -> bool:
		var moving_ns: bool = absf(dir_xz.y) >= absf(dir_xz.x)
		if moving_ns:
			return phase != 0
		return phase != 2


func _spawn_single_traffic_car(sp: Dictionary) -> void:
	var tc := TRAFFIC_CAR_SCENE.instantiate() as Node3D
	tc.name = "TrafficCar_%d" % int(sp["idx"])
	tc.set("_road_graph", road_graph)
	_traffic_root.add_child(tc)
	if tc.has_method("setup_on_road_graph"):
		tc.call("setup_on_road_graph", road_graph, int(sp["nid"]), -1, float(sp["frac"]))


func _setup_ambient_traffic(start_idx: int = 0, limit_count: int = -1) -> void:
	if start_idx == 0 and _traffic_root.get_node_or_null("TrafficLightController") == null:
		var tlc := TrafficLightController.new()
		tlc.name = "TrafficLightController"
		_traffic_root.add_child(tlc)

	var all_ids := road_graph.get_all_node_ids()
	if all_ids.size() < 4:
		return
	var target_total := 26
	if limit_count > 0:
		target_total = mini(target_total, start_idx + limit_count)

	# Распределяем трафик по раздельным участкам дорог с зазором >= 34м и >= 55м от спавна игрока!
	var center_seed: Vector3 = BarnaulMapLayout.POIS["oktyabrya"] if menu_flyover_mode else BarnaulMapLayout.POIS["oleg_spawn"]
	var home_car_pos: Vector3 = BarnaulMapLayout.POIS["home_car_spawn"]
	var candidate_nodes: Array[int] = []
	for nid_v in all_ids:
		var nid := int(nid_v)
		var np := road_graph.get_node_pos(nid)
		var d_seed := np.distance_to(center_seed)
		if d_seed >= 55.0 and d_seed <= 640.0 and np.distance_to(home_car_pos) >= 45.0:
			var near_rb := false
			for rb in BarnaulMapLayout.ROUNDABOUTS:
				if Vector2(np.x, np.z).distance_to(rb["center"] as Vector2) < float(rb["radius"]) + 18.0:
					near_rb = true
					break
			if not near_rb:
				candidate_nodes.append(nid)
	if candidate_nodes.is_empty():
		for nid_v in all_ids:
			candidate_nodes.append(int(nid_v))

	var is_headless := DisplayServer.get_name() == "headless"
	var immediate_cap := target_total if is_headless else mini(target_total, start_idx + (12 if menu_flyover_mode else 10))
	var spawned_positions: Array[Vector3] = []
	var stride := maxi(1, candidate_nodes.size() / maxi(1, target_total))
	var idx_cursor := 0
	for i in range(start_idx, target_total):
		var chosen_nid := -1
		var chosen_pos := Vector3.ZERO
		for attempt in range(candidate_nodes.size()):
			var test_nid := candidate_nodes[(idx_cursor + attempt * stride + i * 3) % candidate_nodes.size()]
			var test_pos := road_graph.get_node_pos(test_nid)
			var too_close := false
			for sp_p in spawned_positions:
				if sp_p.distance_squared_to(test_pos) < 34.0 * 34.0:
					too_close = true
					break
			if not too_close:
				chosen_nid = test_nid
				chosen_pos = test_pos
				break
		if chosen_nid == -1:
			chosen_nid = candidate_nodes[(i * 7) % candidate_nodes.size()]
			chosen_pos = road_graph.get_node_pos(chosen_nid)
		idx_cursor = (idx_cursor + stride) % candidate_nodes.size()
		spawned_positions.append(chosen_pos)
		var sp := {"nid": chosen_nid, "frac": fmod(0.22 + float(i) * 0.19, 0.68), "idx": i, "pos": chosen_pos}
		if i < immediate_cap:
			_spawn_single_traffic_car(sp)
		else:
			_pending_traffic_spawns.append(sp)
	_flyover_traffic_count = maxi(_flyover_traffic_count, target_total)


func _spawn_single_pedestrian(def: Dictionary, idx: int) -> void:
	var pos: Vector3 = def["pos"]
	var ped := PEDESTRIAN_SCENE.instantiate() as Node3D
	ped.name = "Pedestrian_%d" % idx
	ped.set("behavior_role", str(def["role"]))
	ped.position = pos
	_peds_root.add_child(ped)
	ped.global_position = pos


func _spawn_pedestrians() -> void:
	if _ped_spawn_points.is_empty():
		return
	var roles := ["stroll", "phone_call", "chat_pair", "park_bench"]
	var start_pos: Vector3 = BarnaulMapLayout.POIS["oleg_spawn"]
	# Отбираем до 28 пешеходов с интервалом >= 28м и не ближе 45м от точки старта Олега
	var sorted_pts := _ped_spawn_points.duplicate()
	sorted_pts.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(start_pos) < b.distance_squared_to(start_pos)
	)
	var chosen_pts: Array[Vector3] = []
	for pt in sorted_pts:
		if pt.distance_to(start_pos) < 45.0:
			continue
		var p2 := Vector2(pt.x, pt.z)
		if BarnaulMapLayout.distance_to_nearest_road(p2) < 1.2 or _is_point_in_any_building(p2, 1.4):
			continue
		var too_close := false
		for c in chosen_pts:
			if c.distance_squared_to(pt) < 28.0 * 28.0:
				too_close = true
				break
		if not too_close:
			chosen_pts.append(pt)
			if chosen_pts.size() >= 28:
				break

	var is_headless := DisplayServer.get_name() == "headless"
	var immediate_peds := chosen_pts.size() if is_headless else mini(chosen_pts.size(), 8)
	for i in range(chosen_pts.size()):
		var def := {"pos": chosen_pts[i], "role": roles[i % roles.size()], "idx": i}
		if i < immediate_peds:
			_spawn_single_pedestrian(def, i)
		else:
			_pending_ped_spawns.append(def)


# ==============================================================================
# ОПТИМИЗАЦИЯ РЕНДЕРА И СПАВН ИГРОКА
# ==============================================================================
func _apply_world_render_optimizations() -> void:
	_opt_building_entries.clear()
	_opt_prop_meshes.clear()
	_opt_decor_lights.clear()

	for entry in _chunk_batcher.opt_building_entries:
		_opt_building_entries.append(entry)
	for pm in _chunk_batcher.opt_prop_meshes:
		_opt_prop_meshes.append(pm)

	if is_instance_valid(_world_geom):
		for mi in _world_geom.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if is_instance_valid(_props_root):
		for mi in _props_root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_opt_prop_meshes.append(m)

	if is_instance_valid(_buildings_root):
		for mi in _buildings_root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var is_small := m.mesh != null and m.mesh.get_aabb().size.length() < 4.5
			var is_landmark := false
			var is_cheese := false
			var p: Node = m
			while p != null and p != _buildings_root:
				var nm := p.name
				if "Cheese" in nm or "College" in nm:
					is_cheese = true
				if ("DomPodShpilem" in nm) or ("Barnaulmash" in nm) or ("TSUM" in nm) or ("Rechnoy" in nm) or ("Lenta" in nm) or ("CargoTerminal" in nm) or ("MallGalaxy" in nm) or ("Nagorny" in nm) or ("Airport" in nm):
					is_landmark = true
					break
				p = p.get_parent()
			_opt_building_entries.append({"mesh": m, "landmark": is_landmark, "small": is_small, "cheese": is_cheese, "lod": -1})
			if is_small:
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	for lnode in find_children("*", "OmniLight3D", true, false):
		var ol := lnode as OmniLight3D
		if ol != null and not ol.is_in_group("gameplay_light"):
			ol.distance_fade_enabled = true
			ol.distance_fade_begin = 58.0
			ol.distance_fade_length = 24.0
			_opt_decor_lights.append(ol)

	_build_building_occluders()
	var wm := get_node_or_null("/root/WeatherManager")
	var q := str(wm.get("graphics_quality")) if wm != null else "HIGH"
	apply_graphics_quality_tier(q)


func _build_building_occluders() -> void:
	if not is_instance_valid(_buildings_root) or not is_instance_valid(_occluders_root):
		return
	for bnode in _buildings_root.get_children():
		if not (bnode is Node3D) or bnode is MultiMeshInstance3D or bnode is StaticBody3D:
			continue
		var bn := bnode as Node3D
		var nm := bn.name
		if ("Cheese" in nm) or ("College" in nm) or ("STO" in nm) or ("Arch" in nm):
			continue
		var bid := bn.get_instance_id()
		if not _building_world_bounds.has(bid):
			continue
		_chunk_batcher.add_occluder_box(_building_world_bounds[bid] as AABB)
	_chunk_batcher.flush_occluders(_occluders_root)


func apply_graphics_quality_tier(quality: String) -> void:
	var q := quality.to_upper()
	var lod0_dist := 520.0
	var lod1_dist := 1350.0
	var lm_dist := 1750.0
	var small_dist := 320.0
	var prop_dist := 380.0
	var shadow_proxy_on := true
	var bld_shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var lights_enabled := true
	var light_fade_begin := 72.0
	var shadow_dist := 125.0
	var cam_far := 1500.0
	_minimap_interval = 0.16

	match q:
		"LOW":
			lod0_dist = 240.0
			lod1_dist = 700.0
			lm_dist = 950.0
			small_dist = 150.0
			prop_dist = 190.0
			shadow_proxy_on = false
			bld_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lights_enabled = false
			light_fade_begin = 35.0
			shadow_dist = 0.0
			cam_far = 820.0
			_minimap_interval = 0.36
		"MEDIUM":
			lod0_dist = 380.0
			lod1_dist = 1050.0
			lm_dist = 1350.0
			small_dist = 240.0
			prop_dist = 290.0
			shadow_proxy_on = true
			bld_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			lights_enabled = true
			light_fade_begin = 54.0
			shadow_dist = 70.0
			cam_far = 1150.0
			_minimap_interval = 0.22
		"ULTRA":
			lod0_dist = 680.0
			lod1_dist = 1700.0
			lm_dist = 2200.0
			small_dist = 420.0
			prop_dist = 500.0
			shadow_proxy_on = true
			bld_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			lights_enabled = true
			light_fade_begin = 105.0
			shadow_dist = 200.0
			cam_far = 1900.0
			_minimap_interval = 0.12

	for entry_var in _opt_building_entries:
		var entry: Dictionary = entry_var
		var gi := entry.get("mesh") as GeometryInstance3D
		if not is_instance_valid(gi):
			continue
		var lod: int = int(entry.get("lod", -1))
		var is_lm := bool(entry.get("landmark", false))
		var is_small := bool(entry.get("small", false))
		var is_cheese := bool(entry.get("cheese", false))
		if lod == 0:
			gi.visible = true
			gi.visibility_range_begin = 0.0
			gi.visibility_range_end = small_dist if is_small else lod0_dist
			gi.visibility_range_end_margin = 18.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif lod == 1:
			gi.visible = true
			gi.visibility_range_begin = maxf(0.0, lod0_dist - 18.0)
			gi.visibility_range_begin_margin = 18.0
			gi.visibility_range_end = lod1_dist
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif lod == 2:
			gi.visible = shadow_proxy_on
			gi.visibility_range_begin = 0.0
			gi.visibility_range_end = shadow_dist + 40.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif is_cheese:
			gi.visibility_range_begin = 0.0
			gi.visibility_range_end = minf(lod0_dist, 340.0)
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_small else bld_shadows
		elif is_small:
			gi.visibility_range_begin = 0.0
			gi.visibility_range_end = small_dist
			gi.visibility_range_end_margin = 14.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif is_lm:
			gi.visibility_range_begin = 0.0
			gi.visibility_range_end = lm_dist
			gi.cast_shadow = bld_shadows
		else:
			gi.visibility_range_begin = 0.0
			gi.visibility_range_end = lod0_dist
			gi.cast_shadow = bld_shadows

	for pm in _opt_prop_meshes:
		if is_instance_valid(pm):
			pm.visibility_range_end = prop_dist
			pm.visibility_range_end_margin = 20.0

	for ol in _opt_decor_lights:
		if is_instance_valid(ol):
			ol.visible = lights_enabled
			ol.distance_fade_begin = light_fade_begin
			ol.distance_fade_length = light_fade_begin * 0.40

	if not menu_flyover_mode and not GameManager.ui_modal_open:
		var vp := get_viewport()
		if vp != null:
			var cam := vp.get_camera_3d()
			if is_instance_valid(cam) and cam != _minimap_cam:
				cam.far = cam_far


func _spawn_player_and_home_car() -> void:
	var player := PLAYER_SCENE.instantiate() as Node3D
	player.name = "OlegPlayer"
	add_child(player)
	player.global_position = BarnaulMapLayout.POIS["oleg_spawn"]

	var car := CAR_2109_SCENE.instantiate() as Node3D
	car.name = "OlegVaz2109"
	car.set("is_player_home_car", true)
	add_child(car)
	car.global_position = BarnaulMapLayout.POIS["home_car_spawn"]
	car.rotation_degrees.y = 90.0


func _get_player_or_car_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return BarnaulMapLayout.POIS["oleg_spawn"]


# ==============================================================================
# УТИЛИТЫ СБОРКИ ГЕОМЕТРИИ И КОЛЛИЗИЙ
# ==============================================================================
func _collect_meshes_with_xforms(node: Node, parent_xf: Transform3D, out: Array[Dictionary]) -> void:
	var cur_xf := parent_xf
	if node is Node3D and node.get_parent() != null:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append({"mi": node as MeshInstance3D, "xf": cur_xf})
	for c in node.get_children():
		_collect_meshes_with_xforms(c, cur_xf, out)


func _attach_static_wheels_to_parked(car_holder: Node3D) -> void:
	var wheel_path := "res://assets/blender/veh_wheel.glb"
	if not ResourceLoader.exists(wheel_path):
		return
	var wpk := load(wheel_path) as PackedScene
	if wpk == null:
		return
	for id in ["FL", "FR", "RL", "RR"]:
		var hub := car_holder.get_node_or_null("Hub_" + id) as Node3D
		if hub == null:
			continue
		var pos := hub.position
		var w := wpk.instantiate() as Node3D
		if w != null:
			w.position = pos
			w.scale = Vector3.ONE * (pos.y / 0.35)
			if pos.x > 0.0:
				w.rotation_degrees.y = 180.0
			car_holder.add_child(w)


func _batch_world_geometry_boxes() -> void:
	var groups: Dictionary = {}
	var to_remove: Array[Node] = []

	for child in _world_geom.get_children():
		if not (child is MeshInstance3D):
			continue
		var mi := child as MeshInstance3D
		if mi.get_child_count() > 0 or not (mi.mesh is BoxMesh):
			continue
		var mat: Material = mi.material_override
		if mat == null:
			continue
		var bm := mi.mesh as BoxMesh
		var key := str(mat.get_instance_id()) + ("_S" if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "_N")
		var g: _BoxBatchData = groups.get(key) as _BoxBatchData
		if g == null:
			g = _BoxBatchData.new()
			g.mat = mat
			g.shadow = mi.cast_shadow
			groups[key] = g
		g.origins.append(mi.transform.origin)
		g.sizes.append(bm.size)
		g.rx.append(mi.transform.basis.x)
		g.ry.append(mi.transform.basis.y)
		g.rz.append(mi.transform.basis.z)
		to_remove.append(mi)

	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var batch_idx := 0
	var use_native_buf := (_native_engine != null and DisplayServer.get_name() != "headless")
	for k in groups.keys():
		var g := groups[k] as _BoxBatchData
		var count := g.origins.size()
		if count == 0:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = unit_box
		mm.instance_count = count
		if use_native_buf:
			var buf := _native_engine.call("pack_box_batch_buffer", g.origins, g.sizes, g.rx, g.ry, g.rz) as PackedFloat32Array
			if buf.size() == count * 12:
				mm.set_buffer(buf)
			else:
				for i in range(count):
					var xf := Transform3D(Basis(g.rx[i], g.ry[i], g.rz[i]) * Basis.from_scale(g.sizes[i]), g.origins[i])
					mm.set_instance_transform(i, xf)
		else:
			for i in range(count):
				var xf := Transform3D(Basis(g.rx[i], g.ry[i], g.rz[i]) * Basis.from_scale(g.sizes[i]), g.origins[i])
				mm.set_instance_transform(i, xf)

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "WorldGeomBatch_%d" % batch_idx
		batch_idx += 1
		mmi.multimesh = mm
		mmi.material_override = g.mat
		mmi.cast_shadow = g.shadow as GeometryInstance3D.ShadowCastingSetting
		_world_geom.add_child(mmi)

	for n in to_remove:
		_world_geom.remove_child(n)
		n.free()


func _place_glb_building(nname: String, path: String, pos: Vector3, yaw_deg: float) -> void:
	_place_glb_static(nname, path, pos, yaw_deg, _buildings_root)
	var placed := _buildings_root.get_node_or_null(nname) as Node3D
	if placed != null:
		var cached_info: Dictionary = _glb_aabb_cache.get(path, {})
		var use_cached_aabb := bool(cached_info.get("has_aabb", false))
		var world_min_x := INF
		var world_max_x := -INF
		var world_min_z := INF
		var world_max_z := -INF
		if use_cached_aabb:
			var full_w_aabb := placed.transform * (cached_info["aabb"] as AABB)
			world_min_x = full_w_aabb.position.x
			world_max_x = full_w_aabb.end.x
			world_min_z = full_w_aabb.position.z
			world_max_z = full_w_aabb.end.z
			_building_world_bounds[placed.get_instance_id()] = full_w_aabb
		else:
			var fp := BarnaulWorldConstants.get_building_footprint(path, yaw_deg)
			world_min_x = pos.x - fp.x * 0.5
			world_max_x = pos.x + fp.x * 0.5
			world_min_z = pos.z - fp.y * 0.5
			world_max_z = pos.z + fp.y * 0.5
		if world_min_x < world_max_x and world_min_z < world_max_z:
			_register_building_rect((world_min_x + world_max_x) * 0.5, (world_min_z + world_max_z) * 0.5, world_max_x - world_min_x, world_max_z - world_min_z)


func _place_glb_static(nname: String, path: String, pos: Vector3, yaw_deg: float, parent: Node) -> void:
	var packed := _load_cached_scene(path)
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return
	inst.name = nname
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	parent.add_child(inst)
	_ensure_building_collision(inst, path)


func _ensure_building_collision(root_node: Node3D, cache_key: String = "") -> void:
	var nl := root_node.name.to_lower()
	var needs_trimesh := (
		"shop" in nl
		or "maria" in nl
		or "seven" in nl
		or "lenta" in nl
		or "sto" in nl
		or "garage" in nl
		or "yarche" in nl
		or "grilnitsa" in nl
		or "newbridgespan" in nl
		or "arch" in nl
		or "silikonbase" in nl
	)

	if not needs_trimesh and cache_key != "" and _glb_aabb_cache.has(cache_key):
		var cached: Dictionary = _glb_aabb_cache[cache_key]
		if bool(cached.get("has_col", false)):
			return
		var ca: AABB = cached.get("aabb", AABB())
		if bool(cached.get("has_aabb", false)) and ca.size.x > 0.05 and ca.size.y > 0.05 and ca.size.z > 0.05:
			var sb_c := StaticBody3D.new()
			sb_c.name = "FastBoxCollider"
			sb_c.collision_layer = 1
			sb_c.collision_mask = 0
			var col_c := CollisionShape3D.new()
			var bs_c := BoxShape3D.new()
			bs_c.size = ca.size
			col_c.shape = bs_c
			col_c.position = ca.get_center()
			sb_c.add_child(col_c)
			root_node.add_child(sb_c)
		return

	var meshes: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root_node]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is CollisionShape3D:
			if cache_key != "" and not needs_trimesh:
				_glb_aabb_cache[cache_key] = {"has_col": true, "has_aabb": false, "aabb": AABB()}
			return
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			meshes.append(n as MeshInstance3D)
		for c in n.get_children():
			stack.append(c)

	if meshes.is_empty():
		return

	if needs_trimesh:
		for mi in meshes:
			mi.create_trimesh_collision()
			for c in mi.get_children():
				if c is StaticBody3D:
					(c as StaticBody3D).collision_layer = 1
					(c as StaticBody3D).collision_mask = 0
		return

	var combined_aabb := AABB()
	var has_aabb := false
	for mi in meshes:
		var local_aabb := mi.mesh.get_aabb()
		if local_aabb.size.length_squared() <= 0.0001:
			continue
		var rel_xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root_node:
			if cur is Node3D:
				rel_xf = (cur as Node3D).transform * rel_xf
			cur = cur.get_parent()
		var xformed := rel_xf * local_aabb
		if not has_aabb:
			combined_aabb = xformed
			has_aabb = true
		else:
			combined_aabb = combined_aabb.merge(xformed)

	if cache_key != "":
		_glb_aabb_cache[cache_key] = {"has_col": false, "has_aabb": has_aabb, "aabb": combined_aabb}

	if has_aabb and combined_aabb.size.x > 0.05 and combined_aabb.size.y > 0.05 and combined_aabb.size.z > 0.05:
		var sb := StaticBody3D.new()
		sb.name = "FastBoxCollider"
		sb.collision_layer = 1
		sb.collision_mask = 0
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = combined_aabb.size
		col.shape = bs
		col.position = combined_aabb.get_center()
		sb.add_child(col)
		root_node.add_child(sb)


func _create_static_box(nname: String, pos: Vector3, size: Vector3, mat: Material, parent: Node, add_visual: bool = true) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = nname
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = pos
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	sb.add_child(col)
	if add_visual:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		if mat != null:
			mi.material_override = mat
		if size.y <= 0.35:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sb.add_child(mi)
	parent.add_child(sb)
	return sb


func _create_static_cylinder(nname: String, pos: Vector3, radius: float, height: float, mat: Material, parent: Node) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = nname
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = pos
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = radius
	cs.height = height
	col.shape = cs
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 32
	mi.mesh = cm
	if mat != null:
		mi.material_override = mat
	sb.add_child(mi)
	parent.add_child(sb)
	return sb


func _create_box_mesh(nname: String, pos: Vector3, size: Vector3, mat: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nname
	mi.position = pos
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	if mat != null:
		mi.material_override = mat
	if size.y <= 0.35:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


class _BoxBatchData extends RefCounted:
	var mat: Material = null
	var shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var origins: PackedVector3Array = PackedVector3Array()
	var sizes: PackedVector3Array = PackedVector3Array()
	var rx: PackedVector3Array = PackedVector3Array()
	var ry: PackedVector3Array = PackedVector3Array()
	var rz: PackedVector3Array = PackedVector3Array()
