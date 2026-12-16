class_name SevenBasement
extends Node3D
## Полноценный подземный 3D-интерьер под «Семёркой» («Барнаул: Смена окончена» — Миссия 26 и свободный мир).
## - Построен на базе assets/blender/int_seven_basement.glb с полными коллизиями, неоновым светом,
##   барной стойкой, VIP-зоной, серверной и бронированной камерой хранилища с открываемой дверью VaultDoor.

signal player_entered_basement
signal player_exited_basement
signal vault_opened

const INTERIOR_GLB_PATH := "res://assets/blender/int_seven_basement.glb"

# Координаты под «Семёркой» в центре (глубоко под землёй Y=-125, скрыто пока игрок снаружи)
const BASEMENT_ORIGIN := Vector3(846.0, -125.0, 120.0)
const EXTERIOR_DOOR_POS := Vector3(845.5, 0.0, 120.5)
const EXTERIOR_EXIT_SPAWN := Vector3(843.0, 0.35, 122.5)
const INSIDE_ENTRY_SPAWN := Vector3(-8.8, 0.22, 4.8)
const INSIDE_EXIT_DOOR := Vector3(-10.0, 0.0, 5.2)
const VAULT_CONSOLE_LOCAL := Vector3(2.4, 0.0, -5.2)
const VAULT_DOOR_LOCAL := Vector3(3.4, 0.0, 0.0)
const VAULT_LOOT_LOCAL := Vector3(7.8, 0.0, 0.0)

var is_player_inside: bool = false
var vault_open: bool = false
var entry_locked: bool = false
var _interior_root: Node3D = null
var _vault_door_node: Node3D = null
var _exterior_marker: Node3D = null
var _fade_layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _busy: bool = false
var _prompt_active: bool = false


func _ready() -> void:
	if not is_in_group("seven_basement"):
		add_to_group("seven_basement")
	_build_fade_overlay()
	_build_interior()
	_build_exterior_portal()


func _build_fade_overlay() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "SevenBasementFade"
	_fade_layer.layer = 41
	add_child(_fade_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.02, 0.01, 0.04, 0.0)
	_fade_layer.add_child(_fade_rect)


func _build_interior() -> void:
	_interior_root = Node3D.new()
	_interior_root.name = "SevenBasementInteriorRoot"
	_interior_root.position = BASEMENT_ORIGIN
	_interior_root.visible = false
	add_child(_interior_root)

	if ResourceLoader.exists(INTERIOR_GLB_PATH):
		var pk := load(INTERIOR_GLB_PATH) as PackedScene
		if pk != null:
			var inst := pk.instantiate() as Node3D
			if inst != null:
				inst.name = "IntSevenBasementMesh"
				_interior_root.add_child(inst)
				_attach_collisions(inst)
				_vault_door_node = inst.find_child("VaultDoor", true, false) as Node3D

	# Страховочный пол на случай динамической загрузки
	var safe_floor := StaticBody3D.new()
	safe_floor.name = "BasementSafetyFloor"
	safe_floor.collision_layer = 1
	safe_floor.collision_mask = 0
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(23.0, 0.30, 17.0)
	fcol.shape = fbox
	fcol.position = Vector3(0.0, -0.15, 0.0)
	safe_floor.add_child(fcol)
	_interior_root.add_child(safe_floor)

	# Многослойное клубное + хранилищное освещение (розовый неон + циан + тёплое золото в сейфе)
	var lights := [
		{"name": "NeonPinkBar", "pos": Vector3(-3.8, 2.85, -3.5), "col": Color(1.0, 0.22, 0.68), "energy": 2.4, "range": 12.0},
		{"name": "NeonCyanMain", "pos": Vector3(0.8, 2.85, 2.5), "col": Color(0.18, 0.88, 1.0), "energy": 2.1, "range": 12.0},
		{"name": "BarAmber", "pos": Vector3(-3.2, 2.1, -6.5), "col": Color(1.0, 0.72, 0.28), "energy": 1.6, "range": 7.5},
		{"name": "StairExitLight", "pos": Vector3(-9.5, 2.5, 4.8), "col": Color(1.0, 0.36, 0.72), "energy": 1.6, "range": 8.0},
		{"name": "VaultGoldLight", "pos": Vector3(8.0, 2.8, 0.0), "col": Color(1.0, 0.82, 0.38), "energy": 2.5, "range": 11.0},
	]
	for ld in lights:
		var ol := OmniLight3D.new()
		ol.name = str(ld["name"])
		ol.position = ld["pos"] as Vector3
		ol.light_color = ld["col"] as Color
		ol.light_energy = float(ld["energy"])
		ol.omni_range = float(ld["range"])
		ol.omni_attenuation = 1.2
		ol.shadow_enabled = false
		_interior_root.add_child(ol)

	# Кольцо выхода внутри подвала у лестницы
	var marker := MeshInstance3D.new()
	marker.name = "BasementExitRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.54
	marker.mesh = torus
	marker.position = INSIDE_EXIT_DOOR + Vector3(0.0, 0.05, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.24, 0.90, 1.0, 0.72)
	marker.material_override = mat
	_interior_root.add_child(marker)


func _attach_collisions(root_node: Node) -> void:
	var skip_kw := ["neon", "bottle", "sign", "led", "light"]
	for child in _get_all_descendants(root_node):
		if not (child is MeshInstance3D):
			continue
		var mi := child as MeshInstance3D
		var lname := mi.name.to_lower()
		var skip := false
		for kw in skip_kw:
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
	_exterior_marker.name = "SevenBasementExteriorDoor"
	_exterior_marker.position = EXTERIOR_DOOR_POS
	add_child(_exterior_marker)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.56
	torus.outer_radius = 0.72
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.08, 0.0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.24, 0.88, 1.0, 0.75)
	ring.material_override = rmat
	_exterior_marker.add_child(ring)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "ПОДВАЛ СЕМЁРКИ [E]"
	sign_lbl.position = Vector3(0.0, 2.0, 0.0)
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.font_size = 34
	sign_lbl.modulate = Color(0.32, 0.90, 1.0)
	sign_lbl.outline_modulate = Color(0.04, 0.02, 0.08)
	sign_lbl.outline_size = 6
	_exterior_marker.add_child(sign_lbl)


func is_position_inside(pos: Vector3) -> bool:
	if absf(pos.y - BASEMENT_ORIGIN.y) > 6.5:
		return false
	var loc := pos - BASEMENT_ORIGIN
	return absf(loc.x) <= 13.0 and absf(loc.z) <= 10.0


func get_basement_world_pos(local_off: Vector3) -> Vector3:
	return BASEMENT_ORIGIN + local_off


func open_vault_door(instant: bool = false) -> void:
	vault_open = true
	if is_instance_valid(_vault_door_node):
		if instant:
			_vault_door_node.rotation_degrees.y = -105.0
		else:
			var tw := create_tween()
			tw.tween_property(_vault_door_node, "rotation_degrees:y", -105.0, 1.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	vault_opened.emit()


func reset_vault_door() -> void:
	vault_open = false
	if is_instance_valid(_vault_door_node):
		_vault_door_node.rotation_degrees.y = 0.0


func _process(_delta: float) -> void:
	if not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open or _busy:
		_clear_prompt()
		return
	var player := GameManager.player_node
	if not is_instance_valid(player) or bool(player.get("is_in_car")):
		_clear_prompt()
		return

	var ppos := player.global_position
	is_player_inside = is_position_inside(ppos)
	if is_instance_valid(_interior_root) and _interior_root.visible != is_player_inside:
		_interior_root.visible = is_player_inside

	if not is_player_inside:
		var d_ext := Vector2(ppos.x - EXTERIOR_DOOR_POS.x, ppos.z - EXTERIOR_DOOR_POS.z).length()
		if not entry_locked and d_ext <= 2.6 and absf(ppos.y - EXTERIOR_DOOR_POS.y) < 3.5:
			_set_prompt("[E] Спуститься в подвал «Семёрки»")
		else:
			_clear_prompt()
	else:
		var exit_w := BASEMENT_ORIGIN + INSIDE_EXIT_DOOR
		if Vector2(ppos.x - exit_w.x, ppos.z - exit_w.z).length() <= 2.2:
			_set_prompt("[E] Выйти из подвала на улицу")
		else:
			_clear_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if not _prompt_active or _busy or not GameManager.game_started or GameManager.in_cutscene or GameManager.ui_modal_open:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		if not is_player_inside:
			enter_basement(true)
		else:
			exit_basement(true)


func enter_basement(move_partner_if_following: bool = true) -> void:
	if _busy:
		return
	var player := GameManager.player_node
	if not is_instance_valid(player):
		return
	_busy = true
	_clear_prompt()
	if player.has_method("force_exit_car") and bool(player.get("is_in_car")):
		player.call("force_exit_car")
	await _fade_to(1.0, 0.22)
	if is_instance_valid(_interior_root):
		_interior_root.visible = true
	if is_instance_valid(player):
		player.global_position = BASEMENT_ORIGIN + INSIDE_ENTRY_SPAWN
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	if move_partner_if_following:
		var pnode := GameManager.partner_node
		if is_instance_valid(pnode) and int(pnode.get("mode")) == 0:
			pnode.global_position = BASEMENT_ORIGIN + INSIDE_ENTRY_SPAWN + Vector3(1.6, 0.0, -0.6)
	is_player_inside = true
	player_entered_basement.emit()
	await _fade_to(0.0, 0.25)
	_busy = false


func exit_basement(move_partner_if_following: bool = true) -> void:
	if _busy:
		return
	var player := GameManager.player_node
	if not is_instance_valid(player):
		return
	_busy = true
	_clear_prompt()
	await _fade_to(1.0, 0.22)
	if is_instance_valid(player):
		player.global_position = EXTERIOR_EXIT_SPAWN
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	if move_partner_if_following:
		var pnode := GameManager.partner_node
		if is_instance_valid(pnode) and int(pnode.get("mode")) == 0:
			pnode.global_position = EXTERIOR_EXIT_SPAWN + Vector3(2.0, 0.0, 1.5)
	is_player_inside = false
	if is_instance_valid(_interior_root):
		_interior_root.visible = false
	player_exited_basement.emit()
	await _fade_to(0.0, 0.25)
	_busy = false


func _fade_to(alpha: float, dur: float) -> void:
	if not is_instance_valid(_fade_rect) or not is_inside_tree():
		return
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", alpha, dur)
	await tw.finished


func _set_prompt(txt: String) -> void:
	_prompt_active = true
	GameManager.set_interaction_prompt("seven_basement", txt, true, 7)


func _clear_prompt() -> void:
	if _prompt_active:
		_prompt_active = false
		GameManager.set_interaction_prompt("seven_basement", "", false, 7)


func _get_all_descendants(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	for c in node.get_children():
		out.append(c)
		out.append_array(_get_all_descendants(c))
	return out
