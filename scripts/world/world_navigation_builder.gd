extends Node
## Секторная 3x3 запечка NavigationRegion3D без фризов главного потока.

var _w: Node3D
var _pending_nav_bakes: Array[Dictionary] = []
var _shared_nav_source_geom: NavigationMeshSourceGeometryData3D = null


func setup(world: Node3D) -> void:
	_w = world


func build_navigation() -> void:
	var nav_root := Node3D.new()
	nav_root.name = "CityNavigation"
	_w.add_child(nav_root)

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
				Vector3(x0, 0.05, z0), Vector3(x1, 0.05, z0),
				Vector3(x1, 0.05, z1), Vector3(x0, 0.05, z1),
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

	var world_geom: Node3D = _w._world_geom
	for gname: String in ["CityGround", "FarShoreGround", "NewBridgeRamp"]:
		var gn := world_geom.get_node_or_null(gname)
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
	NavigationServer3D.parse_source_geometry_data(base_nav_mesh, _shared_nav_source_geom, _w)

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
		if is_instance_valid(self):
			call_deferred("_on_nav_bake_finished", nav_region, nav_mesh)
	)


func _on_nav_bake_finished(nav_region: NavigationRegion3D, baked_mesh: NavigationMesh) -> void:
	if is_instance_valid(nav_region) and baked_mesh != null and baked_mesh.get_polygon_count() > 0:
		nav_region.navigation_mesh = baked_mesh
	call_deferred("_bake_next_nav_tile")
