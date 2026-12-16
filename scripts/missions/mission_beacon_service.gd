extends Node
## Сервис 3D GPS-маяка текущей цели и розового сюжетного маркера следующей миссии.

const MissionCatalogScript := preload("res://scripts/missions/mission_catalog.gd")

var _mm: Node
var _beacon_root: Node3D = null
var _beacon_diamond: MeshInstance3D = null
var _beacon_time: float = 0.0
var _beacon_should_be_visible: bool = false

var _story_beacon: Node3D = null
var _story_beacon_pos: Vector3 = Vector3.ZERO
var _story_prompt_shown: bool = false
var _story_beacon_need_exit: bool = false


func setup(mission_manager: Node) -> void:
	_mm = mission_manager


func set_cutscene_hidden(hidden: bool) -> void:
	if not is_instance_valid(_beacon_root):
		return
	if hidden:
		_beacon_root.visible = false
	else:
		_beacon_root.visible = _beacon_should_be_visible and GameManager.has_mission_target and not GameManager.in_cutscene


func on_objective_changed(_title: String, desc: String, target_pos: Vector3, has_target: bool) -> void:
	_beacon_should_be_visible = has_target
	_ensure_beacon()
	if not is_instance_valid(_beacon_root):
		return
	_beacon_root.visible = has_target and not GameManager.in_cutscene
	if has_target:
		_beacon_root.global_position = target_pos
	if bool(_mm.mission_active) and desc != "" and int(_mm.current_step) > 0:
		var vm := _mm.get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_sfx"):
			vm.call("play_sfx", "mission_step", -6.0)


func _ensure_beacon() -> void:
	if is_instance_valid(_beacon_root):
		return
	var world: Node3D = _mm._get_world()
	if world == null:
		return
	_beacon_root = Node3D.new()
	_beacon_root.name = "MissionGPSBeacon"
	_beacon_root.visible = false

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.85, 0.15, 0.36)

	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.6; cyl.bottom_radius = 1.6; cyl.height = 48.0; cyl.radial_segments = 24
	var pillar := MeshInstance3D.new()
	pillar.mesh = cyl; pillar.position = Vector3(0.0, 24.0, 0.0); pillar.material_override = mat
	_beacon_root.add_child(pillar)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.8; ring_mesh.outer_radius = 2.35
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh; ring.position = Vector3(0.0, 0.25, 0.0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(1.0, 0.90, 0.22, 0.9)
	ring.material_override = rmat
	_beacon_root.add_child(ring)

	var diam := PrismMesh.new()
	diam.size = Vector3(1.6, 2.2, 1.6)
	_beacon_diamond = MeshInstance3D.new()
	_beacon_diamond.mesh = diam; _beacon_diamond.position = Vector3(0.0, 4.2, 0.0)
	_beacon_diamond.rotation_degrees.x = 180.0; _beacon_diamond.material_override = rmat
	_beacon_root.add_child(_beacon_diamond)

	world.add_child(_beacon_root)


func update_beacon_visual(delta: float) -> void:
	if not is_instance_valid(_beacon_root) or not _beacon_root.visible:
		return
	_beacon_time += delta
	if is_instance_valid(_beacon_diamond):
		_beacon_diamond.rotation.y += 2.2 * delta
		_beacon_diamond.position.y = 4.2 + sin(_beacon_time * 3.5) * 0.45


func get_safe_world_pos(pos: Vector3, min_clearance: float = 2.8) -> Vector3:
	if pos.y < -20.0:
		return pos
	var world: Node3D = _mm._get_world()
	if is_instance_valid(world) and world.has_method("get_clear_surface_pos"):
		return world.call("get_clear_surface_pos", pos, min_clearance) as Vector3
	return pos


func spawn_story_beacon(mission_id: int) -> void:
	clear_story_beacon()
	var catalog := MissionCatalogScript.STORY_40_CATALOG
	if mission_id < 1 or mission_id > catalog.size():
		return
	var entry: Dictionary = catalog[mission_id - 1]
	var poi_key := str(entry.get("poi", "oleg_yard"))
	var pos: Vector3 = BarnaulMapLayout.POIS.get(poi_key, BarnaulMapLayout.POIS["oleg_yard"])
	pos = get_safe_world_pos(pos, 3.0)
	pos.y = 0.0 if absf(pos.y) < 3.0 else pos.y
	_mm.next_story_mission_id = mission_id
	_story_beacon_pos = pos
	_story_beacon_need_exit = (get_player_pos().distance_to(pos) <= 10.0)

	var world: Node3D = _mm._get_world()
	if world != null:
		_story_beacon = Node3D.new()
		_story_beacon.name = "StoryMissionBeacon_%d" % mission_id
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(0.98, 0.24, 0.68, 0.42)

		var ring_m := TorusMesh.new()
		ring_m.inner_radius = 1.9; ring_m.outer_radius = 2.5
		var ring := MeshInstance3D.new()
		ring.mesh = ring_m; ring.position = Vector3(0.0, 0.25, 0.0)
		var solid_mat := StandardMaterial3D.new()
		solid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		solid_mat.albedo_color = Color(1.0, 0.30, 0.72, 0.95)
		ring.material_override = solid_mat
		_story_beacon.add_child(ring)

		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.4; cyl.bottom_radius = 1.4; cyl.height = 38.0
		var pillar := MeshInstance3D.new()
		pillar.mesh = cyl; pillar.position = Vector3(0.0, 19.0, 0.0); pillar.material_override = mat
		_story_beacon.add_child(pillar)

		world.add_child(_story_beacon)
		_story_beacon.global_position = pos

	var title := str(entry.get("title", "Миссия %d" % mission_id))
	GameManager.set_mission_objective("Сюжет: %s" % title, "Доберитесь до розового маркера миссии на карте (или выберите в [F9])", pos, true)


func clear_story_beacon() -> void:
	if _story_prompt_shown:
		_story_prompt_shown = false
		GameManager.set_interaction_prompt("story_beacon", "", false, 8)
	if is_instance_valid(_story_beacon):
		_story_beacon.queue_free()
	_story_beacon = null
	_story_beacon_pos = Vector3.ZERO


func tick_story_beacon(delta: float) -> void:
	var mid := int(_mm.next_story_mission_id)
	if mid <= 0 or _story_beacon_pos == Vector3.ZERO:
		return
	if is_instance_valid(_story_beacon):
		_story_beacon.rotation.y += 1.6 * delta
	var d := get_player_pos().distance_to(_story_beacon_pos)
	var title := MissionCatalogScript.get_title(mid)
	if d > 11.0:
		_story_beacon_need_exit = false
	var trigger_dist := d <= 7.5 and Input.is_action_just_pressed("interact")
	var walk_in_trigger := (not _story_beacon_need_exit) and d <= 4.0
	if trigger_dist or walk_in_trigger:
		clear_story_beacon()
		_mm.next_story_mission_id = 0
		GameManager.free_roam_mode = false
		_mm.start_mission(mid, true)
		return
	if d <= 7.5:
		_story_prompt_shown = true
		GameManager.set_interaction_prompt("story_beacon", "[E] Начать миссию: %s" % title, true, 8)
	elif _story_prompt_shown:
		_story_prompt_shown = false
		GameManager.set_interaction_prompt("story_beacon", "", false, 8)


func get_player_pos() -> Vector3:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car.global_position
	if is_instance_valid(GameManager.player_node):
		return GameManager.player_node.global_position
	return Vector3.ZERO
