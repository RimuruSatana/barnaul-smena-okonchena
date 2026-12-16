extends Node3D
## Координатор открытого 3D-мира Барнаула 3.0 (~3.6 × 3.2 км):
## связывает генераторы дороги/кварталов/чанков с модулями рендера, трафика, навигации и сценария.

const WorldRenderOptimizerScript := preload("res://scripts/world/world_render_optimizer.gd")
const WorldGeometryBuilderScript := preload("res://scripts/world/world_geometry_builder.gd")
const WorldNavigationBuilderScript := preload("res://scripts/world/world_navigation_builder.gd")
const WorldTrafficSpawnerScript := preload("res://scripts/world/world_traffic_spawner.gd")
const WorldInteractablesScript := preload("res://scripts/world/world_interactables.gd")
const WorldFlowControllerScript := preload("res://scripts/world/world_flow_controller.gd")

@export var menu_flyover_mode: bool = false

var _world_geom: Node3D
var _buildings_root: Node3D
var _shops_root: Node3D
var _props_root: Node3D
var _mud_root: Node3D
var _traffic_root: Node3D
var _peds_root: Node3D
var _occluders_root: Node3D = null
var _police_spawner: PoliceSpawner
var road_graph: RoadGraph = RoadGraph.new()

var _road_builder: BarnaulRoadBuilder = BarnaulRoadBuilder.new()
var _chunk_batcher: BarnaulChunkBatcher = BarnaulChunkBatcher.new()
var _block_generator: BarnaulBlockGenerator = BarnaulBlockGenerator.new()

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
var _ped_spawn_points: Array[Vector3] = []
var _building_world_bounds: Dictionary = {}
var _native_engine: RefCounted = null
var _rect_grid: RefCounted = null
var _fence_grid: RefCounted = null
var _scene_cache: Dictionary = {}
var _gameplay_activated: bool = false

var _render_opt: WorldRenderOptimizerScript
var _geom_builder: WorldGeometryBuilderScript
var _nav_builder: WorldNavigationBuilderScript
var _traffic_spawner: WorldTrafficSpawnerScript
var _interactables: WorldInteractablesScript
var _flow_ctrl: WorldFlowControllerScript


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


func _ensure_world_modules() -> void:
	if _render_opt != null:
		return
	_render_opt = WorldRenderOptimizerScript.new()
	_geom_builder = WorldGeometryBuilderScript.new()
	_nav_builder = WorldNavigationBuilderScript.new()
	_traffic_spawner = WorldTrafficSpawnerScript.new()
	_interactables = WorldInteractablesScript.new()
	_flow_ctrl = WorldFlowControllerScript.new()
	for mod in [_render_opt, _geom_builder, _nav_builder, _traffic_spawner, _interactables, _flow_ctrl]:
		add_child(mod)
	_render_opt.setup(self)
	_geom_builder.setup(self)
	_nav_builder.setup(self)
	_traffic_spawner.setup(self)
	_interactables.setup(self)
	_flow_ctrl.setup(self)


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
	_ensure_world_modules()
	set_process(false)
	if not menu_flyover_mode:
		GameManager.world_node = self
		_gameplay_activated = true
	var mats := _render_opt.init_materials()
	_mat_asphalt = mats["asphalt"]; _mat_lane = mats["lane"]
	_mat_sidewalk = mats["sidewalk"]; _mat_grass = mats["grass"]
	_mat_park_grass = mats["park_grass"]; _mat_concrete = mats["concrete"]
	_mat_stone_pave = mats["stone_pave"]; _mat_gravel = mats["gravel"]
	_mat_mud = mats["mud"]; _mat_water = mats["water"]
	_setup_containers()
	_render_opt.setup_environment()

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
	_geom_builder.batch_world_geometry_boxes()

	if menu_flyover_mode:
		_traffic_spawner.setup_ambient_traffic(0, 18)
		_render_opt.apply_world_render_optimizations()
		_flow_ctrl.hide_canvases_for_flyover()
		return

	_nav_builder.build_navigation()
	_traffic_spawner.setup_ambient_traffic()
	_traffic_spawner.spawn_pedestrians()
	_flow_ctrl.spawn_player_and_home_car()
	_render_opt.apply_world_render_optimizations()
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

	var sh_script := load("res://scenes/world/safehouse_apartment.gd") as GDScript
	if sh_script != null:
		var safehouse := sh_script.new() as Node3D
		safehouse.name = "SafehouseApartment"
		add_child(safehouse)
		GameManager.safehouse_node = safehouse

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


func _deferred_start_mode() -> void:
	_flow_ctrl.deferred_start_mode()


func activate_from_menu_flyover() -> void:
	if _gameplay_activated:
		return
	_gameplay_activated = true
	menu_flyover_mode = false
	GameManager.world_node = self
	_flow_ctrl.restore_canvases_after_flyover()

	var env_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("SunLight") as DirectionalLight3D
	var wm := get_node_or_null("/root/WeatherManager")
	if wm != null and wm.has_method("attach_world"):
		wm.call("attach_world", self, env_node, sun)
	if wm != null and wm.has_method("apply_graphics_quality"):
		wm.call("apply_graphics_quality")

	_nav_builder.build_navigation()
	_traffic_spawner.setup_ambient_traffic(_traffic_spawner.get_flyover_traffic_count(), -1)
	_traffic_spawner.spawn_pedestrians()
	_flow_ctrl.spawn_player_and_home_car()
	_finish_gameplay_world_setup()


func _exit_tree() -> void:
	if GameManager != null and GameManager.wanted_level_changed.is_connected(_on_wanted_level_bark):
		GameManager.wanted_level_changed.disconnect(_on_wanted_level_bark)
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


func _process(_delta: float) -> void:
	if _traffic_spawner != null:
		_traffic_spawner.step_spawn_queues(get_player_or_car_pos())


func _setup_containers() -> void:
	_world_geom = _ensure_child("WorldGeometry")
	_buildings_root = _ensure_child("Buildings")
	_shops_root = _ensure_child("Shops")
	_props_root = _ensure_child("Props")
	_mud_root = _ensure_child("MudZones")
	_traffic_root = _ensure_child("Traffic")
	_peds_root = _ensure_child("Pedestrians")
	if not _buildings_root.is_in_group("nav_source"):
		_buildings_root.add_to_group("nav_source")


func _ensure_child(node_name: String) -> Node3D:
	var n := get_node_or_null(node_name) as Node3D
	if n == null:
		n = Node3D.new()
		n.name = node_name
		add_child(n)
	return n


func exit_to_main_menu_smooth() -> void: _flow_ctrl.exit_to_main_menu_smooth()
func respawn_player_at_hospital() -> void: _flow_ctrl.respawn_player_at_hospital()
func respawn_player_arrested(fine: int) -> void: _flow_ctrl.respawn_player_arrested(fine)
func request_car_delivery_nearby(delay_sec: float = 3.0, vehicle_scene: String = "res://scenes/entities/car_2109.tscn") -> bool: return _interactables.request_car_delivery_nearby(delay_sec, vehicle_scene)
func apply_graphics_quality_tier(quality: String) -> void: _render_opt.apply_graphics_quality_tier(quality)
func get_minimap_texture() -> ViewportTexture: return null
func get_chunk_batcher() -> BarnaulChunkBatcher: return _chunk_batcher
func get_block_generator() -> BarnaulBlockGenerator: return _block_generator
func get_courtyard_records() -> Array[Dictionary]: return _block_generator.courtyard_records
func get_district_name(pos: Vector3) -> String: return BarnaulMapLayout.get_district_name(pos)
func get_road_graph() -> RoadGraph:
	if road_graph == null: road_graph = RoadGraph.new()
	return road_graph

func get_minimap_world_data() -> Dictionary:
	return {
		"roads": BarnaulMapLayout.get_all_roads(), "roundabouts": BarnaulMapLayout.ROUNDABOUTS,
		"ob_west_bank": BarnaulMapLayout.OB_WEST_BANK, "ob_east_bank": BarnaulMapLayout.OB_EAST_BANK,
		"parks": BarnaulMapLayout.PARKS, "buildings": _placed_building_rects,
	}

func get_police_stations() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for st in BarnaulMapLayout.POLICE_STATIONS:
		var d: Dictionary = st.duplicate(true)
		var base_pos: Vector3 = d.get("pos", Vector3.ZERO)
		var local_pad := Vector3(-1.6, 9.52, -0.4).rotated(Vector3.UP, deg_to_rad(float(d.get("yaw", 0.0))))
		d["helipad_pos"] = base_pos + local_pad
		out.append(d)
	return out

func get_player_or_car_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car): return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node): return GameManager.player_node.global_position
	return BarnaulMapLayout.POIS["oleg_spawn"]

func _reserve_rect(cx: float, cz: float, sx: float, sz: float, pad: float = 0.0) -> void:
	_occupied_rects.append(Rect2(cx - sx * 0.5 - pad, cz - sz * 0.5 - pad, sx + pad * 2.0, sz + pad * 2.0))
	if _rect_grid != null: _rect_grid.call("reserve_rect", cx, cz, sx, sz, pad)

func _reserve_box(x0: float, z0: float, x1: float, z1: float, pad: float = 0.0) -> void:
	_occupied_rects.append(Rect2(minf(x0, x1) - pad, minf(z0, z1) - pad, absf(x1 - x0) + pad * 2.0, absf(z1 - z0) + pad * 2.0))
	if _rect_grid != null: _rect_grid.call("reserve_box", x0, z0, x1, z1, pad)

func _reserve_fence_excl_box(x0: float, z0: float, x1: float, z1: float, pad: float = 0.0) -> void:
	_fence_exclusion_rects.append(Rect2(minf(x0, x1) - pad, minf(z0, z1) - pad, absf(x1 - x0) + pad * 2.0, absf(z1 - z0) + pad * 2.0))
	if _fence_grid != null: _fence_grid.call("reserve_box", x0, z0, x1, z1, pad)

func _is_free_rect(cx: float, cz: float, sx: float, sz: float, pad: float = 1.5) -> bool:
	if _rect_grid != null: return bool(_rect_grid.call("is_free_rect", cx, cz, sx, sz, pad))
	var hx := sx * 0.5 + pad; var hz := sz * 0.5 + pad
	if cx - hx < BarnaulMapLayout.WORLD_MIN_X or cx + hx > BarnaulMapLayout.WORLD_MAX_X or cz - hz < BarnaulMapLayout.WORLD_MIN_Z or cz + hz > BarnaulMapLayout.WORLD_MAX_Z:
		return false
	var test := Rect2(cx - hx, cz - hz, hx * 2.0, hz * 2.0)
	for r in _occupied_rects:
		if test.intersects(r): return false
	return true

func _register_building_rect(cx: float, cz: float, sx: float, sz: float) -> void:
	var r := Rect2(cx - sx * 0.5, cz - sz * 0.5, sx, sz)
	_placed_building_rects.append(r)
	const BCELL := 64.0
	for gx in range(int(floor(r.position.x / BCELL)), int(floor(r.end.x / BCELL)) + 1):
		for gz in range(int(floor(r.position.y / BCELL)), int(floor(r.end.y / BCELL)) + 1):
			var k := Vector2i(gx, gz)
			if not _building_cell_buckets.has(k): _building_cell_buckets[k] = [r]
			else: (_building_cell_buckets[k] as Array).append(r)

func is_point_in_any_building(pt: Vector2, pad: float = 0.5) -> bool:
	return _is_point_in_any_building(pt, pad)

func _is_point_in_any_building(pt: Vector2, pad: float = 0.5) -> bool:
	const BCELL := 64.0
	for gx in range(int(floor((pt.x - pad) / BCELL)), int(floor((pt.x + pad) / BCELL)) + 1):
		for gz in range(int(floor((pt.y - pad) / BCELL)), int(floor((pt.y + pad) / BCELL)) + 1):
			var bucket_v: Variant = _building_cell_buckets.get(Vector2i(gx, gz))
			if bucket_v is Array:
				for br_var in (bucket_v as Array):
					var br: Rect2 = br_var
					if pt.x >= br.position.x - pad and pt.x <= br.end.x + pad and pt.y >= br.position.y - pad and pt.y <= br.end.y + pad:
						return true
	return false

func get_clear_surface_pos(pos: Vector3, min_clearance: float = 2.8) -> Vector3:
	if pos.y < -20.0 or not _is_point_in_any_building(Vector2(pos.x, pos.z), min_clearance):
		return pos
	var best_pt := pos; var best_score := 999999.0
	for r in [3.5, 6.5, 10.0, 14.5, 20.0, 26.0, 34.0]:
		for ai in range(16):
			var ang := float(ai) * (TAU / 16.0)
			var cx := pos.x + cos(ang) * float(r); var cz := pos.z + sin(ang) * float(r)
			var c2 := Vector2(cx, cz)
			if _is_point_in_any_building(c2, min_clearance) or BarnaulMapLayout.is_in_ob_river(c2): continue
			var score := float(r) + (4.0 if BarnaulMapLayout.is_on_roadway(c2, 1.0) else 0.0) - (1.2 if sin(ang) > 0.3 else 0.0)
			if score < best_score:
				best_score = score; best_pt = Vector3(cx, maxf(0.0, pos.y) if pos.y < 3.0 else pos.y, cz)
		if best_score < 999990.0: break
	return best_pt

func _on_ob_water_rescue_entered(body: Node3D) -> void: _flow_ctrl.on_ob_water_rescue_entered(body)
func _collect_meshes_with_xforms(node: Node, parent_xf: Transform3D, out: Array[Dictionary]) -> void: _geom_builder.collect_meshes_with_xforms(node, parent_xf, out)
func _place_glb_building(nname: String, path: String, pos: Vector3, yaw_deg: float) -> void: _geom_builder.place_glb_building(nname, path, pos, yaw_deg)
func _place_glb_static(nname: String, path: String, pos: Vector3, yaw_deg: float, parent: Node) -> void: _geom_builder.place_glb_static(nname, path, pos, yaw_deg, parent)
func _create_static_box(nname: String, pos: Vector3, size: Vector3, mat: Material, parent: Node, add_visual: bool = true) -> StaticBody3D: return _geom_builder.create_static_box(nname, pos, size, mat, parent, add_visual)
func _create_static_cylinder(nname: String, pos: Vector3, radius: float, height: float, mat: Material, parent: Node) -> StaticBody3D: return _geom_builder.create_static_cylinder(nname, pos, radius, height, mat, parent)
func _create_box_mesh(nname: String, pos: Vector3, size: Vector3, mat: Material, parent: Node) -> MeshInstance3D: return _geom_builder.create_box_mesh(nname, pos, size, mat, parent)
func _spawn_robbery(nname: String, pos: Vector3, yaw: float, shop_name: String, cash: int, stars: int, dur: float) -> void: _interactables.spawn_robbery(nname, pos, yaw, shop_name, cash, stars, dur)
func _spawn_sto(nname: String, pos: Vector3, yaw: float, gname: String) -> void: _interactables.spawn_sto(nname, pos, yaw, gname)
func _spawn_weapon_shop(nname: String, pos: Vector3, yaw: float, sname: String) -> void: _interactables.spawn_weapon_shop(nname, pos, yaw, sname)
func _spawn_food_kiosk(nname: String, pos: Vector3, yaw: float, ktype: String, sname: String, price: int, heal: float, buff: float) -> void: _interactables.spawn_food_kiosk(nname, pos, yaw, ktype, sname, price, heal, buff)
func _build_police_helipad(station_pos: Vector3, yaw_deg: float, idx: int) -> void: _interactables.build_police_helipad(station_pos, yaw_deg, idx)
func _spawn_cheese_college_node(pos: Vector3) -> void: _interactables.spawn_cheese_college_node(pos)
